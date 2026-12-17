#!/usr/bin/env bash
# Gera os ZIPs de envio em dist/, com os arquivos de detalhe dentro da skill:
#   dist/chargefy-migracao.zip     plugin inteiro, para o portal da OpenAI
#   dist/migrar-para-chargefy.zip  só a skill, para upload no claude.ai e no ChatGPT
# O diretório da Claude recebe o plugin direto do GitHub, sem os detalhes (limite de 500 KiB).
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
plugin="$raiz/plugins/chargefy-migracao"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp -R "$plugin" "$tmp/chargefy-migracao"
cp -R "$raiz/referencias" "$tmp/chargefy-migracao/skills/migrar-para-chargefy/referencias"
rm -rf "$raiz/dist" && mkdir -p "$raiz/dist"
(cd "$tmp/chargefy-migracao" && zip -qrX "$raiz/dist/chargefy-migracao.zip" plugin.json .claude-plugin skills -x '*.DS_Store')
(cd "$tmp/chargefy-migracao/skills" && zip -qrX "$raiz/dist/migrar-para-chargefy.zip" migrar-para-chargefy -x '*.DS_Store')
ls -1 "$raiz/dist"
