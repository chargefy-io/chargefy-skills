#!/usr/bin/env bash
# Gera os ZIPs de envio em dist/:
#   dist/plugins/<nome>.zip  um plugin por arquivo, para o portal da OpenAI
#   dist/skills/<nome>.zip   uma skill por arquivo, para upload no claude.ai e no ChatGPT
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
rm -rf "$raiz/dist" && mkdir -p "$raiz/dist/plugins" "$raiz/dist/skills"
for plugin in "$raiz"/plugins/*/; do
  nome="$(basename "$plugin")"
  (cd "$plugin" && zip -qrX "$raiz/dist/plugins/$nome.zip" plugin.json .claude-plugin skills -x '*.DS_Store')
  (cd "$plugin/skills" && zip -qrX "$raiz/dist/skills/$nome.zip" "$nome" -x '*.DS_Store')
done
ls -1 "$raiz/dist/plugins" "$raiz/dist/skills"
