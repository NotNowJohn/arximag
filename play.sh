#!/usr/bin/env bash
# Обновить проект и запустить игру. Использование: ./play.sh [сцена]
#   ./play.sh                                   — открытый мир
#   ./play.sh res://scenes/tests/playground.tscn — полигон паркура
set -e
cd "$(dirname "$0")"
GODOT="${GODOT:-$HOME/godot/Godot_v4.8-stable_linux.x86_64}"
git pull --ff-only
python3 tools/fetch_assets.py | tail -1
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true   # регистрирует новые классы и ассеты
exec "$GODOT" --path . "$@"
