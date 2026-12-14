"""
Season Schedule Index
---------------------
Maps the user's *local* calendar date to exact NBA game IDs using the official
season schedule, which includes real UTC tip-off times, statuses, and scores.

Data sources
------------
1. NBA public CDN (``cdn.nba.com/static/json/staticData/scheduleLeagueV2.json``):
   fast, reliable, and continuously updated for the current season.
2. Stats API (``ScheduleLeagueV2``) fallback for historical seasons or if the
   CDN is temporarily unreachable.
3. Stale SQLite cache fallback if both upstream sources are unavailable.

Why this exists
---------------
The NBA calendar is based on US Eastern Time. A 7:00 PM ET game on Jan 5 is
Jan 6 in Asia and still Jan 5 in the US. Deriving the NBA date with a hardcoded
``local_date - 1`` works in Asia but is wrong in the US and partially wrong in
Europe. The schedule index removes the guesswork: every game has a UTC tip-off
time, so its local date can be computed exactly.

The index is cached in memory and in SQLite. If the schedule endpoint is
unavailable and no cached schedule exists, callers fall back to
:func:`timezone_utils.nba_date_candidates`.
"""
from __future__ import annotations

import threading
import time
from datetime import datetime
from typing import Any, Dict, Iterable, List, Optional, Set

import requests

from . import cache_service
from .timezone_utils import utc_to_et_date, utc_to_local_date

SCHEDULE_TTL_HOURS = 2
_STALE_RETRY_SECONDS = 300
_FORCE_REFRESH_COOLDOWN_SECONDS = 60
_CACHE_KEY_PREFIX = "season_schedule_v1_"

_CDN_SCHEDULE_URLS = (
    "https://cdn.nba.com/static/json/staticData/scheduleLeagueV2.json",
    "https://cdn.nba.com/static/json/staticData/scheduleLeagueV2_1.json",
)
_CDN_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/125.0.0.0 Safari/537.36"
    ),
    "Referer": "https://www.nba.com/",
    "Origin": "https://www.nba.com",
    "Accept": "application/json, text/plain, */*",
    "Accept-Language": "en-US,en;q=0.9",
}

_LOCK = threading.Lock()
_MEMORY: Dict[str, Any] = {
    "season": None,
    "built_at": 0.0,
    "ttl_seconds": SCHEDULE_TTL_HOURS * 3600,
    "fetched_at": 0.0,
    "index": None,
}


def season_for_date(date_str: str) -> str:
    """
    Return the NBA season string (e.g. ``2025-26``) that contains ``date_str``.

    The NBA season starts in October. A July date belongs to the season that
    started the previous October.
    """
    day = datetime.strptime(date_str, "%Y-%m-%d")
    start_year = day.year if day.month >= 10 else day.year - 1
    return f"{start_year}-{str(start_year + 1)[-2:]}"


def _coerce_score(value: Any) -> int:
    try:
        return int(value) if value is not None else 0
    except (TypeError, ValueError):
        return 0


def _slim_game(raw: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """Keep only the fields needed to build the index and render score fallbacks."""
    game_id = raw.get("gameId")
    tipoff = raw.get("gameDateTimeUTC")
    if not game_id or not tipoff:
        return None

    home = raw.get("homeTeam") or {}
    away = raw.get("awayTeam") or {}

    return {
        "gameId": game_id,
        "gameDateTimeUTC": tipoff,
        "gameStatus": raw.get("gameStatus"),
        "gameStatusText": raw.get("gameStatusText"),
        "homeTeam": {
            "teamId": home.get("teamId"),
            "teamName": home.get("teamName"),
            "teamCity": home.get("teamCity"),
            "teamTricode": home.get("teamTricode"),
            "score": _coerce_score(home.get("score")),
        },
        "awayTeam": {
            "teamId": away.get("teamId"),
            "teamName": away.get("teamName"),
            "teamCity": away.get("teamCity"),
            "teamTricode": away.get("teamTricode"),
            "score": _coerce_score(away.get("score")),
        },
    }


def _extract_games_from_payload(data: Dict[str, Any]) -> List[Dict[str, Any]]:
    game_dates = (data.get("leagueSchedule") or {}).get("gameDates") or []
    games: List[Dict[str, Any]] = []
    for game_date in game_dates:
        for raw in game_date.get("games") or []:
            slim = _slim_game(raw)
            if slim is not None:
                games.append(slim)
    return games


def _fetch_schedule_from_cdn(season: str) -> Optional[List[Dict[str, Any]]]:
    """
    Fetch the official season schedule from NBA's public CDN.
    Returns None if the CDN is serving a different season or is unreachable.
    """
    last_error: Optional[Exception] = None
    for url in _CDN_SCHEDULE_URLS:
        try:
            resp = requests.get(url, headers=_CDN_HEADERS, timeout=15)
            resp.raise_for_status()
            data = resp.json()
            league_schedule = data.get("leagueSchedule") or {}

            league_id = str(league_schedule.get("leagueId") or "00")
            if league_id != "00":
                continue

            cdn_season = str(league_schedule.get("seasonYear") or "")
            if cdn_season and cdn_season != season:
                # CDN only serves the current season; let Stats API handle historical seasons.
                return None

            games = _extract_games_from_payload(data)
            if games:
                return games
        except Exception as error:
            last_error = error

    if last_error is not None:
        print(f"[Schedule] CDN fetch failed for {season}: {last_error}", flush=True)
    return None


def _fetch_schedule_from_stats(season: str) -> List[Dict[str, Any]]:
    """Fetch the official season schedule from stats.nba.com."""
    from nba_api.stats.endpoints import scheduleleaguev2

    data = scheduleleaguev2.ScheduleLeagueV2(season=season, timeout=15).get_dict()
    return _extract_games_from_payload(data)


def _fetch_schedule(season: str) -> List[Dict[str, Any]]:
    """Fetch and slim the official season schedule (CDN first, Stats API fallback)."""
    cdn_games = _fetch_schedule_from_cdn(season)
    if cdn_games:
        return cdn_games
    return _fetch_schedule_from_stats(season)


class ScheduleIndex:
    """Exact local-date / ET-date index for a single season."""

    def __init__(self, season: str, games: Iterable[Dict[str, Any]]):
        self.season = season
        self.by_game_id: Dict[str, Dict[str, Any]] = {}
        self.by_local_date: Dict[str, Set[str]] = {}
        self.by_et_date: Dict[str, Set[str]] = {}
        self.min_local_date: Optional[str] = None
        self.max_local_date: Optional[str] = None

        for game in games:
            game_id = game.get("gameId")
            tipoff = game.get("gameDateTimeUTC")
            if not game_id or not tipoff:
                continue

            try:
                local_date = utc_to_local_date(tipoff)
                et_date = utc_to_et_date(tipoff)
            except (ValueError, TypeError):
                continue

            # Prefer the NBA-provided team data, but allow callers to pass a
            # minimal {gameId, gameDateTimeUTC} record in tests.
            entry = dict(game)
            entry["localDate"] = local_date
            entry["etDate"] = et_date
            self.by_game_id[game_id] = entry
            self.by_local_date.setdefault(local_date, set()).add(game_id)
            self.by_et_date.setdefault(et_date, set()).add(game_id)

            if self.min_local_date is None or local_date < self.min_local_date:
                self.min_local_date = local_date
            if self.max_local_date is None or local_date > self.max_local_date:
                self.max_local_date = local_date

    def covers(self, local_date: str) -> bool:
        """Whether the official schedule covers this local date."""
        if self.min_local_date is None or self.max_local_date is None:
            return False
        return self.min_local_date <= local_date <= self.max_local_date

    def game_ids_for_local_date(self, local_date: str) -> Set[str]:
        """Game IDs that tip off on ``local_date`` in the user's timezone."""
        return set(self.by_local_date.get(local_date, set()))

    def et_dates_for_local_date(self, local_date: str) -> List[str]:
        """NBA/ET dates that need to be queried for ``local_date``."""
        game_ids = self.by_local_date.get(local_date, set())
        et_dates = {
            self.by_game_id[game_id]["etDate"]
            for game_id in game_ids
            if game_id in self.by_game_id
        }
        return sorted(et_dates)

    def tipoff_utc(self, game_id: str) -> Optional[str]:
        entry = self.by_game_id.get(game_id)
        return entry.get("gameDateTimeUTC") if entry else None

    def et_date(self, game_id: str) -> Optional[str]:
        entry = self.by_game_id.get(game_id)
        return entry.get("etDate") if entry else None

    def local_date(self, game_id: str) -> Optional[str]:
        entry = self.by_game_id.get(game_id)
        return entry.get("localDate") if entry else None


def _build_index(season: str, games: List[Dict[str, Any]]) -> ScheduleIndex:
    return ScheduleIndex(season, games)


def get_index(season: str, force_refresh: bool = False) -> Optional[ScheduleIndex]:
    """
    Get the schedule index for ``season``, fetching it if needed.

    Falls back to stale SQLite cache if upstream fetch fails. Returns None only
    when both upstream and local cache are unavailable.
    """
    global _MEMORY

    with _LOCK:
        now = time.monotonic()
        cached = _MEMORY.get("index")
        same_season = cached is not None and _MEMORY.get("season") == season
        mem_ttl = float(_MEMORY.get("ttl_seconds") or SCHEDULE_TTL_HOURS * 3600)
        mem_fresh = same_season and (now - float(_MEMORY.get("built_at") or 0.0) < mem_ttl)

        if mem_fresh:
            if not force_refresh:
                return cached  # type: ignore[return-value]
            if now - float(_MEMORY.get("fetched_at") or 0.0) < _FORCE_REFRESH_COOLDOWN_SECONDS:
                return cached  # type: ignore[return-value]

        cache_key = f"{_CACHE_KEY_PREFIX}{season}"

        if not force_refresh:
            stored = cache_service.get_cached_by_key(cache_key, ttl_hours=SCHEDULE_TTL_HOURS)
            if stored and isinstance(stored.get("games"), list) and stored["games"]:
                index = _build_index(season, stored["games"])
                _MEMORY = {
                    "season": season,
                    "built_at": now,
                    "ttl_seconds": SCHEDULE_TTL_HOURS * 3600,
                    "fetched_at": 0.0,
                    "index": index,
                }
                return index

        games: List[Dict[str, Any]] = []
        try:
            games = _fetch_schedule(season)
        except Exception as error:
            print(f"[Schedule] Failed to fetch {season} schedule: {error}", flush=True)

        if games:
            cache_service.cache_by_key(
                cache_key,
                {"games": games},
                ttl_hours=SCHEDULE_TTL_HOURS,
            )
            index = _build_index(season, games)
            _MEMORY = {
                "season": season,
                "built_at": now,
                "ttl_seconds": SCHEDULE_TTL_HOURS * 3600,
                "fetched_at": now,
                "index": index,
            }
            return index

        # Upstream failed or returned empty: fall back to stale SQLite cache if present.
        stale = cache_service.get_cached_by_key_fallback(cache_key)
        if stale and isinstance(stale.get("games"), list) and stale["games"]:
            print(
                f"[Schedule] Using stale cached {season} schedule "
                f"({len(stale['games'])} games)",
                flush=True,
            )
            index = _build_index(season, stale["games"])
            _MEMORY = {
                "season": season,
                "built_at": now,
                "ttl_seconds": _STALE_RETRY_SECONDS,
                "fetched_at": now,
                "index": index,
            }
            return index

        return cached if same_season else None  # type: ignore[return-value]


def get_index_for_date(date_str: str, force_refresh: bool = False) -> Optional[ScheduleIndex]:
    """Get the schedule index for the season containing ``date_str``."""
    try:
        season = season_for_date(date_str)
        if force_refresh:
            return get_index(season, force_refresh=True)
        return get_index(season)
    except (ValueError, TypeError):
        return None


def clear_memory_cache() -> None:
    """Drop the in-memory index (used by tests)."""
    global _MEMORY
    with _LOCK:
        _MEMORY = {
            "season": None,
            "built_at": 0.0,
            "ttl_seconds": SCHEDULE_TTL_HOURS * 3600,
            "fetched_at": 0.0,
            "index": None,
        }


__all__ = [
    "ScheduleIndex",
    "clear_memory_cache",
    "get_index",
    "get_index_for_date",
    "season_for_date",
]
