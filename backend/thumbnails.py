"""Read ZIP thumbnails over HTTP ranges without downloading the whole game."""
import io
from functools import lru_cache
from urllib.request import Request, urlopen
from zipfile import ZipFile


class RemoteZip(io.RawIOBase):
    def __init__(self, url):
        self.url = url
        with urlopen(Request(url, method="HEAD"), timeout=8) as response:
            self.size = int(response.headers["Content-Length"])
            self.etag = response.headers.get("ETag")
        self.position = 0

    def seekable(self):
        return True

    def tell(self):
        return self.position

    def seek(self, offset, whence=0):
        position = offset + (0 if whence == 0 else self.position if whence == 1 else self.size)
        if position < 0:
            raise ValueError("negative ZIP offset")
        self.position = position
        return position

    def read(self, size=-1):
        size = min(self.size - self.position, size if size >= 0 else self.size)
        if size <= 0:
            return b""
        if size > 8 * 1024 * 1024:
            raise ValueError("ZIP thumbnail or directory too large")
        headers = {"Range": f"bytes={self.position}-{self.position + size - 1}"}
        if self.etag:
            headers["If-Match"] = self.etag
        with urlopen(Request(self.url, headers=headers), timeout=8) as response:
            if response.status != 206:
                raise ValueError("game server does not support byte ranges")
            data = response.read(size)
        if len(data) != size:
            raise ValueError("incomplete ZIP range")
        self.position += len(data)
        return data


@lru_cache(maxsize=32)
def zip_thumbnail(url, version):
    with RemoteZip(url) as source, ZipFile(source) as archive:
        candidates = [entry for entry in archive.infolist()
                      if not entry.is_dir() and entry.filename.split("/")[-1] == "Thumbnail.png"]
        if not candidates:
            raise FileNotFoundError("Thumbnail.png missing")
        entry = min(candidates, key=lambda item: item.filename.count("/"))
        if entry.file_size > 8 * 1024 * 1024:
            raise ValueError("thumbnail too large")
        data = archive.read(entry)
        if not data.startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError("invalid PNG thumbnail")
        return data
