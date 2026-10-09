import tempfile
import unittest
from unittest.mock import patch
from urllib.error import URLError

import db
import main


class CatalogAvailabilityTests(unittest.TestCase):
    def test_catalog_lists_bundled_games_when_network_is_unavailable(self):
        with tempfile.TemporaryDirectory() as directory, \
                patch.object(db, "DB_PATH", directory + "/catalog.db"), \
                patch.object(main, "urlopen", side_effect=URLError("offline")):
            db.init_db()
            catalog = main.list_catalog(x_device_id=None)
        games = {game["id"]: game for game in catalog["games"]}
        self.assertEqual(set(games), set(main.GAME_MANIFESTS))
        self.assertEqual(games["Energycity"]["binary"], "Energycity.x86_64")
        self.assertTrue(all(game["download_url"].startswith("https://") for game in games.values()))

    def test_unknown_manifest_still_reports_unavailable(self):
        with patch.object(main, "urlopen", side_effect=URLError("offline")):
            with self.assertRaises(main.HTTPException) as raised:
                main.manifest_to_game("Unknown", "https://example.com/version.json")
        self.assertEqual(raised.exception.status_code, 502)
