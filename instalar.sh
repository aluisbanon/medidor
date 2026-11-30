#!/bin/bash
# Instala Medidor en ~/Applications con una sola línea:
#
#   curl -fsSL https://raw.githubusercontent.com/aluisbanon/medidor/v0.1.2/instalar.sh | bash
#
# (La dirección apunta a una versión concreta, no a la rama principal: lo que ejecutas es
#  siempre el instalador de esa versión.)
#
# Qué hace, paso a paso (puedes descargarlo y leerlo antes de ejecutarlo):
#   1. Comprueba que es un Mac con Apple Silicon (M1 o posterior) y macOS 14 o superior.
#   2. Descarga Medidor.zip de esa versión, desde las publicaciones del repositorio.
#   3. Comprueba su huella SHA-256 con la que está escrita en este archivo. Si no coincide, para.
#   4. Copia Medidor.app a ~/Applications (sin contraseña de administrador) y la abre.
#      Si ya la tenías, la antigua no se borra hasta que la nueva está copiada.
#
# Para quitarla:  ... | bash -s -- --desinstalar
#
# Todo va dentro de main(), que solo se llama en la última línea: si la descarga del script
# se corta a medias, bash no llega a ejecutar nada.
set -euo pipefail

REPO="aluisbanon/medidor"
VERSION="0.1.2"
SHA256="7fac4d2964178f89c7177fd9c79690d7e89877d4e703e988b4249b2bc8a6fd76"

main() {
  [ -n "${HOME:-}" ] && [ -d "$HOME" ] || { echo "❌ No encuentro tu carpeta de usuario (HOME)."; exit 1; }
  local destino="$HOME/Applications/Medidor.app"

  if [ "${1:-}" = "--desinstalar" ]; then
    pkill -x Medidor 2>/dev/null || true
    rm -rf "$destino"
    defaults delete com.aluisbanon.medidor 2>/dev/null || true
    echo "✅ Medidor desinstalado."
    echo "   Si lo tenías en «Abrir al iniciar sesión», quítalo en Ajustes del Sistema → General → Ítems de inicio."
    return 0
  fi

  [ "$(uname -s)" = "Darwin" ] || { echo "❌ Medidor es para macOS."; exit 1; }
  [ "$(uname -m)" = "arm64" ] || { echo "❌ Medidor necesita un Mac con Apple Silicon (M1 o posterior)."; exit 1; }
  local macos
  macos=$(sw_vers -productVersion | cut -d. -f1)
  [ "$macos" -ge 14 ] || { echo "❌ Medidor necesita macOS 14 (Sonoma) o posterior. Tienes $(sw_vers -productVersion)."; exit 1; }
  [ "$SHA256" != "pendiente" ] || { echo "❌ Todavía no hay ninguna versión publicada."; exit 1; }

  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT

  echo "⬇️  Descargando Medidor ${VERSION}…"
  curl -fsSL --proto '=https' "https://github.com/$REPO/releases/download/v$VERSION/Medidor.zip" -o "$TMP/Medidor.zip"

  local real
  real=$(shasum -a 256 "$TMP/Medidor.zip" | awk '{print $1}')
  if [ "$real" != "$SHA256" ]; then
    echo "❌ La descarga no coincide con la huella esperada. No se instala nada."
    echo "   esperada: $SHA256"
    echo "   recibida: $real"
    exit 1
  fi
  echo "🔒 Huella comprobada."

  ditto -x -k "$TMP/Medidor.zip" "$TMP/app"
  codesign --verify "$TMP/app/Medidor.app"

  # Sustitución segura: primero se copia la nueva al lado; la antigua solo se quita al final.
  mkdir -p "$HOME/Applications"
  rm -rf "$destino.nueva" "$destino.anterior"
  ditto "$TMP/app/Medidor.app" "$destino.nueva"
  pkill -x Medidor 2>/dev/null || true
  if [ -e "$destino" ]; then mv "$destino" "$destino.anterior"; fi
  if ! mv "$destino.nueva" "$destino"; then
    if [ -e "$destino.anterior" ]; then mv "$destino.anterior" "$destino"; fi
    echo "❌ No se pudo colocar la app nueva; se ha dejado la que tenías."
    exit 1
  fi
  rm -rf "$destino.anterior"
  open "$destino"

  echo "✅ Medidor $VERSION instalado en ~/Applications. Búscalo en la barra de menús, arriba a la derecha."
}

main "$@"
