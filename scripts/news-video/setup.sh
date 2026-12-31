#!/usr/bin/env bash
# One-time setup for a news-video run (idempotent). Installs the map libraries, the Kokoro voice model,
# and the Google fonts inlined into every composition. Everything lands in scripts/news-video/.cache.
set -euo pipefail
cd "$(dirname "$0")"
C=.cache; mkdir -p "$C"
[ -d node_modules/d3-geo ] && [ -d node_modules/lucide-static ] || npm install --silent --no-audit --no-fund
[ -f "$C/countries-50m.json" ] || cp node_modules/world-atlas/countries-50m.json "$C/"
if [ ! -x "$C/venv/bin/python" ]; then python3 -m venv "$C/venv"; "$C/venv/bin/pip" install -q kokoro-onnx soundfile; fi
R=https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0
[ -f "$C/kokoro.onnx" ] || curl -sSL -o "$C/kokoro.onnx" "$R/kokoro-v1.0.onnx"
[ -f "$C/voices.bin" ] || curl -sSL -o "$C/voices.bin" "$R/voices-v1.0.bin"
[ -f "$C/fonts.css" ] || "$C/venv/bin/python" fonts.py "$C/fonts.css"
echo "news-video setup ok"
