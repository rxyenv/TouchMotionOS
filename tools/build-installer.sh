#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
destination="${1:-/mnt/d/TouchMotion ISOs}"
cd "$repo_root"

nix --extra-experimental-features 'nix-command flakes' build \
  path:.#nixosConfigurations.iso.config.system.build.isoImage \
  --out-link result-installer

shopt -s nullglob
images=("$repo_root"/result-installer/iso/*.iso)
if [[ ${#images[@]} -ne 1 ]]; then
  echo "Expected one installer ISO under result-installer/iso." >&2
  exit 1
fi

python3 "$repo_root/tools/export-installer.py" "${images[0]}" "$destination"
