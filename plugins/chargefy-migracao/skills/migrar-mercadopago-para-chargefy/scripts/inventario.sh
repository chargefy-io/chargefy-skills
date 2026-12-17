#!/usr/bin/env bash
# inventario.sh: lista onde um repositório fala com o Mercado Pago.
#
# Uso:
#   bash scripts/inventario.sh [opções] [caminho-do-repo]
#   (sem caminho, usa o diretório atual)
#
# Opções:
#   -h, --help     mostra esta ajuda e sai
#   --max N        máximo de linhas impressas por categoria (padrão: 200)
#   --sem-rg       força a busca com grep, mesmo com rg instalado
#
# Variáveis de ambiente equivalentes:
#   INVENTARIO_MAX=200     o mesmo que --max
#   INVENTARIO_SEM_RG=1    o mesmo que --sem-rg
#
# Códigos de saída:
#   0  inventário concluído (com ou sem achados; veja o Resumo no fim)
#   2  uso incorreto: opção desconhecida, --max sem número ou caminho que não é diretório
#
# Garantias:
#   Somente leitura: não altera arquivos, não cria temporários, não acessa a rede.
#   Portável: bash 3.2 (macOS) e Linux. Usa rg se existir no PATH, senão grep -rnE.
#   Nunca imprime valor de segredo: em arquivos .env* mostra só o nome da variável,
#   e nas demais linhas mascara credenciais e valores literais de chave ou token.
#
# Categorias da saída, cada linha no formato arquivo:linha:trecho:
#   Dependências, Variáveis de ambiente, Hosts da API, Webhooks, IDs e prefixos,
#   Chamadas e campos da API, Front-end e mobile, Plugins e pastas, Resumo.

set -u

ajuda() {
  printf '%s\n' \
    "inventario.sh: lista onde um repositório fala com o Mercado Pago." \
    "" \
    "Uso:" \
    "  bash scripts/inventario.sh [opções] [caminho-do-repo]" \
    "" \
    "Opções:" \
    "  -h, --help   mostra esta ajuda e sai" \
    "  --max N      máximo de linhas por categoria (padrão: 200; ou INVENTARIO_MAX)" \
    "  --sem-rg     força a busca com grep (ou INVENTARIO_SEM_RG=1)" \
    "" \
    "Saída: oito categorias com arquivo:linha:trecho e um Resumo com a contagem." \
    "Segredos aparecem mascarados. Somente leitura, sem rede." \
    "" \
    "Códigos de saída:" \
    "  0  inventário concluído, com ou sem achados" \
    "  2  uso incorreto (opção desconhecida ou caminho que não é diretório)"
}

RAIZ=""
MAX="${INVENTARIO_MAX:-200}"
SEM_RG="${INVENTARIO_SEM_RG:-0}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      ajuda
      exit 0
      ;;
    --max)
      if [ "$#" -lt 2 ]; then
        echo "erro: --max pede um número" >&2
        exit 2
      fi
      MAX="$2"
      shift 2
      ;;
    --sem-rg)
      SEM_RG=1
      shift
      ;;
    --)
      shift
      if [ "$#" -gt 0 ]; then RAIZ="$1"; shift; fi
      ;;
    -*)
      echo "erro: opção desconhecida '$1'. Use --help." >&2
      exit 2
      ;;
    *)
      RAIZ="$1"
      shift
      ;;
  esac
done

[ -z "$RAIZ" ] && RAIZ="."

case "$MAX" in
  ''|*[!0-9]*)
    echo "erro: --max pede um número inteiro, recebeu '$MAX'" >&2
    exit 2
    ;;
esac

if [ ! -d "$RAIZ" ]; then
  echo "erro: '$RAIZ' não é um diretório" >&2
  exit 2
fi
cd "$RAIZ" || exit 2

USA_RG=0
if [ "$SEM_RG" != "1" ] && command -v rg >/dev/null 2>&1; then
  USA_RG=1
fi

# Diretórios e arquivos ignorados em todas as buscas de conteúdo.
DIRS_IGNORADOS=".git node_modules vendor dist build .next target venv .venv __pycache__ .turbo .cache coverage"
ARQS_IGNORADOS="package-lock.json yarn.lock pnpm-lock.yaml composer.lock Gemfile.lock poetry.lock go.sum *.min.js *.map *.png *.jpg *.jpeg *.gif *.pdf *.zip *.gz *.jar *.class *.pyc *.so *.dylib *.exe *.woff *.woff2 *.ico"

# busca <i|s> <regex> [glob de inclusão ...]
#   i = ignora maiúsculas e minúsculas; s = diferencia.
#   Saída: ./arquivo:linha:conteúdo
busca() {
  _caso="$1"; _re="$2"; shift 2
  if [ "$USA_RG" = "1" ]; then
    set -- "$@" __FIM__
    _args="-n --no-heading --color never --hidden --no-ignore --no-messages"
    [ "$_caso" = "i" ] && _args="$_args -i"
    # shellcheck disable=SC2086
    (
      set -f
      _globs=""
      for d in $DIRS_IGNORADOS; do _globs="$_globs -g !**/$d/**"; done
      for a in $ARQS_IGNORADOS; do _globs="$_globs -g !$a"; done
      _globs="$_globs -g !.env* -g !*.env"
      _inc=""
      for g in "$@"; do
        [ "$g" = "__FIM__" ] && break
        _inc="$_inc -g $g"
      done
      rg $_args $_globs $_inc -e "$_re" . 2>/dev/null
    )
  else
    _args="-rnIE"
    [ "$_caso" = "i" ] && _args="${_args}i"
    (
      set -f
      _ex=""
      for d in $DIRS_IGNORADOS; do _ex="$_ex --exclude-dir=$d"; done
      for a in $ARQS_IGNORADOS; do _ex="$_ex --exclude=$a"; done
      _ex="$_ex --exclude=.env* --exclude=*.env"
      _inc=""
      for g in "$@"; do _inc="$_inc --include=$g"; done
      # shellcheck disable=SC2086
      grep $_args $_ex $_inc -e "$_re" . 2>/dev/null
    )
  fi
}

# mascara: remove valores de segredo de qualquer linha antes de imprimir.
mascara() {
  sed -E \
    -e 's/(APP_USR|TEST)-[A-Za-z0-9_-]{6,}/\1-<mascarado>/g' \
    -e 's/(([A-Za-z0-9_.-]*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Nn][Hh][Aa])[A-Za-z0-9_.-]*)["'"'"']?[[:space:]]*(:|=|=>)[[:space:]]*)(["'"'"'])[^"'"'"']{8,}["'"'"']/\1\5<mascarado>\5/g' \
    -e 's/(([A-Za-z0-9_.-]*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Nn][Hh][Aa])[A-Za-z0-9_.-]*)["'"'"']?[[:space:]]*(:|=)[[:space:]]*)[A-Za-z0-9_+\/=-]{16,}/\1<mascarado>/g' \
    -e 's/(Bearer[[:space:]]+)[A-Za-z0-9_.+\/=-]{12,}/\1<mascarado>/g' \
  | cut -c1-220
}

TOTAL=0
RESUMO=""

# secao <título> <conteúdo>
secao() {
  _titulo="$1"; _conteudo="$2"
  if [ -z "$_conteudo" ]; then _n=0; else _n=$(printf '%s\n' "$_conteudo" | grep -c .); fi
  echo
  echo "== $_titulo ($_n) =="
  if [ "$_n" -eq 0 ]; then
    echo "  nada encontrado"
  else
    printf '%s\n' "$_conteudo" | head -n "$MAX" | sed 's/^/  /'
    if [ "$_n" -gt "$MAX" ]; then
      echo "  ... mais $((_n - MAX)) linha(s). Use --max N para ver tudo."
    fi
  fi
  TOTAL=$((TOTAL + _n))
  RESUMO="$RESUMO
$(printf '  %5s  %s' "$_n" "$_titulo")"
}

echo "Inventário de integração com o Mercado Pago"
echo "Raiz: $(pwd)"
if [ "$USA_RG" = "1" ]; then echo "Busca: rg"; else echo "Busca: grep"; fi
echo "Segredos aparecem mascarados. Nenhum arquivo foi alterado."

# 1. Dependências: só arquivos de manifesto.
DEPS=$(busca i 'mercado[-_ ]?pago' \
  'package.json' 'requirements*.txt' 'pyproject.toml' 'Pipfile' 'setup.py' 'setup.cfg' \
  'composer.json' 'Gemfile' '*.gemspec' 'pom.xml' 'build.gradle' 'build.gradle.kts' \
  'settings.gradle' 'settings.gradle.kts' '*.csproj' 'packages.config' 'go.mod' \
  'pubspec.yaml' 'Package.swift' 'Podfile' | mascara)
secao "Dependências" "$DEPS"

# 2. Variáveis de ambiente.
#    2a. Arquivos .env*: só o nome da variável, valor sempre mascarado.
ENV_ARQS=$(find . \
  \( -name .git -o -name node_modules -o -name vendor -o -name dist -o -name build \
     -o -name .next -o -name target -o -name venv -o -name .venv -o -name __pycache__ \) -prune \
  -o -type f \( -name '.env*' -o -name '*.env' \) -print 2>/dev/null | sort)
ENV_OUT=""
if [ -n "$ENV_ARQS" ]; then
  _old_ifs="$IFS"
  IFS='
'
  for f in $ENV_ARQS; do
    _l=$(grep -nE '^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_]+[[:space:]]*=' "$f" 2>/dev/null \
      | grep -iE '^[0-9]+:[[:space:]]*(export[[:space:]]+)?(MP_|MELI_|[A-Za-z0-9_]*_(MP|MELI)(_|[[:space:]]*=)|[A-Za-z0-9_]*(MERCADO[_-]?PAGO|MERCADOLIBRE|MERCADOLIVRE))|APP_USR-|=[[:space:]]*["'"'"']?TEST-[0-9A-Za-z]' \
      | sed -E 's/^([0-9]+):[[:space:]]*(export[[:space:]]+)?([A-Za-z0-9_]+)[[:space:]]*=.*/\1:\3=<mascarado>/')
    if [ -n "$_l" ]; then
      _l=$(printf '%s\n' "$_l" | sed "s|^|$f:|")
      if [ -z "$ENV_OUT" ]; then ENV_OUT="$_l"; else ENV_OUT="$ENV_OUT
$_l"; fi
    fi
  done
  IFS="$_old_ifs"
fi
#    2b. Referências a variáveis no código, na infraestrutura e no CI.
ENV_REFS=$(busca s '(^|[^A-Za-z0-9_])(MP|MERCADOPAGO|MERCADO_PAGO|MELI)_[A-Z0-9_]+' | mascara)
if [ -n "$ENV_OUT" ] && [ -n "$ENV_REFS" ]; then
  ENV_TUDO="$ENV_OUT
$ENV_REFS"
else
  ENV_TUDO="$ENV_OUT$ENV_REFS"
fi
secao "Variáveis de ambiente" "$ENV_TUDO"

# 3. Hosts da API, do OAuth, do SDK de front e do checkout.
HOSTS=$(busca i '(api|auth|sdk|www)\.mercadopago\.com|mercadopago\.com(\.br)?/' | mascara)
secao "Hosts da API" "$HOSTS"

# 4. Webhooks e IPN.
HOOKS=$(busca i 'x-signature|WebhookSignatureValidator|notification_url|topic=(payment|merchant_order|chargebacks)|merchant_order|source_news|subscription_(preapproval|authorized_payment)|topic_[a-z_]+_wh|mp-connect|payment\.(created|updated)|order\.processed' | mascara)
secao "Webhooks" "$HOOKS"

# 5. IDs e prefixos: credenciais, colunas e campos que guardam IDs da origem.
IDS=$(busca s 'APP_USR-|TEST-[0-9a-f]{6,}|external_reference|preapproval(_plan)?(_id)?|collector_id|payer_id|merchant_order_id|preference_id|payment_id|(mp|mercadopago|mercado_pago)_[a-z_]*id|init_point' | mascara)
secao "IDs e prefixos" "$IDS"

# 6. Chamadas e campos da API no backend.
API=$(busca s '/v1/payments|/v1/orders|/checkout/preferences|/preapproval|/authorized_payments|/v1/customers|/v1/chargebacks|/merchant_orders|/oauth/token|/v1/account/(release|settlement)_report|X-Idempotency-Key|transaction_amount|payment_method_id|status_detail|money_release_date|application_fee|marketplace_fee|MercadoPagoConfig|mercadopago\.SDK|Mercadopago::SDK|sdk-go/pkg' | mascara)
secao "Chamadas e campos da API" "$API"

# 7. Front-end e mobile.
FRONT=$(busca s 'sdk\.mercadopago\.com|new MercadoPago\(|initMercadoPago|@mercadopago/sdk-|\.bricks\(|\.cardForm\(|createCardToken|getInstallments|getIdentificationTypes|getIssuers|MercadoPagoSDK|mercadopago_sdk_flutter|com\.mercadopago\.android' | mascara)
secao "Front-end e mobile" "$FRONT"

# 8. Plugins de loja: pastas com o nome da origem (inclui vendor/ e wp-content/).
PLUG=$(find . -maxdepth 7 \
  \( -name .git -o -name node_modules -o -name dist -o -name build -o -name .next \
     -o -name target -o -name venv -o -name .venv -o -name __pycache__ \) -prune \
  -o -type d \( -iname '*mercadopago*' -o -iname '*mercado-pago*' -o -iname '*mercado_pago*' \) -print 2>/dev/null | sort)
secao "Plugins e pastas" "$PLUG"

echo
echo "== Resumo =="
printf '%s\n' "$RESUMO" | grep .
printf '  %5s  %s\n' "$TOTAL" "Total"
if [ "$TOTAL" -eq 0 ]; then
  echo
  echo "Nada encontrado. A cobrança pode estar em um plugin de loja, em outro"
  echo "serviço ou em uma ferramenta sem código. Pergunte ao usuário onde a"
  echo "cobrança acontece antes de concluir que não há integração."
fi
exit 0
