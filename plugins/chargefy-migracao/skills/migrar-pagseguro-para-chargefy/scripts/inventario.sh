#!/usr/bin/env bash
# inventario.sh
# Inventario somente leitura da integracao com PagSeguro / PagBank em um repositorio.
#
# Uso:
#   bash scripts/inventario.sh [opcoes] [caminho-do-repo]
#
#   caminho-do-repo   Pasta a inspecionar. Padrao: diretorio atual.
#
# Opcoes:
#   -h, --help        Mostra esta ajuda e sai.
#
# Variaveis de ambiente:
#   INVENTARIO_MAX      Maximo de linhas impressas por categoria. Padrao: 200.
#   INVENTARIO_SEM_RG   Com o valor 1, usa grep mesmo quando o rg esta instalado.
#
# Codigos de saida:
#   0   Inventario concluido, com ou sem ocorrencias. Veja o total no resumo.
#   2   Erro de uso: opcao desconhecida, argumento a mais ou pasta inexistente.
#
# O que faz: procura dependencias, variaveis de ambiente, credenciais fixas,
# hosts da API, webhooks, IDs e prefixos, scripts de front-end, plugins de loja
# e indicios da geracao de API usada. Imprime arquivo:linha e um resumo de
# contagem no fim. A ultima categoria lista todo arquivo que cita a origem,
# com a contagem de linhas, para pegar o que os padroes acima nao reconhecem.
#
# O que nao faz: nao altera arquivos, nao acessa a rede, nao imprime valor de
# segredo. Cada linha mostra so o trecho que casou com o padrao, nunca a linha
# inteira. Em arquivos .env o valor aparece como ****.
#
# Compativel com bash 3.2 (macOS) e Linux. Usa rg se existir, senao grep -rnE.

ajuda() {
  cat <<'AJUDA'
Uso: bash scripts/inventario.sh [opcoes] [caminho-do-repo]

Inventario somente leitura da integracao com PagSeguro / PagBank.
Nao altera arquivos, nao acessa a rede e nao imprime valor de segredo.

Argumentos:
  caminho-do-repo     Pasta a inspecionar. Padrao: diretorio atual.

Opcoes:
  -h, --help          Mostra esta ajuda e sai.

Variaveis de ambiente:
  INVENTARIO_MAX      Maximo de linhas impressas por categoria. Padrao: 200.
  INVENTARIO_SEM_RG   Com o valor 1, usa grep mesmo quando o rg esta instalado.

Codigos de saida:
  0   Inventario concluido, com ou sem ocorrencias.
  2   Erro de uso: opcao desconhecida, argumento a mais ou pasta inexistente.

Exemplos:
  bash scripts/inventario.sh .
  bash scripts/inventario.sh /caminho/do/repositorio > migracao/inventario.txt
  INVENTARIO_MAX=50 bash scripts/inventario.sh servicos/cobranca
AJUDA
}

RAIZ=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      ajuda
      exit 0
      ;;
    --)
      shift
      if [ "$#" -gt 0 ] && [ -z "$RAIZ" ]; then RAIZ="$1"; shift; fi
      if [ "$#" -gt 0 ]; then
        echo "erro: argumento a mais: $1" >&2
        echo "Use --help para ver o uso." >&2
        exit 2
      fi
      ;;
    -*)
      echo "erro: opcao desconhecida: $1" >&2
      echo "Use --help para ver o uso." >&2
      exit 2
      ;;
    *)
      if [ -n "$RAIZ" ]; then
        echo "erro: argumento a mais: $1" >&2
        echo "Use --help para ver o uso." >&2
        exit 2
      fi
      RAIZ="$1"
      shift
      ;;
  esac
done
[ -n "$RAIZ" ] || RAIZ="."
MAX="${INVENTARIO_MAX:-200}"

if [ ! -d "$RAIZ" ]; then
  echo "erro: diretorio nao encontrado: $RAIZ" >&2
  exit 2
fi
cd "$RAIZ" || exit 2

case "$MAX" in
  ''|*[!0-9]*) MAX=200 ;;
esac

TEM_RG=0
if [ "${INVENTARIO_SEM_RG:-0}" != "1" ] && command -v rg >/dev/null 2>&1; then
  TEM_RG=1
fi

# Pastas ignoradas em todas as buscas. A pasta da propria skill fica de fora
# para o inventario nao encontrar a si mesmo. A pasta migracao/ fica de fora
# porque guarda exportacoes com dados pessoais.
PASTAS_IGNORADAS=".git node_modules vendor dist build .next target venv .venv __pycache__ .gradle .idea .terraform coverage Pods migracao"
ARQUIVOS_IGNORADOS="*.lock package-lock.json pnpm-lock.yaml npm-shrinkwrap.json *.min.js *.map *.svg"

RG_EXCL=()
GREP_EXCL=()
FIND_PRUNE=()
for d in $PASTAS_IGNORADAS; do
  RG_EXCL=("${RG_EXCL[@]}" -g "!$d")
  GREP_EXCL=("${GREP_EXCL[@]}" "--exclude-dir=$d")
  FIND_PRUNE=("${FIND_PRUNE[@]}" -name "$d" -o)
done
RG_EXCL=("${RG_EXCL[@]}" -g '!migrar-*-para-chargefy')
GREP_EXCL=("${GREP_EXCL[@]}" '--exclude-dir=migrar-*-para-chargefy')
FIND_PRUNE=("${FIND_PRUNE[@]}" -name 'migrar-*-para-chargefy')
for a in $ARQUIVOS_IGNORADOS; do
  RG_EXCL=("${RG_EXCL[@]}" -g "!$a")
  GREP_EXCL=("${GREP_EXCL[@]}" "--exclude=$a")
done

# busca MODO PADRAO [glob ...]
#   MODO: i = ignora maiusculas e minusculas, s = diferencia
#   Imprime "arquivo:linha: trecho" so com o trecho que casou.
#   Com globs, restringe a busca a esses nomes de arquivo.
busca() {
  local modo="$1" padrao="$2"
  shift 2
  local caixa=""
  [ "$modo" = "i" ] && caixa="-i"
  if [ "$TEM_RG" = "1" ]; then
    local inc=()
    local g
    for g in "$@"; do inc=("${inc[@]}" -g "$g"); done
    rg --no-config --no-ignore --hidden --no-heading --no-messages --color never \
      -n -o $caixa -e "$padrao" ${inc[@]+"${inc[@]}"} "${RG_EXCL[@]}" . 2>/dev/null
  else
    local inc=()
    local g
    for g in "$@"; do inc=("${inc[@]}" "--include=$g"); done
    grep -rnoIE $caixa "${GREP_EXCL[@]}" ${inc[@]+"${inc[@]}"} -e "$padrao" . 2>/dev/null
  fi | sed -e 's|^\./||' -e 's|^\([^:]*:[0-9]*\):|\1: |' | sort -u | sort -s -t: -k1,1 -k2,2n
}

# arquivos_com PADRAO: lista arquivos que mencionam o padrao (sem diferenciar caixa).
arquivos_com() {
  if [ "$TEM_RG" = "1" ]; then
    rg --no-config --no-ignore --hidden --no-messages --color never -l -i -e "$1" "${RG_EXCL[@]}" . 2>/dev/null
  else
    grep -rlIiE "${GREP_EXCL[@]}" -e "$1" . 2>/dev/null
  fi | sed -e 's|^\./||' | sort -u
}

RESUMO=""
TOTAL=0

secao() {
  local titulo="$1" conteudo="$2" n=0
  if [ -n "$conteudo" ]; then
    n=$(printf '%s\n' "$conteudo" | wc -l | tr -d ' ')
  fi
  echo
  echo "== $titulo ($n) =="
  if [ "$n" -eq 0 ]; then
    echo "(nada encontrado)"
  else
    printf '%s\n' "$conteudo" | head -n "$MAX"
    if [ "$n" -gt "$MAX" ]; then
      echo "... mais $((n - MAX)) ocorrencias. Aumente INVENTARIO_MAX para ver todas."
    fi
  fi
  RESUMO="${RESUMO}$(printf '%-34s %s' "$titulo" "$n")
"
  TOTAL=$((TOTAL + n))
}

echo "Inventario PagSeguro / PagBank"
echo "Raiz: $(pwd)"
if [ "$TEM_RG" = "1" ]; then echo "Busca: rg"; else echo "Busca: grep -rnE"; fi
echo "Somente leitura. Valores de segredo nunca sao impressos."

# 1. Dependencias declaradas em manifestos.
DEPS=$(busca i '[A-Za-z0-9_./@-]*(pagseguro|pagbank|plugpag)[A-Za-z0-9_./-]*' \
  'package.json' 'requirements*.txt' 'pyproject.toml' 'Pipfile' 'setup.py' 'setup.cfg' \
  'composer.json' 'Gemfile' '*.gemspec' 'pom.xml' 'build.gradle' 'build.gradle.kts' \
  '*.csproj' 'packages.config' 'go.mod' 'pubspec.yaml' 'Podfile' 'Package.swift' 'mix.exs')
secao "Dependencias" "$DEPS"

# 2. Variaveis de ambiente. Fora de .env mostra so o nome. Em .env mascara o valor.
ENV_NOMES=$(busca s '(PAGSEGURO|PAGBANK|PAG_SEGURO|PLUGPAG)_[A-Z0-9_]+' | grep -vE '(^|/)\.env[^/:]*:|\.env:' )
ENV_ARQS=$(find . \( "${FIND_PRUNE[@]}" \) -prune -o -type f \( -name '.env' -o -name '.env.*' -o -name '*.env' \) -print 2>/dev/null | sort |
  while IFS= read -r f; do
    awk -v f="${f#./}" '{
      linha = $0
      sub(/^[ \t]*(export[ \t]+)?/, "", linha)
      if (linha ~ /^[A-Za-z_][A-Za-z0-9_]*[ \t]*=/) {
        nome = linha
        sub(/[ \t]*=.*/, "", nome)
        if (toupper(linha) ~ /PAGSEGURO|PAGBANK|PAG_SEGURO|PLUGPAG/) {
          print f ":" NR ": " nome "=**** (valor mascarado)"
        }
      }
    }' "$f" 2>/dev/null
  done)
ENV_TUDO=$(printf '%s\n%s\n' "$ENV_ARQS" "$ENV_NOMES" | grep -v '^$')
secao "Variaveis de ambiente" "$ENV_TUDO"

# 3. Credenciais fixas no codigo, em arquivos que mencionam a origem. So arquivo e linha.
PADRAO_SEGREDO="(token|app_?key|app_?id|client_secret|secret|senha|password)[\"' ]*(=>|[:=])[ ]*[\"'][A-Za-z0-9+/_.-]{20,}[\"']|[?&](token|appKey)=[A-Za-z0-9-]{20,}|Bearer [A-Za-z0-9._-]{30,}"
SEGREDOS=$(arquivos_com 'pagseguro|pagbank' | while IFS= read -r f; do
  [ -f "$f" ] || continue
  case "$f" in
    (.env|.env.*|*.env|*/.env|*/.env.*) continue ;;
  esac
  grep -nIiE -e "$PADRAO_SEGREDO" -- "$f" 2>/dev/null | cut -d: -f1 | while IFS= read -r n; do
    echo "$f:$n: possivel credencial fixa no codigo (valor omitido)"
  done
done)
secao "Credenciais fixas no codigo" "$SEGREDOS"

# 4. Hosts da API, atuais e legados.
HOSTS=$(busca i '(sandbox\.api|secure\.sandbox\.api|secure\.api|api)\.pagseguro\.com|(sandbox\.)?api\.assinaturas\.pagseguro\.com|ws\.(sandbox\.)?pagseguro\.uol\.com\.br|stc\.(sandbox\.)?pagseguro\.uol\.com\.br|connect\.(sandbox\.)?pagseguro\.uol\.com\.br|assets\.pagseguro\.com\.br|edi\.api\.pagbank\.com\.br|(sandbox\.)?pagseguro\.uol\.com\.br|pagamento\.pagbank\.com\.br|assinaturas\.(sandbox\.)?pagbank\.com\.br')
secao "Hosts da API" "$HOSTS"

# 5. Webhooks e notificacoes.
HOOKS=$(busca i 'notificationCode|notificationType|notificationURL|payment_notification_urls|notification_urls|x-authenticity-token|x-payload-signature|x-product-origin|x-product-id|notifications/preferences|transactions/notifications|pre-approvals/notifications')
secao "Webhooks e notificacoes" "$HOOKS"

# 6. IDs e prefixos da origem, em codigo, fixtures e migrations.
IDS=$(busca s '(ORDE|CHAR|QRCO|CUST|CARD|PLAN|SUBS|INVO|PAYM|CHEC|CBKS|ACCO|COUP|TOKE|PREF|NTF|3DS)_[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}')
COLUNAS=$(busca s '(pagseguro|pagbank|pag_seguro)_[a-z0-9_]*(id|code|codigo|token|reference|referencia|status)\b|(pagseguro|pagbank|pagSeguro|pagBank)[A-Z][A-Za-z]*(Id|Code|Token|Reference|Status)\b|\b(transaction_code|pre_?approval_code|notification_code|sender_hash|transactionCode|preApprovalCode|senderHash)\b')
IDS_TUDO=$(printf '%s\n%s\n' "$IDS" "$COLUNAS" | grep -v '^$')
secao "IDs e prefixos" "$IDS_TUDO"

# 7. Front-end: SDK JS atual e biblioteca legada.
FRONT=$(busca s 'checkout-sdk-js[A-Za-z0-9/._-]*|pagseguro\.min\.js|pagseguro\.directpayment\.js|PagSeguro\.(encryptCard|setUp|authenticate3DS)|PagSeguroDirectPayment(\.[A-Za-z]+)?|PagSeguroLightbox|createCardToken|onSenderHashReady|getSenderHash|encryptedCard')
secao "Front-end" "$FRONT"

# 8. Plugins de loja e modulos. Nomes de pasta e de arquivo, mais referencias no codigo.
PLUG_PASTAS=$(find . \( "${FIND_PRUNE[@]}" \) -prune -o \( -iname '*pagseguro*' -o -iname '*pagbank*' \) -print 2>/dev/null | sed -e 's|^\./||' -e 's|$|: nome de arquivo ou pasta|' | sort)
PLUG_REFS=$(busca i 'pagbank-for-woocommerce|pagbank/payment-magento|PagBank/PaymentMagento|PagBank_PaymentMagento|pagseguro-modulo-prestashop|split-webkul-magento|split-magento|wp-content/plugins/[A-Za-z0-9_-]*(pagseguro|pagbank)[A-Za-z0-9_-]*|woocommerce[A-Za-z0-9_-]*(pagseguro|pagbank)[A-Za-z0-9_-]*')
PLUG_TUDO=$(printf '%s\n%s\n' "$PLUG_PASTAS" "$PLUG_REFS" | grep -v '^$')
secao "Plugins e modulos" "$PLUG_TUDO"

# 9. Indicios da geracao de API. Legado (XML, v2 e v3) e atual (REST JSON).
LEGADO=$(busca i '/v[23]/transactions[A-Za-z0-9/_-]*|/v2/checkout[A-Za-z0-9/_-]*|/v2/sessions|/pre-approvals[A-Za-z0-9/_-]*|paymentMode=default|creditCardToken|installmentQuantity|noInterestInstallmentQuantity|vnd\.pagseguro\.com\.br[A-Za-z0-9.+;=-]*|[?&]appID=|[?&]email=[^&"'"'"' ]*&token=')
LEGADO=$(printf '%s\n' "$LEGADO" | sed -e 's|\([?&]email=\)[^&]*\(&token=\)|\1****\2|' | grep -v '^$' | sort -u)
secao "Geracao legada (v2 e v3)" "$LEGADO"

ATUAL=$(busca s 'qr_codes|x-idempotency-key|reference_id|payment_methods_configs|recurrence_plan|next_invoice_at|best_invoice_date|billing_info|/oauth2/(authorize|token|refresh|revoke)|/public-keys|/charges/fees/calculate|/tokens/cards|/checkouts\b|/charges/[A-Za-z0-9_{}$.-]*/(cancel|capture)')
secao "Geracao atual (REST JSON)" "$ATUAL"

# 10. Varredura geral: todo arquivo que cita a origem, com a contagem de linhas.
# Pega chamadas a classes do proprio projeto, textos de e-mail, tarefas
# agendadas e testes que nenhum padrao acima reconhece. So nome e contagem.
MENCOES=$(arquivos_com 'pagseguro|pagbank|plugpag|pag_seguro' | while IFS= read -r f; do
  [ -f "$f" ] || continue
  n=$(grep -ciIE -e 'pagseguro|pagbank|plugpag|pag_seguro' -- "$f" 2>/dev/null)
  case "$n" in
    (''|*[!0-9]*) n="?" ;;
  esac
  echo "$f: mencoes em $n linha(s)"
done)
secao "Arquivos que citam a origem" "$MENCOES"

echo
echo "== Resumo =="
printf '%s' "$RESUMO"
printf '%-34s %s\n' "Total" "$TOTAL"
echo
if [ "$TOTAL" -eq 0 ]; then
  echo "Nada encontrado. A integracao pode estar em um plugin de loja fora do"
  echo "repositorio, em outro servico, em uma ferramenta low-code ou em outra conta."
  echo "Pergunte ao usuario antes de concluir que nao ha integracao."
else
  echo "Proximo passo: classifique cada ocorrencia por geracao de API e por perfil"
  echo "de projeto antes de mapear para a Chargefy."
fi
exit 0
