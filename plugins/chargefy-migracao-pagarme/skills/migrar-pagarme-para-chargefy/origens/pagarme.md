# Pagar.me

Ficha da origem Pagar.me para a skill `migrar-pagarme-para-chargefy`. O roteiro das fases está no `SKILL.md`; aqui fica só o que muda nesta origem. Os arquivos de detalhe ficam em `referencias/pagarme/`, lidos como o `SKILL.md` explica.

- **Sinais no código:** pacote pagarme, `@pagarme/pagarme-nodejs-sdk`, pagarme-php, tokenizecard.js, api.pagar.me ou variáveis PAGARME_*.
- **Código da origem** na `Idempotency-Key`: `mig-pagarme-<objeto>-<id na origem>`.

## Depois do inventário

Com o resultado do inventário, responda:

- **Geração da API.** A Core v5 usa `https://api.pagar.me/core/v5`, autenticação Basic com a chave secreta como usuário e senha vazia, e IDs com prefixo (`or_`, `ch_`, `cus_`, `sub_`, `plan_`). O legado v1 a v4 usa `https://api.pagar.me/1/`, `api_key`, `encryption_key`, rota `/transactions`, IDs numéricos, `card_hash` e `postback_url`. Um projeto pode ter as duas.
- **Conta já migrada para a v5?** O Pagar.me informa que as versões v1 a v4 estão sendo descontinuadas e que migra assinaturas legadas para a v5 com novos IDs. Com código legado, pergunte: a base a exportar pode estar na v5.
- **Modelo de contrato.** Gateway ou PSP. Vários recursos existem só em um deles.
- **IDs guardados.** Onde ficam os IDs do Pagar.me (tabelas, colunas, caches, planilhas). Os prefixos `ch_`, `cus_` e `sub_` existem dos dois lados: guarde o provedor em coluna própria.
- **Webhooks e postbacks.** Quais eventos o sistema trata e o que cada um dispara.

## Equivalências mais usadas

| No Pagar.me (Core v5) | Na Chargefy | Atenção |
| --- | --- | --- |
| Customer `cus_*` | Customer `cus_*` | Mesmo prefixo, IDs diferentes. Na Chargefy `email` é obrigatório e `document` é único. |
| Address `addr_*` | `billing_address` do customer | `line_1` composto vira `line1` e `line2`. |
| Card `card_*` | Payment Method `pm_*` | Não é criado por importação. |
| Token `token_*` (`tokenizecard.js`) | Chargefy.js com `client_secret` | O fluxo muda: o servidor cria o intent antes. |
| Order `or_*` com `payments` | Payment Intent `pi_*` | Para página hospedada, Checkout Session `cs_*`. |
| Charge `ch_*` | Charge `ch_*` | Na Chargefy, `ch_test_` e `ch_live_` são chaves secretas. |
| `DELETE /charges/{id}` | `POST /v1/refunds` | Reembolso `re_*`. Boleto não é reembolsado pela Chargefy. |
| Plan `plan_*` e itens | Product `prod_*` e Price `price_*` | `plan_*` na Chargefy é plano de taxas, outro objeto. |
| Subscription `sub_*` | Subscription `sub_*` | Importe com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. |
| Invoice `in_*` | Invoice `inv_*` | Histórico não é importado. |
| Recipient `rp_*` e `split` | Organização conectada `org_*` ou afiliação `aff_*` | Split na Chargefy é percentual. |
| Payment link (`/paymentlinks`) | Payment Link `plink_*` | Link antigo é recriado. |
| Webhook `hook_*`, evento em `type` | Evento `evt_*`, Standard Webhooks | Segredo `whsec_*`, HMAC-SHA-256 sobre o corpo bruto. |
| Valor em centavos, `BRL` | Valor em centavos, `brl` | A unidade não muda. A caixa da moeda muda. |
| Paginação `page` e `size` | `limit` e `starting_after` | Cursor, com `has_more`. |

Tabela completa, campo a campo e status a status: o detalhe `mapeamento-de-objetos.md`.

## O que não migra

Além do que não migra em toda origem (listado no `SKILL.md`):

- **Sem equivalente lido na documentação da Chargefy:** voucher, `cash`, transferência bancária e SafetyPay; split de valor fixo; `billing_type` `postpaid` e `exact_day`; `minimum_price`; `increments`; preço por pacote, volume ou faixa; captura parcial; pedido com vários meios de pagamento; desafio 3DS; saque manual. Cartão de débito é `A confirmar`: as páginas públicas da Chargefy divergem. Para cada um, decida com o usuário e registre no plano.

## Arquivos de detalhe

| Arquivo | Leia quando |
| --- | --- |
| `mapeamento-de-objetos.md` | Fase 2: converter objetos, campos e status. |
| `mapeamento-de-webhooks.md` | Fases 2 e 6: converter eventos e trocar a verificação de assinatura. |
| `armadilhas.md` | Antes de escrever código, antes de cada importação e antes de cada virada. |
| `plano-de-virada.md` | Fases 3, 7 e 8: coortes, sequência de cada virada, volta atrás e desligamento. |
| `exportacao-da-origem.md` | Fase 5: extrair os dados do Pagar.me. |
| `importacao-na-chargefy.md` | Fase 5: ordem, idempotência, de-para e assinatura com período preservado. |
| `cartoes-e-tokens.md` | Sempre que houver cartão salvo ou coleta de cartão no navegador. |

## Inventário

**Quando ler.** Na fase 1, depois das perguntas ao usuário. De novo na fase 8, para confirmar que não sobrou código do Pagar.me.

O inventário mostra onde o projeto fala com o Pagar.me, na API Core v5 e no legado v1 a v4. Faça as buscas com as ferramentas de busca do agente, por conteúdo e por nome de arquivo. Se o agente só tiver terminal, use `rg` ou `grep -rnEI`. Os padrões abaixo são expressões regulares estendidas.

### Regras

- **Só leitura.** Não altere arquivos do projeto e não acesse a rede. O único arquivo que o inventário grava é `migracao/inventario.md`.
- **Segredos mascarados.** Nunca mostre o valor de um segredo, nem na conversa nem no relatório.
  - Em arquivos de ambiente (`.env`, `.env.*`, `*.env`), mostre só o nome da variável: `PAGARME_SECRET_KEY=<mascarado>`. As regras desses arquivos estão na categoria 2.
  - Nas demais linhas, troque por `****` o que vier depois dos prefixos `sk_`, `pk_`, `ak_` e `ek_`, com ou sem `test_` ou `live_` no meio, quando o prefixo começa a palavra e o valor tem 6 caracteres ou mais.
  - Troque também por `****` o valor depois de `ch_test_` e `ch_live_` (quando o prefixo começa a palavra) e depois de `whsec_`, com 4 caracteres ou mais, e o token depois de `Basic ` ou `Bearer `, com 8 caracteres ou mais.
  - Troque o valor entre aspas atribuído com `=`, `:` ou `=>` a qualquer nome que contenha `key`, `token`, `secret`, `password`, `senha` ou `chave`, sem diferenciar maiúsculas.
  - Em arquivos `.yml`, `.yaml`, `.json`, `.toml`, `.ini`, `.properties`, `.tfvars`, `.conf`, `.cfg` e `.tf`, troque também o valor sem aspas dessas chaves, até o primeiro espaço, `#` ou vírgula. Um valor que começa com `$`, `#` ou `{` é referência e fica como está.
- **Fora da busca.** Pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.turbo`, `.cache`, `coverage`, `.idea`, `.gradle` e `Pods`. Arquivos `*.min.js`, `*.map`, `*.lock`, `package-lock.json`, `pnpm-lock.yaml`, `*.svg`, `*.png`, `*.jpg`, `*.jpeg`, `*.gif`, `*.pdf`, `*.zip`, `*.gz`, `*.jar`, `*.class`, `*.pyc`, `*.woff`, `*.woff2` e `*.ico`. A categoria 8 tem uma lista própria de pastas.
- **Maiúsculas.** A busca diferencia maiúsculas, salvo quando a categoria diz "sem diferenciar maiúsculas".
- **Linhas.** Mostre cada achado como `arquivo:linha: trecho`, com o trecho cortado em 220 caracteres. Mostre até 60 linhas por categoria e diga quantas ficaram de fora. A contagem do resumo é sempre a real.

### Passo 1: onde buscar

Cada categoria busca em todos os arquivos do repositório, a partir da raiz. Inclua arquivos ocultos e os ignorados pelo `.gitignore`. Fique só fora do que as regras excluem.

Não há filtro prévio de arquivos. Um ID ou uma chave sem a palavra `pagarme` por perto também conta.

Os arquivos de ambiente ficam fora das buscas gerais e entram apenas na categoria 2. Para achá-los, liste os arquivos cujo nome é `.env`, começa com `.env.` ou termina em `.env`, fora das pastas ignoradas.

### Passo 2: categorias

Manifestos de pacote, usados na categoria 1: `package.json`, `requirements.txt`, `requirements-*.txt`, `requirements_*.txt`, `pyproject.toml`, `Pipfile`, `setup.py`, `setup.cfg`, `composer.json`, `Gemfile`, `*.gemspec`, `pom.xml`, `build.gradle`, `build.gradle.kts`, `*.csproj`, `packages.config`, `Directory.Packages.props`, `go.mod`, `pubspec.yaml`, `Podfile` e `Package.swift`.

#### 1. Dependências (manifestos de pacote)

Nos manifestos de pacote, sem diferenciar maiúsculas:

```text
pagar\.?me
```

#### 2. Variáveis de ambiente (nomes; valores mascarados)

Nos arquivos de ambiente, as linhas que casam com este padrão, sem diferenciar maiúsculas:

```text
pagar[._-]?me
```

Mostre cada uma como `arquivo:linha: NOME=<mascarado>`. O valor nunca aparece.

- Para achar o nome, tire do começo da linha os espaços, os `#` e um `export `, e corte tudo a partir do `=`.
- Se o resultado ficar vazio ou tiver algo além de letras, números e `_`, use `(linha sem formato NOME=valor)` no lugar do nome.
- Se a linha começa com `#`, ou com um espaço e depois `#`, acrescente ` (linha comentada)` no fim.

No código, as referências a variáveis:

```text
PAGAR_?ME_[A-Z0-9_]+
```

Liste primeiro as linhas dos arquivos de ambiente e depois as do código.

#### 3. Hosts da API e do checkout

Sem diferenciar maiúsculas:

```text
api\.pagar\.me|checkout\.pagar\.me|dashboard\.pagar\.me|id\.pagar\.me|api\.stone\.com\.br|pagar\.me/security\.pub
```

#### 4. SDK e referências no código (qualquer menção a pagarme)

Sem diferenciar maiúsculas:

```text
pagar\.?me
```

Descarte as linhas de arquivos cujo caminho casa com o padrão abaixo, diferenciando maiúsculas. A lista não é a mesma dos manifestos: `setup.py`, `setup.cfg`, `*.gemspec`, `packages.config`, `Directory.Packages.props`, `Podfile` e `Package.swift` continuam aqui.

```text
(package\.json|composer\.json|Gemfile|pom\.xml|build\.gradle(\.kts)?|go\.mod|pyproject\.toml|requirements[^:]*\.txt|Pipfile|[^:]*\.csproj|pubspec\.yaml)$
```

#### 5. Webhooks e postbacks (nomes de evento podem casar com outros provedores)

Verificação de assinatura, postbacks e nomes de evento, sem diferenciar maiúsculas:

```text
x-hub-signature|HTTP_X_HUB_SIGNATURE|postback_url|postbacks?[^a-z]|transaction_status_changed|subscription_status_changed|recipient_status_changed|["'](order|charge|invoice|subscription|chargeback)\.(paid|payment_failed|created|updated|canceled|closed|refunded|pending|processing|underpaid|overpaid|partial_canceled|chargedback|received)["']|hook_[A-Za-z0-9]{16}
```

#### 6. IDs, prefixos e colunas que guardam IDs da origem

Literais com ID ou chave do Pagar.me e nomes de campo que guardam esses IDs:

```text
(^|[^A-Za-z0-9_])(or|ch|cus|sub|plan|card|tran|in|token|addr|oi|rp|cycle|acc|ba)_[A-Za-z0-9]{16}([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])(re|sr|card)_c[a-z0-9]{24}([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])(sk|pk)_(test_)?[A-Za-z0-9]{8,}|(^|[^A-Za-z0-9_])(ak|ek)_(test|live)_[A-Za-z0-9]{6,}|[Pp]agar_?[Mm]e[A-Za-z0-9_]*_?([Ii][Dd]|code|token)([^A-Za-z0-9]|$)
```

#### 7. Front-end (tokenização e checkout)

Sem diferenciar maiúsculas:

```text
tokenizecard|data-pagarmecheckout|PagarmeCheckout|pagarmetoken|card_hash|encryption_key|[?&]appId=
```

#### 8. Plugins de loja e diretórios com pagarme no nome

- Pastas com `pagarme` no nome, sem diferenciar maiúsculas, em qualquer nível. Aqui só ficam de fora `.git`, `node_modules`, `dist`, `build`, `.next`, `target`, `venv`, `.venv` e `__pycache__`. Pastas como `vendor` entram. Mostre cada uma como `pasta/ (diretório)`, antes das linhas.
- Linhas que citam plugins de loja, sem diferenciar maiúsculas:

```text
pagarme-payments-for-woocommerce|pagarme-magento2-module|woocommerce[^:]{0,40}pagar\.?me|pagar\.?me[^:]{0,40}(woocommerce|magento|shopify|vtex|nuvemshop)
```

#### Geração da API (indícios, confirme com o usuário)

Estas duas buscas não são categorias. Não entram no total e não mostram linhas, só a contagem. Elas diferenciam maiúsculas e seguem as mesmas regras de escopo.

Sinais da Core v5:

```text
api\.pagar\.me/core/v5|PagarmeApiSDK|pagarmeapisdk|pagarme-nodejs-sdk|pagarmecoreapi|pagarme-php-sdk|tokenizecard|(^|[^A-Za-z0-9_])(or|plan|hook)_[A-Za-z0-9]{16}([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])sk_(test_)?[A-Za-z0-9]{8,}
```

Sinais do legado v1 a v4:

```text
api\.pagar\.me/1([^0-9]|$)|(^|[^A-Za-z0-9_])(ak|ek)_(test|live)_|card_hash|encryption_key|postback_url|[Xx]-[Hh]ub-[Ss]ignature|HTTP_X_HUB_SIGNATURE|transaction_status_changed|pagarme\.client\.connect
```

### Passo 3: relatório

Grave `migracao/inventario.md` e mostre ao usuário:

1. Cabeçalho: pasta analisada, ferramenta de busca usada e pastas ignoradas.
2. Uma seção por categoria, com a contagem no título e as linhas encontradas, ou "nada encontrado".
3. Resumo: contagem de cada categoria e total de linhas. Avise que uma mesma linha pode aparecer em mais de uma categoria.
4. Geração da API: as linhas com sinais da Core v5 (`api.pagar.me/core/v5`, `sk_`, `or_`, `plan_`, `hook_`, `tokenizecard`) e as linhas com sinais do legado v1 a v4 (`api.pagar.me/1`, `ak_`, `ek_`, `card_hash`, `postback_url`, `X-Hub-Signature`). São indícios: confirme com o usuário.

Se o total for zero, diga que nada foi encontrado. Isso não prova que o projeto não usa o Pagar.me. A integração pode estar em um plugin de loja, em um serviço externo, em outro repositório ou em uma ferramenta low-code. Pergunte ao usuário onde a cobrança acontece antes de concluir.

Na fase 8, refaça o inventário. O resultado esperado é total zero, ou cada achado restante com justificativa no plano.
