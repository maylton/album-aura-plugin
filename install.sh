#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE_NAME="album-aura"
PLUGIN_ID="maylton/album-aura"
REPOSITORY="https://github.com/maylton/album-aura-plugin"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
LOCAL_PLUGIN="$DATA_HOME/noctalia/plugins/album-aura"
BACKUP=""

fail() {
  printf 'Erro: %s\n' "$*" >&2
  exit 1
}

command -v noctalia >/dev/null 2>&1 || fail "o comando noctalia não foi encontrado"
command -v playerctl >/dev/null 2>&1 || fail "instale playerctl antes de continuar"

if [[ -d "$LOCAL_PLUGIN" && "${1:-}" != "--local" ]]; then
  BACKUP="${LOCAL_PLUGIN}.backup.$(date +%Y%m%d-%H%M%S)"
  mv -- "$LOCAL_PLUGIN" "$BACKUP"
  printf 'Instalação local anterior movida para: %s\n' "$BACKUP"
fi

if [[ "${1:-}" == "--local" ]]; then
  noctalia msg plugins source remove "$SOURCE_NAME" >/dev/null 2>&1 || true
  noctalia msg plugins source add "$SOURCE_NAME" path "$SCRIPT_DIR"
else
  noctalia msg plugins source add "$SOURCE_NAME" git "$REPOSITORY" >/dev/null 2>&1 \
    || noctalia msg plugins update "$SOURCE_NAME"
  noctalia msg plugins update "$SOURCE_NAME" >/dev/null 2>&1 || true
fi

noctalia msg plugins enable "$PLUGIN_ID"
noctalia msg config-reload
noctalia msg plugin "$PLUGIN_ID:service" all refresh >/dev/null 2>&1 || true

cat <<EOF

Album Aura instalado.

Configuração:
  Noctalia Settings → Plugins → Album Aura

Atalho opcional:
  adicione "Album Aura" aos atalhos do Control Center.

Integrações:
  Nocky: https://github.com/maylton/nocky
  OpenRGB Noctalia: https://github.com/maylton/openrgb-noctalia
EOF
