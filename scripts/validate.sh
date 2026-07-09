#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

python3 - <<'PY'
from pathlib import Path
import json
import tomllib

for path in (Path("catalog.toml"), Path("album-aura/plugin.toml")):
    with path.open("rb") as handle:
        tomllib.load(handle)

for path in Path("album-aura/translations").glob("*.json"):
    json.loads(path.read_text(encoding="utf-8"))

template = Path("album-aura/palette.template.json").read_text(encoding="utf-8")
for role in (
    "mPrimary", "mOnPrimary", "mSurface", "mOnSurface",
    "terminal_background", "terminal_bright_white",
):
    if role not in template:
        raise SystemExit(f"template token/role ausente: {role}")

print("TOML, traduções e template válidos.")
PY

bash -n install.sh
bash -n update-album-aura.sh
bash -n uninstall.sh
bash -n tools/publish-test-nocky-bridge.sh
lua tools/test-nocky-policy.lua

grep -Fq 'id           = "maylton/album-aura"' album-aura/plugin.toml
grep -Fq '[[service]]' album-aura/plugin.toml
grep -Fq '[[shortcut]]' album-aura/plugin.toml
grep -Fq 'function onIpc' album-aura/service.luau
grep -Fq 'palette_policy' album-aura/service.luau
grep -Fq 'follow_shell' album-aura/service.luau
grep -Fq 'https://github.com/maylton/nocky' README.md
grep -Fq 'https://github.com/maylton/openrgb-noctalia' README.md

if command -v luac >/dev/null 2>&1; then
  luac -p album-aura/service.luau
  luac -p album-aura/shortcut.luau
fi

echo "Validação concluída."
