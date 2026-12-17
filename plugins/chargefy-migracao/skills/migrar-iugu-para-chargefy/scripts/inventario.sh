#!/usr/bin/env bash
# inventario.sh
#
# Lista os pontos de contato de um repositório com a Iugu, para a fase 1 da
# migração para a Chargefy. A saída vem agrupada por categoria, com
# arquivo:linha em cada ocorrência e um resumo no fim.
#
# USO
#   bash scripts/inventario.sh [opções] [caminho]
#
# ARGUMENTOS
#   caminho              Pasta a examinar. Padrão: diretório atual.
#                        Num monorepo, rode uma vez por pacote.
#
# OPÇÕES
#   -h, --help           Mostra esta ajuda e sai.
#   --max-linhas N       Máximo de linhas mostradas por busca. Padrão: 200.
#                        Use 0 para mostrar todas.
#
# VARIÁVEIS DE AMBIENTE
#   INVENTARIO_MAX_LINHAS  O mesmo que --max-linhas. A opção vence a variável.
#
# CÓDIGOS DE SAÍDA
#   0   Rodou até o fim, com ou sem ocorrências. Leia a linha "Total".
#   2   Erro de uso: opção desconhecida, valor inválido ou caminho que não é
#       uma pasta.
#
# GARANTIAS
#   Somente leitura: não cria, não altera e não apaga arquivo.
#   Sem rede: não faz chamada a nenhum serviço.
#   Sem segredo na saída: tokens, chaves, IDs longos e o valor de toda linha
#   de arquivo de ambiente aparecem como <mascarado>.
#   Portável: bash 3.2 (macOS) e Linux. Usa rg se existir, senão grep -rnE.
#
# EXEMPLOS
#   bash scripts/inventario.sh
#   bash scripts/inventario.sh apps/api
#   bash scripts/inventario.sh --max-linhas 0 .

ajuda() {
  cat <<'AJUDA'
inventario.sh: lista onde um repositório usa a Iugu.

Uso:
  bash scripts/inventario.sh [opções] [caminho]

Argumentos:
  caminho              Pasta a examinar. Padrão: diretório atual.

Opções:
  -h, --help           Mostra esta ajuda e sai.
  --max-linhas N       Máximo de linhas mostradas por busca (padrão 200).
                       Use 0 para mostrar todas.

Códigos de saída:
  0   Rodou até o fim, com ou sem ocorrências.
  2   Erro de uso.

Somente leitura, sem rede. Valores de segredo aparecem como <mascarado>.
A saída traz nove categorias e um resumo com o total por categoria.
AJUDA
}

RAIZ=""
MAX="${INVENTARIO_MAX_LINHAS:-200}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      ajuda
      exit 0
      ;;
    --max-linhas)
      if [ "$#" -lt 2 ]; then
        echo "erro: --max-linhas pede um número" >&2
        exit 2
      fi
      MAX="$2"
      shift 2
      ;;
    --max-linhas=*)
      MAX="${1#--max-linhas=}"
      shift
      ;;
    --)
      shift
      [ "$#" -gt 0 ] && RAIZ="$1"
      break
      ;;
    -*)
      echo "erro: opção desconhecida: $1" >&2
      echo "uso: bash scripts/inventario.sh [opções] [caminho]. Veja --help." >&2
      exit 2
      ;;
    *)
      if [ -n "$RAIZ" ]; then
        echo "erro: só um caminho por execução" >&2
        exit 2
      fi
      RAIZ="$1"
      shift
      ;;
  esac
done

[ -z "$RAIZ" ] && RAIZ="."

case "$MAX" in
  ''|*[!0-9]*)
    echo "erro: --max-linhas pede um número inteiro, recebeu '$MAX'" >&2
    exit 2
    ;;
esac

if [ ! -d "$RAIZ" ]; then
  echo "erro: '$RAIZ' não é um diretório" >&2
  echo "uso: bash scripts/inventario.sh [opções] [caminho]. Veja --help." >&2
  exit 2
fi

RAIZ="${RAIZ%/}"
[ -z "$RAIZ" ] && RAIZ="/"

DIRS_IGNORADOS=(.git node_modules vendor dist build .next target venv .venv __pycache__ .turbo coverage .cache migrar-iugu-para-chargefy)
ARQUIVOS_IGNORADOS=('*.min.js' '*.min.css' '*.map' '*.lock' 'package-lock.json' 'pnpm-lock.yaml' 'yarn.lock' 'composer.lock' 'Gemfile.lock' 'poetry.lock' '*.svg' '*.png' '*.jpg' '*.jpeg' '*.gif' '*.pdf' '*.zip' '*.gz' '*.jar' '*.class' '*.pyc' '*.woff' '*.woff2' '*.ttf' '*.ico')

MANIFESTOS=('package.json' 'requirements*.txt' 'pyproject.toml' 'Pipfile' 'setup.py' 'setup.cfg' 'composer.json' 'Gemfile' '*.gemspec' 'pom.xml' 'build.gradle' 'build.gradle.kts' '*.csproj' 'packages.config' 'go.mod' 'pubspec.yaml' 'Podfile' 'Package.swift')

if command -v rg >/dev/null 2>&1; then
  FERRAMENTA="rg"
else
  FERRAMENTA="grep"
fi

# busca <i|s> <padrao ERE> [glob de inclusao ...]
# i = sem diferenciar maiúsculas; s = diferenciando.
busca() {
  local caso="$1" padrao="$2" args item
  shift 2
  if [ "$FERRAMENTA" = "rg" ]; then
    args=(-n --no-heading --color never --no-ignore --hidden --no-messages)
    [ "$caso" = "i" ] && args+=(-i)
    for item in "$@"; do args+=(-g "$item"); done
    for item in "${DIRS_IGNORADOS[@]}"; do args+=(-g "!**/$item/**"); done
    for item in "${ARQUIVOS_IGNORADOS[@]}"; do args+=(-g "!$item"); done
    rg "${args[@]}" -e "$padrao" "$RAIZ" 2>/dev/null
  else
    args=(-rnEI)
    [ "$caso" = "i" ] && args+=(-i)
    for item in "$@"; do args+=("--include=$item"); done
    for item in "${DIRS_IGNORADOS[@]}"; do args+=("--exclude-dir=$item"); done
    for item in "${ARQUIVOS_IGNORADOS[@]}"; do args+=("--exclude=$item"); done
    grep "${args[@]}" -e "$padrao" "$RAIZ" 2>/dev/null
  fi
}

RE_NOME='^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_.-]*)[[:space:]]*[:=]'
RE_ATRIB='^(.*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Ss][Ee][Nn][Hh][Aa]|[Aa][Uu][Tt][Hh][Oo][Rr][Ii][Zz][Aa][Tt][Ii][Oo][Nn])[A-Za-z0-9_]*["'"'"']?[[:space:]]*(=>|=|:)[[:space:]]*)(.+)$'
RE_LITERAL='^["'"'"']?[A-Za-z0-9_/+=.:-]{8,}["'"'"']?[,;]?[[:space:]]*$'

# Lê linhas "arquivo:linha:conteudo" e devolve as mesmas linhas sem segredos.
mascarar() {
  sed -E \
    -e 's/[0-9A-Fa-f]{32,}/<mascarado>/g' \
    -e 's/[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}/<mascarado>/g' \
    -e 's/(ch_test_|ch_live_|pk_test_|pk_live_|whsec_)[A-Za-z0-9_\/+=-]+/\1<mascarado>/g' \
    -e 's#(https?://)[^/@[:space:]]+@#\1<mascarado>@#g' \
    -e 's/(([Bb]earer|[Bb]asic)[[:space:]]+)[A-Za-z0-9._~+\/=-]{12,}/\1<mascarado>/g' |
  while IFS= read -r linha; do
    arquivo="${linha%%:*}"
    resto="${linha#*:}"
    num="${resto%%:*}"
    conteudo="${resto#*:}"
    base="${arquivo##*/}"
    sensivel=0
    case "$base" in
      .env|.env.*|*.env|.envrc|*.tfvars|*.pem|*.key|credentials*|secrets*) sensivel=1 ;;
    esac
    if [ "$sensivel" = "1" ]; then
      if [[ "$conteudo" =~ $RE_NOME ]]; then
        conteudo="${BASH_REMATCH[2]}=<mascarado>"
      else
        conteudo="<linha omitida: arquivo de segredos>"
      fi
    elif [[ "$conteudo" =~ $RE_ATRIB ]]; then
      prefixo="${BASH_REMATCH[1]}"
      valor="${BASH_REMATCH[4]}"
      case "$valor" in
        process.env*|import.meta.env*|os.environ*|os.getenv*|ENV*|getenv*|env\(*|System.getenv*|Environment.*|\$*|\"\$*|\'\$*|config*|settings*|secrets.*|var.*|\<*) ;;
        *)
          if [[ "$valor" =~ $RE_LITERAL ]]; then
            conteudo="${prefixo}<mascarado>"
          fi
          ;;
      esac
    fi
    conteudo="$(printf '%s' "$conteudo" | cut -c1-180)"
    arquivo="${arquivo#"$RAIZ"/}"
    printf '  %s:%s: %s\n' "$arquivo" "$num" "$conteudo"
  done
}

TOTAL_GERAL=0
RESUMO=""
CATEGORIA=""
CONTAGEM=0

abrir() {
  CATEGORIA="$1"
  CONTAGEM=0
  printf '\n== %s ==\n' "$1"
  [ -n "${2:-}" ] && printf '%s\n' "$2"
}

fechar() {
  [ "$CONTAGEM" = "0" ] && printf '  (nada encontrado)\n'
  RESUMO="${RESUMO}  ${CATEGORIA}: ${CONTAGEM}
"
  TOTAL_GERAL=$((TOTAL_GERAL + CONTAGEM))
}

# item <rotulo> <i|s> <padrao> [globs de inclusao ...]
item() {
  local rotulo="$1" saida n
  shift
  saida="$(busca "$@" | mascarar)"
  [ -z "$saida" ] && return 0
  n="$(printf '%s\n' "$saida" | wc -l | tr -d ' ')"
  CONTAGEM=$((CONTAGEM + n))
  printf -- '- %s (%s)\n' "$rotulo" "$n"
  if [ "$MAX" != "0" ] && [ "$n" -gt "$MAX" ]; then
    printf '%s\n' "$saida" | head -n "$MAX"
    printf '  ... mais %s linhas. Rode com --max-linhas 0 para ver todas.\n' "$((n - MAX))"
  else
    printf '%s\n' "$saida"
  fi
}

printf 'Inventário da integração com a Iugu\n'
printf 'Raiz: %s\n' "$RAIZ"
printf 'Busca com: %s\n' "$FERRAMENTA"
printf 'Somente leitura. Valores de segredo aparecem como <mascarado>.\n'

# 1. Dependências
abrir "Dependências" "Pacotes e imports da Iugu."
item "Manifestos de dependência" i 'iugu' "${MANIFESTOS[@]}"
item "Imports e clientes no código" s "require\\(['\"]iugu['\"]\\)|from ['\"]iugu['\"]|^[[:space:]]*import iugu|^[[:space:]]*from iugu|require ['\"]iugu['\"]|Iugu::|Iugu_[A-Z]|IuguConfiguration|IuguException|com\\.iugu|Iugu\\.api_key|iugu\\.config\\(|iugu\\.setApiKey|iugu-(node|php|ruby|python|java|net)"
fechar

# 2. Variáveis de ambiente
abrir "Variáveis de ambiente" "Só o nome da variável aparece. O valor é mascarado."
item "Variáveis IUGU_*" s 'IUGU_[A-Z0-9_]+'
item "Chaves e tokens com nome iugu" i 'iugu[a-z0-9_.-]*(token|key|secret|account)'
item "Parâmetros de token da Iugu" s 'api_token|user_token'
fechar

# 3. Hosts da API
abrir "Hosts da API" "Chamadas HTTP diretas e links para domínios da Iugu."
item "Domínios iugu.com" i '[a-z0-9.-]*iugu\.com'
item "Rotas próprias da API da Iugu" s '/v1/charge([^a-z_]|$)|/v1/payment_token|/v1/web_hooks|/v1/plans/identifier|financial_transaction_requests|advancement_request|automatic_pix'
fechar

# 4. Webhooks
abrir "Webhooks (gatilhos)" "Nomes como invoice.created e subscription.created também existem em outros provedores: confira o contexto."
item "Eventos de fatura" s 'invoice\.(created|status_changed|refund|payment_failed|due|dunning_action|released|installment_released|bank_slip_status|partially_refunded|refund_reverted|rejected|split_[a-z_]+)'
item "Eventos de assinatura" s 'subscription\.(created|renewed|expired|suspended|activated|changed)'
item "Outros eventos" s 'customer_payment_method\.new|bank_slip_payment\.[a-z_]+|withdraw_request\.[a-z_]+|referrals\.[a-z_]+|advancement_request\.[a-z_]+|automatic_pix\.[a-z_]+|transfer\.(debited|credited)|transfer_request\.[a-z_]+|deposit\.(pix|ted)_status_changed|pix_key\.status_changed|payment_request\.(created|status_changed)'
item "Cadastro e formato de gatilho" s 'web_hooks|notification_url|data\[(id|status|subscription_id|account_id|event)\]'
fechar

# 5. IDs e prefixos
abrir "IDs e prefixos" "IDs da Iugu não têm prefixo (32 caracteres). O que identifica o tipo é a coluna ou o campo."
item "Colunas e campos com iugu no nome" i 'iugu_(id|customer|invoice|subscription|plan|account|payment|charge|token)[a-z_]*|(customer|client|cliente|invoice|fatura|subscription|assinatura|account|conta|plan|plano)_?iugu[a-z_]*|iugu[a-z]*id'
item "Campos próprios da API da Iugu" s 'plan_identifier|secure_url|secure_id|customer_payment_method_id|custom_variables|price_cents|total_cents|payable_with'
item "Literais de 32 caracteres hexadecimais" s "['\"][0-9A-Fa-f]{32}['\"]"
fechar

# 6. Front-end
abrir "Front-end" "Tokenização de cartão e páginas de pagamento."
item "iugu.js" s 'js\.iugu\.com|Iugu\.(setAccountID|setTestMode|createPaymentToken|CreditCard|setup)|data-iugu'
item "Token de pagamento" s 'payment_token|charge_two_credit_cards'
fechar

# 7. Plugins
abrir "Plugins" "Lojas e ERPs. Em loja com plugin, a migração troca o plugin, não o código."
item "Referências a plugins" i 'wc_iugu|woocommerce-iugu|iugu-woocommerce|iugu-new-woocommerce|iugu_payment-gateway-woocommerce|iugu-magento|iugu-opencart|iugu_iugu|whmcs[a-z0-9_/.-]*iugu|iugu[a-z0-9_/.-]*whmcs'
PRUNE=()
for d in "${DIRS_IGNORADOS[@]}"; do
  [ "${#PRUNE[@]}" -gt 0 ] && PRUNE+=(-o)
  PRUNE+=(-name "$d")
done
CAMINHOS="$(find "$RAIZ" -mindepth 1 \( "${PRUNE[@]}" \) -prune -o -iname '*iugu*' -print 2>/dev/null | sed "s#^$RAIZ/##" | sort | head -n 100)"
if [ -n "$CAMINHOS" ]; then
  n="$(printf '%s\n' "$CAMINHOS" | wc -l | tr -d ' ')"
  CONTAGEM=$((CONTAGEM + n))
  printf -- '- Arquivos e pastas com iugu no nome (%s)\n' "$n"
  printf '%s\n' "$CAMINHOS" | sed 's/^/  /'
fi
fechar

# 8. Marketplace e split
abrir "Marketplace e split" "Subcontas, divisão de valores, transferências e saques."
item "Subcontas e verificação" s 'marketplace/create_account|request_verification|bank_verification|/v1/marketplace([^a-z_]|$)'
item "Split, transferência e saque" s "recipient_account_id|request_withdraw|/v1/transfers|withdraw_request|['\"]splits['\"]|splits[[:space:]]*[:=]|\\.splits"
fechar

# 9. Chargefy já presente
abrir "Chargefy já presente" "Ajuda a retomar uma migração em andamento."
item "Referências à Chargefy" s 'api\.chargefy\.io|chargefy\.js|CHARGEFY_[A-Z0-9_]+|ch_(test|live)_|pk_(test|live)_|whsec_|webhook-signature'
fechar

printf '\n== Resumo (ocorrências por categoria) ==\n'
printf '%s' "$RESUMO"
printf '  Total: %s\n' "$TOTAL_GERAL"

if [ "$TOTAL_GERAL" = "0" ]; then
  printf '\nNada encontrado. A cobrança pode estar em um plugin, em outro repositório,\n'
  printf 'em um serviço externo ou em uma ferramenta sem código. Pergunte ao usuário\n'
  printf 'onde a cobrança nasce e para onde os gatilhos da conta Iugu apontam.\n'
fi

exit 0
