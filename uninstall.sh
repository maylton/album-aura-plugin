#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE_NAME="album-aura"
PLUGIN_ID="maylton/album-aura"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
NOCTALIA_ROOT="${NOCTALIA_CONFIG_HOME:-$CONFIG_HOME}/noctalia"

if command -v noctalia >/dev/null 2>&1; then
  noctalia msg plugin "$PLUGIN_ID:service" all restore >/dev/null 2>&1 || true
  sleep 0.2
  noctalia msg plugins disable "$PLUGIN_ID" >/dev/null 2>&1 || true
  noctalia msg plugins source remove "$SOURCE_NAME" >/dev/null 2>&1 || true
  noctalia msg config-reload >/dev/null 2>&1 || true
fi

if [[ "${1:-}" == "--purge" ]]; then
  rm -f "$NOCTALIA_ROOT/palettes/AlbumAura.json"
  rm -rf \
    "$STATE_HOME/noctalia/album-aura" \
    "$CACHE_HOME/noctalia/album-aura"
fi

echo "Album Aura removido."
