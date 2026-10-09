"""Regression checks for the thumbnail route's internal catalog lookup."""
import tempfile
import unittest
from unittest.mock import patch

from fastapi import HTTPException

import db
import main


class ThumbnailRouteTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        database = patch.object(db, "DB_PATH", self.directory.name + "/catalog.db")
        database.start()
        self.addCleanup(database.stop)
        db.init_db()
        manifest = patch.object(main, "manifest_to_game", return_value={
            "download_url": "https://example.com/game.zip", "version": "1.0.0",
        })
        manifest.start()
        self.addCleanup(manifest.stop)

    def test_thumbnail_lookup_does_not_log_a_header_definition_as_device_id(self):
        png = b"\x89PNG\r\n\x1a\nexample"
        with patch.object(main, "zip_thumbnail", return_value=png):
            response = main.get_thumbnail("Waterscape")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.media_type, "image/png")
        self.assertEqual(response.body, png)
        with db.get_conn() as connection:
            self.assertEqual(connection.execute("SELECT COUNT(*) FROM devices").fetchone()[0], 0)

    def test_missing_thumbnail_returns_not_found(self):
        with patch.object(main, "zip_thumbnail", side_effect=FileNotFoundError("missing")):
            with self.assertRaises(HTTPException) as raised:
                main.get_thumbnail("Waterscape")
        self.assertEqual(raised.exception.status_code, 404)


if __name__ == "__main__":
    unittest.main()
