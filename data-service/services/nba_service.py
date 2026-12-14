"""
NBA Service
Wraps nba_api for game data access
"""
from typing import Any
from nba_api.live.nba.endpoints import scoreboard, boxscore, playbyplay
from nba_api.stats.static import teams
from nba_api.stats.endpoints import leaguestandings, commonteamroster, teamgamelog, teaminfocommon, teamdetails, teamplayerdashboard
from . import cache_service, schedule_service


class NBAService:
    """Service for fetching NBA game and team data"""

    _STATS_FAILURE_COOLDOWN_SECONDS = 300

    def __init__(self):
        self._teams_cache = None
        self._stats_api_failed_at: float | None = None

    def _is_stats_api_in_cooldown(self) -> bool:
        import time

        if self._stats_api_failed_at is None:
            return False
        if (time.monotonic() - self._stats_api_failed_at) >= self._STATS_FAILURE_COOLDOWN_SECONDS:
            self._stats_api_failed_at = None
            return False
        return True
    
    def get_today_games(self) -> list[dict[str, Any]]:
        """
        Get all games scheduled for today (user's local date).
        """
        from .timezone_utils import get_local_today
        
        # Get today's date in user's local timezone
        today_str = get_local_today()
        
        return self.get_games_by_date(today_str)

    def get_games_by_date(self, date_str: str) -> list[dict[str, Any]]:
        """
        Get games for a specific local date (YYYY-MM-DD in the user's timezone).

        Resolution order:
        1. Completed-date cache (keyed by local date).
        2. Live API for today (real-time scores and true UTC tip-off times).
        3. Official season schedule -> exact NBA/ET dates for this local date.
        4. Timezone heuristic fallback if the schedule is unavailable.

        The schedule index is authoritative because it knows every game's UTC
        tip-off time. That removes the previous hardcoded "local date - 1"
        assumption, which was correct in Asia but wrong in the US.
        """
        from datetime import datetime, timezone
        from .timezone_utils import (
            get_local_today,
            nba_date_candidates,
            utc_to_et_date,
            utc_to_local_date,
        )

        def normalize_cached(games: list[dict[str, Any]], target_date: str) -> list[dict[str, Any]]:
            """Ensure cached games always carry the display date."""
            for game in games:
                game["localDate"] = target_date
            return games

        local_today = get_local_today()
        is_today = date_str == local_today
        is_past = date_str < local_today
        is_future = date_str > local_today

        # 1. Cache completed/past dates by LOCAL date. Also check schedule cache for future dates.
        if not is_today:
            cached = cache_service.get_cached_games(date_str)
            if cached is None:
                cached = cache_service.get_cached_schedule(date_str)
            if cached is not None:
                return normalize_cached(cached, date_str)

        # 2. Today: the Live API has the freshest scores and true UTC times.
        if is_today:
            try:
                live_games, nba_game_date = self._fetch_today_games_via_live_api_with_date(date_str)
                if live_games:
                    for game in live_games:
                        game_time = game.get("gameTimeUTC", "")
                        game["localDate"] = utc_to_local_date(game_time) if game_time else date_str
                        game["gameDateET"] = utc_to_et_date(game_time) if game_time else nba_game_date

                    filtered_games = [g for g in live_games if g.get("localDate") == date_str]
                    if filtered_games and len(nba_date_candidates(date_str)) == 1:
                        print(
                            f"DEBUG: Live API (NBA date: {nba_game_date}) has "
                            f"{len(filtered_games)} games for local date {date_str}"
                        )
                        return filtered_games
                    print(
                        f"DEBUG: Live API (NBA date: {nba_game_date}) has no games "
                        f"for local date {date_str}"
                    )
            except Exception as e:
                print(f"DEBUG: Live API failed for today: {e}, falling back to Stats API")

        # 3. Official schedule: exact local-date -> game mapping.
        schedule = schedule_service.get_index_for_date(date_str)
        schedule_game_ids: set[str] | None = None

        if schedule is not None and schedule.covers(date_str):
            schedule_game_ids = schedule.game_ids_for_local_date(date_str)
            if not schedule_game_ids:
                # Off-day (or a game whose time is not announced yet). Cache the
                # empty result so we do not re-query the stats API every time.
                cache_service.cache_schedule(date_str, [])
                return []
            et_dates = schedule.et_dates_for_local_date(date_str)
        else:
            # Fallback: query the likely ET dates and filter by tip-off time
            # when the stats endpoint gives us one.
            et_dates = nba_date_candidates(date_str)

        def _schedule_has_complete_finals(sched: Any, gids: set[str]) -> bool:
            if sched is None or not gids:
                return False
            for gid in gids:
                s_game = sched.by_game_id.get(gid)
                if not s_game or int(s_game.get("gameStatus") or 0) != 3:
                    return False
                h_score = int((s_game.get("homeTeam") or {}).get("score") or 0)
                a_score = int((s_game.get("awayTeam") or {}).get("score") or 0)
                if h_score == 0 and a_score == 0:
                    return False
            return True

        # For past dates whose schedule entries are not yet marked Final, try one
        # forced CDN schedule refresh (cooldown-protected) before hitting stats.nba.com.
        if is_past and schedule is not None and schedule_game_ids and not _schedule_has_complete_finals(schedule, schedule_game_ids):
            refreshed = schedule_service.get_index_for_date(date_str, force_refresh=True)
            if refreshed is not None and refreshed.covers(date_str):
                schedule = refreshed
                schedule_game_ids = schedule.game_ids_for_local_date(date_str)
                et_dates = schedule.et_dates_for_local_date(date_str)

        schedule_is_complete = bool(
            schedule is not None
            and schedule_game_ids
            and (is_future or (is_past and _schedule_has_complete_finals(schedule, schedule_game_ids)))
        )

        # Build (home_team_id, away_team_id) -> official NBA gameId lookup when
        # schedule index covers this date, so ESPN fallback preserves NBA gameIds.
        nba_game_id_lookup: dict[tuple[int, int], str] = {}
        if schedule is not None and schedule_game_ids:
            for gid in schedule_game_ids:
                s_game = schedule.by_game_id.get(gid)
                if not s_game:
                    continue
                hid = (s_game.get("homeTeam") or {}).get("teamId")
                aid = (s_game.get("awayTeam") or {}).get("teamId")
                if hid and aid:
                    nba_game_id_lookup[(int(hid), int(aid))] = gid

        # 4. Fetch scoreboard for each relevant ET date only when the CDN
        # schedule does not already provide complete data for this date.
        # Fallback chain: NBA Stats API (circuit-broken) -> ESPN Scoreboard.
        import time

        games_by_id: dict[str, dict[str, Any]] = {}
        if not schedule_is_complete:
            if not self._is_stats_api_in_cooldown():
                stats_succeeded = False
                for et_date in et_dates:
                    try:
                        for game in self._fetch_stats_games(et_date):
                            games_by_id[game["gameId"]] = game
                        stats_succeeded = True
                    except Exception as e:
                        self._stats_api_failed_at = time.monotonic()
                        print(
                            f"[NBA API] Failed for ET date {et_date} (local {date_str}): {e}",
                            flush=True,
                        )
                        break
                if stats_succeeded:
                    self._stats_api_failed_at = None

            needs_espn_fallback = (
                not games_by_id
                or (
                    schedule_game_ids is not None
                    and any(gid not in games_by_id for gid in schedule_game_ids)
                )
            )
            if needs_espn_fallback:
                for et_date in et_dates:
                    try:
                        for game in self._fetch_games_from_espn(
                            et_date, nba_game_id_lookup=nba_game_id_lookup
                        ):
                            games_by_id.setdefault(game["gameId"], game)
                    except Exception as e:
                        print(
                            f"[ESPN Scoreboard] Failed for ET date {et_date} (local {date_str}): {e}",
                            flush=True,
                        )

        # Populate from schedule index for any games not returned by Stats API
        # (including future dates and CDN-complete past dates).
        if schedule is not None and schedule_game_ids:
            for gid in schedule_game_ids:
                if gid not in games_by_id and gid in schedule.by_game_id:
                    s_game = schedule.by_game_id[gid]
                    home_raw = s_game.get("homeTeam", {})
                    away_raw = s_game.get("awayTeam", {})
                    home_team = self._get_team_info(home_raw.get("teamId"))
                    away_team = self._get_team_info(away_raw.get("teamId"))
                    if not home_team.get("teamName") or home_team.get("teamName") == "Unknown":
                        home_team["teamName"] = home_raw.get("teamName", "")
                        home_team["teamCity"] = home_raw.get("teamCity", "")
                        home_team["teamTricode"] = home_raw.get("teamTricode", "")
                    if not away_team.get("teamName") or away_team.get("teamName") == "Unknown":
                        away_team["teamName"] = away_raw.get("teamName", "")
                        away_team["teamCity"] = away_raw.get("teamCity", "")
                        away_team["teamTricode"] = away_raw.get("teamTricode", "")

                    games_by_id[gid] = {
                        "gameId": gid,
                        "gameStatus": int(s_game.get("gameStatus") or 1),
                        "gameStatusText": s_game.get("gameStatusText") or "",
                        "period": 0,
                        "gameClock": "",
                        "gameTimeUTC": s_game.get("gameDateTimeUTC", ""),
                        "gameDateET": s_game.get("etDate", ""),
                        "localDate": s_game.get("localDate", date_str),
                        "homeTeam": {**home_team, "score": int(home_raw.get("score") or 0)},
                        "awayTeam": {**away_team, "score": int(away_raw.get("score") or 0)},
                    }

        games_list = list(games_by_id.values())

        # 5. Keep only the games that actually belong to this local date.
        if schedule_game_ids is not None:
            games_list = [g for g in games_list if g["gameId"] in schedule_game_ids]
        else:
            games_list = [
                g
                for g in games_list
                if (g.get("localDate") or date_str) == date_str
            ]

        # If both schedule index and stats API failed completely, fall back to
        # any stale per-date schedule cache rather than returning an empty off-day.
        if not games_list and schedule_game_ids is None:
            stale_date_cache = cache_service.get_cached_schedule_fallback(date_str)
            if stale_date_cache:
                return normalize_cached(stale_date_cache, date_str)

        # 6. Enrich with exact tip-off times and both calendar dates.
        if schedule is not None:
            for game in games_list:
                game_id = game.get("gameId", "")
                tipoff = schedule.tipoff_utc(game_id)
                if tipoff:
                    game["gameTimeUTC"] = tipoff
                game["gameDateET"] = schedule.et_date(game_id) or game.get("gameDateET")
                game["localDate"] = schedule.local_date(game_id) or date_str
        else:
            for game in games_list:
                game.setdefault("localDate", date_str)
                if not game.get("gameDateET") and game.get("gameTimeUTC"):
                    game["gameDateET"] = utc_to_et_date(game["gameTimeUTC"])

        # 6b. For past dates where a game is still missing final scores (e.g.
        # stale schedule + stats.nba.com unreachable), recover via CDN boxscore.
        if is_past and games_list:
            for game in games_list:
                needs_score = (
                    game.get("gameStatus") != 3
                    or (
                        int((game.get("homeTeam") or {}).get("score") or 0) == 0
                        and int((game.get("awayTeam") or {}).get("score") or 0) == 0
                    )
                )
                if not needs_score:
                    continue
                box_data = self.get_boxscore(game["gameId"])
                if box_data and int(box_data.get("gameStatus") or 0) == 3:
                    game["gameStatus"] = 3
                    game["gameStatusText"] = box_data.get("gameStatusText") or "Final"
                    game["period"] = box_data.get("period", game.get("period", 0))
                    game["homeTeam"]["score"] = int((box_data.get("homeTeam") or {}).get("score") or 0)
                    game["awayTeam"]["score"] = int((box_data.get("awayTeam") or {}).get("score") or 0)

        # 7. Merge live scores when today's games are in progress.
        has_live_games = any(g.get("gameStatus") == 2 for g in games_list)
        if games_list and (has_live_games or is_today):
            try:
                print(f"DEBUG: Attempting to merge live scores. is_today={is_today}")
                games_list = self._merge_live_scores(games_list)
                print(f"DEBUG: Merge successful. Games count: {len(games_list)}")
            except Exception as e:
                print(f"DEBUG: Merge failed: {e}")
                import traceback

                traceback.print_exc()

        # 8. Cache by LOCAL date. Empty off-days are cached via cache_schedule.
        all_completed = bool(games_list) and all(
            g.get("gameStatus") == 3 for g in games_list
        )
        all_scheduled = bool(games_list) and all(
            g.get("gameStatus") == 1 for g in games_list
        )

        if all_completed:
            cache_service.cache_games(date_str, games_list)
        elif all_scheduled and not is_past:
            cache_service.cache_schedule(date_str, games_list)

        return games_list

    def _fetch_stats_games(self, et_date: str) -> list[dict[str, Any]]:
        """
        Fetch one NBA/ET calendar day from Stats API (ScoreboardV3, with fallback to ScoreboardV2).
        """
        from datetime import datetime, timezone

        from .timezone_utils import utc_to_et_date, utc_to_local_date

        games: dict[str, dict[str, Any]] = {}

        # 1. Prefer ScoreboardV3
        try:
            from nba_api.stats.endpoints import scoreboardv3

            board = scoreboardv3.ScoreboardV3(game_date=et_date, timeout=5)
            data = board.get_dict()
            sb = data.get("scoreboard", {})
            sb_games = sb.get("games", [])
            for g in sb_games:
                game_id = g.get("gameId")
                if not game_id:
                    continue

                home_raw = g.get("homeTeam", {})
                away_raw = g.get("awayTeam", {})
                home_team = self._get_team_info(home_raw.get("teamId"))
                away_team = self._get_team_info(away_raw.get("teamId"))

                if not home_team.get("teamName") or home_team.get("teamName") == "Unknown":
                    home_team["teamName"] = home_raw.get("teamName") or home_raw.get("teamSlug", "")
                    home_team["teamCity"] = home_raw.get("teamCity", "")
                    home_team["teamTricode"] = home_raw.get("teamTricode", "")

                if not away_team.get("teamName") or away_team.get("teamName") == "Unknown":
                    away_team["teamName"] = away_raw.get("teamName") or away_raw.get("teamSlug", "")
                    away_team["teamCity"] = away_raw.get("teamCity", "")
                    away_team["teamTricode"] = away_raw.get("teamTricode", "")

                home_score = home_raw.get("score")
                away_score = away_raw.get("score")

                game_time_utc = g.get("gameTimeUTC", "")
                games[game_id] = {
                    "gameId": game_id,
                    "gameStatus": int(g.get("gameStatus", 1)),
                    "gameStatusText": g.get("gameStatusText", ""),
                    "period": g.get("period", 0),
                    "gameClock": self._parse_game_clock(g.get("gameClock", "")) if g.get("gameClock") else "",
                    "gameTimeUTC": game_time_utc,
                    "gameDateET": et_date,
                    "localDate": utc_to_local_date(game_time_utc) if game_time_utc else None,
                    "homeTeam": {**home_team, "score": home_score if home_score is not None else 0},
                    "awayTeam": {**away_team, "score": away_score if away_score is not None else 0},
                }

            if games:
                if any(g["gameStatus"] == 1 for g in games.values()):
                    now_et_date = utc_to_et_date(datetime.now(timezone.utc).isoformat())
                    if et_date < now_et_date:
                        self._fill_scores_from_gamelog(list(games.values()), et_date)
                return list(games.values())
        except Exception as e:
            print(f"[NBA API] ScoreboardV3 failed for {et_date}: {e}", flush=True)

        # 2. ScoreboardV2 fallback
        try:
            from nba_api.stats.endpoints import scoreboardv2

            board = scoreboardv2.ScoreboardV2(game_date=et_date, timeout=5)
            data = board.get_dict()

            if "resultSets" in data and len(data["resultSets"]) >= 2:
                headers = data["resultSets"][0]["headers"]
                rows = data["resultSets"][0]["rowSet"]
                header_map = {name: index for index, name in enumerate(headers)}

                line_score_headers = data["resultSets"][1]["headers"]
                line_score_rows = data["resultSets"][1]["rowSet"]
                line_score_map = {
                    name: index for index, name in enumerate(line_score_headers)
                }

                for row in rows:
                    game_id = row[header_map["GAME_ID"]]
                    if game_id in games:
                        continue

                    home_id = row[header_map["HOME_TEAM_ID"]]
                    away_id = row[header_map["VISITOR_TEAM_ID"]]

                    home_score = 0
                    away_score = 0
                    for line_row in line_score_rows:
                        if line_row[line_score_map["GAME_ID"]] != game_id:
                            continue
                        team_id = line_row[line_score_map["TEAM_ID"]]
                        points = line_row[line_score_map["PTS"]]
                        if points is None:
                            points = 0
                        if team_id == home_id:
                            home_score = points
                        elif team_id == away_id:
                            away_score = points

                    home_team = self._get_team_info(home_id)
                    away_team = self._get_team_info(away_id)

                    games[game_id] = {
                        "gameId": game_id,
                        "gameStatus": int(row[header_map["GAME_STATUS_ID"]]),
                        "gameStatusText": row[header_map["GAME_STATUS_TEXT"]],
                        "period": 0,
                        "gameClock": "",
                        "gameTimeUTC": "",
                        "gameDateET": et_date,
                        "homeTeam": {**home_team, "score": home_score},
                        "awayTeam": {**away_team, "score": away_score},
                    }

                if games and any(g["gameStatus"] == 1 for g in games.values()):
                    now_et_date = utc_to_et_date(datetime.now(timezone.utc).isoformat())
                    if et_date < now_et_date:
                        self._fill_scores_from_gamelog(list(games.values()), et_date)
        except Exception:
            pass

        return list(games.values())

    def _fill_scores_from_gamelog(
        self, games_list: list[dict[str, Any]], et_date: str
    ) -> None:
        """Best-effort score recovery from LeagueGameLog for past ET dates."""
        try:
            from datetime import datetime, timezone

            from nba_api.stats.endpoints import leaguegamelog

            from .timezone_utils import utc_to_et_date

            now_et_date = utc_to_et_date(datetime.now(timezone.utc).isoformat())
            if et_date >= now_et_date:
                return

            year, month, day = map(int, et_date.split("-"))
            season_start_year = year if month >= 10 else year - 1
            season_str = f"{season_start_year}-{str(season_start_year + 1)[-2:]}"
            log_date = f"{month:02d}/{day:02d}/{year}"

            log = leaguegamelog.LeagueGameLog(
                season=season_str,
                date_from_nullable=log_date,
                date_to_nullable=log_date,
            )
            log_data = log.get_dict()
            if "resultSets" not in log_data or not log_data["resultSets"]:
                return

            result_set = log_data["resultSets"][0]
            log_headers = result_set["headers"]
            log_rows = result_set["rowSet"]
            log_map = {name: index for index, name in enumerate(log_headers)}

            scores_map: dict[int, int] = {}
            for log_row in log_rows:
                team_id = log_row[log_map["TEAM_ID"]]
                points = log_row[log_map["PTS"]]
                if points is not None:
                    scores_map[team_id] = points

            for game in games_list:
                if game.get("gameStatus") != 1:
                    continue
                home_id = game["homeTeam"]["teamId"]
                away_id = game["awayTeam"]["teamId"]
                if home_id in scores_map and away_id in scores_map:
                    game["homeTeam"]["score"] = scores_map[home_id]
                    game["awayTeam"]["score"] = scores_map[away_id]
                    game["gameStatus"] = 3
                    game["gameStatusText"] = "Final"
        except Exception:
            # The fallback is optional; never break the main endpoint for it.
            return

    def _fetch_today_games_via_live_api_with_date(self, date_str: str) -> tuple[list[dict[str, Any]], str]:
        """
        Fetch games using the Live API (CDN).
        Returns a tuple of (games_list, nba_game_date).
        
        The nba_game_date is the date according to NBA's calendar (Eastern Time),
        which may differ from the user's local date.
        """
        try:
            live_board = scoreboard.ScoreBoard()
            live_data = live_board.get_dict()
            
            if 'scoreboard' not in live_data or 'games' not in live_data['scoreboard']:
                return [], ""
            
            nba_game_date = live_data['scoreboard'].get('gameDate', '')

            games = live_data['scoreboard']['games']
            formatted_games = []
            
            for lg in games:
                # Map Live API fields to our internal format
                formatted_games.append({
                    "gameId": lg['gameId'],
                    "gameStatus": lg['gameStatus'],
                    "gameStatusText": lg['gameStatusText'],
                    "period": lg['period'],
                    "gameClock": self._parse_game_clock(lg['gameClock']),
                    "gameTimeUTC": lg['gameTimeUTC'],
                    # localDate will be added by ensure_local_date in caller
                    "homeTeam": {
                        "teamId": lg['homeTeam']['teamId'],
                        "teamName": lg['homeTeam']['teamName'],
                        "teamCity": lg['homeTeam']['teamCity'],
                        "teamTricode": lg['homeTeam']['teamTricode'],
                        "score": lg['homeTeam']['score']
                    },
                    "awayTeam": {
                        "teamId": lg['awayTeam']['teamId'],
                        "teamName": lg['awayTeam']['teamName'],
                        "teamCity": lg['awayTeam']['teamCity'],
                        "teamTricode": lg['awayTeam']['teamTricode'],
                        "score": lg['awayTeam']['score']
                    }
                })
                
            # Overlay live games with single-game CDN boxscore so stale edge-cached
            # todaysScoreboard_00.json scores never lag behind the game detail view.
            live_games = [g for g in formatted_games if g.get("gameStatus") == 2]
            if live_games:
                self._overlay_live_games_with_boxscores(live_games)

            return formatted_games, nba_game_date
        except Exception as e:
            print(f"Error parsing Live API: {e}")
            raise e

    def _overlay_live_games_with_boxscores(self, live_games: list[dict[str, Any]]) -> None:
        """
        Refresh in-progress games in place using single-game CDN boxscore files,
        which update more frequently than the aggregated todaysScoreboard_00.json.
        Only applies updates that are at least as fresh (higher status or score/period).
        """
        from concurrent.futures import ThreadPoolExecutor

        def _fetch_one(game_id: str) -> tuple[str, dict[str, Any] | None]:
            try:
                return game_id, self.get_boxscore(game_id)
            except Exception:
                return game_id, None

        max_workers = min(4, len(live_games))
        with ThreadPoolExecutor(max_workers=max_workers) as pool:
            results = dict(pool.map(_fetch_one, [g["gameId"] for g in live_games]))

        for g in live_games:
            box_data = results.get(g["gameId"])
            if not box_data:
                continue
            box_status = int(box_data.get("gameStatus") or 0)
            cur_status = int(g.get("gameStatus") or 0)
            if box_status < cur_status:
                continue

            box_home = int((box_data.get("homeTeam") or {}).get("score") or 0)
            box_away = int((box_data.get("awayTeam") or {}).get("score") or 0)
            cur_home = int((g.get("homeTeam") or {}).get("score") or 0)
            cur_away = int((g.get("awayTeam") or {}).get("score") or 0)

            box_period = int(box_data.get("period") or 0)
            cur_period = int(g.get("period") or 0)

            if box_status == cur_status and (box_home + box_away) < (cur_home + cur_away) and box_period <= cur_period:
                continue

            g["gameStatus"] = box_status
            if box_data.get("gameStatusText"):
                g["gameStatusText"] = box_data["gameStatusText"]
            if box_period > 0:
                g["period"] = box_period
            if box_data.get("gameClock") is not None:
                g["gameClock"] = self._parse_game_clock(str(box_data.get("gameClock") or ""))
            g["homeTeam"]["score"] = box_home
            g["awayTeam"]["score"] = box_away

    
    def _merge_live_scores(self, games_list: list[dict[str, Any]]) -> list[dict[str, Any]]:
        """
        Merge real-time scores from Live API for games that are in progress.
        Only updates games with gameStatus=2.
        """
        # Fetch Live API scoreboard
        live_board = scoreboard.ScoreBoard()
        live_data = live_board.get_dict()
        
        if 'scoreboard' not in live_data or 'games' not in live_data['scoreboard']:
            return games_list
        
        live_games = live_data['scoreboard']['games']
        
        # Build lookup by gameId
        live_lookup = {}
        for lg in live_games:
            live_lookup[lg['gameId']] = lg
        
        # Merge live data into our games list
        for game in games_list:
            game_id = game['gameId']
            if game_id in live_lookup:
                lg = live_lookup[game_id]
                
                # Update scores
                game['homeTeam']['score'] = lg.get('homeTeam', {}).get('score', game['homeTeam']['score'])
                game['awayTeam']['score'] = lg.get('awayTeam', {}).get('score', game['awayTeam']['score'])
                
                # Update status
                game['gameStatus'] = lg.get('gameStatus', game['gameStatus'])
                game['gameStatusText'] = lg.get('gameStatusText', game['gameStatusText'])
                
                # Update period and clock (for live games)
                game['period'] = lg.get('period', 0)
                raw_clock = lg.get('gameClock', '')
                game['gameClock'] = self._parse_game_clock(raw_clock)
        
        return games_list
    
    def _parse_game_clock(self, iso_clock: str) -> str:
        """
        Parse ISO 8601 duration format (PT06M58.00S or PT45.20S) to human readable (6:58 / 0:45).
        """
        if not iso_clock or not iso_clock.startswith('PT'):
            return iso_clock

        import re
        match = re.match(r'PT(?:(\d+)M)?([\d.]+)S', iso_clock)
        if match:
            minutes = int(match.group(1) or 0)
            seconds = int(float(match.group(2)))
            return f"{minutes}:{seconds:02d}"
        return iso_clock
    
    def _get_team_info(self, team_id: int) -> dict:
        all_teams = self.get_all_teams()
        for t in all_teams:
            if t['id'] == team_id:
                return {
                    "teamId": t['id'],
                    "teamName": t['nickname'],
                    "teamCity": t['city'],
                    "teamTricode": t['abbreviation'],
                }
        return {"teamId": team_id, "teamName": "Unknown", "teamCity": "", "teamTricode": "UNK"}

    def get_all_teams(self) -> list[dict[str, Any]]:
        """
        Get all NBA teams (cached)
        
        Returns:
            List of team dictionaries
        """
        if self._teams_cache is None:
            self._teams_cache = teams.get_teams()
        return self._teams_cache
    
    def get_boxscore(self, game_id: str) -> dict[str, Any]:
        """
        Get boxscore for a specific game.
        Uses cache for completed games.
        """
        # Check cache first
        cached = cache_service.get_cached_boxscore(game_id)
        if cached is not None:
            return cached
        
        try:
            box = boxscore.BoxScore(game_id=game_id)
            data = box.get_dict()
            game_data = data.get("game", {})
            
            # Cache if game is completed (gameStatus = 3)
            if game_data and game_data.get("gameStatus") == 3:
                cache_service.cache_boxscore(game_id, game_data)
            
            return game_data
        except Exception:
            return None

    def get_playbyplay(self, game_id: str, game_status: int = None) -> dict[str, Any]:
        """
        Get play-by-play data for a specific game.
        Caches data for completed games (gameStatus=3).
        
        Args:
            game_id: NBA game ID
            game_status: Optional game status (3=Final). If provided, enables caching.
        """
        try:
            # Check cache first for completed games
            if game_status == 3:
                cached = cache_service.get_cached_playbyplay(game_id)
                if cached:
                    return cached
            
            # Fetch from API
            pbp = playbyplay.PlayByPlay(game_id=game_id)
            data = pbp.get_dict()
            game_data = data.get("game", {})
            
            # Cache if game is completed
            if game_status == 3 and game_data:
                cache_service.cache_playbyplay(game_id, game_data)
            
            return game_data
        except Exception:
            return None

    _TEAM_CONFERENCE_BY_ID: dict[int, str] = {
        # East (15)
        1610612737: "East",  # Atlanta Hawks
        1610612738: "East",  # Boston Celtics
        1610612739: "East",  # Cleveland Cavaliers
        1610612741: "East",  # Chicago Bulls
        1610612748: "East",  # Miami Heat
        1610612749: "East",  # Milwaukee Bucks
        1610612751: "East",  # Brooklyn Nets
        1610612752: "East",  # New York Knicks
        1610612753: "East",  # Orlando Magic
        1610612754: "East",  # Indiana Pacers
        1610612755: "East",  # Philadelphia 76ers
        1610612761: "East",  # Toronto Raptors
        1610612764: "East",  # Washington Wizards
        1610612765: "East",  # Detroit Pistons
        1610612766: "East",  # Charlotte Hornets
        # West (15)
        1610612740: "West",  # New Orleans Pelicans
        1610612742: "West",  # Dallas Mavericks
        1610612743: "West",  # Denver Nuggets
        1610612744: "West",  # Golden State Warriors
        1610612745: "West",  # Houston Rockets
        1610612746: "West",  # LA Clippers
        1610612747: "West",  # Los Angeles Lakers
        1610612750: "West",  # Minnesota Timberwolves
        1610612756: "West",  # Phoenix Suns
        1610612757: "West",  # Portland Trail Blazers
        1610612758: "West",  # Sacramento Kings
        1610612759: "West",  # San Antonio Spurs
        1610612760: "West",  # Oklahoma City Thunder
        1610612762: "West",  # Utah Jazz
        1610612763: "West",  # Memphis Grizzlies
    }

    def _compute_standings_from_cdn(self, force: bool = False) -> list[dict[str, Any]]:
        """
        Compute real-time NBA regular-season standings directly from the NBA CDN
        season schedule (scheduleLeagueV2.json) overlaid with today's CDN live
        scoreboard so newly completed games are reflected immediately without
        depending on stats.nba.com.
        """
        from functools import cmp_to_key
        from .timezone_utils import get_local_today

        today_str = get_local_today()
        schedule = schedule_service.get_index_for_date(today_str, force_refresh=force)
        if schedule is None or not schedule.by_game_id:
            return []

        # Collect regular-season games (gameId prefix "002").
        # Excludes preseason ("001"), All-Star ("003"), playoffs ("004"),
        # Play-In ("005"), and NBA Cup Championship ("006").
        games_by_id: dict[str, dict[str, Any]] = {}
        for gid, s_game in schedule.by_game_id.items():
            if not str(gid).startswith("002"):
                continue
            games_by_id[gid] = {
                "gameId": gid,
                "gameStatus": int(s_game.get("gameStatus") or 0),
                "gameTimeUTC": s_game.get("gameDateTimeUTC") or "",
                "homeTeam": dict(s_game.get("homeTeam") or {}),
                "awayTeam": dict(s_game.get("awayTeam") or {}),
            }

        # Overlay today's live CDN scoreboard so games that just went Final are
        # included immediately even before scheduleLeagueV2.json updates.
        try:
            live_games, _ = self._fetch_today_games_via_live_api_with_date(today_str)
            for lg in live_games:
                gid = str(lg.get("gameId") or "")
                if not gid.startswith("002"):
                    continue
                if int(lg.get("gameStatus") or 0) == 3:
                    games_by_id[gid] = {
                        "gameId": gid,
                        "gameStatus": 3,
                        "gameTimeUTC": lg.get("gameTimeUTC")
                        or (games_by_id.get(gid) or {}).get("gameTimeUTC", ""),
                        "homeTeam": dict(lg.get("homeTeam") or {}),
                        "awayTeam": dict(lg.get("awayTeam") or {}),
                    }
        except Exception as e:
            print(f"[Standings] Live scoreboard overlay skipped: {e}", flush=True)

        total_final_regular = 0
        completed_games: list[dict[str, Any]] = []
        for g in games_by_id.values():
            if g.get("gameStatus") != 3:
                continue
            total_final_regular += 1
            home = g.get("homeTeam") or {}
            away = g.get("awayTeam") or {}
            home_id = home.get("teamId")
            away_id = away.get("teamId")
            home_score = int(home.get("score") or 0)
            away_score = int(away.get("score") or 0)
            if (
                home_id not in self._TEAM_CONFERENCE_BY_ID
                or away_id not in self._TEAM_CONFERENCE_BY_ID
                or (home_score == 0 and away_score == 0)
                or home_score == away_score
            ):
                continue
            completed_games.append(g)

        if not completed_games or len(completed_games) < total_final_regular:
            print(
                f"[Standings] CDN schedule incomplete ({len(completed_games)}/{total_final_regular} "
                "final regular-season games have scores); skipping CDN standings computation",
                flush=True,
            )
            return []

        completed_games.sort(key=lambda g: (g.get("gameTimeUTC") or "", g.get("gameId") or ""))

        stats: dict[int, dict[str, Any]] = {}
        for team_id, conf in self._TEAM_CONFERENCE_BY_ID.items():
            info = self._get_team_info(team_id)
            stats[team_id] = {
                "teamId": team_id,
                "teamCity": info.get("teamCity", ""),
                "teamName": info.get("teamName", ""),
                "teamAbbreviation": info.get("teamTricode", ""),
                "conference": conf,
                "wins": 0,
                "losses": 0,
                "homeWins": 0,
                "homeLosses": 0,
                "roadWins": 0,
                "roadLosses": 0,
                "confWins": 0,
                "confLosses": 0,
                "pointDiff": 0,
                "results": [],  # chronological list of 'W' / 'L'
                "h2h": {},  # opp_id -> [wins, losses]
            }

        for g in completed_games:
            home = g["homeTeam"]
            away = g["awayTeam"]
            hid = home["teamId"]
            aid = away["teamId"]
            h_score = int(home["score"])
            a_score = int(away["score"])
            home_won = h_score > a_score
            same_conf = stats[hid]["conference"] == stats[aid]["conference"]

            h_st = stats[hid]
            a_st = stats[aid]
            h_st["pointDiff"] += h_score - a_score
            a_st["pointDiff"] += a_score - h_score

            h_h2h = h_st["h2h"].setdefault(aid, [0, 0])
            a_h2h = a_st["h2h"].setdefault(hid, [0, 0])

            if home_won:
                h_st["wins"] += 1
                h_st["homeWins"] += 1
                h_st["results"].append("W")
                h_h2h[0] += 1

                a_st["losses"] += 1
                a_st["roadLosses"] += 1
                a_st["results"].append("L")
                a_h2h[1] += 1

                if same_conf:
                    h_st["confWins"] += 1
                    a_st["confLosses"] += 1
            else:
                a_st["wins"] += 1
                a_st["roadWins"] += 1
                a_st["results"].append("W")
                a_h2h[0] += 1

                h_st["losses"] += 1
                h_st["homeLosses"] += 1
                h_st["results"].append("L")
                h_h2h[1] += 1

                if same_conf:
                    a_st["confWins"] += 1
                    h_st["confLosses"] += 1

        def _win_pct(w: int, l: int) -> float:
            total = w + l
            return (w / total) if total > 0 else 0.0

        def _compare_teams(a: dict[str, Any], b: dict[str, Any]) -> int:
            # Higher win% first
            pct_a = _win_pct(a["wins"], a["losses"])
            pct_b = _win_pct(b["wins"], b["losses"])
            if abs(pct_a - pct_b) > 1e-9:
                return -1 if pct_a > pct_b else 1

            # Head-to-head tiebreaker
            h2h_a = a["h2h"].get(b["teamId"])
            if h2h_a and (h2h_a[0] + h2h_a[1]) > 0:
                h2h_pct_a = _win_pct(h2h_a[0], h2h_a[1])
                h2h_pct_b = 1.0 - h2h_pct_a
                if abs(h2h_pct_a - h2h_pct_b) > 1e-9:
                    return -1 if h2h_pct_a > h2h_pct_b else 1

            # Conference win% tiebreaker
            conf_a = _win_pct(a["confWins"], a["confLosses"])
            conf_b = _win_pct(b["confWins"], b["confLosses"])
            if abs(conf_a - conf_b) > 1e-9:
                return -1 if conf_a > conf_b else 1

            # Point differential tiebreaker
            if a["pointDiff"] != b["pointDiff"]:
                return -1 if a["pointDiff"] > b["pointDiff"] else 1

            # Total wins tiebreaker
            if a["wins"] != b["wins"]:
                return -1 if a["wins"] > b["wins"] else 1

            return -1 if a["teamName"] < b["teamName"] else (1 if a["teamName"] > b["teamName"] else 0)

        standings_rows: list[dict[str, Any]] = []
        for conf in ("East", "West"):
            conf_teams = [s for s in stats.values() if s["conference"] == conf]
            conf_teams.sort(key=cmp_to_key(_compare_teams))
            leader = conf_teams[0] if conf_teams else None

            for rank, st in enumerate(conf_teams, start=1):
                w = st["wins"]
                l = st["losses"]
                pct = round(_win_pct(w, l), 3)
                gb = (
                    round(((leader["wins"] - w) + (l - leader["losses"])) / 2.0, 1)
                    if leader is not None
                    else 0.0
                )

                last_10 = st["results"][-10:]
                l10_w = sum(1 for r in last_10 if r == "W")
                l10_l = len(last_10) - l10_w

                streak_count = 0
                streak_type = ""
                if st["results"]:
                    streak_type = st["results"][-1]
                    for r in reversed(st["results"]):
                        if r == streak_type:
                            streak_count += 1
                        else:
                            break
                signed_streak = streak_count if streak_type == "W" else -streak_count
                str_streak = f"{streak_type} {streak_count}" if streak_type else ""

                standings_rows.append({
                    "TeamID": st["teamId"],
                    "TeamCity": st["teamCity"],
                    "TeamName": st["teamName"],
                    "TeamAbbreviation": st["teamAbbreviation"],
                    "Conference": conf,
                    "PlayoffRank": rank,
                    "WINS": w,
                    "LOSSES": l,
                    "WinPCT": pct,
                    "ConferenceGamesBack": gb,
                    "L10": f"{l10_w}-{l10_l}",
                    "CurrentStreak": signed_streak,
                    "strCurrentStreak": str_streak,
                    "HOME": f"{st['homeWins']}-{st['homeLosses']}",
                    "ROAD": f"{st['roadWins']}-{st['roadLosses']}",
                    "Record": f"{w}-{l}",
                })

        return standings_rows

    _ESPN_STANDINGS_URL = "https://site.api.espn.com/apis/v2/sports/basketball/nba/standings"
    _ESPN_SCOREBOARD_URL = "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard"
    _ESPN_TO_NBA_ABBREV: dict[str, str] = {
        "GS": "GSW",
        "NY": "NYK",
        "NO": "NOP",
        "SA": "SAS",
        "UTAH": "UTA",
        "WSH": "WAS",
        "PHO": "PHX",
    }
    _ESPN_HEADERS: dict[str, str] = {
        "User-Agent": (
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            "AppleWebKit/537.36 (KHTML, like Gecko) "
            "Chrome/131.0.0.0 Safari/537.36"
        ),
        "Accept": "application/json",
    }

    def _resolve_espn_team(self, espn_team: dict[str, Any]) -> dict[str, Any] | None:
        all_teams = self.get_all_teams()
        by_tricode = {t["abbreviation"].upper(): t for t in all_teams}
        by_nickname = {t["nickname"].lower(): t for t in all_teams}
        by_full_name = {t["full_name"].lower(): t for t in all_teams}

        raw_abbr = str(espn_team.get("abbreviation") or "").upper()
        mapped_abbr = self._ESPN_TO_NBA_ABBREV.get(raw_abbr, raw_abbr)
        if mapped_abbr in by_tricode:
            return by_tricode[mapped_abbr]
        for key in ("shortDisplayName", "name", "displayName"):
            val = str(espn_team.get(key) or "").strip().lower()
            if val in by_nickname:
                return by_nickname[val]
            if val in by_full_name:
                return by_full_name[val]
        return None

    def _fetch_games_from_espn(
        self,
        et_date: str,
        nba_game_id_lookup: dict[tuple[int, int], str] | None = None,
    ) -> list[dict[str, Any]]:
        """
        Fetch one NBA/ET calendar day from ESPN's public scoreboard API.
        Normalizes teams to canonical NBA IDs/tricodes and attaches official
        NBA gameIds when ``nba_game_id_lookup`` has a matching matchup.
        """
        import re
        import requests
        from .timezone_utils import utc_to_et_date, utc_to_local_date

        date_param = et_date.replace("-", "")
        resp = requests.get(
            self._ESPN_SCOREBOARD_URL,
            params={"dates": date_param},
            headers=self._ESPN_HEADERS,
            timeout=8,
        )
        resp.raise_for_status()
        payload = resp.json()

        games_list: list[dict[str, Any]] = []
        for event in payload.get("events") or []:
            competitions = event.get("competitions") or []
            if not competitions:
                continue
            comp = competitions[0]
            competitors = comp.get("competitors") or []
            home_comp = next((c for c in competitors if c.get("homeAway") == "home"), None)
            away_comp = next((c for c in competitors if c.get("homeAway") == "away"), None)
            if not home_comp or not away_comp:
                continue

            home_nba = self._resolve_espn_team(home_comp.get("team") or {})
            away_nba = self._resolve_espn_team(away_comp.get("team") or {})
            if not home_nba or not away_nba:
                continue

            home_id = int(home_nba["id"])
            away_id = int(away_nba["id"])
            try:
                home_score = int(home_comp.get("score") or 0)
            except (TypeError, ValueError):
                home_score = 0
            try:
                away_score = int(away_comp.get("score") or 0)
            except (TypeError, ValueError):
                away_score = 0

            status = comp.get("status") or event.get("status") or {}
            status_type = status.get("type") or {}
            state = str(status_type.get("state") or "").lower()
            completed = bool(status_type.get("completed"))
            if completed or state == "post":
                game_status = 3
            elif state == "in":
                game_status = 2
            else:
                game_status = 1

            status_text = str(
                status_type.get("shortDetail") or status_type.get("description") or ""
            ).strip()
            try:
                period = int(status.get("period") or 0)
            except (TypeError, ValueError):
                period = 0
            game_clock = str(status.get("displayClock") or "").strip()

            raw_utc = str(comp.get("date") or event.get("date") or "").strip()
            if re.match(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}Z$", raw_utc):
                game_time_utc = raw_utc[:-1] + ":00Z"
            else:
                game_time_utc = raw_utc

            game_id = None
            if nba_game_id_lookup:
                game_id = nba_game_id_lookup.get((home_id, away_id))
            if not game_id:
                espn_id = str(
                    event.get("id")
                    or f"{date_param}_{away_nba['abbreviation']}_{home_nba['abbreviation']}"
                )
                game_id = f"espn_{espn_id}"

            games_list.append({
                "gameId": game_id,
                "gameStatus": game_status,
                "gameStatusText": status_text,
                "period": period,
                "gameClock": game_clock,
                "gameTimeUTC": game_time_utc,
                "gameDateET": utc_to_et_date(game_time_utc) if game_time_utc else et_date,
                "localDate": utc_to_local_date(game_time_utc) if game_time_utc else et_date,
                "homeTeam": {
                    "teamId": home_id,
                    "teamName": home_nba["nickname"],
                    "teamCity": home_nba["city"],
                    "teamTricode": home_nba["abbreviation"],
                    "score": home_score,
                },
                "awayTeam": {
                    "teamId": away_id,
                    "teamName": away_nba["nickname"],
                    "teamCity": away_nba["city"],
                    "teamTricode": away_nba["abbreviation"],
                    "score": away_score,
                },
            })

        return games_list

    def _fetch_standings_from_espn(self) -> list[dict[str, Any]]:
        """
        Fetch official, real-time NBA regular-season standings from ESPN's
        public v2 standings endpoint. Reflects official NBA standings (including
        NBA Cup Group Play, Quarterfinals, and Semifinals; excluding only the
        NBA Cup Championship game) without depending on stats.nba.com.
        """
        import re
        import requests

        headers = {
            "User-Agent": (
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) "
                "Chrome/131.0.0.0 Safari/537.36"
            ),
            "Accept": "application/json",
        }
        resp = requests.get(self._ESPN_STANDINGS_URL, headers=headers, timeout=10)
        resp.raise_for_status()
        payload = resp.json()

        all_teams = self.get_all_teams()
        by_tricode = {t["abbreviation"].upper(): t for t in all_teams}
        by_nickname = {t["nickname"].lower(): t for t in all_teams}
        by_full_name = {t["full_name"].lower(): t for t in all_teams}

        def _resolve_nba_team(espn_team: dict[str, Any]) -> dict[str, Any] | None:
            raw_abbr = str(espn_team.get("abbreviation") or "").upper()
            mapped_abbr = self._ESPN_TO_NBA_ABBREV.get(raw_abbr, raw_abbr)
            if mapped_abbr in by_tricode:
                return by_tricode[mapped_abbr]
            for key in ("shortDisplayName", "name", "displayName"):
                val = str(espn_team.get(key) or "").strip().lower()
                if val in by_nickname:
                    return by_nickname[val]
                if val in by_full_name:
                    return by_full_name[val]
            return None

        def _find_stat(
            stats_list: list[dict[str, Any]],
            names: tuple[str, ...],
            abbrs: tuple[str, ...] = (),
        ) -> dict[str, Any] | None:
            name_set = {n.lower() for n in names}
            abbr_set = {a.lower() for a in abbrs}
            for s in stats_list:
                sname = str(s.get("name") or "").strip().lower()
                if sname in name_set:
                    return s
            for s in stats_list:
                sabbr = str(s.get("abbreviation") or s.get("shortDisplayName") or "").strip().lower()
                if sabbr in abbr_set:
                    return s
            return None

        def _stat_int(stat: dict[str, Any] | None, default: int = 0) -> int:
            if not stat:
                return default
            val = stat.get("value")
            if val is not None:
                try:
                    return int(round(float(val)))
                except (TypeError, ValueError):
                    pass
            disp = str(stat.get("displayValue") or "").strip()
            try:
                return int(round(float(disp)))
            except (TypeError, ValueError):
                return default

        def _stat_float(stat: dict[str, Any] | None, default: float | None = None) -> float | None:
            if not stat:
                return default
            val = stat.get("value")
            if val is not None:
                try:
                    return float(val)
                except (TypeError, ValueError):
                    pass
            disp = str(stat.get("displayValue") or "").strip()
            if disp in ("", "-", "--", "—"):
                return 0.0
            try:
                return float(disp)
            except (TypeError, ValueError):
                return default

        def _stat_text(stat: dict[str, Any] | None, default: str = "") -> str:
            if not stat:
                return default
            return str(stat.get("displayValue") or stat.get("summary") or default).strip()

        by_conf: dict[str, list[dict[str, Any]]] = {"East": [], "West": []}
        seen_ids: set[int] = set()

        for child in payload.get("children") or []:
            child_label = f"{child.get('name', '')} {child.get('abbreviation', '')}".lower()
            child_conf = "East" if "east" in child_label else ("West" if "west" in child_label else "")
            entries = (child.get("standings") or {}).get("entries") or []

            for entry in entries:
                espn_team = entry.get("team") or {}
                nba_team = _resolve_nba_team(espn_team)
                if not nba_team:
                    continue
                team_id = int(nba_team["id"])
                if team_id in seen_ids:
                    continue
                seen_ids.add(team_id)

                conf = self._TEAM_CONFERENCE_BY_ID.get(team_id) or child_conf
                if conf not in by_conf:
                    continue

                stats_list = entry.get("stats") or []
                wins = _stat_int(_find_stat(stats_list, ("wins",), ("w",)), 0)
                losses = _stat_int(_find_stat(stats_list, ("losses",), ("l",)), 0)

                win_pct_val = _stat_float(_find_stat(stats_list, ("winpercent",), ("pct",)))
                if win_pct_val is None:
                    total = wins + losses
                    win_pct_val = (wins / total) if total > 0 else 0.0
                win_pct = round(win_pct_val, 3)

                gb_val = _stat_float(_find_stat(stats_list, ("gamesbehind",), ("gb",)))
                seed = _stat_int(_find_stat(stats_list, ("playoffseed",), ("seed",)), 0)

                streak_stat = _find_stat(stats_list, ("streak",), ("strk",))
                signed_streak = _stat_int(streak_stat, 0)
                raw_streak = _stat_text(streak_stat, "")
                m = re.match(r"^([WL])\s*(\d+)$", raw_streak.upper())
                if m:
                    s_type, s_num = m.group(1), int(m.group(2))
                    str_streak = f"{s_type} {s_num}"
                    if signed_streak == 0:
                        signed_streak = s_num if s_type == "W" else -s_num
                elif signed_streak > 0:
                    str_streak = f"W {signed_streak}"
                elif signed_streak < 0:
                    str_streak = f"L {abs(signed_streak)}"
                else:
                    str_streak = ""

                l10 = _stat_text(
                    _find_stat(stats_list, ("last ten games", "lasttengames"), ("l10",)),
                    "0-0",
                )
                home_rec = _stat_text(_find_stat(stats_list, ("home",), ("home",)), "")
                road_rec = _stat_text(_find_stat(stats_list, ("road", "away"), ("away", "road")), "")

                by_conf[conf].append({
                    "TeamID": team_id,
                    "TeamCity": nba_team["city"],
                    "TeamName": nba_team["nickname"],
                    "TeamAbbreviation": nba_team["abbreviation"],
                    "Conference": conf,
                    "PlayoffRank": seed,
                    "WINS": wins,
                    "LOSSES": losses,
                    "WinPCT": win_pct,
                    "ConferenceGamesBack": round(gb_val, 1) if gb_val is not None else None,
                    "L10": l10,
                    "CurrentStreak": signed_streak,
                    "strCurrentStreak": str_streak,
                    "HOME": home_rec,
                    "ROAD": road_rec,
                    "Record": f"{wins}-{losses}",
                })

        standings_rows: list[dict[str, Any]] = []
        for conf in ("East", "West"):
            conf_rows = by_conf[conf]
            conf_rows.sort(
                key=lambda r: (
                    r["PlayoffRank"] if r["PlayoffRank"] > 0 else 99,
                    -r["WinPCT"],
                    -r["WINS"],
                    r["TeamName"],
                )
            )
            leader = conf_rows[0] if conf_rows else None
            for idx, row in enumerate(conf_rows, start=1):
                if row["PlayoffRank"] <= 0:
                    row["PlayoffRank"] = idx
                if row["ConferenceGamesBack"] is None:
                    row["ConferenceGamesBack"] = (
                        round(((leader["WINS"] - row["WINS"]) + (row["LOSSES"] - leader["LOSSES"])) / 2.0, 1)
                        if leader is not None
                        else 0.0
                    )
                standings_rows.append(row)

        if len(standings_rows) != 30:
            print(
                f"[Standings] ESPN returned {len(standings_rows)} teams (expected 30); discarding",
                flush=True,
            )
            return []

        return standings_rows

    def get_standings(self, force: bool = False) -> list[dict[str, Any]]:
        """
        Get current league standings with caching.
        Uses 30-minute cache TTL by default. When ``force=True``, bypasses the
        cache (subject to a short cooldown window) and fetches live official
        standings with fallback chain:
        1. ESPN public NBA standings API (real-time, official, no stats.nba.com block)
        2. NBA Stats API LeagueStandings (short timeout)
        3. NBA CDN schedule + live scoreboard computation (only if schedule scores are complete)
        4. Stale SQLite standings cache
        """
        if not force:
            cached = cache_service.get_cached_standings()
            if cached is not None:
                return cached
        else:
            cached_with_age = cache_service.get_cached_standings_with_age()
            if cached_with_age is not None:
                data, age_seconds = cached_with_age
                if age_seconds < cache_service.STANDINGS_FORCE_COOLDOWN_SECONDS:
                    return data

        # 1. Primary: ESPN public NBA standings API.
        try:
            espn_standings = self._fetch_standings_from_espn()
            if len(espn_standings) == 30:
                cache_service.cache_standings(espn_standings)
                return espn_standings
        except Exception as e:
            print(f"[Standings] ESPN fetch failed: {e}, trying Stats API", flush=True)

        # 2. Fallback: Stats API LeagueStandings (short timeout so clients never hang).
        try:
            ls = leaguestandings.LeagueStandings(timeout=5)
            data = ls.get_dict()
            if 'resultSets' in data and len(data['resultSets']) > 0:
                result_set = data['resultSets'][0]
                headers = result_set['headers']
                row_set = result_set['rowSet']

                standings = [dict(zip(headers, row)) for row in row_set]
                if len(standings) == 30:
                    cache_service.cache_standings(standings)
                    return standings
        except Exception as e:
            print(f"[Standings] Stats API failed: {e}, trying CDN computation", flush=True)

        # 3. Fallback: compute from NBA CDN schedule + live scoreboard (strictly guarded).
        try:
            cdn_standings = self._compute_standings_from_cdn(force=force)
            if len(cdn_standings) == 30:
                cache_service.cache_standings(cdn_standings)
                return cdn_standings
        except Exception as e:
            print(f"[Standings] CDN computation failed: {e}, trying fallback cache", flush=True)

        # 4. Last resort: stale cache.
        fallback = cache_service.get_cached_standings_fallback()
        if fallback:
            print(f"[Standings] Using fallback cache with {len(fallback)} teams", flush=True)
            return fallback
        return []

    def get_team_roster(self, team_id: int) -> dict[str, Any]:
        """
        Get team roster with player stats.
        Uses commonteamroster for basic info and teamplayerdashboard for stats.
        Caches for 24 hours.
        """
        cache_key = f"team_roster_{team_id}"
        
        # Check cache first (24h TTL)
        cached = cache_service.get_cached_by_key(cache_key, ttl_hours=24)
        if cached is not None:
            return cached
        
        try:
            # Get basic roster info
            roster = commonteamroster.CommonTeamRoster(team_id=team_id)
            roster_data = roster.get_dict()
            
            players = []
            coaches = []
            
            if 'resultSets' in roster_data:
                for result_set in roster_data['resultSets']:
                    name = result_set.get('name', '')
                    headers = result_set['headers']
                    rows = result_set['rowSet']
                    
                    if name == 'CommonTeamRoster':
                        for row in rows:
                            player = dict(zip(headers, row))
                            players.append({
                                'playerId': player.get('PLAYER_ID'),
                                'name': player.get('PLAYER'),
                                'num': player.get('NUM'),
                                'position': player.get('POSITION'),
                                'height': player.get('HEIGHT'),
                                'weight': player.get('WEIGHT'),
                                'age': player.get('AGE'),
                                'exp': player.get('EXP'),
                                'school': player.get('SCHOOL'),
                            })
                    elif name == 'Coaches':
                        for row in rows:
                            coach = dict(zip(headers, row))
                            coaches.append({
                                'coachId': coach.get('COACH_ID'),
                                'name': coach.get('COACH_NAME'),
                                'type': coach.get('COACH_TYPE'),
                                'isAssistant': coach.get('IS_ASSISTANT'),
                            })
            
            # Try to get player stats from teamplayerdashboard
            try:
                dashboard = teamplayerdashboard.TeamPlayerDashboard(team_id=team_id)
                dash_data = dashboard.get_dict()
                
                # Build stats lookup by player_id
                stats_lookup = {}
                if 'resultSets' in dash_data:
                    for result_set in dash_data['resultSets']:
                        if result_set.get('name') == 'PlayersSeasonTotals':
                            headers = result_set['headers']
                            rows = result_set['rowSet']
                            for row in rows:
                                player_stats = dict(zip(headers, row))
                                pid = player_stats.get('PLAYER_ID')
                                gp = player_stats.get('GP') or 1
                                # Safely coalesce None stats to 0 before arithmetic
                                stats_lookup[pid] = {
                                    'gp': gp,
                                    'ppg': round((player_stats.get('PTS') or 0) / gp, 1),
                                    'rpg': round((player_stats.get('REB') or 0) / gp, 1),
                                    'apg': round((player_stats.get('AST') or 0) / gp, 1),
                                    'spg': round((player_stats.get('STL') or 0) / gp, 1),
                                    'bpg': round((player_stats.get('BLK') or 0) / gp, 1),
                                    'fgPct': round((player_stats.get('FG_PCT') or 0) * 100, 1),
                                    'fg3Pct': round((player_stats.get('FG3_PCT') or 0) * 100, 1),
                                    'ftPct': round((player_stats.get('FT_PCT') or 0) * 100, 1),
                                    'min': round((player_stats.get('MIN') or 0) / gp, 1),
                                }
                
                # Merge stats into players
                for player in players:
                    pid = player.get('playerId')
                    if pid in stats_lookup:
                        player['stats'] = stats_lookup[pid]
                        
            except Exception as e:
                print(f"[TeamRoster] Failed to get player stats: {e}")
            
            result = {
                'teamId': team_id,
                'players': players,
                'coaches': coaches,
            }
            
            # Cache the result
            cache_service.cache_by_key(cache_key, result, ttl_hours=24)
            
            return result
        except Exception as e:
            print(f"[TeamRoster] API failed for team {team_id}: {e}")
            return {'teamId': team_id, 'players': [], 'coaches': []}

    def get_team_gamelog(self, team_id: int, last_n: int = 10) -> dict[str, Any]:
        """
        Get team's recent game log.
        Uses leaguegamelog to get PLUS_MINUS data for opponent score calculation.
        Caches for 1 hour.
        """
        cache_key = f"team_gamelog_{team_id}_{last_n}"
        
        # Check cache (1h TTL)
        cached = cache_service.get_cached_by_key(cache_key, ttl_hours=1)
        if cached is not None:
            return cached
        
        try:
            # Use leaguegamelog which provides PLUS_MINUS
            from nba_api.stats.endpoints import leaguegamelog
            
            # Determine season string (e.g. '2025-26')
            from datetime import datetime
            now = datetime.now()
            season_start_year = now.year if now.month >= 10 else now.year - 1
            season_str = f"{season_start_year}-{str(season_start_year + 1)[-2:]}"

            gamelog = leaguegamelog.LeagueGameLog(season=season_str)
            log_data = gamelog.get_dict()
            
            games = []
            
            if 'resultSets' in log_data and len(log_data['resultSets']) > 0:
                result_set = log_data['resultSets'][0]
                headers = result_set['headers']
                rows = result_set['rowSet']
                
                # Build a map of all games by GAME_ID for opponent lookup
                all_games_by_id: dict[str, list] = {}
                for row in rows:
                    game = dict(zip(headers, row))
                    game_id = game.get('GAME_ID')
                    if game_id:
                        if game_id not in all_games_by_id:
                            all_games_by_id[game_id] = []
                        all_games_by_id[game_id].append(game)
                
                # Filter for the requested team and get last N games
                team_games = [dict(zip(headers, row)) for row in rows if row[headers.index('TEAM_ID')] == team_id]
                
                # Sort by date descending (newest first)
                team_games.sort(key=lambda x: x.get('GAME_DATE', ''), reverse=True)
                
                for game in team_games[:last_n]:
                    pts = game.get('PTS') or 0
                    plus_minus = game.get('PLUS_MINUS') or 0
                    game_id = game.get('GAME_ID')
                    
                    # Try to find opponent score from the same game
                    opp_pts = 0
                    if game_id and game_id in all_games_by_id:
                        for g in all_games_by_id[game_id]:
                            if g.get('TEAM_ID') != team_id:
                                opp_pts = g.get('PTS') or 0
                                break
                    
                    # Fallback: calculate from plus_minus if opponent not found
                    if opp_pts == 0 and plus_minus != 0:
                        opp_pts = pts - plus_minus
                    
                    games.append({
                        'gameId': game_id,
                        'date': game.get('GAME_DATE'),
                        'matchup': game.get('MATCHUP'),
                        'result': game.get('WL'),
                        'wins': 0,  # Not available in leaguegamelog
                        'losses': 0,
                        'points': pts,
                        'oppPoints': opp_pts,
                        'plusMinus': plus_minus,
                        'fgm': game.get('FGM'),
                        'fga': game.get('FGA'),
                        'fgPct': round((game.get('FG_PCT') or 0) * 100, 1),
                        'fg3m': game.get('FG3M'),
                        'fg3a': game.get('FG3A'),
                        'fg3Pct': round((game.get('FG3_PCT') or 0) * 100, 1),
                        'ftm': game.get('FTM'),
                        'fta': game.get('FTA'),
                        'ftPct': round((game.get('FT_PCT') or 0) * 100, 1),
                        'reb': game.get('REB'),
                        'ast': game.get('AST'),
                        'stl': game.get('STL'),
                        'blk': game.get('BLK'),
                        'tov': game.get('TOV'),
                    })
            
            # Calculate current streak
            streak = 0
            streak_type = ''
            if games:
                first_result = games[0].get('result')
                streak_type = first_result
                for g in games:
                    if g.get('result') == first_result:
                        streak += 1
                    else:
                        break
            
            result = {
                'teamId': team_id,
                'games': games,
                'streak': streak,
                'streakType': streak_type,  # 'W' or 'L'
            }
            
            # Cache the result
            cache_service.cache_by_key(cache_key, result, ttl_hours=1)
            
            return result
        except Exception as e:
            print(f"[TeamGamelog] API failed for team {team_id}: {e}")
            return {'teamId': team_id, 'games': [], 'streak': 0, 'streakType': ''}

    def get_team_info(self, team_id: int) -> dict[str, Any]:
        """
        Get team details and season info.
        Uses teamdetails for background info and teaminfocommon for season stats.
        Caches for 7 days.
        """
        cache_key = f"team_info_{team_id}"
        
        # Check cache (7 day TTL)
        cached = cache_service.get_cached_by_key(cache_key, ttl_hours=168)
        if cached is not None:
            return cached
        
        try:
            result = {
                'teamId': team_id,
                'background': {},
                'seasonInfo': {},
                'seasonRanks': {},
                'championships': [],
                'confTitles': [],
                'divTitles': [],
                'retiredNumbers': [],
                'hallOfFame': [],
            }
            
            # Get team details (background, history, awards)
            try:
                details = teamdetails.TeamDetails(team_id=team_id)
                details_data = details.get_dict()
                
                if 'resultSets' in details_data:
                    for result_set in details_data['resultSets']:
                        name = result_set.get('name', '')
                        headers = result_set['headers']
                        rows = result_set['rowSet']
                        
                        if name == 'TeamBackground' and rows:
                            bg = dict(zip(headers, rows[0]))
                            result['background'] = {
                                'nickname': bg.get('NICKNAME'),
                                'city': bg.get('CITY'),
                                'arena': bg.get('ARENA'),
                                'arenaCapacity': bg.get('ARENACAPACITY'),
                                'owner': bg.get('OWNER'),
                                'gm': bg.get('GENERALMANAGER'),
                                'headCoach': bg.get('HEADCOACH'),
                                'dLeagueAffiliate': bg.get('DLEAGUEAFFILIATION'),
                                'yearFounded': bg.get('YEARFOUNDED'),
                            }
                        elif name == 'TeamAwardsChampionships':
                            result['championships'] = [
                                {'year': dict(zip(headers, row)).get('YEARAWARDED')}
                                for row in rows
                            ]
                        elif name == 'TeamAwardsConf':
                            result['confTitles'] = [
                                {'year': dict(zip(headers, row)).get('YEARAWARDED')}
                                for row in rows
                            ]
                        elif name == 'TeamAwardsDiv':
                            result['divTitles'] = [
                                {'year': dict(zip(headers, row)).get('YEARAWARDED')}
                                for row in rows
                            ]
                        elif name == 'TeamRetired':
                            for row in rows:
                                retired = dict(zip(headers, row))
                                result['retiredNumbers'].append({
                                    'playerId': retired.get('PLAYERID'),
                                    'player': retired.get('PLAYER'),
                                    'jersey': retired.get('JERSEY'),
                                    'position': retired.get('POSITION'),
                                })
                        elif name == 'TeamHof':
                            for row in rows:
                                hof = dict(zip(headers, row))
                                result['hallOfFame'].append({
                                    'playerId': hof.get('PLAYERID'),
                                    'player': hof.get('PLAYER'),
                                    'position': hof.get('POSITION'),
                                    'year': hof.get('YEAR'),
                                })
            except Exception as e:
                print(f"[TeamInfo] TeamDetails failed: {e}")
            
            # Get team season info (record, rankings)
            try:
                info = teaminfocommon.TeamInfoCommon(team_id=team_id)
                info_data = info.get_dict()
                
                if 'resultSets' in info_data:
                    for result_set in info_data['resultSets']:
                        name = result_set.get('name', '')
                        headers = result_set['headers']
                        rows = result_set['rowSet']
                        
                        if name == 'TeamInfoCommon' and rows:
                            info_row = dict(zip(headers, rows[0]))
                            result['seasonInfo'] = {
                                'seasonYear': info_row.get('SEASON_YEAR'),
                                'teamCity': info_row.get('TEAM_CITY'),
                                'teamName': info_row.get('TEAM_NAME'),
                                'tricode': info_row.get('TEAM_ABBREVIATION'),
                                'conference': info_row.get('TEAM_CONFERENCE'),
                                'division': info_row.get('TEAM_DIVISION'),
                                'wins': info_row.get('W'),
                                'losses': info_row.get('L'),
                                'pct': round((info_row.get('PCT') or 0), 3),
                                'confRank': info_row.get('CONF_RANK'),
                                'divRank': info_row.get('DIV_RANK'),
                            }
                        elif name == 'TeamSeasonRanks' and rows:
                            ranks_row = dict(zip(headers, rows[0]))
                            result['seasonRanks'] = {
                                'ptsRank': ranks_row.get('PTS_RANK'),
                                'ptsPg': ranks_row.get('PTS_PG'),
                                'rebRank': ranks_row.get('REB_RANK'),
                                'rebPg': ranks_row.get('REB_PG'),
                                'astRank': ranks_row.get('AST_RANK'),
                                'astPg': ranks_row.get('AST_PG'),
                                'oppPtsRank': ranks_row.get('OPP_PTS_RANK'),
                                'oppPtsPg': ranks_row.get('OPP_PTS_PG'),
                            }
            except Exception as e:
                print(f"[TeamInfo] TeamInfoCommon failed: {e}")
            
            # Only cache when upstream actually returned data (avoid 7-day empty cache poisoning)
            if result['background'] or result['seasonInfo']:
                cache_service.cache_by_key(cache_key, result, ttl_hours=168)

            return result
        except Exception as e:
            print(f"[TeamInfo] API failed for team {team_id}: {e}")
            return {'teamId': team_id, 'background': {}, 'seasonInfo': {}, 'seasonRanks': {}}    
    def _format_games(self, games: list[dict]) -> list[dict[str, Any]]:
        """Format raw game data into a cleaner structure"""
        formatted = []
        for game in games:
            formatted.append({
                "gameId": game.get("gameId"),
                "gameStatus": game.get("gameStatus"),  # 1=Scheduled, 2=InProgress, 3=Final
                "gameStatusText": game.get("gameStatusText"),
                "period": game.get("period"),
                "gameClock": game.get("gameClock"),
                "gameTimeUTC": game.get("gameTimeUTC"),
                "homeTeam": {
                    "teamId": game.get("homeTeam", {}).get("teamId"),
                    "teamName": game.get("homeTeam", {}).get("teamName"),
                    "teamCity": game.get("homeTeam", {}).get("teamCity"),
                    "teamTricode": game.get("homeTeam", {}).get("teamTricode"),
                    "score": game.get("homeTeam", {}).get("score", 0),
                },
                "awayTeam": {
                    "teamId": game.get("awayTeam", {}).get("teamId"),
                    "teamName": game.get("awayTeam", {}).get("teamName"),
                    "teamCity": game.get("awayTeam", {}).get("teamCity"),
                    "teamTricode": game.get("awayTeam", {}).get("teamTricode"),
                    "score": game.get("awayTeam", {}).get("score", 0),
                },
            })
        return formatted

    def preload_future_schedules(self, days: int = 14) -> dict:
        """
        Preload game schedules for the next N days.
        Called on startup to ensure smooth browsing of future dates.
        Returns stats about cached dates.
        """
        from datetime import datetime, timedelta
        
        cached_count = 0
        failed_count = 0
        
        today = datetime.now()
        
        for i in range(1, days + 1):
            future_date = today + timedelta(days=i)
            date_str = future_date.strftime('%Y-%m-%d')
            
            # Skip if already cached and not stale
            if cache_service.is_schedule_cached(date_str):
                cached_count += 1
                continue
            
            try:
                # Fetch and cache (will auto-cache if all games are scheduled)
                games = self.get_games_by_date(date_str)
                if games:
                    cached_count += 1
                    print(f"[Preload] Cached schedule for {date_str}: {len(games)} games", flush=True)
            except Exception as e:
                failed_count += 1
                print(f"[Preload] Failed to cache {date_str}: {e}", flush=True)
        
        return {
            "days_requested": days,
            "cached": cached_count,
            "failed": failed_count
        }
