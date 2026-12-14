"""Tests for real-time NBA standings fetching (ESPN primary, CDN fallback, stale cache)."""
import os
import sqlite3
import tempfile
import unittest
from unittest import mock

from services import cache_service, schedule_service
from services.nba_service import NBAService


class StandingsTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self._original_db_path = cache_service.CACHE_DB_PATH
        self._original_schema_checked = cache_service._schema_checked
        cache_service.CACHE_DB_PATH = os.path.join(self._tmp.name, "cache.db")
        cache_service._schema_checked = False
        schedule_service.clear_memory_cache()
        self.service = NBAService()

    def tearDown(self):
        schedule_service.clear_memory_cache()
        cache_service.CACHE_DB_PATH = self._original_db_path
        cache_service._schema_checked = self._original_schema_checked
        self._tmp.cleanup()

    def _build_espn_payload(self) -> dict:
        """Build a realistic 30-team ESPN v2 standings payload using ESPN abbreviations."""
        nba_to_espn = {
            "GSW": "GS",
            "NYK": "NY",
            "NOP": "NO",
            "SAS": "SA",
            "UTA": "UTAH",
            "WAS": "WSH",
        }
        all_teams = self.service.get_all_teams()
        east_entries = []
        west_entries = []

        east_rank = 0
        west_rank = 0
        for t in all_teams:
            tid = t["id"]
            conf = NBAService._TEAM_CONFERENCE_BY_ID[tid]
            if conf == "East":
                east_rank += 1
                rank = east_rank
                target = east_entries
            else:
                west_rank += 1
                rank = west_rank
                target = west_entries

            wins = 22 - rank
            losses = 3 + rank
            espn_abbr = nba_to_espn.get(t["abbreviation"], t["abbreviation"])

            # Give Rockets a distinct recent loss streak to verify formatting
            if t["abbreviation"] == "HOU":
                wins, losses, streak_val, streak_disp, l10 = 18, 6, -1, "L1", "7-3"
            elif t["abbreviation"] == "SAS":
                wins, losses, streak_val, streak_disp, l10 = 20, 5, 3, "W3", "8-2"
            else:
                streak_val, streak_disp, l10 = 2, "W2", "6-4"

            target.append({
                "team": {
                    "abbreviation": espn_abbr,
                    "shortDisplayName": t["nickname"],
                    "displayName": t["full_name"],
                },
                "stats": [
                    {"name": "wins", "value": float(wins), "displayValue": str(wins)},
                    {"name": "losses", "value": float(losses), "displayValue": str(losses)},
                    {"name": "winPercent", "value": wins / (wins + losses)},
                    {"name": "gamesBehind", "value": float(rank - 1), "displayValue": "-" if rank == 1 else str(rank - 1)},
                    {"name": "playoffSeed", "value": float(rank), "displayValue": str(rank)},
                    {"name": "streak", "value": float(streak_val), "displayValue": streak_disp},
                    {"name": "Last Ten Games", "displayValue": l10, "summary": l10},
                    {"name": "Home", "displayValue": "10-2", "summary": "10-2"},
                    {"name": "Road", "displayValue": "8-4", "summary": "8-4"},
                ],
            })

        return {
            "children": [
                {"name": "Eastern Conference", "abbreviation": "East", "standings": {"entries": east_entries}},
                {"name": "Western Conference", "abbreviation": "West", "standings": {"entries": west_entries}},
            ]
        }

    def test_espn_standings_primary_maps_abbreviations_and_normalizes_fields(self):
        """ESPN v2 standings resolves all 30 NBA teams (including GS/NY/NO/SA/UTAH/WSH)."""
        mock_resp = mock.MagicMock()
        mock_resp.json.return_value = self._build_espn_payload()
        mock_resp.raise_for_status.return_value = None

        with mock.patch("requests.get", return_value=mock_resp):
            standings = self.service.get_standings(force=True)

        self.assertEqual(len(standings), 30)
        by_abbr = {row["TeamAbbreviation"]: row for row in standings}

        # Verify remapped ESPN abbreviations resolved to canonical NBA tricodes & IDs
        for expected_tricode in ("GSW", "NYK", "NOP", "SAS", "UTA", "WAS"):
            self.assertIn(expected_tricode, by_abbr)

        rockets = by_abbr["HOU"]
        self.assertEqual(rockets["TeamID"], 1610612745)
        self.assertEqual(rockets["Conference"], "West")
        self.assertEqual(rockets["WINS"], 18)
        self.assertEqual(rockets["LOSSES"], 6)
        self.assertEqual(rockets["L10"], "7-3")
        self.assertEqual(rockets["CurrentStreak"], -1)
        self.assertEqual(rockets["strCurrentStreak"], "L 1")
        self.assertEqual(rockets["HOME"], "10-2")
        self.assertEqual(rockets["ROAD"], "8-4")

        spurs = by_abbr["SAS"]
        self.assertEqual(spurs["TeamID"], 1610612759)
        self.assertEqual(spurs["strCurrentStreak"], "W 3")

    def test_cdn_standings_rejects_incomplete_scoreless_schedule(self):
        """Stale scoreless schedule + today's live games must NOT produce 1-0/0-1 standings."""
        stale_scoreless_schedule = [
            # Historical final game from old cache without scores
            {
                "gameId": "0022600010",
                "gameDateTimeUTC": "2026-12-10T01:00:00Z",
                "gameStatus": 3,
                "homeTeam": {"teamId": 1610612745},
                "awayTeam": {"teamId": 1610612759},
            },
            # Today's game
            {
                "gameId": "0022600030",
                "gameDateTimeUTC": "2026-12-13T23:00:00Z",
                "gameStatus": 1,
                "homeTeam": {"teamId": 1610612741},
                "awayTeam": {"teamId": 1610612745},
            },
        ]
        live_today_games = [
            {
                "gameId": "0022600030",
                "gameStatus": 3,
                "gameTimeUTC": "2026-12-13T23:00:00Z",
                "homeTeam": {"teamId": 1610612741, "score": 115},
                "awayTeam": {"teamId": 1610612745, "score": 107},
            }
        ]

        with mock.patch("services.timezone_utils.get_local_today", return_value="2026-12-14"), \
             mock.patch.object(schedule_service, "_fetch_schedule", return_value=stale_scoreless_schedule), \
             mock.patch.object(
                 self.service,
                 "_fetch_today_games_via_live_api_with_date",
                 return_value=(live_today_games, "2026-12-13"),
             ):
            result = self.service._compute_standings_from_cdn(force=True)

        self.assertEqual(result, [])

    def test_cdn_standings_overlays_live_final_games_and_computes_streaks(self):
        """Regular-season CDN schedule + live Final overlay computes accurate standings when complete."""
        schedule_games = [
            # Preseason game (001) should be ignored
            {
                "gameId": "0012600001",
                "gameDateTimeUTC": "2026-10-05T00:00:00Z",
                "gameStatus": 3,
                "homeTeam": {"teamId": 1610612745, "score": 90},
                "awayTeam": {"teamId": 1610612759, "score": 110},
            },
            # Game 1: Rockets beat Spurs at home
            {
                "gameId": "0022600010",
                "gameDateTimeUTC": "2026-12-10T01:00:00Z",
                "gameStatus": 3,
                "homeTeam": {"teamId": 1610612745, "score": 112},
                "awayTeam": {"teamId": 1610612759, "score": 104},
            },
            # Game 2: Rockets beat Lakers on road
            {
                "gameId": "0022600020",
                "gameDateTimeUTC": "2026-12-12T03:00:00Z",
                "gameStatus": 3,
                "homeTeam": {"teamId": 1610612747, "score": 99},
                "awayTeam": {"teamId": 1610612745, "score": 108},
            },
            # Game 3 (today): still marked Scheduled in scheduleLeagueV2.json
            {
                "gameId": "0022600030",
                "gameDateTimeUTC": "2026-12-13T23:00:00Z",
                "gameStatus": 1,
                "homeTeam": {"teamId": 1610612741, "score": 0},
                "awayTeam": {"teamId": 1610612745, "score": 0},
            },
            # NBA Cup Final (006) should be ignored for regular-season standings
            {
                "gameId": "0062600001",
                "gameDateTimeUTC": "2026-12-12T01:00:00Z",
                "gameStatus": 3,
                "homeTeam": {"teamId": 1610612738, "score": 94},
                "awayTeam": {"teamId": 1610612759, "score": 84},
            },
        ]

        live_today_games = [
            {
                "gameId": "0022600030",
                "gameStatus": 3,
                "gameTimeUTC": "2026-12-13T23:00:00Z",
                "homeTeam": {"teamId": 1610612741, "score": 115},
                "awayTeam": {"teamId": 1610612745, "score": 107},
            }
        ]

        with mock.patch.object(self.service, "_fetch_standings_from_espn", side_effect=RuntimeError("espn down")), \
             mock.patch("nba_api.stats.endpoints.leaguestandings.LeagueStandings", side_effect=RuntimeError("stats down")), \
             mock.patch("services.timezone_utils.get_local_today", return_value="2026-12-14"), \
             mock.patch.object(schedule_service, "_fetch_schedule", return_value=schedule_games), \
             mock.patch.object(
                 self.service,
                 "_fetch_today_games_via_live_api_with_date",
                 return_value=(live_today_games, "2026-12-13"),
             ):
            standings = self.service.get_standings(force=True)

        self.assertEqual(len(standings), 30)
        by_id = {row["TeamID"]: row for row in standings}

        rockets = by_id[1610612745]
        self.assertEqual(rockets["Conference"], "West")
        self.assertEqual(rockets["WINS"], 2)
        self.assertEqual(rockets["LOSSES"], 1)
        self.assertEqual(rockets["L10"], "2-1")
        self.assertEqual(rockets["strCurrentStreak"], "L 1")
        self.assertEqual(rockets["HOME"], "1-0")
        self.assertEqual(rockets["ROAD"], "1-1")
        self.assertEqual(rockets["PlayoffRank"], 1)

        bulls = by_id[1610612741]
        self.assertEqual(bulls["Conference"], "East")
        self.assertEqual(bulls["WINS"], 1)
        self.assertEqual(bulls["LOSSES"], 0)
        self.assertEqual(bulls["strCurrentStreak"], "W 1")
        self.assertEqual(bulls["PlayoffRank"], 1)

        # Celtics NBA Cup Final (006) was not counted in regular-season record
        celtics = by_id[1610612738]
        self.assertEqual(celtics["WINS"], 0)
        self.assertEqual(celtics["LOSSES"], 0)

    def test_get_standings_falls_back_to_stale_cache_when_all_sources_fail(self):
        stale_data = [
            {
                "TeamID": 1610612745,
                "TeamCity": "Houston",
                "TeamName": "Rockets",
                "Conference": "West",
                "PlayoffRank": 2,
                "WINS": 18,
                "LOSSES": 5,
            }
        ]
        cache_service.cache_standings(stale_data)

        conn = sqlite3.connect(cache_service.CACHE_DB_PATH)
        conn.execute("UPDATE standings_cache SET cached_at = '2020-01-01T00:00:00'")
        conn.commit()
        conn.close()

        with mock.patch.object(self.service, "_fetch_standings_from_espn", side_effect=RuntimeError("espn down")), \
             mock.patch.object(self.service, "_compute_standings_from_cdn", return_value=[]), \
             mock.patch("nba_api.stats.endpoints.leaguestandings.LeagueStandings", side_effect=RuntimeError("stats down")):
            standings = self.service.get_standings(force=True)
            self.assertEqual(len(standings), 1)
            self.assertEqual(standings[0]["TeamName"], "Rockets")


if __name__ == "__main__":
    unittest.main()
