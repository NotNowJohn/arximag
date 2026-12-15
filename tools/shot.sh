#!/usr/bin/env bash
# Снимок сцены в облачном контейнере без видеокарты: Xvfb + программный Vulkan (lavapipe).
# Использование: tools/shot.sh shots/name.png [доп. аргументы capture.gd]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-shots/capture.png}"; shift || true
ICD=/opt/lavapipe/lvp_icd.json
[ -f "$ICD" ] && export VK_ICD_FILENAMES="$ICD"
unset VK_DRIVER_FILES || true
xvfb-run -a -s "-screen 0 1920x1080x24" \
  godot --path . --audio-driver Dummy --rendering-driver vulkan --resolution 1600x900 \
  -s res://tools/capture.gd -- --out "$OUT" "$@"
