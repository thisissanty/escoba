#!/bin/bash
# Compila Escoba y arma dist/Escoba.app, un .zip y un .dmg para compartir.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Recursos/Info.plist)
APP=dist/Escoba.app
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

ARCHS="--arch arm64 --arch x86_64"
swift build -c release $ARCHS 2>&1 | grep -E "error|Build complete" || true
cp "$(swift build -c release $ARCHS --show-bin-path 2>/dev/null)/Escoba" "$APP/Contents/MacOS/Escoba"
lipo -info "$APP/Contents/MacOS/Escoba"
cp Recursos/Info.plist "$APP/Contents/Info.plist"

# Ícono
TMP=$(mktemp -d)
swift Recursos/icono.swift "$TMP/icono.png"
mkdir "$TMP/Escoba.iconset"
for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icono.png" --out "$TMP/Escoba.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icono.png" --out "$TMP/Escoba.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/Escoba.iconset" -o "$APP/Contents/Resources/Escoba.icns"
cp "$TMP/icono.png" Recursos/icono.png

# Firma local (sin cuenta de desarrollador de Apple)
codesign --force --deep --sign - "$APP"

ditto -c -k --keepParent "$APP" "dist/Escoba-$VERSION.zip"
STAGE="$TMP/dmg" && mkdir "$STAGE" && cp -R "$APP" "$STAGE/" && ln -s /Applications "$STAGE/Aplicaciones"
hdiutil create -volname "Escoba" -srcfolder "$STAGE" -ov -format UDZO "dist/Escoba-$VERSION.dmg" >/dev/null
rm -rf "$TMP"
ls -lh dist
