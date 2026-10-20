from fastapi import FastAPI, HTTPException, Header
from fastapi.responses import Response
from pydantic import BaseModel, Field, field_validator
from datetime import datetime, timezone
from typing import Literal, Optional
from uuid import uuid4
from urllib.error import URLError
from urllib.request import Request, urlopen
from zipfile import BadZipFile
import json
import logging
from pathlib import Path
import db
from thumbnails import zip_thumbnail

app = FastAPI(title="Tomoro Store API")

GAME_MANIFESTS = {
    "Energycity": "https://allrealapps.blob.core.windows.net/game-content/Energycity/version.json",
    "Mudmaker": "https://allrealapps.blob.core.windows.net/game-content/Mudmaker/version.json",
    "Waterscape": "https://allrealapps.blob.core.windows.net/game-content/Waterscape/version.json",
}
MANIFEST_CACHE = json.loads(Path(__file__).with_name("game_manifests.json").read_text())
logger = logging.getLogger(__name__)

@app.on_event("startup")
def startup():
    db.init_db()


# ── models ──────────────────────────────────────────────────────────────────

class DeviceRegister(BaseModel):
    device_id: str


class PhysioRequest(BaseModel):
    patient_name: str = Field(min_length=1, max_length=200)
    request_type: Literal['consultation', 'appointment']

    @field_validator('patient_name')
    @classmethod
    def validate_patient_name(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError('patient name is required')
        return value


# ── helpers ─────────────────────────────────────────────────────────────────

def log_device(device_id: Optional[str]):
    if not device_id:
        return
    now = datetime.now(timezone.utc).isoformat()
    with db.get_conn() as conn:
        conn.execute(
            "INSERT INTO devices(device_id, last_seen) VALUES(?,?) "
            "ON CONFLICT(device_id) DO UPDATE SET last_seen=excluded.last_seen",
            (device_id, now),
        )


def row_to_game(row) -> dict:
    return {
        "id": row["id"],
        "name": row["name"],
        "description": row["description"],
        "cover_url": row["cover_url"],
        "download_url": row["download_url"],
        "version": row["version"],
        "size_bytes": row["size_bytes"],
        "binary": row["binary"],
    }


def manifest_to_game(game_id: str, manifest_url: str) -> dict:
    """Adapt a public game-manager version.json to the Store catalog."""
    cached = False
    try:
        with urlopen(manifest_url, timeout=8) as response:
            manifest = json.load(response)
        download_url = manifest["url"]
        version = manifest["version"]
        binary = manifest["executableName"]
        if not all(isinstance(value, str) and value for value in (download_url, version, binary)):
            raise ValueError("incomplete game manifest")
        if not download_url.startswith("https://"):
            raise ValueError("game download must use HTTPS")
        MANIFEST_CACHE[game_id] = manifest
    except (URLError, OSError, ValueError, KeyError, TypeError) as exc:
        logger.warning("%s manifest unavailable: %s", game_id, exc)
        manifest = MANIFEST_CACHE.get(game_id)
        if manifest is None:
            raise HTTPException(status_code=502, detail=f"{game_id} manifest unavailable") from exc
        download_url = manifest["url"]
        version = manifest["version"]
        binary = manifest["executableName"]
        cached = True

    size_bytes = 0
    try:
        if not cached:
            with urlopen(Request(download_url, method="HEAD"), timeout=8) as response:
                size_bytes = int(response.headers.get("Content-Length", "0"))
    except (URLError, OSError, ValueError):
        pass

    return {
        "id": game_id,
        "name": manifest.get("gameName") or game_id,
        "description": manifest.get("description") or "",
        "cover_url": f"/catalog/{game_id}/thumbnail?version={version}",
        "download_url": download_url,
        "version": version,
        "size_bytes": size_bytes,
        "binary": binary,
    }


# ── routes ───────────────────────────────────────────────────────────────────

@app.post('/physio/requests', status_code=201)
def submit_physio_request(body: PhysioRequest):
    request_id = str(uuid4())
    created_at = datetime.now(timezone.utc).isoformat()
    with db.get_conn() as conn:
        conn.execute(
            'INSERT INTO physio_requests(id, patient_name, request_type, created_at) '
            'VALUES(?,?,?,?)',
            (request_id, body.patient_name, body.request_type, created_at),
        )
    return {'id': request_id, 'status': 'pending', 'created_at': created_at}

@app.get("/catalog")
def list_catalog(x_device_id: Optional[str] = Header(default=None)):
    log_device(x_device_id)
    with db.get_conn() as conn:
        rows = conn.execute("SELECT * FROM games ORDER BY name").fetchall()
    games = {row["id"]: row_to_game(row) for row in rows}
    for game_id, manifest_url in GAME_MANIFESTS.items():
        games[game_id] = manifest_to_game(game_id, manifest_url)
    return {"games": sorted(games.values(), key=lambda game: game["name"].lower())}


@app.get("/catalog/{game_id}")
def get_game(game_id: str, x_device_id: Optional[str] = Header(default=None)):
    log_device(x_device_id)
    if game_id in GAME_MANIFESTS:
        return manifest_to_game(game_id, GAME_MANIFESTS[game_id])
    with db.get_conn() as conn:
        row = conn.execute("SELECT * FROM games WHERE id=?", (game_id,)).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="game not found")
    return row_to_game(row)


@app.post("/devices/register")
def register_device(body: DeviceRegister):
    now = datetime.now(timezone.utc).isoformat()
    with db.get_conn() as conn:
        conn.execute(
            "INSERT INTO devices(device_id, last_seen) VALUES(?,?) "
            "ON CONFLICT(device_id) DO UPDATE SET last_seen=excluded.last_seen",
            (body.device_id, now),
        )
    return {"registered": body.device_id, "last_seen": now}


@app.get("/catalog/{game_id}/thumbnail")
def get_thumbnail(game_id: str):
    game = get_game(game_id, x_device_id=None)
    try:
        data = zip_thumbnail(game["download_url"], game["version"])
    except (OSError, ValueError, KeyError, BadZipFile, RuntimeError) as exc:
        raise HTTPException(status_code=404, detail="thumbnail unavailable") from exc
    return Response(content=data, media_type="image/png")
