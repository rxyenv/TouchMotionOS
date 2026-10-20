#!/usr/bin/env python3
"""Copy a completed installer ISO with a unique name and verified checksum."""
import argparse
from datetime import datetime, timezone
import hashlib
from pathlib import Path
import shutil


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('iso', type=Path)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    source = args.iso.resolve(strict=True)
    if source.suffix != '.iso' or 'vm' in source.name.lower():
        parser.error('Expected an appliance installer .iso, not a VM image')
    checksum = digest(source)
    timestamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    name = f'TouchMotionOS-installer-x86_64-{timestamp}-{checksum[:12]}.iso'
    args.destination.mkdir(parents=True, exist_ok=True)
    target = args.destination / name
    # Exclusive creation ensures an earlier build is never overwritten.
    with source.open('rb') as reader, target.open('xb') as writer:
        shutil.copyfileobj(reader, writer, length=8 * 1024 * 1024)
    if digest(target) != checksum:
        raise RuntimeError(f'Copied ISO failed checksum verification: {target}')
    with target.with_suffix('.iso.sha256').open('x') as sidecar:
        sidecar.write(f'{checksum}  {name}\n')
    print(target)
    print(f'SHA256: {checksum}')
    print(f'Bytes: {target.stat().st_size}')


if __name__ == '__main__':
    main()
