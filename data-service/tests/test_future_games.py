"""Tests for future game schedule retrieval, ScoreboardV3, and fallback."""
import os
import tempfile
import unittest
from unittest import mock

from tests.helpers import set_timezone

from services import cache_service, schedule_service
from services.nba_service import NBAService


SAMPLE_SCHEDULE_GAMES = [
    {
        "gameId": "0022600119",
        "gameDateTimeUTC": "2026-10-26T23:00:00Z",
        "gameStatus": 1,
        "gameStatusText": "7:00 pm ET",
        "homeTeam": {
            "teamId": 1610612766,
            "teamName": "Hornets",
            "teamCity": "Charlotte",
            "teamTricode": "CHA",
        },
        "awayTeam": {
            "teamId": 1610612764,
            "teamName": "Wizards",
            "teamCity": "Washington",
            "teamTricode": "WAS",
        },
    },
    {
        "gameId": "0022600120",
        "gameDateTimeUTC": "2026-10-26T23:00:00Z",
        "gameStatus": 1,
        "gameStatusText": "7:00 pm ET",
        "homeTeam": {
            "teamId": 1610612739,
            "teamName": "Cavaliers",
            "teamCity": "Cleveland",
            "teamTricode": "CLE",
        },
        "awayTeam": {
            "teamId": 1610612750,
            "teamName": "Timberwolves",
            "teamCity": "Minnesota",
            "teamTricode": "MIN",
        },
    },
]


class FutureGamesTest(unittest.TestCase):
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

    def test_future_games_fallback_to_schedule_when_stats_api_fails(self):
        """When Stats API fails, games are recovered from season schedule index."""
        with set_timezone("Asia/Shanghai"):
            with mock.patch(
                "services.timezone_utils.get_local_today", return_value="2026-10-25"
            ), mock.patch.object(
                schedule_service, "_fetch_schedule", return_value=SAMPLE_SCHEDULE_GAMES
            ), mock.patch.object(
                self.service, "_fetch_stats_games", side_effect=Exception("API down")
            ):
                games = self.service.get_games_by_date("2026-10-27")
                self.assertEqual(len(games), 2)
                game_ids = {g["gameId"] for g in games}
                self.assertEqual(game_ids, {"0022600119", "0022600120"})
                self.assertEqual(games[0]["gameStatus"], 1)
                self.assertEqual(games[0]["homeTeam"]["score"], 0)
                self.assertEqual(games[0]["awayTeam"]["score"], 0)
                self.assertEqual(games[0]["localDate"], "2026-10-27")

    def test_future_games_cached_in_schedule_cache(self):
        """Scheduled future games are stored in and served from schedule_cache."""
        with set_timezone("Asia/Shanghai"):
            with mock.patch(
                "services.timezone_utils.get_local_today", return_value="2026-10-25"
            ), mock.patch.object(
                schedule_service, "_fetch_schedule", return_value=SAMPLE_SCHEDULE_GAMES
            ), mock.patch.object(
                self.service, "_fetch_stats_games", return_value=[]
            ):
                # First call populates cache
                games = self.service.get_games_by_date("2026-10-27")
                self.assertEqual(len(games), 2)

                # Ensure it was cached in schedule_cache
                cached = cache_service.get_cached_schedule("2026-10-27")
                self.assertIsNotNone(cached)
                self.assertEqual(len(cached), 2)

            # Second call retrieves from cache without touching schedule or stats API
            with mock.patch(
                "services.timezone_utils.get_local_today", return_value="2026-10-25"
            ), mock.patch.object(
                schedule_service, "get_index_for_date", side_effect=AssertionError("Should not be called")
            ):
                cached_games = self.service.get_games_by_date("2026-10-27")
                self.assertEqual(len(cached_games), 2)
                self.assertEqual(cached_games[0]["localDate"], "2026-10-27")

    def test_fetch_stats_games_parses_scoreboard_v3(self):
        """ScoreboardV3 responses are properly mapped to internal game objects."""
        fake_v3_data = {
            "scoreboard": {
                "gameDate": "2026-10-26",
                "games": [
                    {
                        "gameId": "0022600119",
                        "gameStatus": 1,
                        "gameStatusText": "7:00 pm ET",
                        "period": 0,
                        "gameClock": "",
                        "gameTimeUTC": "2026-10-26T23:00:00Z",
                        "homeTeam": {
                            "teamId": 1610612766,
                            "teamName": "Hornets",
                            "teamCity": "Charlotte",
                            "teamTricode": "CHA",
                            "score": 0,
                        },
                        "awayTeam": {
                            "teamId": 1610612764,
                            "teamName": "Wizards",
                            "teamCity": "Washington",
                            "teamTricode": "WAS",
                            "score": 0,
                        },
                    }
                ],
            }
        }

        mock_board = mock.MagicMock()
        mock_board.get_dict.return_value = fake_v3_data

        with mock.patch("services.timezone_utils.utc_to_et_date", return_value="2026-10-20"), \
             mock.patch("nba_api.stats.endpoints.scoreboardv3.ScoreboardV3", return_value=mock_board):
            games = self.service._fetch_stats_games("2026-10-26")
            self.assertEqual(len(games), 1)
            self.assertEqual(games[0]["gameId"], "0022600119")
            self.assertEqual(games[0]["gameStatus"], 1)
            self.assertEqual(games[0]["gameStatusText"], "7:00 pm ET")
            self.assertEqual(games[0]["homeTeam"]["teamTricode"], "CHA")
            self.assertEqual(games[0]["awayTeam"]["teamTricode"], "WAS")

    def test_past_date_uses_cdn_schedule_final_scores_without_stats_api(self):
        """Past dates with completed CDN schedule scores do not depend on stats.nba.com."""
        completed_schedule = [
            {
                "gameId": "0022600350",
                "gameDateTimeUTC": "2026-12-13T00:00:00Z",
                "gameStatus": 3,
                "gameStatusText": "Final",
                "homeTeam": {
                    "teamId": 1610612738,
                    "teamName": "Celtics",
                    "teamCity": "Boston",
                    "teamTricode": "BOS",
                    "score": 115,
                },
                "awayTeam": {
                    "teamId": 1610612751,
                    "teamName": "Nets",
                    "teamCity": "Brooklyn",
                    "teamTricode": "BKN",
                    "score": 105,
                },
            }
        ]
        with set_timezone("Asia/Tokyo"), mock.patch(
            "services.timezone_utils.get_local_today", return_value="2026-12-14"
        ), mock.patch.object(
            schedule_service, "_fetch_schedule", return_value=completed_schedule
        ), mock.patch.object(
            self.service, "_fetch_stats_games", side_effect=AssertionError("Should not call stats API")
        ):
            games = self.service.get_games_by_date("2026-12-13")
            self.assertEqual(len(games), 1)
            self.assertEqual(games[0]["gameStatus"], 3)
            self.assertEqual(games[0]["homeTeam"]["score"], 115)
            self.assertEqual(games[0]["awayTeam"]["score"], 105)
            self.assertIsNotNone(cache_service.get_cached_games("2026-12-13"))

    def test_past_date_recovers_scores_from_boxscore_when_stats_api_fails(self):
        """If schedule is stale and stats.nba.com fails, final scores recover from CDN boxscore."""
        stale_schedule = [
            {
                "gameId": "0022600350",
                "gameDateTimeUTC": "2026-12-13T00:00:00Z",
                "gameStatus": 1,
                "gameStatusText": "7:00 pm ET",
                "homeTeam": {
                    "teamId": 1610612738,
                    "teamName": "Celtics",
                    "teamCity": "Boston",
                    "teamTricode": "BOS",
                    "score": 0,
                },
                "awayTeam": {
                    "teamId": 1610612751,
                    "teamName": "Nets",
                    "teamCity": "Brooklyn",
                    "teamTricode": "BKN",
                    "score": 0,
                },
            }
        ]
        boxscore_payload = {
            "gameId": "0022600350",
            "gameStatus": 3,
            "gameStatusText": "Final",
            "period": 4,
            "homeTeam": {"score": 115},
            "awayTeam": {"score": 105},
        }
        with set_timezone("Asia/Tokyo"), mock.patch(
            "services.timezone_utils.get_local_today", return_value="2026-12-14"
        ), mock.patch.object(
            schedule_service, "_fetch_schedule", return_value=stale_schedule
        ), mock.patch.object(
            self.service, "_fetch_stats_games", return_value=[]
        ), mock.patch.object(
            self.service, "_fetch_games_from_espn", return_value=[]
        ), mock.patch.object(
            self.service, "get_boxscore", return_value=boxscore_payload
        ):
            games = self.service.get_games_by_date("2026-12-13")
            self.assertEqual(len(games), 1)
            self.assertEqual(games[0]["gameStatus"], 3)
            self.assertEqual(games[0]["homeTeam"]["score"], 115)
            self.assertEqual(games[0]["awayTeam"]["score"], 105)

    def test_fallback_to_stale_date_cache_when_all_upstreams_fail(self):
        """When both schedule index and stats API fail, stale schedule_cache is served."""
        with set_timezone("Asia/Tokyo"):
            cache_service.cache_schedule(
                "2026-12-15",
                [
                    {
                        "gameId": "0022600360",
                        "gameStatus": 1,
                        "gameStatusText": "7:00 pm ET",
                        "homeTeam": {"teamId": 1610612738, "teamTricode": "BOS", "score": 0},
                        "awayTeam": {"teamId": 1610612764, "teamTricode": "WAS", "score": 0},
                    }
                ],
            )
            import sqlite3
            conn = sqlite3.connect(cache_service.CACHE_DB_PATH)
            conn.execute("UPDATE schedule_cache SET cached_at = '2020-01-01T00:00:00'")
            conn.commit()
            conn.close()

            with mock.patch(
                "services.timezone_utils.get_local_today", return_value="2026-12-14"
            ), mock.patch.object(
                schedule_service, "_fetch_schedule", side_effect=RuntimeError("down")
            ), mock.patch.object(
                self.service, "_fetch_stats_games", return_value=[]
            ), mock.patch.object(
                self.service, "_fetch_games_from_espn", return_value=[]
            ):
                games = self.service.get_games_by_date("2026-12-15")
                self.assertEqual(len(games), 1)
                self.assertEqual(games[0]["gameId"], "0022600360")

    def test_espn_scoreboard_fallback_recovers_past_scores_and_preserves_nba_game_id(self):
        """When schedule is scoreless and stats API fails, ESPN recovers scores with NBA gameId."""
        stale_schedule = [
            {
                "gameId": "0022600351",
                "gameDateTimeUTC": "2026-12-13T01:00:00Z",
                "gameStatus": 3,
                "gameStatusText": "Final",
                "homeTeam": {"teamId": 1610612759, "teamTricode": "SAS", "score": 0},
                "awayTeam": {"teamId": 1610612744, "teamTricode": "GSW", "score": 0},
            }
        ]
        espn_payload = {
            "events": [
                {
                    "id": "401812345",
                    "date": "2026-12-13T01:00Z",
                    "competitions": [
                        {
                            "date": "2026-12-13T01:00Z",
                            "competitors": [
                                {
                                    "homeAway": "home",
                                    "score": "118",
                                    "team": {"abbreviation": "SA", "shortDisplayName": "Spurs"},
                                },
                                {
                                    "homeAway": "away",
                                    "score": "112",
                                    "team": {"abbreviation": "GS", "shortDisplayName": "Warriors"},
                                },
                            ],
                            "status": {
                                "period": 4,
                                "displayClock": "0.0",
                                "type": {"state": "post", "completed": True, "shortDetail": "Final"},
                            },
                        }
                    ],
                }
            ]
        }
        mock_resp = mock.MagicMock()
        mock_resp.json.return_value = espn_payload
        mock_resp.raise_for_status.return_value = None

        with set_timezone("Asia/Tokyo"):
            with mock.patch(
                "services.timezone_utils.get_local_today", return_value="2026-12-14"
            ), mock.patch.object(
                schedule_service, "_fetch_schedule", return_value=stale_schedule
            ), mock.patch.object(
                self.service, "_fetch_stats_games", side_effect=RuntimeError("stats down")
            ), mock.patch("requests.get", return_value=mock_resp):
                games = self.service.get_games_by_date("2026-12-13")

            self.assertEqual(len(games), 1)
            g = games[0]
            self.assertEqual(g["gameId"], "0022600351")
            self.assertEqual(g["gameStatus"], 3)
            self.assertEqual(g["homeTeam"]["teamTricode"], "SAS")
            self.assertEqual(g["homeTeam"]["score"], 118)
            self.assertEqual(g["awayTeam"]["teamTricode"], "GSW")
            self.assertEqual(g["awayTeam"]["score"], 112)
            self.assertIsNotNone(cache_service.get_cached_games("2026-12-13"))

    def test_espn_scoreboard_fallback_serves_games_when_schedule_and_stats_unavailable(self):
        """When both schedule index and stats API fail, ESPN serves games directly."""
        espn_payload = {
            "events": [
                {
                    "id": "401899999",
                    "date": "2026-12-15T01:30Z",
                    "competitions": [
                        {
                            "date": "2026-12-15T01:30Z",
                            "competitors": [
                                {
                                    "homeAway": "home",
                                    "score": "0",
                                    "team": {"abbreviation": "HOU", "shortDisplayName": "Rockets"},
                                },
                                {
                                    "homeAway": "away",
                                    "score": "0",
                                    "team": {"abbreviation": "NY", "shortDisplayName": "Knicks"},
                                },
                            ],
                            "status": {
                                "period": 0,
                                "displayClock": "0.0",
                                "type": {"state": "pre", "completed": False, "shortDetail": "8:30 PM EST"},
                            },
                        }
                    ],
                }
            ]
        }
        mock_resp = mock.MagicMock()
        mock_resp.json.return_value = espn_payload
        mock_resp.raise_for_status.return_value = None

        with set_timezone("Asia/Tokyo"), mock.patch(
            "services.timezone_utils.get_local_today", return_value="2026-12-14"
        ), mock.patch.object(
            schedule_service, "_fetch_schedule", side_effect=RuntimeError("cdn 403")
        ), mock.patch.object(
            self.service, "_fetch_stats_games", side_effect=RuntimeError("stats down")
        ), mock.patch("requests.get", return_value=mock_resp):
            games = self.service.get_games_by_date("2026-12-15")

        self.assertEqual(len(games), 1)
        g = games[0]
        self.assertEqual(g["gameId"], "espn_401899999")
        self.assertEqual(g["gameStatus"], 1)
        self.assertEqual(g["localDate"], "2026-12-15")
        self.assertEqual(g["homeTeam"]["teamTricode"], "HOU")
        self.assertEqual(g["awayTeam"]["teamTricode"], "NYK")

    def test_stats_api_circuit_breaker_skips_repeated_calls_during_cooldown(self):
        """After stats API fails once, subsequent date lookups skip it during cooldown."""
        stats_mock = mock.MagicMock(side_effect=RuntimeError("stats down"))
        espn_mock = mock.MagicMock(return_value=[])

        with set_timezone("Asia/Tokyo"), mock.patch(
            "services.timezone_utils.get_local_today", return_value="2026-12-14"
        ), mock.patch.object(
            schedule_service, "_fetch_schedule", side_effect=RuntimeError("cdn 403")
        ), mock.patch.object(
            self.service, "_fetch_stats_games", stats_mock
        ), mock.patch.object(
            self.service, "_fetch_games_from_espn", espn_mock
        ):
            self.service.get_games_by_date("2026-12-15")
            self.assertEqual(stats_mock.call_count, 1)

            # Second call within cooldown should skip _fetch_stats_games completely
            self.service.get_games_by_date("2026-12-16")
            self.assertEqual(stats_mock.call_count, 1)
            self.assertEqual(espn_mock.call_count, 2)

    def test_live_games_overlay_fresher_boxscore_without_regressing(self):
        """Live scoreboard scores are upgraded from single-game boxscore and never regressed."""
        stale_live_game = {
            "gameId": "0022600400",
            "gameStatus": 2,
            "gameStatusText": "Q2 8:10",
            "period": 2,
            "gameClock": "8:10",
            "homeTeam": {"teamId": 1610612758, "teamTricode": "SAC", "score": 33},
            "awayTeam": {"teamId": 1610612740, "teamTricode": "NOP", "score": 42},
        }
        fresher_boxscore = {
            "gameId": "0022600400",
            "gameStatus": 2,
            "gameStatusText": "Q2 2:24",
            "period": 2,
            "gameClock": "PT02M24.00S",
            "homeTeam": {"score": 45},
            "awayTeam": {"score": 61},
        }
        with mock.patch.object(self.service, "get_boxscore", return_value=fresher_boxscore):
            self.service._overlay_live_games_with_boxscores([stale_live_game])

        self.assertEqual(stale_live_game["homeTeam"]["score"], 45)
        self.assertEqual(stale_live_game["awayTeam"]["score"], 61)
        self.assertEqual(stale_live_game["gameClock"], "2:24")
        self.assertEqual(stale_live_game["gameStatusText"], "Q2 2:24")

        # Older boxscore must NOT regress already-higher scores
        older_boxscore = {
            "gameId": "0022600400",
            "gameStatus": 2,
            "gameStatusText": "Q2 5:00",
            "period": 2,
            "gameClock": "PT05M00.00S",
            "homeTeam": {"score": 40},
            "awayTeam": {"score": 50},
        }
        with mock.patch.object(self.service, "get_boxscore", return_value=older_boxscore):
            self.service._overlay_live_games_with_boxscores([stale_live_game])

        self.assertEqual(stale_live_game["homeTeam"]["score"], 45)
        self.assertEqual(stale_live_game["awayTeam"]["score"], 61)


if __name__ == "__main__":
    unittest.main()
