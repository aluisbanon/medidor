#!/bin/zsh
# Compila Medidor.app con las herramientas de Xcode (no necesita nada más).
#
#   ./build.sh            → build/Medidor.app
#   ./build.sh install    → además la copia a ~/Applications y la abre
#   ./build.sh paquetes   → además prepara build/Medidor.zip, build/Medidor.dmg y sus huellas SHA-256,
#                           y apunta versión y huella del .zip en instalar.sh (para publicar una versión)
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
swift build -c release --arch arm64
APP=build/Medidor.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/arm64-apple-macosx/release/Medidor "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null   # firma local («ad hoc»); no es la de Apple de pago
echo "✔ $APP (versión $VERSION)"

case "${1:-}" in
  install)
    pkill -x Medidor 2>/dev/null || true
    mkdir -p ~/Applications
    rm -rf ~/Applications/Medidor.app
    ditto "$APP" ~/Applications/Medidor.app
    open ~/Applications/Medidor.app
    echo "✔ instalada en ~/Applications/Medidor.app"
    ;;
  paquetes)
    rm -f build/Medidor.zip build/Medidor.dmg build/Medidor.zip.sha256 build/Medidor.dmg.sha256
    # .zip para el instalador de una línea
    ditto -c -k --keepParent "$APP" build/Medidor.zip
    # .dmg para quien prefiera arrastrar la app a Aplicaciones
    DMG_DIR=$(mktemp -d)
    ditto "$APP" "$DMG_DIR/Medidor.app"
    ln -s /Applications "$DMG_DIR/Aplicaciones"
    hdiutil create -quiet -volname "Medidor $VERSION" -srcfolder "$DMG_DIR" -fs HFS+ -format UDZO build/Medidor.dmg
    rm -rf "$DMG_DIR"
    (cd build && shasum -a 256 Medidor.zip > Medidor.zip.sha256 && shasum -a 256 Medidor.dmg > Medidor.dmg.sha256)
    ZIP_SHA=$(awk '{print $1}' build/Medidor.zip.sha256)
    sed -i '' -E "s/^VERSION=.*/VERSION=\"$VERSION\"/; s/^SHA256=.*/SHA256=\"$ZIP_SHA\"/; s#/medidor/v[0-9.]+/instalar.sh#/medidor/v$VERSION/instalar.sh#" instalar.sh
    echo "✔ build/Medidor.zip  $ZIP_SHA"
    echo "✔ build/Medidor.dmg  $(awk '{print $1}' build/Medidor.dmg.sha256)"
    echo "✔ instalar.sh apunta a la versión $VERSION"
    ;;
esac
