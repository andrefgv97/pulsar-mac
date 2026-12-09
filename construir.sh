#!/bin/bash
# Compila Púlsar sin Xcode: solo necesita las herramientas de línea de comandos de Apple.
#
#   ./construir.sh               compila para este Mac y deja la app en build/
#   ./construir.sh --instalar    además la copia a Aplicaciones y la abre
#   ./construir.sh --universal   una sola app para Mac con Apple Silicon y con Intel
set -euo pipefail
cd "$(dirname "$0")"

NOMBRE="Púlsar"
EJECUTABLE="Pulsar"
MINIMO="14.0"
APP="build/${NOMBRE}.app"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Faltan las herramientas de línea de comandos de Apple."
  echo "Instálalas con:  xcode-select --install"
  exit 1
fi

if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = "1" ]; then
  ARQUITECTURAS=(arm64)
else
  ARQUITECTURAS=(x86_64)
fi
INSTALAR=0
for opcion in "$@"; do
  case "$opcion" in
    --universal) ARQUITECTURAS=(arm64 x86_64) ;;
    --instalar) INSTALAR=1 ;;
    *) echo "Opción desconocida: $opcion"; exit 1 ;;
  esac
done

# El motor del antivirus (YARA). Se compila una vez y se guarda en antivirus/build.
if [ ! -x antivirus/build/yara ] || [ ! -x antivirus/build/yarac ]; then
  if ! command -v autoreconf >/dev/null 2>&1; then
    echo "Para compilar el antivirus hacen falta autoconf, automake y libtool:"
    echo "  brew install autoconf automake libtool"
    exit 1
  fi
  antivirus/construir-yara.sh
fi

SDK="$(xcrun --sdk macosx --show-sdk-path)"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

BINARIOS=()
for arq in "${ARQUITECTURAS[@]}"; do
  echo "Compilando para ${arq} (puede tardar un par de minutos)…"
  xcrun swiftc -O -swift-version 5 -parse-as-library \
    -sdk "$SDK" -target "${arq}-apple-macos${MINIMO}" \
    -module-name "$EJECUTABLE" \
    Fuentes/*.swift \
    -o "build/obj/${EJECUTABLE}-${arq}"
  BINARIOS+=("build/obj/${EJECUTABLE}-${arq}")
done

if [ "${#BINARIOS[@]}" -gt 1 ]; then
  lipo -create "${BINARIOS[@]}" -output "$APP/Contents/MacOS/$EJECUTABLE"
else
  cp "${BINARIOS[0]}" "$APP/Contents/MacOS/$EJECUTABLE"
fi

cp Recursos/Info.plist "$APP/Contents/Info.plist"
cp Recursos/AppIcon.icns "$APP/Contents/Resources/"

# Antivirus: yara y yarac (ya firmados) y las reglas.
mkdir -p "$APP/Contents/Helpers" "$APP/Contents/Resources/Reglas/elastic"
cp antivirus/build/yara antivirus/build/yarac "$APP/Contents/Helpers/"
cp antivirus/build/LICENCIA-YARA.txt "$APP/Contents/Resources/Reglas/"
cp antivirus/reglas/pulsar.yar "$APP/Contents/Resources/Reglas/"
cp antivirus/reglas/elastic/*.yar antivirus/reglas/elastic/LICENCIA-Elastic-2.0.txt "$APP/Contents/Resources/Reglas/elastic/"

# La firma local ("-") basta para usar la app en tu propio Mac.
echo "Firmando…"
codesign --force --sign - "$APP/Contents/Helpers/yara"
codesign --force --sign - "$APP/Contents/Helpers/yarac"
codesign --force --sign - "$APP"
# La misma revisión que hace el actualizador antes de instalar una versión nueva.
codesign --verify --deep --strict "$APP"

if [ "$INSTALAR" -eq 1 ]; then
  DESTINO="/Applications"
  [ -w "$DESTINO" ] || DESTINO="$HOME/Applications"
  mkdir -p "$DESTINO"
  rm -rf "${DESTINO}/${NOMBRE}.app"
  ditto "$APP" "${DESTINO}/${NOMBRE}.app"
  echo "Instalada en: ${DESTINO}/${NOMBRE}.app"
  open "${DESTINO}/${NOMBRE}.app"
else
  echo "Lista: $APP"
  echo "Ábrela con:  open \"$APP\""
fi
