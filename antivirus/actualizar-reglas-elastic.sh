#!/bin/bash
# Copia las reglas YARA de macOS más recientes de elastic/protections-artifacts a antivirus/reglas/elastic.
set -euo pipefail
cd "$(dirname "$0")"
TEMPORAL="$(mktemp -d)"
git clone -q --depth 1 --filter=blob:none --sparse https://github.com/elastic/protections-artifacts.git "$TEMPORAL/elastic"
git -C "$TEMPORAL/elastic" sparse-checkout set yara/rules
rm -f reglas/elastic/*.yar
find "$TEMPORAL/elastic/yara/rules" -maxdepth 1 -iname 'macos_*.yar' -exec cp {} reglas/elastic/ \;
cp "$TEMPORAL/elastic/LICENSE.txt" reglas/elastic/LICENCIA-Elastic-2.0.txt
echo "Archivos: $(ls reglas/elastic/*.yar | wc -l | xargs) (commit $(git -C "$TEMPORAL/elastic" rev-parse --short HEAD))"
rm -rf "$TEMPORAL"
