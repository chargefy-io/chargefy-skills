#!/usr/bin/env bash
# inventario.sh
#
# Lista onde um repositório fala com a Vindi (Vindi Recorrência e Vindi
# Pagamentos, antiga Yapay). É o ponto de partida da fase 1 da skill
# migrar-vindi-para-chargefy.
#
# Uso:
#   bash scripts/inventario.sh [opções] [caminho-do-repo]
#
#   caminho-do-repo   Pasta a examinar. Padrão: o diretório atual.
#
# Opções:
#   -h, --help        Mostra esta ajuda e sai.
#   --max N           Máximo de linhas mostradas por categoria. Padrão: 200.
#   --sem-rg          Usa grep mesmo com rg (ripgrep) instalado.
#
# Variáveis de ambiente (as opções têm prioridade):
#   INVENTARIO_MAX=200     o mesmo que --max
#   INVENTARIO_SEM_RG=1    o mesmo que --sem-rg
#
# Códigos de saída:
#   0   Inventário concluído, com ou sem achados. O total está no resumo.
#   1   Opção desconhecida ou valor inválido.
#   2   Diretório não encontrado.
#
# Garantias:
#   - Somente leitura: não cria, não altera e não apaga nenhum arquivo.
#   - Não acessa a rede.
#   - Nunca imprime valor de segredo: em arquivos de ambiente e em linhas que
#     parecem atribuir chave, token ou senha, mostra só o nome da variável, com
#     o valor mascarado.
#
# Compatível com bash 3.2 (macOS) e Linux. Usa rg (ripgrep) se existir; senão,
# grep -rnE.
#
# Saída: sete categorias (Dependências, Variáveis de ambiente, Hosts da API,
# Webhooks, IDs e prefixos, Front-end, Plugins), cada uma com linhas no formato
# arquivo:linha: trecho, e um resumo com a contagem por categoria.

ajuda() {
  cat <<'AJUDA'
Uso: bash scripts/inventario.sh [opções] [caminho-do-repo]

Lista onde um repositório fala com a Vindi. Somente leitura, sem rede.
Valores de segredo aparecem mascarados.

Argumento:
  caminho-do-repo   Pasta a examinar. Padrão: o diretório atual.

Opções:
  -h, --help        Mostra esta ajuda e sai.
  --max N           Máximo de linhas mostradas por categoria. Padrão: 200.
  --sem-rg          Usa grep mesmo com rg (ripgrep) instalado.

Variáveis de ambiente:
  INVENTARIO_MAX=200     o mesmo que --max
  INVENTARIO_SEM_RG=1    o mesmo que --sem-rg

Códigos de saída:
  0   Inventário concluído, com ou sem achados.
  1   Opção desconhecida ou valor inválido.
  2   Diretório não encontrado.

Categorias da saída: Dependências, Variáveis de ambiente, Hosts da API,
Webhooks, IDs e prefixos, Front-end, Plugins. Cada linha tem o formato
arquivo:linha: trecho. O resumo no fim traz a contagem por categoria.

Exemplos:
  bash scripts/inventario.sh
  bash scripts/inventario.sh ../minha-api
  bash scripts/inventario.sh --max 50 --sem-rg /caminho/do/projeto
AJUDA
}

ROOT=""
MAX="${INVENTARIO_MAX:-200}"
SEM_RG="${INVENTARIO_SEM_RG:-0}"

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      ajuda
      exit 0
      ;;
    --max)
      if [ $# -lt 2 ]; then
        echo "erro: --max pede um número" >&2
        exit 1
      fi
      MAX="$2"
      case "$MAX" in
        ''|*[!0-9]*)
          echo "erro: valor inválido para --max: $MAX" >&2
          exit 1
          ;;
      esac
      shift 2
      ;;
    --sem-rg)
      SEM_RG=1
      shift
      ;;
    --)
      shift
      if [ $# -gt 0 ]; then ROOT="$1"; shift; fi
      ;;
    -*)
      echo "erro: opção desconhecida: $1" >&2
      echo "use --help para ver as opções" >&2
      exit 1
      ;;
    *)
      if [ -n "$ROOT" ]; then
        echo "erro: só um caminho é aceito (recebido: $ROOT e $1)" >&2
        exit 1
      fi
      ROOT="$1"
      shift
      ;;
  esac
done

if [ -z "$ROOT" ]; then ROOT="."; fi

if [ ! -d "$ROOT" ]; then
  echo "erro: diretório não encontrado: $ROOT" >&2
  echo "uso: bash scripts/inventario.sh [opções] [caminho-do-repo]" >&2
  exit 2
fi

# Remove a barra final para montar caminhos relativos na saída.
case "$ROOT" in
  /) ;;
  */) ROOT="${ROOT%/}" ;;
esac

case "$MAX" in
  ''|*[!0-9]*) MAX=200 ;;
esac

HAS_RG=0
if [ "$SEM_RG" != "1" ] && command -v rg >/dev/null 2>&1; then
  HAS_RG=1
fi

# Pastas ignoradas: dependências instaladas, saídas de build e pastas de
# skills de agentes (para a skill não encontrar a si mesma).
EXCLUDE_DIRS=".git node_modules vendor dist build .next target venv .venv __pycache__ .claude .agents .codex"
EXCLUDE_FILES="*.min.js *.min.css *.map *.png *.jpg *.jpeg *.gif *.webp *.ico *.pdf *.zip *.gz *.tar *.jar *.war *.class *.so *.dylib *.dll *.exe *.woff *.woff2 *.ttf *.eot *.mp4 *.mov *.lock"

RESUMO=""
TOTAL=0

# ---------------------------------------------------------------------------
# buscar <regex> <sensível a maiúsculas: 0|1> [glob de inclusão ...]
# Imprime linhas cruas no formato arquivo:linha:conteúdo.
# Roda em subshell com "set -f" para os curingas chegarem literais ao rg/grep.
# ---------------------------------------------------------------------------
buscar() {
  pattern="$1"
  case_sensitive="$2"
  shift 2
  (
    set -f
    ARGS=""
    if [ "$HAS_RG" -eq 1 ]; then
      ARGS="--no-ignore --hidden --no-heading --line-number --with-filename --no-messages --max-columns 400 --max-columns-preview"
      if [ "$case_sensitive" = "1" ]; then ARGS="$ARGS -s"; else ARGS="$ARGS -i"; fi
      for g in "$@"; do ARGS="$ARGS --glob=$g"; done
      for d in $EXCLUDE_DIRS; do ARGS="$ARGS --glob=!**/$d/**"; done
      ARGS="$ARGS --glob=!**/migrar-*-para-chargefy/**"
      for f in $EXCLUDE_FILES; do ARGS="$ARGS --glob=!$f"; done
      # shellcheck disable=SC2086
      rg $ARGS -e "$pattern" "$ROOT" 2>/dev/null
    else
      # -I ignora binários; -s cala erros de leitura.
      ARGS="-rnEIs"
      if [ "$case_sensitive" != "1" ]; then ARGS="$ARGS -i"; fi
      for g in "$@"; do ARGS="$ARGS --include=$g"; done
      for d in $EXCLUDE_DIRS; do ARGS="$ARGS --exclude-dir=$d"; done
      ARGS="$ARGS --exclude-dir=migrar-*-para-chargefy"
      for f in $EXCLUDE_FILES; do ARGS="$ARGS --exclude=$f"; done
      # shellcheck disable=SC2086
      grep $ARGS -e "$pattern" "$ROOT" 2>/dev/null
    fi
  )
}

# ---------------------------------------------------------------------------
# mascarar <modo>: lê arquivo:linha:conteúdo e devolve linhas seguras.
#   modo "nomes"  : mascara todas as linhas (categoria de variáveis).
#   modo "normal" : mascara arquivos de ambiente, linhas que atribuem
#                   credencial, credencial em URL e argumento de usuário do
#                   curl. Nas demais linhas, troca por ******** todo trecho
#                   longo de letras e números que possa ser um segredo.
# Uma linha mascarada vira "NOME = ********", mais os nomes de variáveis da
# origem citados nela. Valores nunca são impressos.
# ---------------------------------------------------------------------------
mascarar() {
  awk -v modo="$1" -v root="$ROOT" '
  # Conta os dígitos de um texto.
  function digitos(t,    c) {
    c = t
    return gsub(/[0-9]/, "", c)
  }
  # Troca por ******** os trechos com 16 ou mais caracteres que misturam
  # letras e números. Nomes que citam a origem ficam visíveis.
  function sem_segredo(t,    saida, antes, pedaco) {
    saida = ""
    while (match(t, /[A-Za-z0-9_+=-]+/)) {
      antes = substr(t, 1, RSTART - 1)
      pedaco = substr(t, RSTART, RLENGTH)
      t = substr(t, RSTART + RLENGTH)
      if (length(pedaco) >= 16 && pedaco ~ /[0-9]/ && pedaco ~ /[A-Za-z]/ && tolower(pedaco) !~ /(vindi|yapay)/) pedaco = "********"
      saida = saida antes pedaco
    }
    return saida t
  }
  {
    i = index($0, ":")
    if (i == 0) next
    file = substr($0, 1, i - 1)
    rest = substr($0, i + 1)
    j = index(rest, ":")
    if (j == 0) next
    line = substr(rest, 1, j - 1)
    content = substr(rest, j + 1)

    if (root != "." && index(file, root "/") == 1) file = substr(file, length(root) + 2)
    sub(/^\.\//, "", file)

    base = file
    sub(/.*\//, "", base)
    lc = tolower(content)

    sensivel = 0
    if (modo == "nomes") sensivel = 1
    if (base ~ /^\.env/ || base ~ /\.env$/ || base ~ /\.env\./) sensivel = 1
    if (lc ~ /(key|token|secret|senha|password|passwd|credential|authorization|private|chave)/ && content ~ /[=:]/) sensivel = 1
    if (lc ~ /(basic|bearer) +[a-z0-9+\/=_-][a-z0-9+\/=_-][a-z0-9+\/=_-][a-z0-9+\/=_-][a-z0-9+\/=_-][a-z0-9+\/=_-][a-z0-9+\/=_-][a-z0-9+\/=_-]/) sensivel = 1
    # Credencial dentro de URL (esquema://usuario:senha@host).
    if (content ~ /:\/\/[^\/ "\047@]+@/) sensivel = 1
    # Argumento de usuário do curl.
    if (content ~ /(^|[ \t])(-u|--user)[ \t=]/) sensivel = 1

    if (sensivel) {
      # Nomes de variáveis da origem citados na linha (nunca valores): só
      # entram nomes com sublinhado ou em camelCase e com no máximo 2 dígitos.
      citados = ""
      tmp = content
      while (match(tmp, /[A-Za-z0-9_]*(VINDI|YAPAY|Vindi|Yapay|vindi|yapay)[A-Za-z0-9_]*/)) {
        nome = substr(tmp, RSTART, RLENGTH)
        tmp = substr(tmp, RSTART + RLENGTH)
        if (nome !~ /_/ && nome !~ /[a-z][A-Z]/) continue
        if (digitos(nome) > 2) continue
        if (nome ~ /_/ && nome != toupper(nome) && nome != tolower(nome)) continue
        if (index(citados, nome) == 0) citados = citados (citados == "" ? "" : ", ") nome
      }
      nomevar = ""
      if (match(content, /[A-Za-z_][A-Za-z0-9_.-]*[ \t"\047]*[=:]/)) {
        nomevar = substr(content, RSTART, RLENGTH)
        depois = substr(content, RSTART + RLENGTH, 2)
        sub(/[ \t"\047]*[=:]$/, "", nomevar)
        # "https:" e "http:" são esquemas de URL, não nomes de variável.
        if (depois == "//") nomevar = ""
        if (digitos(nomevar) > 2 || length(nomevar) > 60) nomevar = ""
      }
      if (nomevar != "") {
        content = nomevar " = ******** (valor mascarado)"
      } else {
        content = "(conteúdo omitido: a linha pode conter segredo)"
      }
      if (citados != "" && citados != nomevar) content = content " [cita: " citados "]"
    } else {
      gsub(/^[ \t]+/, "", content)
      gsub(/[ \t]+/, " ", content)
      content = sem_segredo(content)
      if (length(content) > 160) content = substr(content, 1, 160) "..."
    }
    print file ":" line ": " content
  }'
}

# ---------------------------------------------------------------------------
# secao <título> <dica> <linhas já mascaradas>
# ---------------------------------------------------------------------------
secao() {
  titulo="$1"
  dica="$2"
  linhas="$3"
  if [ -z "$linhas" ]; then
    n=0
  else
    linhas="$(printf '%s\n' "$linhas" | sort -u)"
    n="$(printf '%s\n' "$linhas" | wc -l | tr -d ' ')"
  fi
  echo
  echo "== $titulo ($n) =="
  echo "   $dica"
  if [ "$n" -gt 0 ]; then
    printf '%s\n' "$linhas" | head -n "$MAX" | sed 's/^/  /'
    if [ "$n" -gt "$MAX" ]; then
      echo "  ... mais $((n - MAX)) linhas (use --max para ver todas)"
    fi
  else
    echo "  (nada encontrado)"
  fi
  RESUMO="$RESUMO
  $titulo: $n"
  TOTAL=$((TOTAL + n))
}

echo "Inventário da integração com a Vindi"
echo "Repositório: $ROOT"
if [ "$HAS_RG" -eq 1 ]; then echo "Busca: rg"; else echo "Busca: grep -rnE"; fi
echo "Somente leitura. Valores de segredo aparecem mascarados."

# 1. Dependências ------------------------------------------------------------
OUT="$(buscar 'vindi|yapay' 0 \
  'package.json' 'composer.json' 'Gemfile' '*.gemspec' 'requirements*.txt' \
  'pyproject.toml' 'Pipfile' 'setup.py' 'setup.cfg' 'pom.xml' 'build.gradle' \
  'build.gradle.kts' '*.csproj' 'packages.config' 'go.mod' 'pubspec.yaml' \
  'Podfile' 'Package.swift' 'mix.exs' | mascarar normal)"
secao "Dependências" \
  "Pacotes da origem em manifestos (package.json, composer.json, Gemfile, requirements, pom, gradle, csproj, go.mod)." \
  "$OUT"

# 2. Variáveis de ambiente ---------------------------------------------------
OUT="$({
  buscar '(VINDI|YAPAY)_[A-Z0-9_]+' 1
  buscar 'vindi|yapay' 0 '.env' '.env.*' '*.env' '*.env.*'
} | mascarar nomes)"
secao "Variáveis de ambiente" \
  "Variáveis VINDI_* no código e linhas de arquivos .env que citam a origem. Valores nunca são mostrados." \
  "$OUT"

# 3. Hosts da API ------------------------------------------------------------
OUT="$(buscar '[a-z0-9.-]*vindi\.com\.br|[a-z0-9.-]*yapay\.com\.br|api/v1/(payment_profiles|product_items|plan_items|bill_items|bills|charges|periods|usages|import_batches|export_batches|payment_methods|public/payment_profiles)' 0 | mascarar normal)"
secao "Hosts da API" \
  "Chamadas a app.vindi.com.br, sandbox-app.vindi.com.br e caminhos /api/v1 típicos da Vindi." \
  "$OUT"

# 4. Webhooks ----------------------------------------------------------------
OUT="$(buscar 'subscription_(created|canceled|reactivated)|charge_(created|refunded|canceled|rejected)|bill_(created|paid|canceled|seen)|period_created|issue_created|payment_profile_(created|renewed)|message_seen|invoice_issued|Vindi-Hookshot|WebhookHandler' 0 | mascarar normal)"
secao "Webhooks" \
  "Nomes de eventos da Vindi, o User-Agent Vindi-Hookshot e handlers de webhook." \
  "$OUT"

# 5. IDs e prefixos ----------------------------------------------------------
OUT="$(buscar 'vindi_?[a-z_]*id|vindi[a-z]*Id|gateway_token|payment_profile|payment_method_code|billing_trigger_(type|day)|registry_code|pricing_schema|product_items|plan_items' 0 | mascarar normal)"
secao "IDs e prefixos" \
  "Colunas, campos e migrations que guardam IDs inteiros da Vindi (sem prefixo) ou campos próprios do modelo dela." \
  "$OUT"

# 6. Front-end ---------------------------------------------------------------
OUT="$(buscar 'public/payment_profiles|customer/pages/|vindi[a-z_.-]*public|public[a-z_.-]*vindi|NEXT_PUBLIC_[A-Z0-9_]*VINDI|VITE_[A-Z0-9_]*VINDI|REACT_APP_[A-Z0-9_]*VINDI' 0 | mascarar normal)"
secao "Front-end" \
  "Tokenização no navegador com a chave pública (public/payment_profiles) e links da página de pagamento hospedada." \
  "$OUT"

# 7. Plugins -----------------------------------------------------------------
OUT="$({
  buscar 'vindi-woocommerce|vindi-magento|vindi/vindi-magento2|Vindi_Payment|vindi-opencart|woo-yapay|vindi/vindi-php|Vindi\\|Vindi::Client' 0
  # Pastas e arquivos com a origem no nome (plugins instalados, módulos, clientes).
  find "$ROOT" \
    \( -name .git -o -name node_modules -o -name dist -o -name build -o -name .next \
       -o -name target -o -name venv -o -name .venv -o -name __pycache__ \
       -o -name .claude -o -name .agents -o -name .codex \
       -o -name 'migrar-*-para-chargefy' \) -prune \
    -o \( -iname '*vindi*' -o -iname '*yapay*' \) -print 2>/dev/null \
    | sed 's/$/:0:(caminho com a origem no nome)/'
} | mascarar normal)"
secao "Plugins" \
  "Plugins de loja (WooCommerce, Magento, OpenCart), SDKs oficiais e caminhos com vindi ou yapay no nome (linha 0)." \
  "$OUT"

# Resumo ---------------------------------------------------------------------
echo
echo "== Resumo ==$RESUMO"
echo "  Total: $TOTAL"

if [ "$TOTAL" -eq 0 ]; then
  echo
  echo "Nada encontrado. Isso não prova que o projeto não usa a Vindi."
  echo "A integração pode estar em um plugin de loja, em outro repositório ou"
  echo "serviço, em uma ferramenta low-code ou só no painel da Vindi (links e"
  echo "páginas de pagamento). Pergunte ao usuário onde a cobrança acontece."
fi

exit 0
