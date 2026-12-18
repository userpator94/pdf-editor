#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> Сборка (release)…"
swift build -c release --product PDFEditor --build-system native

APP="build/PDF Editor.app"
echo "==> Сборка бандла: $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp .build/release/PDFEditor "$APP/Contents/MacOS/PDFEditor"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Иконка (если есть)
if [ -f "Resources/AppIcon.icns" ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> Подпись (ad-hoc)…"
codesign --force --deep --sign - "$APP"

echo "==> Готово: $APP"
