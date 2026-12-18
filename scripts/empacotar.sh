#!/usr/bin/env bash
# Gera os ZIPs de envio em dist/, com os arquivos de detalhe dentro da skill:
#   dist/chargefy-migracao.zip     plugin inteiro, para o portal da OpenAI
#   dist/migrar-para-chargefy.zip  só a skill, para upload no claude.ai e no ChatGPT
# O diretório da Claude lê do GitHub os seis plugins por origem, cada um com o próprio detalhe
# (limite de 500 KiB por plugin). Este pacote junta o detalhe das seis origens.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
plugin="$raiz/plugins/chargefy-migracao"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp -R "$plugin" "$tmp/chargefy-migracao"
mkdir -p "$tmp/chargefy-migracao/skills/migrar-para-chargefy/referencias"
for origem in "$raiz"/plugins/chargefy-migracao-*/skills/*/referencias/*; do
  cp -R "$origem" "$tmp/chargefy-migracao/skills/migrar-para-chargefy/referencias/"
done
# Só o pacote da OpenAI leva o MCP: o diretório de lá não aceita plugin só com skills.
cp "$raiz/openai/mcp.json" "$tmp/chargefy-migracao/mcp.json"
rm -rf "$raiz/dist" && mkdir -p "$raiz/dist"
(cd "$tmp/chargefy-migracao" && zip -qrX "$raiz/dist/chargefy-migracao.zip" plugin.json mcp.json .claude-plugin skills -x '*.DS_Store')
(cd "$tmp/chargefy-migracao/skills" && zip -qrX "$raiz/dist/migrar-para-chargefy.zip" migrar-para-chargefy -x '*.DS_Store')
ls -1 "$raiz/dist"
