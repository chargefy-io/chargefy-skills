#!/usr/bin/env bash
# Gera os ZIPs de envio em dist/:
#   dist/chargefy-migracao.zip  plugin inteiro, para o portal da OpenAI
#   dist/skills/<nome>.zip      uma skill por arquivo, para upload no claude.ai e no ChatGPT
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
plugin="$raiz/plugins/chargefy-migracao"
rm -rf "$raiz/dist" && mkdir -p "$raiz/dist/skills"
(cd "$plugin" && zip -qrX "$raiz/dist/chargefy-migracao.zip" plugin.json .claude-plugin assets skills -x '*.DS_Store')
for skill in "$plugin"/skills/*/; do
  nome="$(basename "$skill")"
  (cd "$plugin/skills" && zip -qrX "$raiz/dist/skills/$nome.zip" "$nome" -x '*.DS_Store')
done
ls -1 "$raiz/dist" "$raiz/dist/skills"
