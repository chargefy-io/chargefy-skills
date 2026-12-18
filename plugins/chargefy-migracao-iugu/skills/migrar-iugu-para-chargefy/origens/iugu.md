# Iugu

Ficha da origem Iugu para a skill `migrar-iugu-para-chargefy`. O roteiro das fases está no `SKILL.md`; aqui fica só o que muda nesta origem. Os arquivos de detalhe ficam em `referencias/iugu/`, lidos como o `SKILL.md` explica.

- **Sinais no código:** pacote iugu (npm, gem, pip, Composer), iugu.js, js.iugu.com, Iugu.setAccountID, api.iugu.com ou variáveis IUGU_*.
- **Código da origem** na `Idempotency-Key`: `mig-iugu-<objeto>-<id na origem>`.

## Depois do inventário

Com o resultado do inventário, responda:

- **Modelo.** Na Iugu quase tudo gera fatura (`invoice`): a cobrança direta (`POST /v1/charge`) e cada ciclo de assinatura. A Chargefy separa `payment_intent`, `charge`, `invoice` e `subscription`. Venda avulsa passa a ler o payment intent; recorrência lê a assinatura e a fatura.
- **Navegador.** Uso de `iugu.js` (`js.iugu.com`), `Iugu.setAccountID` e criação de token de cartão.
- **Plataforma.** Subcontas (`marketplace/create_account`), `splits[]`, pedidos de saque e transferências.
- **Gatilhos (webhooks).** Quais o sistema trata, como `invoice.status_changed` e `subscription.suspended`, e o que cada um dispara. Na Iugu chegam como formulário sem assinatura.
- **IDs guardados.** Onde ficam os IDs da Iugu e as `custom_variables` (tabelas, colunas, caches).

## Equivalências mais usadas

| Na Iugu | Na Chargefy | Atenção |
| --- | --- | --- |
| `POST /v1/customers` | `POST /v1/customers` | `cpf_cnpj` vira `document`, só dígitos e único por organização. |
| `custom_variables[]` | `metadata` | Até 50 chaves, valor em texto de até 500 caracteres. |
| `POST /v1/plans` (`identifier`, `interval`, `interval_type`, `value_cents`) | `POST /v1/products` e `POST /v1/prices` | `weeks` vira `week`, `months` vira `month`. |
| `POST /v1/subscriptions` (`plan_identifier`, `expires_at`) | `POST /v1/subscriptions` (`items[].price`, `billing_cycle_anchor`) | Importe com `backdate_start_date` e `proration_behavior: "none"`. A Iugu não documenta o início do período: calcule `expires_at` menos um intervalo do plano. |
| `/subscriptions/{id}/suspend` e `/activate` | `pause_collection` na atualização, ou `DELETE` | Decida por assinatura: pausa ou cancelamento. |
| `POST /v1/invoices` (`items`, `due_date`, `payable_with`) | `POST /v1/invoices` (`line_items`, `days_until_due`, `payment_method_types`) | `due_date` na Chargefy é instante com fuso, não dia. |
| `POST /v1/charge` com `token` | `POST /v1/payment-intents` com `confirm: true` | Boleto não nasce de payment intent direto. |
| iugu.js e `POST /v1/customers/{id}/payment_methods` | Chargefy.js, `POST /v1/setup-intents` e `pm_*` | Cartão salvo não é copiado pela API. |
| `POST /v1/invoices/{id}/refund` | `POST /v1/refunds` | Boleto não tem reembolso em nenhuma das duas. |
| `invoice.status_changed` com `paid` | `invoice.paid` e `payment.intent.succeeded` | Formulário sem assinatura vira JSON assinado. |
| `subscription.suspended` e `subscription.expired` | `subscription.updated`, `subscription.paused` e `subscription.canceled` | Decida o acesso pelo `status`, não pelo nome do evento. |
| Subconta (`marketplace/create_account`) | `organization` conectada (`org_*`) | A ativação tem fluxo próprio na Chargefy. |
| `splits[]` com `cents` e `percent` | `affiliates[]` com `affiliate_fee_rate` | Só percentual, em pontos-base. |
| `request_withdraw` e `transfers` | Repasse automático | Sem pedido de saque e sem transferência entre contas na API pública. |
| `start` e `limit` | `starting_after` e `limit` | Cursor, sem número de página. |

Tabela completa, campo a campo e status a status: o detalhe `mapeamento-de-objetos.md`.

## O que não migra

Além do que não migra em toda origem (listado no `SKILL.md`):

- **Autorizações de Pix Automático.** Na Chargefy, a renovação por Pix vira fatura a pagar.
- **Subcontas verificadas.** Cada recebedor passa pela ativação da Chargefy.
- **Sem equivalente confirmado na documentação pública da Chargefy:** desconto por pagamento antecipado na fatura; split em valor fixo, por meio de pagamento ou por número de parcelas; transferência de saldo entre contas e pedido de saque; assinatura por créditos; carnê e pagamento com dois cartões; multa e juros em fatura de renovação de assinatura. Trate como lacuna e decida com o usuário.

## Arquivos de detalhe

| Arquivo | Leia quando |
| --- | --- |
| `mapeamento-de-objetos.md` | Fase 2: converter objetos, campos e status. |
| `mapeamento-de-webhooks.md` | Fases 2 e 6: converter eventos e trocar a verificação de assinatura. |
| `armadilhas.md` | Antes de escrever código, antes de cada importação e antes de cada virada. |
| `plano-de-virada.md` | Fases 3, 7 e 8: coortes, sequência de cada virada, volta atrás e desligamento. |
| `exportacao-da-origem.md` | Fase 5: extrair os dados da Iugu. |
| `importacao-na-chargefy.md` | Fase 5: ordem, idempotência, de-para e assinatura com período preservado. |
| `cartoes-e-tokens.md` | Sempre que houver cartão salvo ou coleta de cartão no navegador. |
| `marketplace-e-split.md` | Plataforma com subcontas, comissão e split. |
| `fontes.md` | Conferir de onde veio um fato e ver a lista completa de itens `A confirmar`. |

## Inventário

**Quando ler.** Na fase 1, depois das perguntas ao usuário. De novo na fase 8, para confirmar que não sobrou código da Iugu.

O inventário mostra onde o projeto fala com a Iugu. Faça as buscas com as ferramentas de busca do agente, por conteúdo e por nome de arquivo. Se o agente só tiver terminal, use `rg` ou `grep -rnEI`. Os padrões abaixo são expressões regulares estendidas.

### Regras

- **Só leitura.** Não altere arquivos do projeto e não acesse a rede. O único arquivo que o inventário grava é `migracao/inventario.md`.
- **Segredos mascarados.** Nunca mostre o valor de um segredo, nem na conversa nem no relatório.
  - Em toda linha, troque por `<mascarado>` cada trecho que casa com um destes padrões: sequência hexadecimal de 32 caracteres ou mais, e UUID.

```text
[0-9A-Fa-f]{32,}
[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}
```

  - Em toda linha, troque por `<mascarado>` o que vier depois dos prefixos `ch_test_`, `ch_live_`, `pk_test_`, `pk_live_` e `whsec_`. Mantenha o prefixo. O trecho trocado é o que casa com:

```text
(ch_test_|ch_live_|pk_test_|pk_live_|whsec_)[A-Za-z0-9_/+=-]+
```

  - Em toda linha, troque por `<mascarado>` o usuário e a senha de uma URL, entre `http://` ou `https://` e o `@`. Troque também o token depois de `Bearer` ou `Basic`, com 12 caracteres ou mais. Mantenha o que vem antes do valor.

```text
(https?://)[^/@[:space:]]+@
(([Bb]earer|[Bb]asic)[[:space:]]+)[A-Za-z0-9._~+/=-]{12,}
```

  - Arquivos de segredos, pelo nome do arquivo: `.env`, `.env.*`, `*.env`, `.envrc`, `*.tfvars`, `*.pem`, `*.key`, `credentials*` e `secrets*`. Mostre só o nome da variável: `IUGU_API_TOKEN=<mascarado>`. O nome é o segundo grupo deste padrão. Se a linha não casar, mostre `<linha omitida: arquivo de segredos>`.

```text
^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_.-]*)[[:space:]]*[:=]
```

  - Nos demais arquivos, procure uma atribuição a um nome que contenha `token`, `secret`, `key`, `password`, `passwd`, `senha` ou `authorization`, sem diferenciar maiúsculas. O valor é o quarto grupo deste padrão:

```text
^(.*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Ss][Ee][Nn][Hh][Aa]|[Aa][Uu][Tt][Hh][Oo][Rr][Ii][Zz][Aa][Tt][Ii][Oo][Nn])[A-Za-z0-9_]*["']?[[:space:]]*(=>|=|:)[[:space:]]*)(.+)$
```

  - Mantenha o valor quando ele começa com `process.env`, `import.meta.env`, `os.environ`, `os.getenv`, `ENV`, `getenv`, `env(`, `System.getenv`, `Environment.`, `$`, `"$`, `'$`, `config`, `settings`, `secrets.`, `var.` ou `<`. Nos outros casos, se o valor inteiro casar com o padrão abaixo, troque o valor por `<mascarado>` e mantenha o que vem antes dele.

```text
^["']?[A-Za-z0-9_/+=.:-]{8,}["']?[,;]?[[:space:]]*$
```

- **Fora da busca.** Pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.turbo`, `coverage`, `.cache` e `migrar-iugu-para-chargefy`, a pasta desta skill. Arquivos minificados (`*.min.js`, `*.min.css`), source maps (`*.map`), arquivos de lock (`*.lock`, `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `composer.lock`, `Gemfile.lock`, `poetry.lock`), imagens (`*.svg`, `*.png`, `*.jpg`, `*.jpeg`, `*.gif`, `*.ico`), PDFs, compactados (`*.zip`, `*.gz`, `*.jar`), compilados (`*.class`, `*.pyc`), fontes (`*.woff`, `*.woff2`, `*.ttf`) e binários.
- **Linhas.** Mostre cada achado como `arquivo:linha: trecho`, com o caminho relativo à pasta analisada e o trecho cortado em 180 caracteres. Mostre até 200 linhas por busca e diga quantas ficaram de fora. A contagem do resumo é sempre a real.

### Passo 1: escopo da busca

Examine a pasta indicada pelo usuário. Padrão: a raiz do projeto. Num monorepo, faça o inventário uma vez por pacote.

Busque em todos os arquivos de texto da pasta, inclusive os ocultos e os ignorados pelo Git, como `.env`. Não há filtro prévio: cada busca do passo 2 roda na pasta inteira, fora o que as regras excluem.

### Passo 2: categorias

Cada categoria tem uma ou mais buscas. As buscas diferenciam maiúsculas, salvo quando o texto diz o contrário.

Manifestos de pacote, usados na categoria 1: `package.json`, `requirements*.txt`, `pyproject.toml`, `Pipfile`, `setup.py`, `setup.cfg`, `composer.json`, `Gemfile`, `*.gemspec`, `pom.xml`, `build.gradle`, `build.gradle.kts`, `*.csproj`, `packages.config`, `go.mod`, `pubspec.yaml`, `Podfile` e `Package.swift`.

#### 1. Dependências

Pacotes e imports da Iugu.

**Manifestos de dependência.** Nos manifestos de pacote, linhas com `iugu`, sem diferenciar maiúsculas.

**Imports e clientes no código.**

```text
require\(['"]iugu['"]\)|from ['"]iugu['"]|^[[:space:]]*import iugu|^[[:space:]]*from iugu|require ['"]iugu['"]|Iugu::|Iugu_[A-Z]|IuguConfiguration|IuguException|com\.iugu|Iugu\.api_key|iugu\.config\(|iugu\.setApiKey|iugu-(node|php|ruby|python|java|net)
```

#### 2. Variáveis de ambiente

Só o nome da variável aparece. O valor é mascarado.

**Variáveis IUGU_\*.**

```text
IUGU_[A-Z0-9_]+
```

**Chaves e tokens com nome iugu.** Sem diferenciar maiúsculas:

```text
iugu[a-z0-9_.-]*(token|key|secret|account)
```

**Parâmetros de token da Iugu.**

```text
api_token|user_token
```

#### 3. Hosts da API

Chamadas HTTP diretas e links para domínios da Iugu.

**Domínios iugu.com.** Sem diferenciar maiúsculas:

```text
[a-z0-9.-]*iugu\.com
```

**Rotas próprias da API da Iugu.**

```text
/v1/charge([^a-z_]|$)|/v1/payment_token|/v1/web_hooks|/v1/plans/identifier|financial_transaction_requests|advancement_request|automatic_pix
```

#### 4. Webhooks (gatilhos)

Nomes como `invoice.created` e `subscription.created` também existem em outros provedores. Confira o contexto.

**Eventos de fatura.**

```text
invoice\.(created|status_changed|refund|payment_failed|due|dunning_action|released|installment_released|bank_slip_status|partially_refunded|refund_reverted|rejected|split_[a-z_]+)
```

**Eventos de assinatura.**

```text
subscription\.(created|renewed|expired|suspended|activated|changed)
```

**Outros eventos.**

```text
customer_payment_method\.new|bank_slip_payment\.[a-z_]+|withdraw_request\.[a-z_]+|referrals\.[a-z_]+|advancement_request\.[a-z_]+|automatic_pix\.[a-z_]+|transfer\.(debited|credited)|transfer_request\.[a-z_]+|deposit\.(pix|ted)_status_changed|pix_key\.status_changed|payment_request\.(created|status_changed)
```

**Cadastro e formato de gatilho.**

```text
web_hooks|notification_url|data\[(id|status|subscription_id|account_id|event)\]
```

#### 5. IDs e prefixos

IDs da Iugu não têm prefixo (32 caracteres). O que identifica o tipo é a coluna ou o campo.

**Colunas e campos com iugu no nome.** Sem diferenciar maiúsculas:

```text
iugu_(id|customer|invoice|subscription|plan|account|payment|charge|token)[a-z_]*|(customer|client|cliente|invoice|fatura|subscription|assinatura|account|conta|plan|plano)_?iugu[a-z_]*|iugu[a-z]*id
```

**Campos próprios da API da Iugu.**

```text
plan_identifier|secure_url|secure_id|customer_payment_method_id|custom_variables|price_cents|total_cents|payable_with
```

**Literais de 32 caracteres hexadecimais.** O valor aparece mascarado.

```text
['"][0-9A-Fa-f]{32}['"]
```

#### 6. Front-end

Tokenização de cartão e páginas de pagamento.

**iugu.js.**

```text
js\.iugu\.com|Iugu\.(setAccountID|setTestMode|createPaymentToken|CreditCard|setup)|data-iugu
```

**Token de pagamento.**

```text
payment_token|charge_two_credit_cards
```

#### 7. Plugins

Lojas e ERPs. Em loja com plugin, a migração troca o plugin, não o código.

**Referências a plugins.** Sem diferenciar maiúsculas:

```text
wc_iugu|woocommerce-iugu|iugu-woocommerce|iugu-new-woocommerce|iugu_payment-gateway-woocommerce|iugu-magento|iugu-opencart|iugu_iugu|whmcs[a-z0-9_/.-]*iugu|iugu[a-z0-9_/.-]*whmcs
```

**Arquivos e pastas com iugu no nome.** Busca por nome, não por conteúdo. Liste os arquivos e as pastas cujo nome contém `iugu`, sem diferenciar maiúsculas. Não entre nas pastas fora da busca. A lista de arquivos ignorados não vale aqui. Mostre só o caminho relativo, em ordem alfabética, até 100 caminhos. A contagem desta busca é a dos caminhos listados.

#### 8. Marketplace e split

Subcontas, divisão de valores, transferências e saques.

**Subcontas e verificação.**

```text
marketplace/create_account|request_verification|bank_verification|/v1/marketplace([^a-z_]|$)
```

**Split, transferência e saque.**

```text
recipient_account_id|request_withdraw|/v1/transfers|withdraw_request|['"]splits['"]|splits[[:space:]]*[:=]|\.splits
```

#### 9. Chargefy já presente

Ajuda a retomar uma migração em andamento.

**Referências à Chargefy.**

```text
api\.chargefy\.io|chargefy\.js|CHARGEFY_[A-Z0-9_]+|ch_(test|live)_|pk_(test|live)_|whsec_|webhook-signature
```

### Passo 3: relatório

Grave `migracao/inventario.md` e mostre ao usuário:

1. Cabeçalho: pasta analisada e ferramenta de busca usada.
2. Uma seção por categoria, com o título e a frase de abertura dela. Em cada busca com achados, o rótulo com a contagem e as linhas encontradas. Busca sem achado não aparece. Categoria sem nenhum achado mostra "nada encontrado".
3. Resumo: ocorrências de cada categoria e o total.
4. Se o total for zero, avise que isso não prova que o projeto não usa a Iugu. A cobrança pode estar em um plugin, em outro repositório, em um serviço externo ou em uma ferramenta sem código. Pergunte ao usuário onde a cobrança nasce e para onde os gatilhos da conta Iugu apontam.

Na fase 8, refaça o inventário. O resultado esperado é zero nas categorias 1 a 8, ou cada achado restante com justificativa no plano. A categoria 9 mostra o código novo da Chargefy.
