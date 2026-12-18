#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Закрыть ранее запущенный экземпляр, иначе `open` просто активирует старую сборку.
pkill -f "PDF Editor.app/Contents/MacOS/PDFEditor" 2>/dev/null || true
sleep 0.3

./Scripts/build-app.sh
exec open "build/PDF Editor.app"
