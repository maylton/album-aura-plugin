#!/usr/bin/env bash
set -Eeuo pipefail

artwork="${1:-}"
[[ -n "$artwork" ]] || {
  echo "Uso: $0 /caminho/absoluto/para/capa.jpg" >&2
  exit 2
}
[[ -f "$artwork" ]] || {
  echo "Arquivo inexistente: $artwork" >&2
  exit 2
}

runtime="${XDG_RUNTIME_DIR:-/run/user/$UID}/nocky"
mkdir -p "$runtime"
target="$runtime/album-aura.json"
tmp="$target.tmp.$$"

python3 - "$artwork" > "$tmp" <<'PY'
import json
import os
import sys
import time

print(json.dumps({
    "version": 1,
    "active": True,
    "player": "Nocky",
    "mpris_track_id": "/io/github/maylton/Nocky/test",
    "track_id": "/io/github/maylton/Nocky/test",
    "title": "Album Aura bridge test",
    "artist": "Nocky",
    "album": "Integration Test",
    "source": "local",
    "playback_status": "Playing",
    "visual_theme": "material_expressive",
    "palette_policy": "publish_album",
    "artwork_path": os.path.abspath(sys.argv[1]),
    "scheme": "m3-content",
    "revision": int(time.time()),
    "updated_at": int(time.time()),
}, indent=2))
PY

mv "$tmp" "$target"
echo "Ponte de teste publicada em: $target"
