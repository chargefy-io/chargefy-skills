#!/usr/bin/env bash
# inventario.sh: inventário somente leitura da integração com o Pagar.me.
#
# Uso:
#   bash scripts/inventario.sh [opções] [caminho-do-repo]
#
# Argumento:
#   caminho-do-repo   Pasta a inspecionar. Padrão: diretório atual.
#
# Opções:
#   -h, --help        Mostra esta ajuda e sai.
#   --max N           Máximo de linhas impressas por categoria (padrão: 60).
#                     A contagem do resumo sempre considera todas as linhas.
#
# Variável de ambiente:
#   INVENTARIO_MAX    Mesmo efeito de --max. A opção --max vence.
#
# Códigos de saída:
#   0   Execução concluída, com ou sem ocorrências.
#   2   Erro de uso: opção desconhecida, valor inválido ou pasta inexistente.
#
# O que faz: procura dependências, variáveis de ambiente, hosts da API,
# webhooks, IDs e prefixos, front-end e plugins do Pagar.me e imprime
# arquivo:linha por categoria, com um resumo de contagem no fim.
#
# Garantias:
#   - Somente leitura: não cria, não altera e não apaga arquivos.
#   - Não acessa a rede.
#   - Não imprime valor de segredo: em arquivos .env mostra só o nome da
#     variável; nas demais linhas mascara chaves, tokens e senhas.
#
# Compatível com bash 3.2 (macOS) e Linux. Usa rg se existir; senão, grep.

# Sem expansão de curingas: os padrões de arquivo vão literais para rg, grep e find.
set -f

usage() {
  cat <<'AJUDA'
inventario.sh: inventário somente leitura da integração com o Pagar.me.

Uso:
  bash scripts/inventario.sh [opções] [caminho-do-repo]

Argumento:
  caminho-do-repo   Pasta a inspecionar. Padrão: diretório atual.

Opções:
  -h, --help        Mostra esta ajuda e sai.
  --max N           Máximo de linhas impressas por categoria (padrão: 60).

Variável de ambiente:
  INVENTARIO_MAX    Mesmo efeito de --max. A opção --max vence.

Códigos de saída:
  0   Execução concluída, com ou sem ocorrências.
  2   Erro de uso: opção desconhecida, valor inválido ou pasta inexistente.

O script não altera arquivos, não acessa a rede e não imprime valor de segredo.
Usa rg se existir; senão, grep. Funciona em bash 3.2 ou mais novo.
AJUDA
}

ROOT="."
MAX="${INVENTARIO_MAX:-60}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --max)
      if [ "$#" -lt 2 ]; then
        echo "erro: --max pede um número" >&2
        exit 2
      fi
      MAX="$2"
      shift
      ;;
    --max=*)
      MAX="${1#--max=}"
      ;;
    --)
      shift
      if [ "$#" -gt 0 ]; then
        ROOT="$1"
      fi
      break
      ;;
    -*)
      echo "erro: opção desconhecida: $1" >&2
      echo "Rode com --help para ver o uso." >&2
      exit 2
      ;;
    *)
      ROOT="$1"
      ;;
  esac
  shift
done

if [ ! -d "$ROOT" ]; then
  echo "erro: diretório não encontrado: $ROOT" >&2
  exit 2
fi

case "$MAX" in
  ''|*[!0-9]*)
    echo "erro: valor inválido para o máximo de linhas: $MAX" >&2
    exit 2
    ;;
esac

HAS_RG=0
if command -v rg >/dev/null 2>&1; then
  HAS_RG=1
fi

EXCLUDE_DIRS=".git node_modules vendor dist build .next target venv .venv __pycache__ .turbo .cache coverage .idea .gradle Pods"

# Arquivos de dependências, por ecossistema.
MANIFESTS="package.json requirements.txt requirements-*.txt requirements_*.txt pyproject.toml Pipfile setup.py setup.cfg composer.json Gemfile *.gemspec pom.xml build.gradle build.gradle.kts *.csproj packages.config Directory.Packages.props go.mod pubspec.yaml Podfile Package.swift"

# Arquivos ignorados na busca geral (ruído ou tratados à parte).
NOISE="*.min.js *.map *.lock package-lock.json pnpm-lock.yaml *.svg *.png *.jpg *.jpeg *.gif *.pdf *.zip *.gz *.jar *.class *.pyc *.woff *.woff2 *.ico"

# ---------------------------------------------------------------------------
# Busca: search MODO PADRÃO [globs de inclusão...]
#   MODO: "i" ignora maiúsculas e minúsculas; "s" diferencia.
# Saída: arquivo:linha:conteúdo. Arquivos .env ficam fora (tratados à parte).
# ---------------------------------------------------------------------------
search() {
  mode="$1"
  pattern="$2"
  shift 2
  if [ "$HAS_RG" -eq 1 ]; then
    args="--no-heading --line-number --color never --no-ignore --hidden --no-messages"
    if [ "$mode" = "i" ]; then
      args="$args -i"
    fi
    # No rg, o glob que vem por último vence: inclusões antes, exclusões depois.
    globs=""
    for inc in "$@"; do
      globs="$globs -g $inc"
    done
    for d in $EXCLUDE_DIRS; do
      globs="$globs -g !**/$d/**"
    done
    for n in $NOISE; do
      globs="$globs -g !$n"
    done
    globs="$globs -g !.env -g !.env.* -g !*.env"
    # A lista de globs não tem espaços dentro de cada item; a expansão é segura.
    # shellcheck disable=SC2086
    (cd "$ROOT" && rg $args $globs -e "$pattern" . 2>/dev/null) | sed 's#^\./##'
  else
    gargs="-rnIE"
    if [ "$mode" = "i" ]; then
      gargs="${gargs}i"
    fi
    excl=""
    for d in $EXCLUDE_DIRS; do
      excl="$excl --exclude-dir=$d"
    done
    for n in $NOISE; do
      excl="$excl --exclude=$n"
    done
    excl="$excl --exclude=.env --exclude=.env.* --exclude=*.env"
    incl=""
    for inc in "$@"; do
      incl="$incl --include=$inc"
    done
    # shellcheck disable=SC2086
    (cd "$ROOT" && grep $gargs $excl $incl -e "$pattern" . 2>/dev/null) | sed 's#^\./##'
  fi
}

# ---------------------------------------------------------------------------
# Máscara: nunca deixa passar valor de chave, token ou senha.
# ---------------------------------------------------------------------------
mask() {
  sed -E \
    -e 's/(^|[^A-Za-z0-9_])((sk|pk|ak|ek)_(test_|live_)?)[A-Za-z0-9]{6,}/\1\2****/g' \
    -e 's/(^|[^A-Za-z0-9_])(ch_(test|live)_)[A-Za-z0-9]{4,}/\1\2****/g' \
    -e 's/(whsec_)[A-Za-z0-9+\/=]{4,}/\1****/g' \
    -e 's/(([Bb]asic|[Bb]earer)[[:space:]]+)[A-Za-z0-9+\/=._-]{8,}/\1****/g' \
    -e 's/(([A-Za-z0-9_.-]*([Kk][Ee][Yy]|[Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Nn][Hh][Aa]|[Cc][Hh][Aa][Vv][Ee])[A-Za-z0-9_.-]*)["'"'"']?\]?[[:space:]]*(=>|[:=])[[:space:]]*)(["'"'"'])[^"'"'"']+(["'"'"'])/\1\5****\6/g' \
    -e '/^[^:]*\.(ya?ml|json|toml|ini|properties|tfvars|conf|cfg|tf):[0-9]+:/ s/^([^:]*:[0-9]+:[[:space:]"-]*[A-Za-z0-9_.-]*([Kk][Ee][Yy]|[Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Nn][Hh][Aa]|[Cc][Hh][Aa][Vv][Ee])[A-Za-z0-9_.-]*"?[[:space:]]*[:=][[:space:]]*)[^[:space:]"'"'"'$#{][^[:space:]#,]*/\1****/' \
    | cut -c1-220
}

# Lista os arquivos .env do repositório (sem entrar nas pastas ignoradas).
env_files() {
  prune=""
  for d in $EXCLUDE_DIRS; do
    prune="$prune -name $d -o"
  done
  prune="${prune% -o}"
  # shellcheck disable=SC2086
  (cd "$ROOT" && find . \( -type d \( $prune \) -prune \) -o \
    -type f \( -name '.env' -o -name '.env.*' -o -name '*.env' \) -print 2>/dev/null) | sed 's#^\./##' | sort
}

# Em arquivos .env: só o nome da variável e o arquivo. O valor nunca é impresso.
env_scan() {
  env_files | while IFS= read -r f; do
    [ -n "$f" ] || continue
    grep -nEi 'pagar[._-]?me' "$ROOT/$f" 2>/dev/null | while IFS= read -r line; do
      num="${line%%:*}"
      rest="${line#*:}"
      note=""
      case "$rest" in
        \#*|[[:space:]]\#*) note=" (linha comentada)" ;;
      esac
      name=$(printf '%s\n' "$rest" | sed -E 's/^[[:space:]#]*(export[[:space:]]+)?//; s/[[:space:]]*=.*$//')
      case "$name" in
        ''|*[!A-Za-z0-9_]*) name="(linha sem formato NOME=valor)" ;;
      esac
      printf '%s:%s: %s=<mascarado>%s\n' "$f" "$num" "$name" "$note"
    done
  done
}

TOTAL=0
SUMMARY=""

section() {
  title="$1"
  body="$2"
  if [ -z "$body" ]; then
    n=0
  else
    n=$(printf '%s\n' "$body" | grep -c .)
  fi
  TOTAL=$((TOTAL + n))
  SUMMARY="${SUMMARY}$(printf '%6d  %s' "$n" "$title")
"
  echo
  echo "== $title ($n)"
  if [ "$n" -eq 0 ]; then
    echo "   nada encontrado"
    return
  fi
  printf '%s\n' "$body" | head -n "$MAX" | sed 's/^/   /'
  if [ "$n" -gt "$MAX" ]; then
    echo "   ... mais $((n - MAX)) linhas. Rode com --max $n para ver tudo."
  fi
}

count() {
  if [ -z "$1" ]; then
    echo 0
  else
    printf '%s\n' "$1" | grep -c .
  fi
}

echo "Inventário Pagar.me (somente leitura)"
echo "Repositório: $(cd "$ROOT" && pwd)"
if [ "$HAS_RG" -eq 1 ]; then
  echo "Busca: rg"
else
  echo "Busca: grep"
fi
echo "Pastas ignoradas: $EXCLUDE_DIRS"

# 1. Dependências ------------------------------------------------------------
# shellcheck disable=SC2086
DEPS=$(search i 'pagar\.?me' $MANIFESTS | mask)
section "Dependências (manifestos de pacote)" "$DEPS"

# 2. Variáveis de ambiente ---------------------------------------------------
ENV_NAMES=$(env_scan)
ENV_CODE=$(search s 'PAGAR_?ME_[A-Z0-9_]+' | mask)
if [ -n "$ENV_NAMES" ] && [ -n "$ENV_CODE" ]; then
  ENV_ALL="$ENV_NAMES
$ENV_CODE"
else
  ENV_ALL="$ENV_NAMES$ENV_CODE"
fi
section "Variáveis de ambiente (nomes; valores mascarados)" "$ENV_ALL"

# 3. Hosts da API ------------------------------------------------------------
HOSTS=$(search i 'api\.pagar\.me|checkout\.pagar\.me|dashboard\.pagar\.me|id\.pagar\.me|api\.stone\.com\.br|pagar\.me/security\.pub' | mask)
section "Hosts da API e do checkout" "$HOSTS"

# 4. SDK e chamadas no código ------------------------------------------------
CODE=$(search i 'pagar\.?me' | grep -vE '^[^:]*(package\.json|composer\.json|Gemfile|pom\.xml|build\.gradle(\.kts)?|go\.mod|pyproject\.toml|requirements[^:]*\.txt|Pipfile|[^:]*\.csproj|pubspec\.yaml):' | mask)
section "SDK e referências no código (qualquer menção a pagarme)" "$CODE"

# 5. Webhooks e postbacks ----------------------------------------------------
HOOKS=$(search i 'x-hub-signature|HTTP_X_HUB_SIGNATURE|postback_url|postbacks?[^a-z]|transaction_status_changed|subscription_status_changed|recipient_status_changed|["'"'"'](order|charge|invoice|subscription|chargeback)\.(paid|payment_failed|created|updated|canceled|closed|refunded|pending|processing|underpaid|overpaid|partial_canceled|chargedback|received)["'"'"']|hook_[A-Za-z0-9]{16}' | mask)
section "Webhooks e postbacks (nomes de evento podem casar com outros provedores)" "$HOOKS"

# 6. IDs e prefixos ----------------------------------------------------------
IDS=$(search s '(^|[^A-Za-z0-9_])(or|ch|cus|sub|plan|card|tran|in|token|addr|oi|rp|cycle|acc|ba)_[A-Za-z0-9]{16}([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])(re|sr|card)_c[a-z0-9]{24}([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])(sk|pk)_(test_)?[A-Za-z0-9]{8,}|(^|[^A-Za-z0-9_])(ak|ek)_(test|live)_[A-Za-z0-9]{6,}|[Pp]agar_?[Mm]e[A-Za-z0-9_]*_?([Ii][Dd]|code|token)([^A-Za-z0-9]|$)' | mask)
section "IDs, prefixos e colunas que guardam IDs da origem" "$IDS"

# 7. Front-end ---------------------------------------------------------------
FRONT=$(search i 'tokenizecard|data-pagarmecheckout|PagarmeCheckout|pagarmetoken|card_hash|encryption_key|[?&]appId=' | mask)
section "Front-end (tokenização e checkout)" "$FRONT"

# 8. Plugins de loja ---------------------------------------------------------
PLUG_REFS=$(search i 'pagarme-payments-for-woocommerce|pagarme-magento2-module|woocommerce[^:]{0,40}pagar\.?me|pagar\.?me[^:]{0,40}(woocommerce|magento|shopify|vtex|nuvemshop)' | mask)
prune=""
for d in .git node_modules dist build .next target venv .venv __pycache__; do
  prune="$prune -name $d -o"
done
prune="${prune% -o}"
# shellcheck disable=SC2086
PLUG_DIRS=$(cd "$ROOT" && find . \( -type d \( $prune \) -prune \) -o -type d -iname '*pagarme*' -print 2>/dev/null | sed 's#^\./##; s#$#/ (diretório)#' | sort)
if [ -n "$PLUG_REFS" ] && [ -n "$PLUG_DIRS" ]; then
  PLUG_ALL="$PLUG_DIRS
$PLUG_REFS"
else
  PLUG_ALL="$PLUG_DIRS$PLUG_REFS"
fi
section "Plugins de loja e diretórios com pagarme no nome" "$PLUG_ALL"

# Indícios de geração da API -------------------------------------------------
V5=$(search s 'api\.pagar\.me/core/v5|PagarmeApiSDK|pagarmeapisdk|pagarme-nodejs-sdk|pagarmecoreapi|pagarme-php-sdk|tokenizecard|(^|[^A-Za-z0-9_])(or|plan|hook)_[A-Za-z0-9]{16}([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])sk_(test_)?[A-Za-z0-9]{8,}')
LEG=$(search s 'api\.pagar\.me/1([^0-9]|$)|(^|[^A-Za-z0-9_])(ak|ek)_(test|live)_|card_hash|encryption_key|postback_url|[Xx]-[Hh]ub-[Ss]ignature|HTTP_X_HUB_SIGNATURE|transaction_status_changed|pagarme\.client\.connect')
N_V5=$(count "$V5")
N_LEG=$(count "$LEG")

echo
echo "== Resumo"
printf '%s' "$SUMMARY"
printf '%6d  %s\n' "$TOTAL" "total de linhas (uma linha pode aparecer em mais de uma categoria)"
echo
echo "== Geração da API (indícios, confirme com o usuário)"
printf '%6d  %s\n' "$N_V5" "linhas com sinais da Core v5 (api.pagar.me/core/v5, sk_, or_, plan_, hook_, tokenizecard)"
printf '%6d  %s\n' "$N_LEG" "linhas com sinais do legado v1 a v4 (api.pagar.me/1, ak_, ek_, card_hash, postback_url, X-Hub-Signature)"

if [ "$TOTAL" -eq 0 ]; then
  echo
  echo "Nada encontrado. A integração pode estar em um plugin de loja, em um"
  echo "serviço externo, em outro repositório ou em uma ferramenta low-code."
  echo "Pergunte ao usuário onde a cobrança acontece antes de concluir."
fi

exit 0
