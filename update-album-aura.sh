#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE_NAME="album-aura"
PLUGIN_ID="maylton/album-aura"

command -v noctalia >/dev/null 2>&1 || {
  echo "Erro: o comando noctalia não foi encontrado." >&2
  exit 1
}

noctalia msg plugins update "$SOURCE_NAME"
noctalia msg config-reload
noctalia msg plugin "$PLUGIN_ID:service" all refresh >/dev/null 2>&1 || true

echo "Album Aura atualizado a partir do repositório configurado."
