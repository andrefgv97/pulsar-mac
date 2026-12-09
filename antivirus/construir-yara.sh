#!/bin/bash
# Compila YARA (el motor del antivirus) para Mac con Apple Silicon y con Intel y deja los programas yara y yarac
# universales en antivirus/build/. Sin OpenSSL: en Mac, el módulo «hash» usa CommonCrypto, del sistema.
#
# YARA no tiene código de red ni telemetría: solo lee reglas y archivos.
# Fuente: https://github.com/VirusTotal/yara (BSD-3-Clause), etiqueta fija y commit comprobado.
#
# Necesita autoconf, automake y libtool (brew install autoconf automake libtool).
set -euo pipefail
cd "$(dirname "$0")"

VERSION="4.5.5"
COMMIT="f44a8958e88daa75d765a52a68876f2286d57a51"
MINIMO="14.0"
SALIDA="$PWD/build"
TEMPORAL="$(mktemp -d)"
trap 'rm -rf "$TEMPORAL"' EXIT

git clone -q --depth 1 --branch "v$VERSION" https://github.com/VirusTotal/yara.git "$TEMPORAL/yara"
REAL="$(git -C "$TEMPORAL/yara" rev-parse HEAD)"
if [ "$REAL" != "$COMMIT" ]; then
  echo "La etiqueta v$VERSION apunta a $REAL y no al commit esperado $COMMIT. No sigo."
  exit 1
fi
(cd "$TEMPORAL/yara" && ./bootstrap.sh > /dev/null 2>&1)

mkdir -p "$SALIDA"
for arq in arm64 x86_64; do
  echo "Compilando YARA ${VERSION} para ${arq}…"
  rm -rf "$TEMPORAL/obra-$arq"
  cp -R "$TEMPORAL/yara" "$TEMPORAL/obra-$arq"
  host="aarch64-apple-darwin"
  [ "$arq" = "x86_64" ] && host="x86_64-apple-darwin"
  (
    cd "$TEMPORAL/obra-$arq"
    CC="clang -arch $arq" CFLAGS="-O2 -mmacosx-version-min=$MINIMO" LDFLAGS="-mmacosx-version-min=$MINIMO" \
      ./configure --host="$host" --disable-shared --enable-static --enable-macho --without-crypto \
        --disable-cuckoo --disable-magic > "$SALIDA/configure-$arq.log" 2>&1
    make -j"$(sysctl -n hw.ncpu)" > "$SALIDA/make-$arq.log" 2>&1
  )
  cp "$TEMPORAL/obra-$arq/yara" "$TEMPORAL/yara-$arq"
  cp "$TEMPORAL/obra-$arq/yarac" "$TEMPORAL/yarac-$arq"
done
grep -i "common crypto\|hash" "$SALIDA/configure-arm64.log" | head -5 || true

lipo -create "$TEMPORAL/yara-arm64" "$TEMPORAL/yara-x86_64" -output "$SALIDA/yara"
lipo -create "$TEMPORAL/yarac-arm64" "$TEMPORAL/yarac-x86_64" -output "$SALIDA/yarac"
codesign --force --sign - "$SALIDA/yara"
codesign --force --sign - "$SALIDA/yarac"
cp "$TEMPORAL/yara/COPYING" "$SALIDA/LICENCIA-YARA.txt"
echo "$VERSION" > "$SALIDA/VERSION"

# Sin bibliotecas de Homebrew: solo las del sistema.
# (otool -L de un binario universal también imprime «(architecture …):»; solo cuentan las líneas con sangría.)
if otool -L "$SALIDA/yara" | grep -E "^[[:space:]]" | grep -v -E "^[[:space:]]+(/usr/lib/|/System/)" ; then
  echo "yara enlaza bibliotecas fuera del sistema; no sirve para repartir."
  exit 1
fi
"$SALIDA/yara" --version
lipo -info "$SALIDA/yara"
echo "Listo: $SALIDA/yara y $SALIDA/yarac"
