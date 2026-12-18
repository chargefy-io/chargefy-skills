# Stripe

Ficha da origem Stripe para a skill `migrar-stripe-para-chargefy`. O roteiro das fases está no `SKILL.md`; aqui fica só o que muda nesta origem. Os arquivos de detalhe ficam em `referencias/stripe/`, lidos como o `SKILL.md` explica.

- **Sinais no código:** pacote stripe, `@stripe/stripe-js`, Elements, Checkout, Billing, Connect, api.stripe.com, js.stripe.com ou variáveis STRIPE_*.
- **Código da origem** na `Idempotency-Key`: `mig-stripe-<objeto>-<id na origem>`.

## Depois do inventário

Com o resultado do inventário, responda:

- **Versão da API.** Procure `apiVersion` no construtor do SDK e o header `Stripe-Version`. A versão muda o formato de vários campos na exportação.
- **Produtos em uso.** Checkout Sessions, Payment Intents com Elements, Billing (assinaturas, faturas, cupons), Customer Portal, Payment Links e Connect. Cada um tem um destino diferente na Chargefy.
- **IDs guardados.** Onde ficam `cus_...`, `sub_...`, `price_...` e `pm_...` (tabelas, colunas, caches). A Chargefy usa os mesmos prefixos: o prefixo não diz de qual plataforma é o ID. Guarde o provedor em coluna própria.
- **Webhooks.** Quais eventos o sistema trata e o que cada um dispara: liberar acesso, cortar acesso, emitir nota.
- **Moeda.** A Chargefy só processa `brl`. Preço, cupom ou assinatura em outra moeda não tem destino.

## Equivalências mais usadas

| Na Stripe | Na Chargefy | Atenção |
| --- | --- | --- |
| `customers` | `/v1/customers` | `email` é obrigatório. O documento vai no próprio cliente. |
| `products` e `prices` | `/v1/products` e `/v1/prices` | `active` vira `is_active`. Na criação do preço, `product` vira `product_id`. |
| `coupons` e `promotion_codes` | `/v1/discounts` e `/v1/discount-codes` | Percentual em pontos-base. Um desconto por assinatura. |
| `payment_intents` | `/v1/payment-intents` | A criação direta aceita `credit_card` e `pix`. Boleto nasce de Checkout Session ou de fatura. |
| `setup_intents` e `payment_methods` | `/v1/setup-intents` e `/v1/payment-methods` | O `pm_...` da Stripe não funciona na Chargefy. |
| Stripe.js e Elements | Chargefy.js | O servidor cria o intent e o navegador confirma com o `client_secret`. |
| `checkout/sessions` | `/v1/checkout-sessions` | `mode` é calculado pela Chargefy e não é enviado. |
| `payment_links` | `/v1/payment-links` | `line_items[].price` vira `line_items[].price_id`. |
| `subscriptions` | `/v1/subscriptions` | Importe com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. |
| `invoices` | `/v1/invoices` | Histórico não é importado. O ID muda de `in_...` para `inv_...`. |
| `billing_portal/sessions` | `/v1/customer-portal-sessions` | As ações do portal são fixas. |
| `refunds` | `/v1/refunds` | Venda feita na Stripe é reembolsada na Stripe. |
| `accounts` (Connect) | `/v1/organizations` | Cadastro financeiro refeito. A taxa da plataforma vem do plano de taxas da organização. |
| Corpo form-encoded, datas em Unix | Corpo JSON, datas em ISO 8601 | Caminhos com hífen: `payment_intents` vira `payment-intents`. |
| Header `Stripe-Signature` | Standard Webhooks | Nomes só com ponto: `customer.subscription.deleted` vira `subscription.canceled`. Sem wildcard. |

Tabela completa, campo a campo e status a status: o detalhe `mapeamento-de-objetos.md`.

## O que não migra

Além do que não migra em toda origem (listado no `SKILL.md`):

- **Sem equivalente público na Chargefy:** moedas diferentes de `brl`; Stripe Tax; preços por faixas (`tiered`) e meters no formato da Stripe; itens com intervalos diferentes na mesma assinatura; mais de um desconto por assinatura; quotes e credit notes; transfers, `application_fee_amount` por cobrança e `on_behalf_of`; repasse manual ou instantâneo; Radar; Link, Apple Pay e Google Pay; Test Clocks; portal com troca de plano. Para cada um, avise o usuário e registre a alternativa no plano.

## Arquivos de detalhe

| Arquivo | Leia quando |
| --- | --- |
| `mapeamento-de-objetos.md` | Fase 2: converter objetos, campos e status. |
| `mapeamento-de-webhooks.md` | Fases 2 e 6: converter eventos e trocar a verificação de assinatura. |
| `armadilhas.md` | Antes de escrever código, antes de cada importação e antes de cada virada. |
| `plano-de-virada.md` | Fases 3, 7 e 8: coortes, sequência de cada virada, volta atrás e desligamento. |
| `exportacao-da-origem.md` | Fase 5: extrair os dados da Stripe. |
| `importacao-na-chargefy.md` | Fase 5: ordem, idempotência, de-para e assinatura com período preservado. |
| `cartoes-e-tokens.md` | Sempre que houver cartão salvo ou coleta de cartão no navegador. |

## Inventário

**Quando ler.** Na fase 1, depois das perguntas ao usuário. De novo na fase 8, para confirmar que não sobrou código da Stripe.

O inventário mostra onde o projeto fala com a Stripe. Faça as buscas com as ferramentas de busca do agente, por conteúdo e por nome de arquivo. Se o agente só tiver terminal, use `rg` ou `grep -rnEI`. Os padrões abaixo são expressões regulares estendidas.

### Regras

- **Só leitura.** Não altere arquivos do projeto e não acesse a rede. O único arquivo que o inventário grava é `migracao/inventario.md`.
- **Segredos mascarados.** Nunca mostre o valor de um segredo, nem na conversa nem no relatório.
  - Em arquivos de ambiente (`.env`, `.env.*`, `*.env`, `.envrc`), mostre só o nome da variável: `STRIPE_SECRET_KEY=<mascarado>`.
  - Nas demais linhas, troque por `<mascarado>` o que vier depois dos prefixos `sk_test_`, `sk_live_`, `rk_test_`, `rk_live_`, `pk_test_`, `pk_live_`, `whsec_`, `ch_test_` e `ch_live_`.
  - Troque também o valor atribuído a qualquer nome que contenha `secret`, `token`, `passw` ou `key`, e o valor inteiro dessas chaves em arquivos `.yml`, `.yaml`, `.toml`, `.ini`, `.properties`, `.tfvars`, `.conf` e `.cfg`.
- **Fora da busca.** Pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.turbo`, `.cache`, `coverage`, `Pods`, `.gradle` e `.idea`. Arquivos de lock (`*.lock`, `package-lock.json`, `pnpm-lock.yaml`, `npm-shrinkwrap.json`, `go.sum`), minificados, source maps, imagens, PDFs, fontes, vídeos, binários, compactados e bancos locais (`*.sqlite`, `*.db`).
- **Linhas.** Mostre cada achado como `arquivo:linha: trecho`, com o trecho cortado em 220 caracteres. Mostre até 40 linhas por categoria e diga quantas ficaram de fora. A contagem do resumo é sempre a real.

### Passo 1: arquivos que citam a Stripe

Liste os arquivos que casam com este padrão, sem diferenciar maiúsculas:

```text
stripe|(sk|rk|pk)_(test|live)_[A-Za-z0-9]|whsec_[A-Za-z0-9]
```

As buscas do passo 2 rodam só nesses arquivos. Os arquivos de ambiente entram apenas na categoria 4.

Se nenhum arquivo casar, isso não prova que o projeto não usa a Stripe. Antes de concluir, confira com o usuário:

- se a cobrança mora em outro repositório ou serviço (monorepo, microsserviço, função serverless);
- se a integração é um plugin de loja ou ERP instalado fora do repositório;
- se um intermediário (plataforma de assinaturas, low-code, automação) chama a Stripe pelo projeto;
- se as dependências estão numa pasta fora da busca, como `vendor` ou `node_modules`.

### Passo 2: categorias

Manifestos de pacote, usados nas categorias 1 e 14: `package.json`, `requirements*.txt`, `pyproject.toml`, `Pipfile`, `setup.py`, `setup.cfg`, `composer.json`, `Gemfile`, `*.gemspec`, `pom.xml`, `build.gradle`, `build.gradle.kts`, `libs.versions.toml`, `*.csproj`, `*.fsproj`, `packages.config`, `Directory.Packages.props`, `go.mod`, `Podfile`, `Package.swift`, `pubspec.yaml`, `Cargo.toml`, `mix.exs`, `deno.json` e `deno.jsonc`.

#### 1. Dependências

Nos manifestos de pacote, linhas com `stripe`, sem diferenciar maiúsculas.

#### 2. Uso do SDK no código

```text
require\(["']stripe["']\)|from ["']stripe["']|import stripe|from stripe|import Stripe|\\Stripe\\|Stripe::|com\.stripe\.|using Stripe|stripe-go|new Stripe\(|StripeClient|stripe\.api_key|Stripe\.apiKey|Stripe\.api_key|StripeConfiguration
```

#### 3. Versão da API da Stripe

A versão fixada define o formato dos objetos exportados e dos eventos.

```text
Stripe-Version|apiVersion|api_version|ApiVersion|stripe_version
```

#### 4. Variáveis de ambiente

Nos arquivos de ambiente, as linhas que casam com o padrão do passo 1, só com o nome da variável. No código, as referências a variáveis:

```text
[A-Za-z0-9_]*STRIPE_[A-Z0-9_]+
```

#### 5. Chaves no código

Chaves escritas direto no código, que deveriam estar em variável de ambiente. Mostre com o valor mascarado.

```text
(sk|rk)_(test|live)_[A-Za-z0-9]{8,}|whsec_[A-Za-z0-9]{8,}
```

#### 6. Hosts da API

Sem diferenciar maiúsculas:

```text
[a-z0-9-]+\.stripe\.(com|network)
```

#### 7. Webhooks

Verificação de assinatura e nomes de evento, sem diferenciar maiúsculas:

```text
stripe-signature|HTTP_STRIPE_SIGNATURE|construct_?event|parse_?event_?notification|whsec_|["'](payment_intent|setup_intent|charge|invoice|invoice_payment|invoiceitem|customer|checkout\.session|payment_method|payment_link|payout|price|product|refund|subscription_schedule|account|application_fee|transfer|capability|mandate|coupon|promotion_code|billing\.meter|balance|radar)\.[a-z_]+(\.[a-z_]+)*["']
```

#### 8. IDs e prefixos

Colunas, campos e literais com ID da Stripe:

```text
stripe_[a-z_]*id|stripe[A-Z][A-Za-z]*Id|StripeId|stripe_id|["'](cus|sub|si|pi|seti|pm|card|src|price|plan|prod|in|ii|ch|py|re|du|dp|po|txn|tr|fee|acct|evt|cs_test|cs_live|plink|promo|ba|mtr|we|sub_sched|tok)_[A-Za-z0-9]{8,}["']|[Ss]tarts?[Ww]ith\(["'](cus|sub|si|pi|seti|pm|card|src|price|plan|prod|in|ii|ch|py|re|du|dp|po|txn|tr|fee|acct|evt|cs_test|cs_live|plink|promo|ba|mtr|we|sub_sched|tok)_|LIKE ["'](cus|sub|si|pi|seti|pm|card|src|price|plan|prod|in|ii|ch|py|re|du|dp|po|txn|tr|fee|acct|evt|cs_test|cs_live|plink|promo|ba|mtr|we|sub_sched|tok)_
```

#### 9. Banco de dados e migrations

Linhas com `stripe`, sem diferenciar maiúsculas, em arquivos cujo caminho, em minúsculas, casa com:

```text
migrat|schema|\.sql$|\.prisma$|(^|/)models?/|(^|/)entit|\.hbm\.xml$|alembic|liquibase|flyway
```

#### 10. Front-end e mobile

```text
[@]stripe/stripe-js|[@]stripe/react-stripe-js|[@]stripe/stripe-react-native|js\.stripe\.com|loadStripe|Stripe\(["']pk_|PaymentElement|CardElement|useStripe|useElements|confirmPayment|confirmCardPayment|confirmCardSetup|confirmSetup|confirmPixPayment|confirmBoletoPayment|createPaymentMethod|createToken|initCheckout|StripeProvider|PaymentSheet|StripePaymentSheet|STPAPIClient|PaymentConfiguration\.init|flutter_stripe
```

#### 11. Connect

Sinais de plataforma ou marketplace:

```text
Stripe-Account|stripeAccount|stripe_account|application_fee_amount|application_fee_percent|transfer_data|transfer_group|on_behalf_of|["']acct_|accountLinks|account_links|AccountLink|\.transfers\.|/v1/transfers
```

#### 12. Jobs agendados e filas

Linhas com `stripe`, sem diferenciar maiúsculas, em arquivos cujo caminho, em minúsculas, casa com:

```text
cron|(^|/)jobs?/|worker|schedul|queue|(^|/)tasks?/|sidekiq|celery|consumer
```

#### 13. Infraestrutura e CI

Linhas com `stripe`, sem diferenciar maiúsculas, em arquivos cujo caminho, em minúsculas, casa com:

```text
\.tf$|\.tfvars|helm|(^|/)charts/|k8s|kubernetes|\.github/|\.gitlab-ci|\.circleci|bitbucket-pipelines|docker-compose|dockerfile|serverless\.ya?ml|values[^/]*\.ya?ml|(^|/)deploy|(^|/)infra|jenkinsfile
```

#### 14. Plugins e bibliotecas de terceiros

- Pastas de plugin ou módulo que citam a Stripe: arquivos do passo 1 dentro de `wp-content/plugins/<nome>/`, `app/code/<nome>/`, `modules/<nome>/`, `extensions/<nome>/`, `addons/<nome>/` ou `plugins/<nome>/`. Mostre só a pasta.
- Nos manifestos de pacote, sem diferenciar maiúsculas:

```text
cashier|dj-?stripe|pay-rails|ngx-stripe|vue-stripe|svelte-stripe|stripity|async-stripe|capacitor-community/stripe|active_?merchant|woocommerce|magento|prestashop|shopware|spree
```

#### 15. Testes e fixtures

Só a lista de arquivos do passo 1 cujo caminho casa, sem diferenciar maiúsculas, com `test|spec|fixture|mock|cassette|__snapshots__|stub`. Eles também precisam ser reescritos.

### Passo 3: relatório

Grave `migracao/inventario.md` e mostre ao usuário:

1. Cabeçalho: pasta analisada e ferramenta de busca usada.
2. Uma seção por categoria, com a contagem no título e as linhas encontradas, ou "nada encontrado".
3. Resumo: contagem de cada categoria, número de arquivos que citam a Stripe e total de ocorrências.
4. Dois avisos: uma mesma linha pode aparecer em mais de uma categoria; e zero numa categoria não prova ausência, então confirme com o usuário onde a cobrança acontece.

Na fase 8, refaça o inventário. O resultado esperado é total zero, ou cada achado restante com justificativa no plano.
