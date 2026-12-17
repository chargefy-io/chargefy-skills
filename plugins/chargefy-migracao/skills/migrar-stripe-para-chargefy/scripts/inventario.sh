#!/usr/bin/env bash
# inventario.sh: localiza a integração com a Stripe num repositório.
#
# USO
#   bash scripts/inventario.sh [opções] [caminho-do-repo]
#
#   caminho-do-repo   Pasta a analisar. Padrão: diretório atual.
#
# OPÇÕES
#   -h, --help        Mostra esta ajuda e sai.
#   --max N           Máximo de linhas impressas por categoria. Padrão: 40.
#                     Use 0 para não limitar. A contagem do resumo é sempre a real.
#
# VARIÁVEL DE AMBIENTE
#   MAX_LINHAS        Mesmo efeito de --max. A opção --max tem prioridade.
#
# CÓDIGOS DE SAÍDA
#   0   Execução concluída, com ou sem ocorrências. Leia o resumo para saber.
#   2   Erro de uso: opção desconhecida, valor inválido ou diretório inexistente.
#
# GARANTIAS
#   Somente leitura: não altera arquivos, não cria arquivos e não acessa a rede.
#   Nunca imprime valor de segredo. Em arquivos .env mostra só o nome da variável.
#   Nas demais linhas, chaves e segredos saem mascarados.
#   Compatível com bash 3.2 (macOS) e Linux. Usa rg se existir, senão grep.
#
# EXEMPLOS
#   bash scripts/inventario.sh
#   bash scripts/inventario.sh ~/projetos/minha-loja
#   bash scripts/inventario.sh --max 0 . > /tmp/inventario-stripe.txt

set -u
LC_ALL=C
export LC_ALL

ajuda() {
  # Imprime o cabeçalho deste arquivo, sem a linha do interpretador.
  sed -n '2,/^$/p' "$0" | sed -e 's/^# \{0,1\}//'
}

RAIZ="."
MAX_LINHAS="${MAX_LINHAS:-40}"

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) ajuda; exit 0 ;;
    --max)
      if [ $# -lt 2 ]; then echo "Erro: --max pede um número." >&2; exit 2; fi
      MAX_LINHAS="$2"; shift 2 ;;
    --max=*) MAX_LINHAS="${1#--max=}"; shift ;;
    --) shift; if [ $# -gt 0 ]; then RAIZ="$1"; shift; fi ;;
    -*) echo "Erro: opção desconhecida: $1" >&2; echo "Rode com --help para ver o uso." >&2; exit 2 ;;
    *) RAIZ="$1"; shift ;;
  esac
done

case "$MAX_LINHAS" in
  ''|*[!0-9]*) echo "Erro: o limite de linhas precisa ser um número inteiro: $MAX_LINHAS" >&2; exit 2 ;;
esac

if [ ! -d "$RAIZ" ]; then
  echo "Erro: diretório não encontrado: $RAIZ" >&2
  echo "Rode com --help para ver o uso." >&2
  exit 2
fi
cd "$RAIZ" || exit 2

# Pastas e arquivos ignorados: dependências baixadas, saídas de build, binários e lockfiles.
PASTAS_IGNORADAS=".git node_modules vendor dist build .next target venv .venv __pycache__ .turbo .cache coverage Pods .gradle .idea"
ARQUIVOS_IGNORADOS="*.lock package-lock.json pnpm-lock.yaml npm-shrinkwrap.json go.sum *.min.js *.min.css *.map *.png *.jpg *.jpeg *.gif *.webp *.ico *.pdf *.zip *.gz *.tar *.jar *.war *.class *.so *.dylib *.dll *.exe *.woff *.woff2 *.ttf *.eot *.mp4 *.mov *.sqlite *.db"

# Um arquivo entra no inventário se citar a Stripe ou contiver um prefixo de chave da Stripe.
PADRAO_BASE='stripe|(sk|rk|pk)_(test|live)_[A-Za-z0-9]|whsec_[A-Za-z0-9]'

listar_arquivos() {
  if command -v rg >/dev/null 2>&1; then
    set -- rg --files-with-matches --ignore-case --hidden --no-ignore --no-messages -e "$PADRAO_BASE"
    for p in $PASTAS_IGNORADAS; do set -- "$@" --glob "!**/$p/**"; done
    for a in $ARQUIVOS_IGNORADOS; do set -- "$@" --glob "!$a"; done
    "$@" . 2>/dev/null
  else
    set -- grep -rIlE --ignore-case
    for p in $PASTAS_IGNORADAS; do set -- "$@" "--exclude-dir=$p"; done
    for a in $ARQUIVOS_IGNORADOS; do set -- "$@" "--exclude=$a"; done
    "$@" -e "$PADRAO_BASE" . 2>/dev/null
  fi
}

if command -v rg >/dev/null 2>&1; then FERRAMENTA="rg"; else FERRAMENTA="grep"; fi

TODOS="$(listar_arquivos | sed 's|^\./||' | sort -u)"

# Arquivos de ambiente recebem tratamento próprio: só o nome da variável aparece.
PADRAO_ENV='(^|/)(\.env[^/]*|[^/]*\.env|\.envrc)$'
ARQ_ENV="$(printf '%s\n' "$TODOS" | grep -E "$PADRAO_ENV" || true)"
ARQ_COD="$(printf '%s\n' "$TODOS" | grep -vE "$PADRAO_ENV" || true)"

Q="[\"']"
NQ="[^\"']"
SEG='([Ss][Ee][Cc][Rr][Ee][Tt]|[Tt][Oo][Kk][Ee][Nn]|[Pp][Aa][Ss][Ss][Ww]|[Kk][Ee][Yy])'

# Mascara segredos em qualquer linha antes de imprimir.
mascarar() {
  sed -E \
    -e "s/(${SEG}[A-Za-z0-9_]*${Q}?[[:space:]]*[:=]>?[[:space:]]*${Q})((sk|rk|pk|ch)_(test|live)_|whsec_)?${NQ}{6,}/\1\3<mascarado>/g" \
    -e "s/^([^:]*\.(ya?ml|toml|ini|properties|tfvars|conf|cfg):[0-9]+:[^:=]*${SEG}[^:=]*[:=][[:space:]]*).+$/\1<mascarado>/" \
    -e "s/((sk|rk|pk)_(test|live)_)[A-Za-z0-9]{4,}/\1<mascarado>/g" \
    -e "s/(whsec_)[A-Za-z0-9+\/=_-]{4,}/\1<mascarado>/g" \
    -e "s/(ch_(test|live)_)[A-Za-z0-9]{4,}/\1<mascarado>/g" \
  | cut -c1-220
}

# buscar <regex> [i]: procura nos arquivos de código já selecionados. "i" ignora maiúsculas.
buscar() {
  [ -n "$ARQ_COD" ] || return 0
  if [ "${2:-}" = "i" ]; then
    printf '%s\n' "$ARQ_COD" | tr '\n' '\0' | xargs -0 grep -nEHI --ignore-case -e "$1" 2>/dev/null
  else
    printf '%s\n' "$ARQ_COD" | tr '\n' '\0' | xargs -0 grep -nEHI -e "$1" 2>/dev/null
  fi
}

# no_caminho <regex>: mantém só as linhas cujo caminho do arquivo casa com o regex.
# O caminho é comparado em minúsculas, então o regex também fica em minúsculas.
no_caminho() { FILTRO="$1" awk -F: 'tolower($1) ~ ENVIRON["FILTRO"]'; }

RESUMO=""
TOTAL_GERAL=0

# mostrar <título> <linhas>: imprime a categoria e registra a contagem.
mostrar() {
  titulo="$1"
  linhas="$2"
  if [ -z "$linhas" ]; then total=0; else total="$(printf '%s\n' "$linhas" | wc -l | tr -d ' ')"; fi
  printf '\n## %s (%s)\n' "$titulo" "$total"
  if [ "$total" -eq 0 ]; then
    echo "  nada encontrado"
  elif [ "$MAX_LINHAS" -gt 0 ] && [ "$total" -gt "$MAX_LINHAS" ]; then
    printf '%s\n' "$linhas" | head -n "$MAX_LINHAS" | sed 's/^/  /'
    echo "  ... mais $((total - MAX_LINHAS)) linhas. Rode com --max 0 para ver tudo."
  else
    printf '%s\n' "$linhas" | sed 's/^/  /'
  fi
  RESUMO="${RESUMO}- ${titulo}: ${total}
"
  TOTAL_GERAL=$((TOTAL_GERAL + total))
}

echo "# Inventário da integração com a Stripe"
echo "Raiz analisada: $(pwd)"
echo "Ferramenta de busca: $FERRAMENTA"
echo "Somente leitura. Valores de segredo aparecem mascarados."

if [ -z "$TODOS" ]; then
  echo
  echo "Nenhum arquivo cita a Stripe nem contém prefixo de chave da Stripe."
  echo "Isso não prova que o projeto não usa a Stripe. Antes de concluir, verifique:"
  echo "  - se a cobrança mora em outro repositório ou serviço (monorepo, microsserviço, função serverless);"
  echo "  - se a integração é um plugin de loja ou ERP instalado fora do repositório;"
  echo "  - se um intermediário (plataforma de assinaturas, low-code, automação) chama a Stripe pelo projeto;"
  echo "  - se as dependências estão numa pasta ignorada por este script (vendor, node_modules)."
  echo
  echo "## Resumo"
  echo "Total de ocorrências: 0"
  exit 0
fi

# 1. Dependências declaradas em manifestos.
MANIFESTOS='(^|/)(package\.json|requirements[^/]*\.txt|pyproject\.toml|pipfile|setup\.(py|cfg)|composer\.json|gemfile|[^/]*\.gemspec|pom\.xml|build\.gradle(\.kts)?|libs\.versions\.toml|[^/]*\.csproj|[^/]*\.fsproj|packages\.config|directory\.packages\.props|go\.mod|podfile|package\.swift|pubspec\.yaml|cargo\.toml|mix\.exs|deno\.jsonc?)$'
mostrar "Dependências" "$(buscar 'stripe' i | no_caminho "$MANIFESTOS" | mascarar | sort -u)"

# 2. Uso do SDK no servidor.
mostrar "Uso do SDK no código" "$(buscar "require\(${Q}stripe${Q}\)|from ${Q}stripe${Q}|import stripe|from stripe|import Stripe|\\\\Stripe\\\\|Stripe::|com\.stripe\.|using Stripe|stripe-go|new Stripe\(|StripeClient|stripe\.api_key|Stripe\.apiKey|Stripe\.api_key|StripeConfiguration" | mascarar | sort -u)"

# 3. Versão da API fixada (define o formato dos objetos exportados e dos eventos).
mostrar "Versão da API da Stripe" "$(buscar 'Stripe-Version|apiVersion|api_version|ApiVersion|stripe_version' | mascarar | sort -u)"

# 4. Variáveis de ambiente.
env_nomes=""
if [ -n "$ARQ_ENV" ]; then
  env_nomes="$(printf '%s\n' "$ARQ_ENV" | tr '\n' '\0' | xargs -0 grep -nEHI --ignore-case -e "$PADRAO_BASE" 2>/dev/null \
    | sed -E -e 's/^([^:]*:[0-9]+:)[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=.*$/\1 \3=<mascarado> (arquivo de ambiente)/' \
             -e '/<mascarado> \(arquivo de ambiente\)$/!s/^([^:]*:[0-9]+:).*$/\1 <linha omitida> (arquivo de ambiente)/')"
fi
env_refs="$(buscar '[A-Za-z0-9_]*STRIPE_[A-Z0-9_]+' | mascarar | sort -u)"
if [ -n "$env_nomes" ] && [ -n "$env_refs" ]; then
  env_tudo="$(printf '%s\n%s\n' "$env_nomes" "$env_refs")"
else
  env_tudo="${env_nomes}${env_refs}"
fi
mostrar "Variáveis de ambiente" "$env_tudo"

# 5. Chaves escritas direto no código (deveriam estar em variável de ambiente).
mostrar "Chaves no código (valor mascarado)" "$(buscar '(sk|rk)_(test|live)_[A-Za-z0-9]{8,}|whsec_[A-Za-z0-9]{8,}' | mascarar | sort -u)"

# 6. Hosts da API e de páginas hospedadas.
mostrar "Hosts da API" "$(buscar '[a-z0-9-]+\.stripe\.(com|network)' i | mascarar | sort -u)"

# 7. Webhooks: verificação de assinatura e nomes de evento.
EVENTOS="${Q}(payment_intent|setup_intent|charge|invoice|invoice_payment|invoiceitem|customer|checkout\.session|payment_method|payment_link|payout|price|product|refund|subscription_schedule|account|application_fee|transfer|capability|mandate|coupon|promotion_code|billing\.meter|balance|radar)\.[a-z_]+(\.[a-z_]+)*${Q}"
mostrar "Webhooks" "$(buscar "stripe-signature|HTTP_STRIPE_SIGNATURE|construct_?event|parse_?event_?notification|whsec_|${EVENTOS}" i | mascarar | sort -u)"

# 8. IDs e prefixos: colunas, campos e literais com ID da Stripe.
PREFIXOS='(cus|sub|si|pi|seti|pm|card|src|price|plan|prod|in|ii|ch|py|re|du|dp|po|txn|tr|fee|acct|evt|cs_test|cs_live|plink|promo|ba|mtr|we|sub_sched|tok)'
mostrar "IDs e prefixos" "$(buscar "stripe_[a-z_]*id|stripe[A-Z][A-Za-z]*Id|StripeId|stripe_id|${Q}${PREFIXOS}_[A-Za-z0-9]{8,}${Q}|[Ss]tarts?[Ww]ith\(${Q}${PREFIXOS}_|LIKE ${Q}${PREFIXOS}_" | mascarar | sort -u)"

# 9. Banco de dados e migrations.
mostrar "Banco de dados e migrations" "$(buscar 'stripe' i | no_caminho 'migrat|schema|\.sql$|\.prisma$|(^|/)models?/|(^|/)entit|\.hbm\.xml$|alembic|liquibase|flyway' | mascarar | sort -u)"

# 10. Front-end e mobile.
mostrar "Front-end e mobile" "$(buscar "@stripe/stripe-js|@stripe/react-stripe-js|@stripe/stripe-react-native|js\.stripe\.com|loadStripe|Stripe\(${Q}pk_|PaymentElement|CardElement|useStripe|useElements|confirmPayment|confirmCardPayment|confirmCardSetup|confirmSetup|confirmPixPayment|confirmBoletoPayment|createPaymentMethod|createToken|initCheckout|StripeProvider|PaymentSheet|StripePaymentSheet|STPAPIClient|PaymentConfiguration\.init|flutter_stripe" | mascarar | sort -u)"

# 11. Connect (plataforma ou marketplace).
mostrar "Connect" "$(buscar "Stripe-Account|stripeAccount|stripe_account|application_fee_amount|application_fee_percent|transfer_data|transfer_group|on_behalf_of|${Q}acct_|accountLinks|account_links|AccountLink|\.transfers\.|/v1/transfers" | mascarar | sort -u)"

# 12. Jobs agendados e filas.
mostrar "Jobs agendados e filas" "$(buscar 'stripe' i | no_caminho 'cron|(^|/)jobs?/|worker|schedul|queue|(^|/)tasks?/|sidekiq|celery|consumer' | mascarar | sort -u)"

# 13. Infraestrutura e CI.
mostrar "Infraestrutura e CI" "$(buscar 'stripe' i | no_caminho '\.tf$|\.tfvars|helm|(^|/)charts/|k8s|kubernetes|\.github/|\.gitlab-ci|\.circleci|bitbucket-pipelines|docker-compose|dockerfile|serverless\.ya?ml|values[^/]*\.ya?ml|(^|/)deploy|(^|/)infra|jenkinsfile' | mascarar | sort -u)"

# 14. Plugins de loja, ERP e bibliotecas de terceiros.
plug_dirs="$(printf '%s\n' "$TODOS" | grep -iE '(^|/)(wp-content/plugins|app/code|modules|extensions|addons|plugins)/[^/]+/' | sed -E 's#^(.*(wp-content/plugins|app/code|modules|extensions|addons|plugins)/[^/]+)/.*$#\1/ (pasta de plugin ou módulo que cita a Stripe)#' | sort -u || true)"
plug_libs="$(buscar 'cashier|dj-?stripe|pay-rails|ngx-stripe|vue-stripe|svelte-stripe|stripity|async-stripe|capacitor-community/stripe|active_?merchant|woocommerce|magento|prestashop|shopware|spree' i | no_caminho "$MANIFESTOS" | mascarar | sort -u)"
if [ -n "$plug_dirs" ] && [ -n "$plug_libs" ]; then
  plug_tudo="$(printf '%s\n%s\n' "$plug_dirs" "$plug_libs")"
else
  plug_tudo="${plug_dirs}${plug_libs}"
fi
mostrar "Plugins e bibliotecas de terceiros" "$plug_tudo"

# 15. Testes e fixtures: só a lista de arquivos, porque também precisam ser reescritos.
mostrar "Testes e fixtures (arquivos)" "$(printf '%s\n' "$ARQ_COD" | grep -iE 'test|spec|fixture|mock|cassette|__snapshots__|stub' || true)"

echo
echo "## Resumo"
printf '%s' "$RESUMO"
echo "- Arquivos que citam a Stripe: $(printf '%s\n' "$TODOS" | wc -l | tr -d ' ')"
echo "- Total de ocorrências: $TOTAL_GERAL"
echo
echo "Uma mesma linha pode aparecer em mais de uma categoria."
echo "Zero numa categoria não prova ausência: confirme com o usuário onde a cobrança acontece."
exit 0
