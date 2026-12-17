# Mapeamento de objetos: Pagar.me para Chargefy

## Para que serve

Dizer, campo a campo e status a status, para onde vai cada dado do Pagar.me na Chargefy, em que formato, com qual transformação e qual é a fonte do fato.

## Quando ler

- Na fase 2 (mapeamento), para preencher a tabela de destino de cada item do inventário.
- Na fase 4 (sandbox), ao reescrever chamadas e leitura de status.
- Na fase 5 (importação), para montar o corpo de cada criação.

## Resumo

- A unidade de valor não muda: inteiro em centavos nos dois lados. A moeda muda de caixa: `BRL` vira `brl`.
- Cliente, plano e assinatura têm destino direto: `customer`, `product` mais `price`, e `subscription` importada com `backdate_start_date`.
- Cartão, histórico de cobranças, saldo e recebíveis não têm importação por API.
- Os prefixos `cus_`, `sub_`, `ch_`, `si_`, `pi_`, `plan_` e `re_` existem nos dois lados, com significado diferente em quatro deles.
- Status de assinatura não é enviado: ele resulta dos campos de data usados na importação.
- 105 valores de status e 13 lacunas estão listados no fim, cada um com a ação.

## Sumário

1. Como ler as tabelas e as fontes
2. Conta, autenticação e convenções da API
3. Cliente e endereço
4. Plano, produto e preço
5. Assinatura e item de assinatura
6. Pedido, cobrança e meios de pagamento
7. Cartão e token
8. Reembolso, captura e disputa
9. Fatura e ciclo
10. Checkout e link de pagamento
11. Recebedor, split, transferência, antecipação e saldo
12. Status: lista completa
13. Legado v1 a v4
14. Lacunas consolidadas
15. Pendências deste arquivo

## 1. Como ler as tabelas e as fontes

As tabelas de campos têm seis colunas fixas. `sem equivalente` na coluna da Chargefy significa que não há campo de destino; a coluna Transformação diz o que fazer com o dado.

Abreviações da coluna Fonte, todas lidas em 2026-12-14:

| Abreviação | Página |
| - | - |
| `PG ref <slug>` | `https://docs.pagar.me/reference/<slug>` |
| `PG docs <slug>` | `https://docs.pagar.me/docs/<slug>` |
| `PG page <slug>` | `https://docs.pagar.me/page/<slug>` |
| `PG v4 <slug>` | `https://docs.pagar.me/v4/reference/<slug>` |
| `PG ajuda` | `https://pagarme.helpjuice.com/pt_BR/sobre-o-pagarme/passo-a-passo-de-migracao-de-api` |
| `CF api <operação ou objeto>` | Contrato OpenAPI em `https://docs.chargefy.io/openapi.json` |
| `CF docs <caminho>` | `https://docs.chargefy.io/<caminho>` |

Dados fictícios usados nos exemplos: cliente `cus_Lm3Qk8ZtYp2RvN7b` no Pagar.me e `cus_Qm7Rt2Xv9Lp4Zk1N` na Chargefy; CPF de teste `52998224725`, indicado pela página de sandbox da Chargefy.

## 2. Conta, autenticação e convenções da API

| Tema | Pagar.me (Core v5) | Chargefy | Fonte |
| - | - | - | - |
| URL base | `https://api.pagar.me/core/v5` | `https://api.chargefy.io/v1` | PG ref introdução-1; CF docs api-reference/introduction |
| Ambientes | Mesma URL; a chave decide | Mesma URL; a chave decide | PG docs chaves-de-acesso; CF docs api-reference/sandbox |
| Chave de servidor | `sk_test_*` (teste), `sk_*` (produção) | `ch_test_*`, `ch_live_*` | PG docs chaves-de-acesso; CF docs api-reference/api-keys |
| Chave de navegador | `pk_test_*`, `pk_*` | `pk_test_*`, `pk_live_*` | Mesmas páginas |
| Autenticação | Basic Auth: chave secreta como usuário, senha vazia | Cabeçalho `Authorization` com `Bearer` e a chave | PG ref autenticação-2; CF docs api-reference/authentication |
| Escopos | Perfis de acesso por chave, definidos na Dashboard | `read`, `write`, `admin`; em plataformas, `platform_admin` com cabeçalho `Organization` | PG ajuda; CF docs api-reference/authentication |
| Atualização de recurso | `PUT` e `PATCH` | `POST` no recurso, com mescla dos campos enviados | PG ref editar-cliente-1; CF docs api-reference/introduction |
| Valores | Inteiro em centavos: `18990` é R$ 189,90 | Inteiro em centavos: `18990` é R$ 189,90 | PG ref planos-1; CF api POST /v1/prices |
| Moeda | `BRL` | `brl`; `BRL` é aceito e gravado como `brl`; outra moeda devolve `400 unsupported_currency` | PG ref planos-1; CF api POST /v1/prices |
| Datas | Data e hora em UTC, exemplo `2026-12-01T00:00:00Z` | Instante ISO 8601 com `Z` ou offset; data sem hora devolve `400` | PG ref assinaturas-1; CF docs api-reference/dates-timezones-currencies |
| Paginação | `page` e `size`, ou `forward_cursor` e `size` | `limit` (1 a 100, padrão 10), `starting_after`, `ending_before`; resposta com `data` e `has_more` | PG ref paginação-1; CF docs api-reference/pagination |
| Idempotência | Cabeçalho `Idempotency-Key` lido só em `POST /transfers` | `Idempotency-Key` em `POST` e `DELETE`, até 255 caracteres, válida por 24 horas | PG ref criando-uma-transferência; CF docs api-reference/idempotency |
| Limite de chamadas | 200 `GET` por minuto em clientes, assinaturas, faturas, cobranças e pedidos; 100 em `/recipients`; teste: 10 por segundo | Chave de organização: 120 leituras e 120 escritas por minuto, 40 chamadas a cada 10 segundos | PG ref rate-limit; CF docs api-reference/rate-limits |
| Erros | HTTP com `message` e `errors` por campo | `error.code`, `error.message`, `error.param`, `error.type` | PG ref erros-1; CF docs api-reference/errors |
| Metadata | Objeto chave e valor | Até 50 chaves; chave de 1 a 40 caracteres; valor texto de até 500; um nível; a atualização substitui o objeto inteiro | PG ref metadata-1; CF docs api-reference/metadata |
| SDK de servidor | Java, .NET, Node, PHP, Python, Ruby e Go (beta) | Não há SDK de servidor: REST ou cliente gerado do OpenAPI 3.1 | PG docs bibliotecas-1; CF docs api/sdks |

## 3. Cliente e endereço

Origem: objeto `customer` de `GET /customers` e `GET /customers/{customer_id}`. Destino: `POST /v1/customers`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `customer.id` | Texto, `cus_` mais 16 caracteres. Ex.: `cus_Lm3Qk8ZtYp2RvN7b` | `customer.metadata` | Objeto de texto para texto | Não vira o ID: a Chargefy gera outro `cus_*`. Grave em `metadata.source_id` e na linha do de-para | PG ref clientes-1; CF api POST /v1/customers |
| `customer.name` | Texto, obrigatório | `customer.name` | Texto ou `null` | Cópia | PG ref criar-cliente-1; CF api POST /v1/customers |
| `customer.email` | Texto, opcional, único por conta | `customer.email` | Texto, obrigatório, mínimo de 1 caractere, gravado em minúsculas, não é único | Cópia. Cliente sem e-mail não pode ser criado: peça o e-mail ao usuário ou deixe o cliente fora do lote e registre no relatório | PG ajuda; CF api POST /v1/customers |
| `customer.document` | Texto só com dígitos, até 16 caracteres | `customer.document` | CPF com 11 dígitos ou CNPJ com 14; máscara aceita e removida; único por organização | Cópia quando o tipo é CPF ou CNPJ. Repetido devolve `409 customer_document_exists` | PG ref listar-clientes-1; CF api POST /v1/customers |
| `customer.document_type` | `CPF`, `CNPJ`, `PASSPORT` | `customer.document_type` | `cpf`, `cnpj` | Minúsculas. `PASSPORT` não tem destino: crie o cliente sem `document` e liste na seção de exceções do relatório | PG ref clientes-1; CF api POST /v1/customers |
| `customer.type` | `individual`, `company` | sem equivalente | Não se aplica | Não envie. O tipo sai de `document_type` | PG ref clientes-1; CF api customer |
| `customer.phones.mobile_phone` | Objeto com `country_code`, `area_code`, `number`, só dígitos. Ex.: `55`, `11`, `999990000` | `customer.phone` | Texto em formato internacional. Ex.: `+5511999990000` | Concatene `+`, `country_code`, `area_code` e `number` | PG ref telefones-1; CF api POST /v1/customers |
| `customer.phones.home_phone` | Mesmo formato do celular | sem equivalente | Não se aplica | A Chargefy guarda um telefone. Use o fixo só quando não houver celular | PG ref telefones-1; CF api customer |
| `customer.address.line_1` | Texto na ordem "Número, Rua, Bairro", separado por vírgula. Ex.: `375, Av. General Justo, Centro` | `customer.billing_address.line1` | Texto. Ex.: `Av. General Justo, 375` | Separe pelas vírgulas e remonte "Rua, Número". Envie também as três partes em `street`, `number` e `neighborhood`, dentro de `billing_address`: a descrição de `POST /v1/customers` aceita esses campos, e o boleto exige bairro em endereço do Brasil (P-29) | PG ref endereços; CF api POST /v1/customers |
| `customer.address.line_2` | Texto com complemento. Ex.: `8º andar` | `customer.billing_address.line2` | Texto ou `null` | Cópia. Envie o mesmo valor em `complement`, dentro de `billing_address` (P-29) | PG ref endereços; CF api POST /v1/customers |
| `customer.address.zip_code` | Só dígitos. Ex.: `20021130` | `customer.billing_address.postal_code` | Texto, com ou sem máscara; com `country` `BR`, 8 dígitos | Cópia. CEP que não combina com o país devolve `400 postal_code_country_mismatch` | PG ref endereços; CF api POST /v1/customers |
| `customer.address.city` | Texto | `customer.billing_address.city` | Texto | Cópia | PG ref endereços; CF api POST /v1/customers |
| `customer.address.state` | Código ISO 3166-2. No exemplo oficial: `RJ` | `customer.billing_address.state` | Com `country` `BR`, só a sigla de uma das 27 UFs; outro valor devolve `400 parameter_invalid` | Se vier `BR-RJ`, use as duas últimas letras, em maiúsculas | PG ref endereços; CF api POST /v1/customers |
| `customer.address.country` | ISO 3166-1 alfa-2. Ex.: `BR` | `customer.billing_address.country` | ISO de duas letras | Cópia | PG ref endereços; CF api POST /v1/customers |
| `customer.address.id` | Texto, `addr_` mais 16 caracteres | sem equivalente | Não se aplica | Não leve: o endereço de cobrança da Chargefy não tem ID próprio | PG ref endereços; CF api customer |
| `customer.address.status` | `active`, `deleted` | sem equivalente | Não se aplica | Use só endereço `active` | PG ref endereços; CF api customer |
| Outros endereços do cliente | Lista de `GET /customers/{customer_id}/addresses` | sem equivalente | Não se aplica | A Chargefy guarda um endereço de cobrança. Use o `active` mais recente e mantenha os demais no seu sistema | PG ref listar-endereços-1; CF api customer |
| `customer.code` | Texto: referência do cliente no sistema da loja | `customer.metadata` | Objeto de texto para texto | Chave extra opcional, por exemplo `store_code`. Não substitui o de-para | PG ref clientes-1; CF docs api-reference/metadata |
| `customer.gender` | `male`, `female` | sem equivalente | Não se aplica | Guarde no seu sistema. Dado pessoal não vai em `metadata` | PG ref clientes-1; CF docs api-reference/metadata |
| `customer.birthdate` | Data | sem equivalente | Não se aplica | Guarde no seu sistema | PG ref clientes-1; CF api customer |
| `customer.delinquent` | Booleano | sem equivalente | Não se aplica | Não leve. A inadimplência aparece em `subscription.status` e `invoice.status` | PG ref clientes-1; CF api subscription |
| `customer.fb_id` | Inteiro | sem equivalente | Não se aplica | Não leve | PG ref clientes-1; CF api customer |
| `customer.fb_access_token` | Texto | sem equivalente | Não se aplica | Não leve. Token de acesso nunca vai em `metadata` | PG ref clientes-1; CF docs api-reference/metadata |
| `customer.metadata` | Objeto chave e valor | `customer.metadata` | Até 50 chaves; valor texto de até 500 caracteres | Copie as chaves que cabem nos limites, converta número e booleano para texto e some as quatro chaves de rastreio | PG ref metadata-1; CF docs api-reference/metadata |
| `customer.created_at` | Data e hora UTC | sem equivalente | Não se aplica | `customer.created_at` na Chargefy é a data da importação. Guarde a data original no seu sistema | PG ref clientes-1; CF api customer |
| `customer.updated_at` | Data e hora UTC | sem equivalente | Não se aplica | Não leve | PG ref clientes-1; CF api customer |
| Razão social (campo do seu sistema) | Texto | `customer.billing_name` | Texto ou `null` | Opcional: envie quando o nome de cobrança difere de `name` | CF api POST /v1/customers |
| Nome fantasia (campo do seu sistema) | Texto | `customer.trade_name` | Texto ou `null` | Opcional, para cliente com CNPJ | CF api POST /v1/customers |

Chaves de rastreio gravadas em todo objeto importado: `migrated_from` com o valor `pagarme`, `source_id` com o ID na origem, `source_object` com o tipo na origem (`customer`, `plan`, `plan_item`, `subscription`, `recipient`) e `migration_batch` com o lote, por exemplo `2026-12-14-coorte-1`.

Endereço com `line_1` fora do padrão de três partes separadas por vírgula: não adivinhe. Envie o texto inteiro em `line1`, sem `street`, `number` e `neighborhood`, e liste o cliente para revisão. Isso só bloqueia quem paga por boleto, que exige rua, bairro, cidade, estado e CEP.

O e-mail não é único na Chargefy e a API não filtra por `metadata`. Quem evita cliente duplicado é o de-para, apoiado por `GET /v1/customers?document=` e `GET /v1/customers?email=`, que fazem busca exata.

## 4. Plano, produto e preço

O plano do Pagar.me junta intervalo, meios de pagamento e itens. Na Chargefy, um plano vira um `product` e cada item do plano vira um `price`. `plan_*` na Chargefy é plano de taxas de plataforma, outro objeto.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `plan.id` | Texto, `plan_` mais 16 caracteres. Ex.: `plan_Vx4Hn8QeTz2LbM6c` | `product.metadata` | Objeto de texto para texto | Um plano vira um produto. Grave em `metadata.source_id` e no de-para, com `objeto` igual a `product` | PG ref planos-1; CF api POST /v1/products |
| `plan.name` | Texto | `product.name` | Texto, obrigatório, mínimo de 1 caractere | Cópia | PG ref planos-1; CF api POST /v1/products |
| `plan.description` | Texto | `product.description` | Texto ou `null` | Cópia | PG ref planos-1; CF api POST /v1/products |
| `plan.currency` | `BRL` | `price.currency` | `brl` | Minúsculas | PG ref planos-1; CF api POST /v1/prices |
| `plan.interval` | `day`, `week`, `month`, `year` | `price.recurring.interval` | `day`, `week`, `month`, `year` | Cópia | PG ref planos-1; CF api POST /v1/prices |
| `plan.interval_count` | Inteiro. Trimestral: `3` com `month` | `price.recurring.interval_count` | Inteiro a partir de 1. Máximo: `day` 1460, `week` 208, `month` 48, `year` 4 | Cópia. Acima do máximo não há destino: decida outro ciclo com o usuário | PG ref planos-1; CF api POST /v1/prices |
| `plan.items.id` | Texto, `pi_` mais 16 caracteres | `price.metadata` | Objeto de texto para texto | Um item vira um preço. Grave o ID em `metadata.source_id`, com `source_object` igual a `plan_item`. `pi_` na Chargefy é Payment Intent | PG ref item-do-plano-1; CF api POST /v1/prices |
| `plan.items.name` | Texto | `price.name` | Texto ou `null` | Cópia | PG ref item-do-plano-1; CF api POST /v1/prices |
| `plan.items.description` | Texto | sem equivalente | Não se aplica | Junte à descrição do produto ou guarde no seu sistema | PG ref item-do-plano-1; CF api price |
| `plan.items.pricing_scheme.scheme_type` | `unit`, `package`, `volume`, `tier` | `price.type` | `one_time`, `recurring` | `unit` vira `recurring` com `unit_amount`. `package`, `volume` e `tier` não têm destino (P-17) | PG docs price-scheme; CF api POST /v1/prices |
| `plan.items.pricing_scheme.price` | Inteiro em centavos. Ex.: `18990` (R$ 189,90) | `price.unit_amount` | Inteiro em centavos, de 0 a 999999999. Ex.: `18990` | Cópia sem conversão. Valor abaixo de `500`: ver P-13 | PG ref item-do-plano-1; CF api POST /v1/prices |
| `plan.items.quantity` | Inteiro | `subscription_item.quantity` | Inteiro, padrão 1 | Não vai no preço: vai no item de cada assinatura | PG ref item-do-plano-1; CF api POST /v1/subscriptions |
| `plan.items.cycles` | Inteiro: ciclos em que o item é cobrado. `1` é cobrança única | sem equivalente | Não se aplica | Na importação, não leve item cujos ciclos já foram cobrados. Em assinatura nova, cobrança única vira item de `add_invoice_items` em `POST /v1/subscriptions` | PG ref item-do-plano-1; CF api POST /v1/subscriptions |
| `plan.items.status` | `active`, `inactive`, `deleted` | `price.is_active` | Booleano | `active` vira `true`. `inactive` e `deleted` só entram, com `false`, se alguma assinatura importada usa o item | PG ref item-do-plano-1; CF api POST /v1/prices |
| `plan.trial_period_days` | Inteiro | `price.recurring.trial_period_days` | Inteiro a partir de 1, ou `null` | Cópia. Vale para assinaturas novas; na importação o trial vai por `trial_end` | PG ref planos-1; CF api POST /v1/prices |
| `plan.payment_methods` | Lista com `credit_card`, `boleto`, `cash` | `subscription.collection_method` | `charge_automatically`, `send_invoice` | Não vai no preço. Cartão salvo na Chargefy: `charge_automatically`. Boleto ou cartão ainda não salvo: `send_invoice`. `cash` não tem destino | PG ref planos-1; CF api POST /v1/subscriptions |
| `plan.installments` | Lista de inteiros; a referência pede `1` em recorrência | `subscription.payment_settings` | Plano `fixed_count`, `interval` `month`, `count` de 2 a 21 | Só em ciclo maior que um mês e com cartão. Nos outros casos, omita | PG ref planos-1; CF api POST /v1/subscriptions |
| `plan.minimum_price` | Inteiro em centavos | sem equivalente | Não se aplica | P-17. Decida com o usuário se a regra de valor mínimo passa para o seu sistema | PG ref planos-1; CF api price |
| `plan.billing_type` | `prepaid`, `postpaid`, `exact_day` | sem equivalente | Não se aplica | `prepaid` é o comportamento da Chargefy: cobra no início do período. `postpaid` e `exact_day`: P-17 | PG ref planos-1; CF docs payments/subscriptions |
| `plan.billing_days` | Lista de inteiros | sem equivalente | Não se aplica | P-17 | PG ref planos-1; CF api price |
| `plan.statement_descriptor` | Texto exibido na fatura do cartão | `organization.statement_descriptor` | Texto de 5 a 22 caracteres depois de normalizado: maiúsculas, sem acento, letras, números e espaços | Não é por plano: é um nome por organização. Defina o nome e avise os clientes (P-20) | PG ref planos-1; CF api POST /v1/organizations/{id} |
| `plan.shippable` | Booleano | sem equivalente | Não se aplica | Guarde no seu sistema | PG ref planos-1; CF api product |
| `plan.status` | `active`, `inactive`, `deleted` | `product.is_active` | Booleano; não entra na criação, muda com `POST /v1/products/{id}` | `active`: nada a fazer, o produto nasce ativo. `inactive` ou `deleted`: crie só se alguma assinatura importada depende dele e desative em seguida com `is_active` `false` | PG ref planos-1; CF api POST /v1/products/{id} |
| `plan.metadata` | Objeto chave e valor | `product.metadata` | Até 50 chaves; valor texto de até 500 caracteres | Copie o que cabe e some as chaves de rastreio | PG ref metadata-1; CF docs api-reference/metadata |
| `plan.url` | Texto | sem equivalente | Não se aplica | Não leve | PG ref listar-planos-1; CF api product |
| `plan.created_at` | Data e hora UTC | sem equivalente | Não se aplica | Não leve | PG ref planos-1; CF api product |
| `plan.updated_at` | Data e hora UTC | sem equivalente | Não se aplica | Não leve | PG ref planos-1; CF api product |
| `plan.deleted_at` | Data e hora UTC | sem equivalente | Não se aplica | Não leve | PG ref planos-1; CF api product |

Os campos de valor de um `price` são imutáveis. Para mudar valor ou ciclo, crie outro preço e desative o antigo.

Um produto pode nascer já com os preços: `POST /v1/products` aceita a lista `prices`, com o mesmo formato de `POST /v1/prices` sem `product_id`. Na importação, crie os preços em chamadas separadas para ter uma linha de de-para por item.

## 5. Assinatura e item de assinatura

Destino: `POST /v1/subscriptions`. Para a base existente, a importação é a criação comum com `backdate_start_date` e `proration_behavior` igual a `none`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `subscription.id` | Texto, `sub_` mais 16 caracteres. Ex.: `sub_Hd5Kp9WmRs3TqY8f` | `subscription.metadata` | Objeto de texto para texto | Grave em `metadata.source_id`. Use também no cabeçalho `Idempotency-Key`: `mig-pagarme-subscription-sub_Hd5Kp9WmRs3TqY8f` | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.code` | Texto até 52 caracteres. Em assinatura migrada do legado, guarda o ID antigo | `subscription.metadata` | Objeto de texto para texto | Chave extra opcional, por exemplo `source_code` | PG page migração-automática-de-assinaturas-legadas-para-formato-v5; CF docs api-reference/metadata |
| `subscription.customer.id` | Texto `cus_*` da origem | `subscription.customer` | Texto `cus_*` da Chargefy, obrigatório | Troque pelo ID do de-para | PG ref assinaturas-1; CF api POST /v1/subscriptions |
| `subscription.plan.id` | Texto `plan_*` | `subscription_item.price` | Texto `price_*`, recorrente e ativo | Troque pelos preços criados a partir dos itens do plano | PG ref assinaturas-1; CF api POST /v1/subscriptions |
| `subscription.items.id` | Texto, `si_` mais 16 caracteres | `subscription_item.metadata` | Objeto de texto para texto | Grave em `metadata.source_id` do item. `si_` existe nos dois lados | PG ref item-da-assinatura-1; CF api POST /v1/subscriptions |
| `subscription.items.pricing_scheme.price` | Inteiro em centavos | `subscription_item.price` | Texto `price_*` com o mesmo valor | Se o valor do item difere do preço do catálogo, crie um preço para esse valor ou envie `price_data` no item | PG ref item-da-assinatura-1; CF api POST /v1/subscriptions |
| `subscription.items.quantity` | Inteiro | `subscription_item.quantity` | Inteiro, padrão 1 | Cópia | PG ref item-da-assinatura-1; CF api POST /v1/subscriptions |
| `subscription.items.description` | Texto | `subscription.items.description` | Texto exibido nas faturas; campo de entrada do item em `POST /v1/subscriptions` | Cópia. Sem ele, a fatura mostra o nome do preço ou do produto | PG ref item-da-assinatura-1; CF api POST /v1/subscriptions |
| `subscription.items.cycles` | Inteiro | sem equivalente | Não se aplica | Não importe item cujos ciclos terminaram | PG ref item-da-assinatura-1; CF api subscription_item |
| `subscription.items.status` | `active`, `inactive`, `deleted` | sem equivalente | Não se aplica | Importe só itens `active` | PG ref item-da-assinatura-1; CF api subscription_item |
| `subscription.interval` | `day`, `week`, `month`, `year` | `price.recurring.interval` | `day`, `week`, `month`, `year` | O ciclo vem do preço. Todos os itens de uma assinatura compartilham moeda e ciclo | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.interval_count` | A referência descreve como texto | `price.recurring.interval_count` | Inteiro | Converta para inteiro | PG ref assinaturas-1; CF api POST /v1/prices |
| `subscription.current_cycle.start_at` | Data e hora UTC. Ex.: `2026-12-01T00:00:00Z` | `subscription.backdate_start_date` | ISO 8601 com `Z` ou offset; precisa estar no passado | Cópia. Vira `current_period_start` e `start_date` | PG ref listar-assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.current_cycle.end_at` | Data e hora UTC. Ex.: `2026-12-31T23:59:59Z` | sem equivalente | Não se aplica | Não use como âncora: no exemplo oficial termina um segundo antes da próxima cobrança. Use `next_billing_at` | PG ref listar-assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.next_billing_at` | Data e hora UTC. Ex.: `2027-01-01T00:00:00Z` | `subscription.billing_cycle_anchor` | ISO 8601; precisa estar no futuro | Cópia. Vira `current_period_end` e `next_billing_at` | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.start_at` | Data e hora; só a data conta, os ciclos começam às 00:00:00 | sem equivalente | Não se aplica | Em assinatura `active`, guarde no seu sistema: `subscription.start_date` na Chargefy fica igual a `backdate_start_date` | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.payment_method` | `credit_card`, `boleto`, `cash`, `debit_card` | `subscription.collection_method` | `charge_automatically`, `send_invoice` | `credit_card` com cartão já salvo na Chargefy: `charge_automatically`. `credit_card` sem cartão na Chargefy e `boleto`: `send_invoice`. `cash` e `debit_card` não têm destino | PG ref assinaturas-1; CF api POST /v1/subscriptions |
| `subscription.card.id` | Texto, `card_` mais 16 caracteres | `subscription.default_payment_method` | Texto `pm_*` | Não há conversão de `card_*` para `pm_*`. Preencha só depois que o cliente salvar o cartão na Chargefy | PG ref cartões-1; CF api POST /v1/subscriptions |
| `subscription.boleto_due_days` | Inteiro, em dias | `subscription.days_until_due` | Inteiro; aceito só com `send_invoice` | Cópia | PG ref listar-assinaturas-1; CF api POST /v1/subscriptions |
| `subscription.installments` | Inteiro; a referência pede `1` em recorrência | `subscription.payment_settings` | Plano `fixed_count` com `count` de 2 a 21 | Omita quando for `1` | PG ref assinaturas-1; CF api POST /v1/subscriptions |
| `subscription.statement_descriptor` | Texto exibido na fatura do cartão | `organization.statement_descriptor` | Texto de 5 a 22 caracteres depois de normalizado | Nome único por organização (P-20) | PG ref assinaturas-1; CF api POST /v1/organizations/{id} |
| `subscription.discounts.value` | Número. No exemplo oficial, `10` com `discount_type` `percentage` | `discount.percent_off_basis_points` | Inteiro de 1 a 10000; `1000` é 10% | Multiplique por 100. Crie o desconto com `POST /v1/discounts` e envie o `disc_*` em `subscription.discount` | PG ref listar-assinaturas-1; CF api POST /v1/discounts |
| `subscription.discounts.discount_type` | `percentage` no exemplo oficial; outros valores não foram lidos (P-11) | `discount.type` | `percentage`, `fixed` | `percentage` vira `percentage`. Valor fixo usaria `fixed` com `amount_off` em centavos, depois de confirmada a P-11 | PG ref listar-assinaturas-1; CF api POST /v1/discounts |
| `subscription.discounts.cycles` | Inteiro: número de ciclos | `discount.duration_in_months` | Inteiro em meses, com `duration` `repeating` | Ciclos que faltam multiplicados por `interval_count`, quando `interval` é `month`. Em `year`, multiplique por 12. Em `day` e `week`, decida com o usuário. Sem `cycles`: `duration` `forever` | PG ref listar-assinaturas-1; CF api POST /v1/discounts |
| `subscription.increments` | Lista com `id` (`inc_*`), `cycles`, `value` | sem equivalente | Não se aplica | P-17. Saída prática: preço novo já com o acréscimo | PG ref listar-assinaturas-1; CF api subscription |
| `subscription.minimum_price` | Inteiro em centavos | sem equivalente | Não se aplica | P-17 | PG ref assinaturas-1; CF api subscription |
| `subscription.billing_type` | `prepaid`, `postpaid`, `exact_day` | sem equivalente | Não se aplica | `prepaid`: nada a fazer. `postpaid` e `exact_day`: P-17, decida antes de importar | PG ref assinaturas-1; CF api subscription |
| `subscription.billing_day` | Inteiro; obrigatório em `exact_day` | sem equivalente | Não se aplica | A âncora enviada em `billing_cycle_anchor` já fixa a data das próximas cobranças | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.split` | Objeto com regras percentuais; só PSP | `subscription.affiliates` | Lista com `affiliation` (`aff_*`) e `affiliate_fee_rate` em pontos-base, de 1 a 10000 | 25% vira `2500`. Cada parte precisa de afiliação ativa na Chargefy | PG ref split-na-recorrência; CF api POST /v1/subscriptions |
| `subscription.metadata` | Objeto chave e valor | `subscription.metadata` | Até 50 chaves; valor texto de até 500 caracteres | Copie o que cabe e some as chaves de rastreio | PG ref metadata-1; CF docs api-reference/metadata |
| `subscription.status` | `active`, `canceled`, `future` | `subscription.status` | `active`, `trialing`, `canceled`, `past_due`, `unpaid`, `paused`, `incomplete`, `incomplete_expired` | Não é enviado: resulta dos campos de data. Ver seção 12 | PG ref assinaturas-1; CF api subscription |
| `subscription.canceled_at` | Data e hora UTC | `subscription.canceled_at` | ISO 8601; precisa estar no passado | Cópia, no lugar de `billing_cycle_anchor`, só para importar histórico. Ver P-27 | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.currency` | `BRL` | `subscription.currency` | `brl` | Não é enviado: vem do preço | PG ref assinaturas-1; CF api subscription |
| `subscription.gateway_affiliation_id` | Texto | sem equivalente | Não se aplica | Não leve | PG ref listar-assinaturas-1; CF api subscription |
| `subscription.created_at` | Data e hora UTC | sem equivalente | Não se aplica | `subscription.created_at` na Chargefy é a data da importação | PG ref assinaturas-1; CF api subscription |
| Fim do trial (calculado) | Data e hora | `subscription.trial_end` | ISO 8601; precisa estar no futuro | Enviado no lugar de `billing_cycle_anchor`. No legado, use `current_period_end` de assinatura `trialing`. Na v5, ver P-06 | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| Confirmação de importação | Não existe na origem | `subscription.proration_behavior` | `none` | Sempre `none` na importação | CF docs payments/import-subscriptions |

Uso medido: a Chargefy tem item com `usage_type` `metered` e registros em `POST /v1/subscription-item-usage-records`, com preço por unidade e sem faixas. As rotas de uso da v5 do Pagar.me não foram localizadas (P-05).

## 6. Pedido, cobrança e meios de pagamento

Histórico não é importado. Esta tabela serve para reescrever o código que cria e lê cobranças novas. No Pagar.me, um pedido (`or_*`) gera cobranças (`ch_*`), cada uma com a última transação em `last_transaction` (`tran_*`). Na Chargefy, a cobrança direta é um `payment_intent` (`pi_*`), que gera uma `charge` (`ch_*`) por tentativa e uma `transaction` (`txn_*`) por movimento financeiro.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `order.id` | Texto, `or_` mais 16 caracteres | sem equivalente | Não se aplica | Não é importado. Mantenha a coluna da origem para consulta | PG ref pedidos-1; CF docs migrate |
| `order.code` | Texto: referência do pedido na loja | `payment_intent.metadata` | Objeto de texto para texto | Grave o número do pedido, por exemplo em `order_id`. Em checkout hospedado, use `checkout_session.client_reference_id`, de até 200 caracteres | PG ref pedidos-1; CF api POST /v1/payment-intents |
| `order.items.amount` | Inteiro em centavos por item | `payment_intent.amount` | Inteiro em centavos, até 999999999 | Some `amount` vezes `quantity` de todos os itens: o `payment_intent` recebe o total | PG ref item-do-pedido-1; CF api POST /v1/payment-intents |
| `order.items.description` | Texto | sem equivalente | Não se aplica | O `payment_intent` não recebe itens. Guarde o carrinho no seu sistema ou use `checkout_session.line_items` | PG ref item-do-pedido-1; CF api POST /v1/checkout-sessions |
| `order.customer_id` | Texto `cus_*` da origem | `payment_intent.customer` | Texto `cus_*` da Chargefy | Troque pelo de-para. Obrigatório quando há `payment_method` | PG ref criar-pedido-2; CF api POST /v1/payment-intents |
| `order.payments.payment_method` | `credit_card`, `debit_card`, `boleto`, `voucher`, `bank_transfer`, `safety_pay`, `cash`, `pix` | `payment_intent.payment_method_types` | Lista com `credit_card` ou `pix` na criação direta | `boleto` sai por fatura ou checkout hospedado. Os outros cinco valores não têm destino | PG ref visão-geral-sobre-pagamento; CF api POST /v1/payment-intents |
| `order.payments.credit_card.installments` | Inteiro | `payment_intent.payment_method_options` | `credit_card.installments.count`, de 1 a 21, limitado pelo máximo da conta | Cópia do número. Quem paga os juros vai em `installments.interest_payer`: `customer` ou `organization` | PG ref cartão-de-crédito-1; CF api POST /v1/payment-intents |
| `order.payments.credit_card.operation_type` | `auth_and_capture`, `auth_only`, `pre_auth` | `payment_intent.capture_method` | `automatic`, `manual` | `auth_and_capture` vira `automatic`. `auth_only` e `pre_auth` viram `manual` | PG ref cartão-de-crédito-1; CF api POST /v1/payment-intents |
| `order.payments.credit_card.card_id` | Texto `card_*` | `payment_intent.payment_method` | Texto `pm_*` | Sem conversão: o cartão precisa existir na Chargefy | PG ref cartão-de-crédito-1; CF api POST /v1/payment-intents |
| `order.payments.credit_card.card_token` | Texto `token_*`, válido por 60 segundos, uso único | `payment_intent.client_secret` | Texto entregue ao navegador | O fluxo inverte: o servidor cria o `payment_intent` e o navegador confirma com Chargefy.js e o `client_secret` | PG ref tokenização-1; CF docs payments/build-white-label-checkout |
| `order.payments.credit_card.statement_descriptor` | Texto: 13 caracteres em PSP, 22 em Gateway | `organization.statement_descriptor` | Texto de 5 a 22 caracteres depois de normalizado | Nome único por organização (P-20) | PG ref cartão-de-crédito-1; CF api POST /v1/organizations/{id} |
| `order.payments.credit_card.authentication` | Objeto de 3DS | sem equivalente | Não se aplica | O fluxo de cartão da Chargefy não tem etapa de desafio. Remova o tratamento | PG docs autenticação-via-3ds; CF docs payments/create-payment |
| `order.payments.credit_card.recurrence_cycle` | `first`, `subsequent` | sem equivalente | Não se aplica | Não envie: a assinatura da Chargefy cuida da recorrência | PG ref cartão-de-crédito-1; CF docs payments/subscriptions |
| `order.payments.pix.expires_in` | Inteiro em segundos | sem equivalente | Não se aplica | O código Pix da Chargefy vale 15 minutos. Gere outro com `POST /v1/payment-intents/{id}/regenerate_pix` | PG ref pix-2; CF docs payments/pix |
| `order.payments.pix.expires_at` | Data e hora, até 10 anos à frente | sem equivalente | Não se aplica | Para prazo longo, emita fatura com página hospedada | PG ref pix-2; CF docs payments/pix |
| `charge.last_transaction.qr_code` | Texto do Pix copia e cola | `payment_intent.next_action` | Objeto `pix_display_qr_code` com `qr_code`, `qr_code_url` e `expires_at` | Leia do `next_action` da resposta | PG ref pix-2; CF docs payments/pix |
| `order.payments.boleto.due_at` | Data e hora | `invoice.due_date` | Instante com `Z` ou offset; alternativa: `days_until_due` | Boleto por API sai de fatura: `POST /v1/invoices` e depois `POST /v1/invoices/{id}/issue_boleto` | PG ref boleto-1; CF api POST /v1/invoices |
| `order.payments.boleto.instructions` | Texto | `invoice.description` | Texto exibido na fatura | Aproximação: não é texto de instrução do boleto | PG ref boleto-1; CF api POST /v1/invoices |
| `order.payments.boleto.interest` | Objeto de juros; só PSP | `invoice.interest` | Objeto com `percent_per_month` | Converta a taxa da origem para percentual ao mês | PG ref boleto-1; CF api POST /v1/invoices |
| `order.payments.boleto.fine` | Objeto de multa; só PSP | `invoice.late_fee` | Objeto com `type` (`percentage`, `fixed`) e `value` | `percentage`: número percentual. `fixed`: centavos | PG ref boleto-1; CF api POST /v1/invoices |
| `order.payments.boleto.bank` | Código do banco | sem equivalente | Não se aplica | Não envie | PG ref boleto-1; CF api invoice |
| `order.payments.boleto.nosso_numero` | Texto | sem equivalente | Não se aplica | Não envie. Linha digitável e PDF vêm em `next_action.boleto_display_details` | PG ref boleto-1; CF docs payments/boleto |
| `order.payments.split` | Lista com `amount`, `type` (`flat`, `percentage`), `recipient_id`, `options` | `payment_intent.affiliates` | Lista com `affiliation` e `affiliate_fee_rate` em pontos-base | `percentage` vira pontos-base. `flat` não tem destino (P-18) | PG ref split-1; CF api POST /v1/payment-intents |
| `order.closed` | Booleano | sem equivalente | Não se aplica | Não existe pedido aberto. Crie um `payment_intent` por pagamento | PG ref pedidos-1; CF api payment_intent |
| `order.metadata` | Objeto chave e valor | `payment_intent.metadata` | Até 50 chaves; valor texto de até 500 caracteres | Cópia do que cabe | PG ref metadata-1; CF docs api-reference/metadata |
| `charge.id` | Texto, `ch_` mais 16 caracteres | sem equivalente | Não se aplica | Não é importado. A Chargefy gera `ch_*` próprio a cada tentativa | PG ref cobranças-1; CF api charge |
| `charge.amount` | Inteiro em centavos | `charge.amount` | Inteiro em centavos | Mesma unidade | PG ref cobranças-1; CF api charge |
| `charge.code` | Texto | `charge.metadata` | Cópia do `metadata` do `payment_intent` a cada tentativa | Não se grava direto na cobrança: grave no `payment_intent` | PG ref cobranças-1; CF docs api-reference/metadata |
| `charge.gateway_id` | Texto | sem equivalente | Não se aplica | Não leve. Concilie pelos IDs da Chargefy e pelo campo `number` | PG ref cobranças-1; CF api charge |
| `charge.last_transaction` | Objeto `tran_*` com dados do adquirente | `payment_intent.latest_charge` | Texto `ch_*` | O detalhe da tentativa fica na `charge`; o movimento financeiro, em `transaction` | PG ref cobranças-1; CF api payment_intent |
| `charge.status` | 8 valores | `charge.status` | `pending`, `processing`, `succeeded`, `failed`, `canceled` | Ver seção 12 | PG ref cobranças-1; CF api charge |

Limites de cobrança lidos na Chargefy: cartão à vista a partir de R$ 1,00; parcela a partir de R$ 7,00 sobre o principal; boleto de R$ 3,00 a R$ 10.000,00, com endereço completo do pagador. O mínimo efetivo de cada cobrança também depende do plano de taxas da conta; abaixo dele a confirmação devolve `400 amount_too_small` com `minimum_amount`.

Recusa de cartão na Chargefy devolve HTTP `402` com o `payment_intent` em `error.payment_intent`. O intent continua confirmável com outro cartão.

## 7. Cartão e token

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `card.id` | Texto, `card_` mais 16 caracteres | `payment_method.id` | Texto `pm_*` | Não há conversão por API. O `pm_*` nasce quando o cliente salva o cartão na Chargefy (P-01 e P-12 tratam da portabilidade) | PG ref cartões-1; CF docs payments/save-card-for-later |
| `card.last_four_digits` | Texto com 4 dígitos | `payment_method.card` | Objeto com `last4` | Não é enviado. Use para conferir, com o cliente, qual cartão foi salvo | PG ref cartões-1; CF docs payments/save-card-for-later |
| `card.first_six_digits` | Texto com 6 dígitos | sem equivalente | Não se aplica | Não leve | PG ref cartões-1; CF api payment_method |
| `card.brand` | Elo, Mastercard, Visa, Amex, JCB, Aura, Hipercard, Diners, Discover e vouchers VR, Pluxee, Ticket, Alelo | `payment_method.card` | Objeto com `brand` | Bandeiras lidas na Chargefy: Visa, Mastercard, Amex, Elo, Diners. Cliente com outra bandeira troca de cartão ou de meio | PG docs bandeiras; CF docs payments/payment-methods |
| `card.holder_name` | Texto | `payment_method.billing_details` | Objeto derivado do cliente | Não é enviado na importação | PG ref cartões-1; CF api payment_method |
| `card.exp_month` | Inteiro | `payment_method.card` | Objeto com `exp_month` | Use para priorizar a recoleta: cartão vencido na origem sai da lista de portabilidade | PG ref cartões-1; CF docs payments/save-card-for-later |
| `card.exp_year` | Inteiro | `payment_method.card` | Objeto com `exp_year` | Mesmo uso de `exp_month` | PG ref cartões-1; CF docs payments/save-card-for-later |
| `card.status` | `active`, `deleted`, `expired` | `payment_method.customer` | Texto `cus_*` ou `null` | Cartão desligado na Chargefy fica com `customer` igual a `null`. Não existe `DELETE` de `payment_method` | PG ref cartões-1; CF docs payments/save-card-for-later |
| `card.type` | `credit`, `voucher` | `payment_method.type` | `credit_card` | `voucher` não tem destino | PG ref cartões-1; CF api GET /v1/payment-methods |
| `token.id` | Texto `token_*`, criado no navegador por `tokenizecard.js` ou `POST /tokens?appId=` | `setup_intent.client_secret` | Texto entregue ao navegador | Para salvar sem cobrar: `POST /v1/setup-intents` no servidor e `confirmSetup` do Chargefy.js no navegador | PG ref criar-token-cartão-1; CF api POST /v1/setup-intents |

A carteira de cartões do Pagar.me é por conta. Na Chargefy, o `payment_method` pertence a um `customer` de uma organização.

## 8. Reembolso, captura e disputa

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `charge.id` em `DELETE /charges/{charge_id}` | Texto `ch_*` da origem | `refund.charge` | Texto `ch_*` da Chargefy; alternativa: `refund.payment_intent` | Reembolso vira objeto próprio, criado com `POST /v1/refunds`. Envie `charge` ou `payment_intent`, nunca os dois | PG ref cancelar-cobrança; CF api POST /v1/refunds |
| `amount` do cancelamento | Inteiro em centavos; ausente cancela o total | `refund.amount` | Inteiro em centavos; ausente devolve o saldo disponível | Cópia | PG ref cancelar-cobrança; CF api POST /v1/refunds |
| Código de motivo do cancelamento | Inteiro de 4000 a 4352 | `refund.reason` | `duplicate`, `fraudulent`, `requested_by_customer` ou `null` | Converta cada código usado pelo sistema para um dos três valores; sem correspondência, omita | PG ref cancelar-cobrança; CF api POST /v1/refunds |
| `amount` em `POST /charges/{charge_id}/capture` | Inteiro em centavos; aceita valor parcial | `payment_intent.amount_capturable` | Inteiro em centavos | A captura da Chargefy é integral: `POST /v1/payment-intents/{id}/capture` captura todo o valor autorizado. Autorize já o valor final | PG ref capturar-cobrança; CF docs payments/asynchronous-capture |
| Disputa em `https://api.stone.com.br/v1/disputes` | Objeto de disputa | `dispute.status` | `warning_needs_response`, `warning_under_review`, `warning_closed`, `needs_response`, `under_review`, `won`, `lost` | Disputa de venda feita no Pagar.me continua no Pagar.me. Para vendas novas, leia `dispute` e os eventos `charge.dispute.*` | PG ref get_v1-disputes; CF api dispute |
| Evidências em `https://api.stone.com.br/v1/disputes/{dispute_id}/evidences` | Arquivos e textos | `dispute.evidence` | Objeto de evidências | Envie com `POST /v1/disputes/{id}`. O prazo está em `dispute.evidence_details` | PG ref post_v1-disputes-dispute-id-evidences; CF docs payments/respond-to-disputes |

A Chargefy não reembolsa boleto. Reembolso de Pix é aceito por até 90 dias; depois, `409 refund_period_expired`. Outros conflitos: `409 refund_in_progress` e `409 charge_disputed`.

## 9. Fatura e ciclo

Faturas antigas não são importadas. A tabela serve para reescrever telas e rotinas que leem fatura.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `invoice.id` | Texto, `in_` mais 16 caracteres | `invoice.id` | Texto `inv_*` | Não é importado. O prefixo muda de `in_` para `inv_` | PG ref faturas-1; CF api invoice |
| `invoice.amount` | Inteiro em centavos | `invoice.amount_due` | Inteiro em centavos | Mesma unidade. Total com desconto e imposto: `invoice.amount_total` | PG ref faturas-1; CF api invoice |
| `invoice.status` | `pending`, `paid`, `canceled`, `scheduled`, `failed` | `invoice.status` | `draft`, `open`, `paid`, `uncollectible`, `void` | Ver seção 12 | PG ref faturas-1; CF api invoice |
| `invoice.due_at` | Data e hora UTC | `invoice.due_date` | Instante com `Z` ou offset, ou `null` | Mesmo conceito | PG ref faturas-1; CF api invoice |
| `invoice.billing_at` | Data e hora UTC | sem equivalente | Não se aplica | A data de cobrança do ciclo está em `subscription.next_billing_at` | PG ref faturas-1; CF api subscription |
| `invoice.url` | Texto: caminho relativo | `invoice.hosted_invoice_url` | URL absoluta da página da fatura | Troque o link exibido ao cliente | PG ref listar-faturas-1; CF api invoice |
| `invoice.payment_method` | `credit_card`, `boleto`, `cash` | `invoice.payment_method_types` | Lista com `credit_card`, `pix`, `boleto` | A fatura da Chargefy aceita mais de um meio na mesma página | PG ref faturas-1; CF api POST /v1/invoices |
| `invoice.subscription.id` | Texto `sub_*` | `invoice.subscription` | Texto `sub_*` ou `null` | Mesmo conceito | PG ref listar-faturas-1; CF api invoice |
| `invoice.customer.id` | Texto `cus_*` | `invoice.customer` | Texto `cus_*` | Mesmo conceito | PG ref listar-faturas-1; CF api invoice |
| `invoice.charge.id` | Texto `ch_*` | `invoice.latest_charge` | Texto `ch_*` ou `null` | Mesmo conceito | PG ref listar-faturas-1; CF api invoice |
| `invoice.total_discount` | Inteiro em centavos | `invoice.amount_discount` | Inteiro em centavos | Mesmo conceito | PG ref faturas-1; CF api invoice |
| `invoice.total_increment` | Inteiro em centavos | sem equivalente | Não se aplica | Não há acréscimo como objeto (P-17) | PG ref faturas-1; CF api invoice |
| `invoice.cycle` | Objeto `cycle_*` com `start_at`, `end_at`, `billing_at` | sem equivalente | Não se aplica | Não há objeto de ciclo. Use `subscription.current_period_start` e `subscription.current_period_end` | PG ref ciclos-1; CF api subscription |
| `invoice.canceled_at` | Data e hora UTC | `invoice.voided_at` | Instante ou `null` | Mesmo conceito | PG ref faturas-1; CF api invoice |
| `invoice.seen_at` | Data e hora UTC | sem equivalente | Não se aplica | Não leve | PG ref faturas-1; CF api invoice |

Operações: `DELETE /invoices/{invoice_id}` vira `POST /v1/invoices/{id}/void`. Pagar fatura aberta com cartão salvo é `POST /v1/invoices/{id}/pay`. `POST /subscriptions/{subscription_id}/cycles` (renovar ciclo) não tem destino lido.

## 10. Checkout e link de pagamento

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `paymentlink.type` | `order`, `subscription` | `checkout_session.mode` | `payment`, `subscription` | Não é enviado: o modo é calculado a partir dos itens | PG ref criar-link; CF api POST /v1/checkout-sessions |
| `paymentlink.cart_settings.items` | Lista de itens com valor em centavos | `payment_link.line_items` | Lista; cada item com `price_id` ou `price_data` | Crie os preços antes, ou descreva o preço no item | PG ref criar-link; CF api POST /v1/payment-links |
| `paymentlink.cart_settings.recurrence` | Objeto de recorrência | `payment_link.subscription_data` | Objeto; só em link recorrente | A recorrência vem do preço recorrente do item | PG ref criar-link; CF api POST /v1/payment-links |
| `paymentlink.payment_settings.accepted_payment_methods` | Lista com `credit_card`, `boleto`, `pix` | `payment_link.payment_method_types` | Lista com `credit_card`, `pix`, `boleto`, sem repetição | Cópia; a ordem da lista é a ordem de exibição | PG ref criar-link; CF api POST /v1/payment-links |
| `paymentlink.expires_in` | Inteiro | sem equivalente | Não se aplica | P-24. Para tirar um link do ar, desative com `payment_link.is_active` | PG ref criar-link; CF api payment_link |
| `paymentlink.max_sessions` | Inteiro | sem equivalente | Não se aplica | P-24 | PG ref criar-link; CF api payment_link |
| `paymentlink.max_paid_sessions` | Inteiro | sem equivalente | Não se aplica | P-24 | PG ref criar-link; CF api payment_link |
| `paymentlink.split_settings` | Regras de split | `payment_link.affiliates` | Lista com `affiliation` e `affiliate_fee_rate` | Só percentual | PG ref criar-link; CF api POST /v1/payment-links |
| `paymentlink.layout_settings` | Aparência do link | `payment_link.checkout_experience` | Objeto de configuração da página | Marca, cores e fonte ficam na organização | PG ref criar-link; CF api POST /v1/payment-links |
| Checkout hospedado do Pagar.me | Página por pedido | `checkout_session.url` | URL da página; a sessão expira em 24 horas | Crie com `POST /v1/checkout-sessions`, com `line_items` e `success_url` | PG docs checkout; CF api POST /v1/checkout-sessions |

Links já enviados a clientes continuam apontando para o Pagar.me. Liste onde cada link está publicado e troque um por um.

## 11. Recebedor, split, transferência, antecipação e saldo

O modelo muda. No Pagar.me, uma conta cria o pedido e divide o valor entre recebedores (`rp_*`). Na Chargefy há dois modelos, e a escolha vem antes do plano:

| Necessidade | Modelo na Chargefy | Como funciona | Fonte |
| - | - | - | - |
| Cada vendedor é dono da própria venda e a plataforma define as taxas | Chargefy for Platforms, com organização conectada `org_*` | A plataforma cria a organização com `POST /v1/organizations`, ela passa pela ativação, e cada pagamento é criado com a chave da plataforma e o cabeçalho `Organization` | CF docs platforms/connected-organizations |
| Uma venda dividida entre partes | Comissão por afiliação: lista `affiliates` com `affiliation` (`aff_*`) e `affiliate_fee_rate` | Só percentual, de 1 a 10000 pontos-base; até 8 partes em venda direta e 7 com plataforma; cada parte tem organização própria e aprovada | CF api POST /v1/payment-intents |

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `recipient.id` | Texto, `rp_` mais 16 caracteres (v5); `re_` no legado | `organization.metadata` | Objeto de texto para texto | Grave em `metadata.source_id`. Atenção: `re_` na Chargefy é reembolso | PG ref recebedores-1; CF api POST /v1/organizations |
| `recipient.name` | Texto | `organization.name` | Texto, obrigatório | Cópia | PG ref recebedores-1; CF api POST /v1/organizations |
| `recipient.email` | Texto | `organization.email` | Texto ou `null` | Cópia | PG ref recebedores-1; CF api POST /v1/organizations |
| `recipient.document` | Texto só com dígitos | `organization.document` | CPF com 11 dígitos ou CNPJ com 14; conferido pelo dígito verificador | Cópia. Criar de novo com o mesmo documento devolve a mesma organização | PG ref recebedores-1; CF api POST /v1/organizations |
| `recipient.type` | `individual`, `company` | `organization.document_type` | `cpf`, `cnpj` | `individual` vira `cpf`; `company` vira `cnpj` | PG ref recebedores-1; CF api POST /v1/organizations |
| `recipient.status` | 7 valores | `organization.activation_status` | `not_submitted`, `in_review`, `action_required`, `active`, `rejected`, `disabled` | Não é importado: cada organização passa pela ativação da Chargefy. Ver seção 12 | PG ref recebedores-1; CF api organization |
| `recipient.default_bank_account` | Objeto `ba_*` com banco, agência e conta | `organization.payout_account` | Objeto da conta para saques | Não é copiado por esta skill: a conta é declarada na ativação, pelo responsável da organização | PG ref conta-bancária-1; CF docs platforms/connected-organizations |
| `recipient.register_information` | Dados cadastrais | `organization.company` | Bloco do cadastro financeiro; pessoa física usa `organization.individual` | Reenvio pelo responsável, na sessão de ativação hospedada ou por API | PG ref criar-recebedor-1; CF api POST /v1/organizations/{id} |
| `recipient.kyc_link` | Link de prova de vida | sem equivalente | Não se aplica | A verificação é refeita na ativação da Chargefy | PG ref criar-link-recebedor; CF docs platforms/connected-organizations |
| `recipient.transfer_settings` | Objeto com `transfer_enabled`, `transfer_interval`, `transfer_day` | sem equivalente | Não se aplica | A Chargefy repassa o saldo disponível automaticamente para a conta de saque padrão. Não há saque manual | PG ref atualizar-informações-de-transferência-1; CF docs payments/payouts |
| `recipient.automatic_anticipation_settings` | Objeto de antecipação automática | sem equivalente | Não se aplica | P-19 | PG docs antecipações; CF docs payments/payouts |
| `recipient.code` | Texto | `organization.metadata` | Objeto de texto para texto | Chave extra opcional | PG ref atualizar-code-de-recebedor; CF api POST /v1/organizations |
| `recipient.metadata` | Objeto chave e valor | `organization.metadata` | Até 50 chaves | Cópia do que cabe | PG ref metadata-1; CF api POST /v1/organizations |
| `split.type` | `flat`, `percentage` | sem equivalente | Não se aplica | Só existe percentual. `flat`: P-18 | PG ref split-1; CF api POST /v1/payment-intents |
| `split.amount` | Inteiro: centavos em `flat`, percentual em `percentage` | `payment_intent.affiliates` | `affiliate_fee_rate` em pontos-base | Percentual vezes 100: 25 vira `2500` | PG ref split-1; CF api POST /v1/payment-intents |
| `split.recipient_id` | Texto `rp_*` | `payment_intent.affiliates` | `affiliation` com `aff_*` | A afiliação é criada na Chargefy para cada parte | PG ref split-1; CF docs payments/affiliates |
| `split.options.liable` | Booleano | sem equivalente | Não se aplica | P-18 | PG ref split-1; CF docs payments/affiliates |
| `split.options.charge_processing_fee` | Booleano | sem equivalente | Não se aplica | P-18 | PG ref split-1; CF docs payments/affiliates |
| `split.options.charge_remainder_fee` | Booleano | sem equivalente | Não se aplica | P-18 | PG ref split-1; CF docs payments/affiliates |
| Taxa cobrada pela plataforma | Regra de split a favor da plataforma | `organization.fee_plan` | Texto `plan_*` de um `fee_plan` | O plano de taxas é atribuído à organização conectada. Com chave de teste o campo é recusado com `400 livemode_mismatch` | PG docs pedidos-com-split; CF docs api-reference/sandbox |
| Transferência (`POST /transfers`) | Objeto de transferência | `payout.status` | `pending`, `in_transit`, `paid`, `failed`, `canceled` | Não há criação de repasse por API. Leia `GET /v1/payouts` e os eventos `payout.*` | PG ref transferências; CF api payout |
| Recebível (`GET /payables`) | Objeto com `status`, `amount`, `fee`, `payment_date` | `transaction.status` | `pending`, `paid`, `canceled`, `refunded` | Conciliação por `GET /v1/transactions`, com `amount`, `fee_amount`, `net_amount`, `available_at`, `settled_at` | PG ref recebíveis; CF api transaction |

Saldo e recebíveis em aberto no Pagar.me liquidam no Pagar.me. Não há transferência de saldo entre os provedores.

Prazo de recebimento e taxas mudam em relação à origem. A condição que vale é a contratada pela conta, visível no Dashboard em Configurações, Pagamentos, Taxas e juros. A página pública é `https://docs.chargefy.io/business-model/fees`. O usuário confirma a condição dele com o time em `https://chargefy.io/conversar` antes da primeira coorte, porque isso muda o fluxo de caixa no mês da migração. A antecipação existe e é opcional.

No sandbox, `/v1/payout-accounts` fora da ativação devolve `409 sandbox_unsupported`.

## 12. Status: lista completa

Um valor por linha. "Mais próximo" marca aproximação: o significado não é idêntico.

### 12.1 Assinatura (Core v5 e legado)

| Campo de status na origem | Valor na origem | Campo de status na Chargefy | Valor na Chargefy | Ação na migração | Fonte |
| - | - | - | - | - | - |
| `subscription.status` | `active` | `subscription.status` | `active` | Importe com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior` `none` | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.status` | `canceled` | `subscription.status` | `canceled` | Opcional: importe como histórico com `canceled_at`. Não gera cobrança, renovação nem webhook | PG ref assinaturas-1; CF docs payments/import-subscriptions |
| `subscription.status` | `future` | `subscription.status` | sem equivalente | `backdate_start_date` exige data passada. Deixe para a coorte seguinte ao início, ou crie no início com agendamento (P-16) | PG ref assinaturas-1; CF api POST /v1/subscription-schedules |
| `subscription.status` | `failed` (citado só na central de ajuda) | `subscription.status` | Mais próximo: `past_due` | Não importe até resolver P-06 e P-15. Regularize na origem primeiro | PG ajuda; CF api subscription |
| `subscription.status` (legado) | `trialing` | `subscription.status` | `trialing` | Importe com `trial_end` igual a `current_period_end` | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.status` (legado) | `paid` | `subscription.status` | `active` | `current_period_start` vira `backdate_start_date`; `current_period_end` vira `billing_cycle_anchor` | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.status` (legado) | `pending_payment` | `subscription.status` | Mais próximo: `past_due` | P-15. Regularize na origem antes de importar | PG v4 objeto-assinatura; CF api subscription |
| `subscription.status` (legado) | `unpaid` | `subscription.status` | Mais próximo: `unpaid` | P-15. Regularize ou cancele na origem | PG v4 objeto-assinatura; CF api subscription |
| `subscription.status` (legado) | `canceled` | `subscription.status` | `canceled` | Histórico com `canceled_at` | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.status` (legado) | `ended` | `subscription.status` | `canceled` | Histórico com `canceled_at` igual à data de término | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |

Status que só existem na Chargefy e que o código novo precisa tratar: `incomplete` (primeira cobrança pendente), `incomplete_expired`, `past_due`, `unpaid` e `paused`. O acesso do cliente final é decidido por `subscription.status`.

### 12.2 Pedido, cobrança e transação

| Campo de status na origem | Valor na origem | Campo de status na Chargefy | Valor na Chargefy | Ação na migração | Fonte |
| - | - | - | - | - | - |
| `order.status` | `pending` | `payment_intent.status` | `requires_action` | Não importe. Pedido pendente termina na origem | PG ref pedidos-1; CF api payment_intent |
| `order.status` | `paid` | `payment_intent.status` | `succeeded` | Histórico: não importe | PG ref pedidos-1; CF api payment_intent |
| `order.status` | `canceled` | `payment_intent.status` | `canceled` | Histórico: não importe | PG ref pedidos-1; CF api payment_intent |
| `order.status` | `failed` | `payment_intent.status` | `requires_payment_method` | No código novo, uma falha não encerra o pagamento: o intent aceita outra tentativa | PG ref pedidos-1; CF api payment_intent |
| `charge.status` | `pending` | `charge.status` | `pending` | O `payment_intent` fica em `requires_action` com `next_action` | PG ref cobranças-1; CF api charge |
| `charge.status` | `paid` | `charge.status` | `succeeded` | Libere o pedido pelo evento `payment.intent.succeeded` | PG ref cobranças-1; CF api charge |
| `charge.status` | `canceled` | `charge.status` | `canceled` | Vale para cancelamento antes do pagamento. Depois do pagamento a cobrança continua `succeeded` e existe um `refund` | PG ref cobranças-1; CF api charge |
| `charge.status` | `processing` | `charge.status` | `processing` | Aguarde o webhook | PG ref cobranças-1; CF api charge |
| `charge.status` | `failed` | `charge.status` | `failed` | Leia o motivo em `charge.payment_error` | PG ref cobranças-1; CF api charge |
| `charge.status` | `overpaid` | `charge.status` | sem equivalente | P-22 | PG ref cobranças-1; CF api charge |
| `charge.status` | `underpaid` | `charge.status` | sem equivalente | P-22 | PG ref cobranças-1; CF api charge |
| `charge.status` | `chargedback` | `dispute.status` | `needs_response` | A disputa é objeto próprio e a cobrança fica com `disputed` verdadeiro | PG page chargeback-novo-status-na-cobrança; CF api dispute |
| `last_transaction.status` (cartão) | `authorized_pending_capture` | `payment_intent.status` | `requires_capture` | Capture com `POST /v1/payment-intents/{id}/capture` | PG ref cartão-de-crédito-1; CF api payment_intent |
| `last_transaction.status` (cartão) | `not_authorized` | `charge.status` | `failed` | O intent volta a `requires_payment_method` | PG ref cartão-de-crédito-1; CF api charge |
| `last_transaction.status` (cartão) | `captured` | `charge.status` | `succeeded` | Nenhuma | PG ref cartão-de-crédito-1; CF api charge |
| `last_transaction.status` (cartão) | `partial_capture` | `charge.status` | sem equivalente | A captura é integral | PG ref cartão-de-crédito-1; CF docs payments/asynchronous-capture |
| `last_transaction.status` (cartão) | `waiting_capture` | `payment_intent.status` | Mais próximo: `processing` | Trate como em andamento e aguarde o webhook | PG ref cartão-de-crédito-1; CF api payment_intent |
| `last_transaction.status` (cartão) | `refunded` | `refund.status` | `succeeded` | A cobrança fica com `refunded` verdadeiro | PG ref cartão-de-crédito-1; CF api refund |
| `last_transaction.status` (cartão) | `voided` | `payment_intent.status` | `canceled` | Cancelamento de autorização: `POST /v1/payment-intents/{id}/cancel` | PG ref cartão-de-crédito-1; CF api payment_intent |
| `last_transaction.status` (cartão) | `partial_refunded` | `refund.status` | `succeeded` | Reembolso com `amount` menor que o total; some em `charge.amount_refunded` | PG ref cartão-de-crédito-1; CF api refund |
| `last_transaction.status` (cartão) | `partial_void` | `payment_intent.status` | sem equivalente | Não há cancelamento parcial de autorização | PG ref cartão-de-crédito-1; CF api payment_intent |
| `last_transaction.status` (cartão) | `error_on_voiding` | `payment_intent.status` | sem equivalente | O erro vem na resposta HTTP do cancelamento; trate pelo `error.code` | PG ref cartão-de-crédito-1; CF docs api-reference/errors |
| `last_transaction.status` (cartão) | `error_on_refunding` | `refund.status` | `failed` | Leia `refund.failure_reason` | PG ref cartão-de-crédito-1; CF api refund |
| `last_transaction.status` (cartão) | `waiting_cancellation` | `refund.status` | `pending` | Aguarde `refund.updated` | PG ref cartão-de-crédito-1; CF api refund |
| `last_transaction.status` (cartão) | `with_error` | `charge.status` | `failed` | Nenhuma | PG ref cartão-de-crédito-1; CF api charge |
| `last_transaction.status` (cartão) | `failed` | `charge.status` | `failed` | Nenhuma | PG ref cartão-de-crédito-1; CF api charge |
| `last_transaction.status` (Pix) | `waiting_payment` | `payment_intent.status` | `requires_action` | Mostre o QR Code de `next_action` | PG ref pix-2; CF api payment_intent |
| `last_transaction.status` (Pix) | `paid` | `payment_intent.status` | `succeeded` | Nenhuma | PG ref pix-2; CF api payment_intent |
| `last_transaction.status` (Pix) | `pending_refund` | `refund.status` | `pending` | Aguarde `refund.updated` | PG ref pix-2; CF api refund |
| `last_transaction.status` (Pix) | `refunded` | `refund.status` | `succeeded` | Nenhuma | PG ref pix-2; CF api refund |
| `last_transaction.status` (Pix) | `with_error` | `charge.status` | `failed` | Nenhuma | PG ref pix-2; CF api charge |
| `last_transaction.status` (Pix) | `failed` | `payment_intent.status` | `requires_payment_method` | Pix vencido volta a este estado, sem evento `payment.intent.canceled` | PG ref pix-2; CF docs payments/pix |
| `last_transaction.status` (boleto) | `generated` | `payment_intent.status` | `requires_action` | Dados do boleto em `next_action.boleto_display_details` | PG ref boleto-1; CF docs payments/boleto |
| `last_transaction.status` (boleto) | `viewed` | `payment_intent.status` | sem equivalente | Não há registro de visualização | PG ref boleto-1; CF api payment_intent |
| `last_transaction.status` (boleto) | `underpaid` | `payment_intent.status` | sem equivalente | P-22 | PG ref boleto-1; CF api payment_intent |
| `last_transaction.status` (boleto) | `overpaid` | `payment_intent.status` | sem equivalente | P-22 | PG ref boleto-1; CF api payment_intent |
| `last_transaction.status` (boleto) | `paid` | `payment_intent.status` | `succeeded` | Em boleto de fatura, `invoice.status` vira `paid` | PG ref boleto-1; CF api payment_intent |
| `last_transaction.status` (boleto) | `voided` | `payment_intent.status` | `canceled` | Cancelamento por `POST /v1/payment-intents/{id}/cancel_boleto` | PG ref boleto-1; CF api payment_intent |
| `last_transaction.status` (boleto) | `with_error` | `charge.status` | `failed` | Nenhuma | PG ref boleto-1; CF api charge |
| `last_transaction.status` (boleto) | `failed` | `charge.status` | `failed` | Nenhuma | PG ref boleto-1; CF api charge |
| `last_transaction.status` (boleto) | `processing` | `payment_intent.status` | `processing` | Aguarde o webhook | PG ref boleto-1; CF api payment_intent |

### 12.3 Fatura, plano, item, cartão e endereço

| Campo de status na origem | Valor na origem | Campo de status na Chargefy | Valor na Chargefy | Ação na migração | Fonte |
| - | - | - | - | - | - |
| `invoice.status` | `pending` | `invoice.status` | `open` | Fatura aberta na origem é paga na origem. Não importe | PG ref faturas-1; CF api invoice |
| `invoice.status` | `paid` | `invoice.status` | `paid` | Histórico: não importe | PG ref faturas-1; CF api invoice |
| `invoice.status` | `canceled` | `invoice.status` | `void` | Histórico: não importe | PG ref faturas-1; CF api invoice |
| `invoice.status` | `scheduled` | `invoice.status` | sem equivalente | A fatura do próximo ciclo só existe quando o ciclo vira, ou alguns dias antes em `send_invoice` | PG ref faturas-1; CF docs payments/import-subscriptions |
| `invoice.status` | `failed` | `invoice.status` | Mais próximo: `open` | Fatura com cobrança recusada continua `open` enquanto há tentativas; depois pode ir a `uncollectible` | PG ref faturas-1; CF api invoice |
| `plan.status` | `active` | `product.is_active` | `true` | Crie produto e preços | PG ref planos-1; CF api product |
| `plan.status` | `inactive` | `product.is_active` | `false` | Crie só se houver assinatura importada que dependa dele | PG ref planos-1; CF api product |
| `plan.status` | `deleted` | `product.is_active` | `false` | Mesmo critério de `inactive` | PG ref planos-1; CF api product |
| `plan.items.status` | `active` | `price.is_active` | `true` | Crie o preço | PG ref item-do-plano-1; CF api price |
| `plan.items.status` | `inactive` | `price.is_active` | `false` | Crie só se houver assinatura importada que use o item | PG ref item-do-plano-1; CF api price |
| `plan.items.status` | `deleted` | `price.is_active` | `false` | Mesmo critério de `inactive` | PG ref item-do-plano-1; CF api price |
| `card.status` | `active` | `payment_method.customer` | `cus_*` preenchido | Entra na lista de recoleta ou portabilidade | PG ref cartões-1; CF api payment_method |
| `card.status` | `deleted` | `payment_method.customer` | `null` | Fora da lista | PG ref cartões-1; CF api payment_method |
| `card.status` | `expired` | `payment_method.customer` | sem equivalente | Fora da portabilidade; o cliente cadastra outro cartão | PG ref cartões-1; CF api payment_method |
| `address.status` | `active` | `customer.billing_address` | Objeto preenchido | Use | PG ref endereços; CF api customer |
| `address.status` | `deleted` | `customer.billing_address` | sem equivalente | Não use | PG ref endereços; CF api customer |

### 12.4 Recebedor, repasse, antecipação e notificação

| Campo de status na origem | Valor na origem | Campo de status na Chargefy | Valor na Chargefy | Ação na migração | Fonte |
| - | - | - | - | - | - |
| `recipient.status` | `registration` | `organization.activation_status` | Mais próximo: `not_submitted` | Status não é importado: a organização refaz a ativação | PG ref recebedores-1; CF api organization |
| `recipient.status` | `affiliation` | `organization.activation_status` | Mais próximo: `in_review` | Mesma ação | PG ref recebedores-1; CF api organization |
| `recipient.status` | `active` | `organization.activation_status` | `active` | Só vale depois da ativação aprovada na Chargefy | PG ref recebedores-1; CF api organization |
| `recipient.status` | `refused` | `organization.activation_status` | Mais próximo: `rejected` | Não migre recebedor recusado sem falar com o usuário | PG ref recebedores-1; CF api organization |
| `recipient.status` | `suspended` | `organization.activation_status` | Mais próximo: `disabled` | Não migre sem falar com o usuário | PG ref recebedores-1; CF api organization |
| `recipient.status` | `blocked` | `organization.activation_status` | Mais próximo: `disabled` | Não migre sem falar com o usuário | PG ref recebedores-1; CF api organization |
| `recipient.status` | `inactive` | `organization.activation_status` | Mais próximo: `disabled` | Não migre | PG ref recebedores-1; CF api organization |
| `transfer.status` | `pending_transfer` | `payout.status` | `pending` | Transferência em curso termina na origem | PG ref objeto-transferência; CF api payout |
| `transfer.status` | `processing` | `payout.status` | `in_transit` | Mesma ação | PG ref objeto-transferência; CF api payout |
| `transfer.status` | `transferred` | `payout.status` | `paid` | Histórico: não importe | PG ref objeto-transferência; CF api payout |
| `transfer.status` | `failed` | `payout.status` | `failed` | Resolva na origem | PG ref objeto-transferência; CF api payout |
| `transfer.status` | `canceled` | `payout.status` | `canceled` | Histórico: não importe | PG ref objeto-transferência; CF api payout |
| `anticipation.status` | `pending` | `transaction.status` | sem equivalente | P-19. Termina na origem | PG ref objeto-antecipação; CF api transaction |
| `anticipation.status` | `pre_approved` | `transaction.status` | sem equivalente | P-19. Termina na origem | PG ref objeto-antecipação; CF api transaction |
| `anticipation.status` | `approved` | `transaction.status` | sem equivalente | P-19. Termina na origem | PG ref objeto-antecipação; CF api transaction |
| `anticipation.status` | `refused` | `transaction.status` | sem equivalente | Histórico: não importe | PG ref objeto-antecipação; CF api transaction |
| `anticipation.status` | `canceled` | `transaction.status` | sem equivalente | Histórico: não importe | PG ref objeto-antecipação; CF api transaction |
| `payable.status` | `waiting_funds` | `transaction.status` | `pending` | Recebível em aberto liquida na origem | PG ref recebíveis; CF api transaction |
| `payable.status` | `prepaid` | `transaction.status` | sem equivalente | Recebível antecipado: P-19 | PG ref recebíveis; CF api transaction |
| `payable.status` | `paid` | `transaction.status` | `paid` | Histórico: não importe | PG ref recebíveis; CF api transaction |
| `hook.status` | `pending` | `event.type` | sem equivalente | O estado de entrega não está no evento: consulte `GET /v1/events?delivery_success=false` | PG ref visão-geral-sobre-webhooks; CF api GET /v1/events |
| `hook.status` | `sent` | `event.type` | sem equivalente | Mesma consulta | PG ref visão-geral-sobre-webhooks; CF api GET /v1/events |
| `hook.status` | `failed` | `event.type` | sem equivalente | Mesma consulta | PG ref visão-geral-sobre-webhooks; CF api GET /v1/events |

### 12.5 Legado v1 a v4: transação e postback

| Campo de status na origem | Valor na origem | Campo de status na Chargefy | Valor na Chargefy | Ação na migração | Fonte |
| - | - | - | - | - | - |
| `transaction.status` (legado) | `processing` | `payment_intent.status` | `processing` | Aguarde o webhook | PG v4 status-das-transacoes; CF api payment_intent |
| `transaction.status` (legado) | `authorized` | `payment_intent.status` | `requires_capture` | No legado a captura ocorre em até 5 dias | PG v4 status-das-transacoes; CF api payment_intent |
| `transaction.status` (legado) | `paid` | `payment_intent.status` | `succeeded` | Histórico: não importe | PG v4 status-das-transacoes; CF api payment_intent |
| `transaction.status` (legado) | `refunded` | `refund.status` | `succeeded` | Histórico: não importe | PG v4 status-das-transacoes; CF api refund |
| `transaction.status` (legado) | `waiting_payment` | `payment_intent.status` | `requires_action` | Boleto ou Pix em aberto termina na origem | PG v4 status-das-transacoes; CF api payment_intent |
| `transaction.status` (legado) | `pending_refund` | `refund.status` | `pending` | Termina na origem | PG v4 status-das-transacoes; CF api refund |
| `transaction.status` (legado) | `refused` | `payment_intent.status` | `requires_payment_method` | A cobrança fica `failed` | PG v4 status-das-transacoes; CF api payment_intent |
| `transaction.status` (legado) | `chargedback` | `dispute.status` | `needs_response` | Disputa antiga continua na origem | PG v4 status-das-transacoes; CF api dispute |
| `transaction.status` (legado) | `analyzing` | `payment_intent.status` | sem equivalente | P-21 | PG v4 status-das-transacoes; CF api payment_intent |
| `transaction.status` (legado) | `pending_review` | `payment_intent.status` | sem equivalente | P-21 | PG v4 status-das-transacoes; CF api payment_intent |
| `postback.status` (legado) | `processing` | `event.type` | sem equivalente | Estado de entrega: consulte `GET /v1/events` | PG v4 postbacks; CF api GET /v1/events |
| `postback.status` (legado) | `waiting_retry` | `event.type` | sem equivalente | Mesma consulta | PG v4 postbacks; CF api GET /v1/events |
| `postback.status` (legado) | `pending_retry` | `event.type` | sem equivalente | Mesma consulta | PG v4 postbacks; CF api GET /v1/events |
| `postback.status` (legado) | `failed` | `event.type` | sem equivalente | Mesma consulta, com `delivery_success=false` | PG v4 postbacks; CF api GET /v1/events |
| `postback.status` (legado) | `success` | `event.type` | sem equivalente | Mesma consulta | PG v4 postbacks; CF api GET /v1/events |

## 13. Legado v1 a v4

Se a base ainda está no legado, mapeie direto para a Chargefy. Não é preciso passar pela v5.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `customer.id` | Inteiro | `customer.metadata` | Objeto de texto para texto | Converta para texto e grave em `metadata.source_id` | PG v4 objeto-cliente; CF docs api-reference/metadata |
| `customer.external_id` | Texto | `customer.metadata` | Objeto de texto para texto | Chave extra opcional, por exemplo `external_id` | PG v4 objeto-cliente; CF docs api-reference/metadata |
| `customer.name` | Texto | `customer.name` | Texto ou `null` | Cópia | PG v4 objeto-cliente; CF api POST /v1/customers |
| `customer.email` | Texto; o legado aceita vários clientes com o mesmo e-mail | `customer.email` | Texto, obrigatório | Cópia. Decida com o usuário se clientes repetidos são unidos antes de importar | PG ajuda; CF api POST /v1/customers |
| `customer.type` | `individual`, `corporation` | sem equivalente | Não se aplica | O tipo sai de `document_type` | PG v4 objeto-cliente; CF api customer |
| `customer.documents` | Lista com `type` e `number` | `customer.document` | CPF ou CNPJ só com dígitos | Use o primeiro documento do tipo CPF ou CNPJ | PG v4 objeto-cliente; CF api POST /v1/customers |
| `customer.phone_numbers` | Lista em E.164. Ex.: `+5511999990000` | `customer.phone` | Texto em formato internacional | Use o primeiro número | PG v4 objeto-cliente; CF api POST /v1/customers |
| `customer.birthday` | Data | sem equivalente | Não se aplica | Guarde no seu sistema | PG v4 objeto-cliente; CF api customer |
| `customer.country` | Texto com duas letras | `customer.billing_address.country` | ISO de duas letras | Só quando houver endereço completo para enviar | PG v4 objeto-cliente; CF api POST /v1/customers |
| `plan.id` | Inteiro | `product.metadata` | Objeto de texto para texto | Converta para texto e grave em `metadata.source_id` | PG v4 objeto-plano; CF api POST /v1/products |
| `plan.name` | Texto | `product.name` | Texto, obrigatório | Cópia | PG v4 objeto-plano; CF api POST /v1/products |
| `plan.amount` | Inteiro em centavos | `price.unit_amount` | Inteiro em centavos | Cópia | PG v4 objeto-plano; CF api POST /v1/prices |
| `plan.days` | Inteiro: dias entre cobranças. Ex.: `30` | `price.recurring.interval_count` | Inteiro, com `price.recurring.interval` igual a `day` | `30` dias não é mês de calendário. Para preservar as datas, use `day` com `30`. Só troque para `month` com decisão do usuário | PG v4 objeto-plano; CF api POST /v1/prices |
| `plan.trial_days` | Inteiro | `price.recurring.trial_period_days` | Inteiro a partir de 1 | Cópia quando maior que zero | PG v4 objeto-plano; CF api POST /v1/prices |
| `plan.charges` | Inteiro: número de cobranças do plano | `subscription.cancel_at` | Instante futuro | Calcule a data da última cobrança que falta e envie em `cancel_at` na assinatura | PG v4 objeto-plano; CF api POST /v1/subscriptions |
| `plan.installments` | Inteiro | `subscription.payment_settings` | Plano `fixed_count` de 2 a 21 | Só em ciclo maior que um mês | PG v4 objeto-plano; CF api POST /v1/subscriptions |
| `plan.payment_methods` | Lista com `credit_card`, `boleto` | `subscription.collection_method` | `charge_automatically`, `send_invoice` | Mesma regra da v5 | PG v4 objeto-plano; CF api POST /v1/subscriptions |
| `plan.invoice_reminder` | Inteiro, em dias | sem equivalente | Não se aplica | Os lembretes de fatura são configurados na organização | PG v4 objeto-plano; CF api POST /v1/invoices |
| `subscription.id` | Inteiro | `subscription.metadata` | Objeto de texto para texto | Converta para texto. Chave de idempotência: `mig-pagarme-subscription-<id>` | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.current_period_start` | Data e hora | `subscription.backdate_start_date` | ISO 8601; precisa estar no passado | Cópia, com fuso explícito | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.current_period_end` | Data e hora | `subscription.billing_cycle_anchor` | ISO 8601; precisa estar no futuro | Cópia. Em `trialing`, vai em `trial_end` | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.payment_method` | `credit_card`, `boleto` | `subscription.collection_method` | `charge_automatically`, `send_invoice` | Mesma regra da v5 | PG v4 objeto-assinatura; CF api POST /v1/subscriptions |
| `subscription.card` | Objeto com `id` no formato `card_` mais 25 caracteres | `subscription.default_payment_method` | Texto `pm_*` | Sem conversão | PG v4 objeto-cartão; CF api POST /v1/subscriptions |
| `subscription.postback_url` | URL | `webhook_endpoint.url` | URL `https` pública | O endpoint é cadastrado uma vez na organização, não por assinatura | PG v4 postbacks; CF api POST /v1/webhook-endpoints |
| `subscription.fine` | Multa | sem equivalente | Não se aplica | A fatura de renovação da Chargefy não tem multa nem juros | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.interest` | Juros | sem equivalente | Não se aplica | Mesma regra de `fine` | PG v4 objeto-assinatura; CF docs payments/import-subscriptions |
| `subscription.metadata` | Objeto | `subscription.metadata` | Até 50 chaves | Cópia do que cabe | PG v4 objeto-assinatura; CF docs api-reference/metadata |
| `transaction.id` | Inteiro | sem equivalente | Não se aplica | Histórico não é importado | PG v4 objeto-transaction; CF docs migrate |
| `transaction.card_hash` | Texto gerado no navegador com a `encryption_key` | `payment_intent.client_secret` | Texto entregue ao navegador | Chargefy.js com `client_secret` | PG v4 gerando-card_hash-manualmente; CF docs payments/build-white-label-checkout |
| `transaction.split_rules` | Lista `sr_*` com `percentage` ou `amount` e `recipient_id` (`re_*`) | `payment_intent.affiliates` | Lista com `affiliation` e `affiliate_fee_rate` | Só percentual (P-18) | PG v4 criar-transacao; CF api POST /v1/payment-intents |

O Pagar.me informa que as versões v1 a v4 estão sendo descontinuadas e que assinaturas legadas são migradas para a v5 com novo ID, guardando o ID antigo em `code`. Antes de exportar do legado, confirme com o usuário em qual versão a base está hoje.

## 14. Lacunas consolidadas

Leve esta lista ao plano. Para cada item em uso no projeto, registre a decisão.

| Recurso em uso no Pagar.me | Situação na Chargefy | Decisões possíveis |
| - | - | - |
| Cartão de débito e voucher | Fora do escopo lido | Oferecer Pix ou cartão de crédito |
| `cash`, `bank_transfer`, `safety_pay` | Sem destino | Manter na origem por um período, ou encerrar |
| Histórico de pedidos, cobranças e faturas | Não é importado | Guardar a exportação e manter acesso de leitura à origem |
| Cartões salvos | Sem importação por API | Portabilidade (P-01, P-12) ou recoleta |
| Pix com validade longa | Código de 15 minutos | Fatura com página hospedada, ou regenerar o código |
| Boleto em criação direta de pagamento | Só por fatura ou checkout hospedado | Usar fatura |
| Captura parcial | Captura integral | Autorizar o valor final |
| Desafio 3DS | Não há etapa de desafio | Remover o tratamento |
| Vários meios ou compradores no mesmo pedido | Sem destino | Um pagamento por meio |
| `billing_type` `postpaid` e `exact_day`, `minimum_price`, `increments` | Sem destino (P-17) | Remodelar o plano com o usuário |
| Preço por pacote, volume ou faixa | Sem destino (P-17) | Preço unitário, ou cálculo no seu sistema com item medido |
| Split de valor fixo | Só percentual (P-18) | Converter para percentual, ou repassar por fora |
| Saque manual e transferência entre recebedores | Repasse automático | Ajustar a rotina do financeiro |

## 15. Pendências deste arquivo

Cada item está marcado `A confirmar`. Não preencha por dedução. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-01 (suporte do Pagar.me): o Pagar.me exporta a base de cartões para outro provedor certificado PCI? Por qual canal, com quais requisitos e em qual formato?
- P-05 (suporte do Pagar.me): quais são as rotas da v5 para listar cartões de um cliente e para ler descontos, incrementos e uso de uma assinatura?
- P-06 (suporte do Pagar.me): durante o trial, a assinatura da v5 fica com `status` `future` e `start_at` no fim do trial? O que significa o status `failed`, citado na central de ajuda e ausente da referência?
- P-10 (suporte do Pagar.me e usuário): na v5, quem calcula os juros do parcelamento? A referência lida mostra `installments` como número e não descreve juros por API. Se o seu sistema soma os juros no `amount`, pare de somar ao usar `interest_payer` `customer`.
- P-11 (suporte do Pagar.me): quais valores `discount_type` aceita além de `percentage`?
- P-12 (produto da Chargefy): a Chargefy recebe uma base de cartões exportada por outro provedor certificado PCI? Qual é o processo?
- P-13 (produto da Chargefy): qual é o mínimo de `price.unit_amount`? A descrição de `POST /v1/prices` diz inteiro `0` ou a partir de `500`; o schema diz mínimo `0` e a descrição do campo diz que valores positivos começam em `1`.
- P-15 (produto da Chargefy): como importar uma assinatura inadimplente? A importação cria `active`, `trialing` ou `canceled`.
- P-16 (produto da Chargefy): um agendamento criado com `customer` e `start_date` futuro cria a assinatura só na data de início, sem cobrança antes?
- P-17 (produto da Chargefy): há como reproduzir `billing_type` `postpaid` e `exact_day`, `minimum_price`, `increments` e preço por `package`, `volume` ou `tier`?
- P-18 (produto da Chargefy): há split de valor fixo? Em afiliação e em organização conectada, quem arca com taxa, chargeback e resto de arredondamento (equivalentes de `liable`, `charge_processing_fee`, `charge_remainder_fee`)?
- P-19 (produto da Chargefy): a antecipação pode ser contratada e consultada por API?
- P-20 (produto da Chargefy): o `statement_descriptor` da organização vale para toda cobrança de cartão, inclusive renovação de assinatura e pagamento direto? Existe prefixo fixo no texto?
- P-21 (produto da Chargefy): há antifraude configurável, validação do cartão ao salvar, atualização automática de cartão vencido e token de bandeira?
- P-22 (produto da Chargefy): o que acontece com boleto pago com valor diferente do emitido?
- P-23 (produto da Chargefy): quais dados do cliente o Pix exige em `POST /v1/payment-intents`? O Pagar.me exige nome, e-mail, documento e telefone.
- P-24 (produto da Chargefy): um link de pagamento aceita limite de usos ou data de expiração?
- P-27 (produto da Chargefy): o schema de `POST /v1/subscriptions` no OpenAPI não lista `canceled_at` em `properties`, mas a descrição da operação e o guia de importação usam o campo. Vale o guia?
- P-29 (produto da Chargefy): a descrição de `POST /v1/customers` aceita `street`, `number`, `complement` e `neighborhood` em `billing_address`, mas o schema só lista `line1`, `line2`, `city`, `state`, `postal_code` e `country`. De qual campo sai o bairro que o boleto exige? Até a resposta, envie os dois formatos e emita um boleto de teste no sandbox.
