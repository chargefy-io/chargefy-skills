# Mapeamento de objetos: Stripe para Chargefy

**Para que serve.** Dizer, campo a campo e status a status, para onde vai cada dado da Stripe na Chargefy, em que formato, com qual transformação e o que fazer quando não existe destino.

**Quando ler.** Na fase 2 (mapeamento), antes de escrever qualquer script de importação ou reescrever uma chamada. Volte aqui sempre que um campo do inventário não tiver destino óbvio.

**Resumo.**

- As duas APIs usam os mesmos nomes de objeto e quase os mesmos status. Mudam caminhos (hífen no lugar de underscore), formato do corpo (JSON no lugar de form-encoded), datas (ISO 8601 no lugar de Unix) e vários nomes de campo.
- A Chargefy só processa `brl`. Preço, cupom ou assinatura em outra moeda não tem destino.
- São importados: clientes, produtos, preços, cupons, códigos promocionais e assinaturas. Pagamentos, faturas, reembolsos, disputas, repasses e extrato ficam na Stripe.
- Cartão salvo (`pm_...`, `card_...`) não migra pela API. O `pm_...` da Stripe nunca funciona na Chargefy.
- Connect vira Chargefy for Platforms com outro modelo: a taxa da plataforma vem do plano de taxas da organização, e não há transferência por cobrança.
- As tabelas de status listam todos os valores que a referência da Stripe documenta, com o valor da Chargefy e a ação de migração.

## Sumário

1. Como ler as tabelas
2. Convenções da API
3. Recursos e endpoints
4. Objetos importados, campo a campo
5. Objetos que só mudam no código, campo a campo
6. Status: lista completa
7. Métodos brasileiros: Pix, boleto e parcelamento
8. Comportamentos de Billing
9. Recursos da Stripe sem equivalente
10. Pendências deste arquivo

## 1. Como ler as tabelas

As tabelas de campo têm seis colunas: origem, formato na origem, destino na Chargefy, formato na Chargefy, transformação e fonte. Quando não há destino, a coluna de destino diz `sem equivalente` e a transformação diz a ação: guardar em `metadata`, manter no sistema do cliente ou descartar, com o motivo.

Abrangência: nos objetos importados (seção 4) há uma linha para cada campo do objeto na referência da Stripe lida em 2026-12-14. Nos objetos que não são importados (seção 5) há uma linha para cada campo de requisição ou de leitura que a reescrita do código usa.

Datas: na Stripe todo timestamp é inteiro Unix em segundos, UTC. Na Chargefy toda data é texto ISO 8601 com fuso, como `2026-12-14T15:30:00Z`. A transformação "Unix para ISO" é `new Date(valor * 1000).toISOString()` em JavaScript ou `datetime.fromtimestamp(valor, tz=timezone.utc).isoformat()` em Python.

Metadata de rastreio: todo objeto criado pela importação recebe `metadata.migrated_from = "stripe"`, `metadata.source_id` (o ID na Stripe), `metadata.source_object` (o tipo na Stripe, como `customer`) e `metadata.migration_batch` (o lote, como `2026-12-14-coorte-1`).

Códigos da coluna Fonte:

| Código | Página |
| - | - |
| C-OAS | Contrato OpenAPI da Chargefy: `https://docs.chargefy.io/openapi.json` (objeto ou operação citada na linha) |
| C-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| C-MET | `https://docs.chargefy.io/api-reference/metadata` |
| C-DAT | `https://docs.chargefy.io/api-reference/dates-timezones-currencies` |
| C-ERR | `https://docs.chargefy.io/api-reference/errors` |
| C-RL | `https://docs.chargefy.io/api-reference/rate-limits` |
| C-AUTH | `https://docs.chargefy.io/api-reference/authentication` |
| C-SBX | `https://docs.chargefy.io/api-reference/sandbox` |
| C-PIX | `https://docs.chargefy.io/payments/pix` |
| C-BOL | `https://docs.chargefy.io/payments/boleto` |
| C-PARC | `https://docs.chargefy.io/payments/installments` |
| C-SUBS | `https://docs.chargefy.io/payments/subscriptions` |
| C-SUBPIX | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| C-REC | `https://docs.chargefy.io/payments/revenue-recovery` |
| C-PORT | `https://docs.chargefy.io/payments/customer-portal` |
| C-USO | `https://docs.chargefy.io/payments/usage-based-billing` |
| C-JS | `https://docs.chargefy.io/api/chargefy-js` |
| C-PLAT | `https://docs.chargefy.io/platforms/overview` e páginas `platforms/*` |
| C-BAL | `https://docs.chargefy.io/payments/balance` |
| C-PO | `https://docs.chargefy.io/payments/payouts` |
| C-FEES | `https://docs.chargefy.io/business-model/fees` |
| C-DISP | `https://docs.chargefy.io/payments/respond-to-disputes` |
| S-API | `https://docs.stripe.com/api` |
| S-KEYS | `https://docs.stripe.com/keys` |
| S-VER | `https://docs.stripe.com/api/versioning` |
| S-RL | `https://docs.stripe.com/rate-limits` |
| S-META | `https://docs.stripe.com/api/metadata` |
| S-CUS | `https://docs.stripe.com/api/customers/object` |
| S-TAX | `https://docs.stripe.com/api/tax_ids/object` |
| S-PROD | `https://docs.stripe.com/api/products/object` |
| S-PRICE | `https://docs.stripe.com/api/prices/object` |
| S-CPN | `https://docs.stripe.com/api/coupons/object` |
| S-PROMO | `https://docs.stripe.com/api/promotion_codes/object` |
| S-SUB | `https://docs.stripe.com/api/subscriptions/object` |
| S-SI | `https://docs.stripe.com/api/subscription_items/object` |
| S-SCH | `https://docs.stripe.com/api/subscription_schedules/object` |
| S-INV | `https://docs.stripe.com/api/invoices/object` |
| S-PI | `https://docs.stripe.com/api/payment_intents/object` |
| S-SETI | `https://docs.stripe.com/api/setup_intents/object` |
| S-PM | `https://docs.stripe.com/api/payment_methods/list` |
| S-CH | `https://docs.stripe.com/api/charges/object` |
| S-CS | `https://docs.stripe.com/api/checkout/sessions/object` |
| S-PL | `https://docs.stripe.com/api/payment-link/object` |
| S-REF | `https://docs.stripe.com/api/refunds/object` |
| S-DIS | `https://docs.stripe.com/api/disputes/object` |
| S-PO | `https://docs.stripe.com/api/payouts/object` |
| S-BT | `https://docs.stripe.com/api/balance_transactions/object` |
| S-BASIL | `https://docs.stripe.com/changelog/basil` e as páginas de mudança de `2025-03-31` |
| S-CON | `https://docs.stripe.com/connect/charges` e `https://docs.stripe.com/connect/authentication` |
| S-PIX | `https://docs.stripe.com/payments/pix` |
| S-PIXA | `https://docs.stripe.com/payments/pix/pix-automatico` |
| S-BOL | `https://docs.stripe.com/payments/boleto` |
| S-INST | `https://docs.stripe.com/payments/installments` |
| S-SR | `https://docs.stripe.com/billing/revenue-recovery/smart-retries` |
| S-PORT | `https://docs.stripe.com/customer-management` |
| S-JS | `https://docs.stripe.com/js` e `https://docs.stripe.com/security/guide` |
| S-TC | `https://docs.stripe.com/billing/testing/test-clocks` |
| S-USO | `https://docs.stripe.com/billing/subscriptions/usage-based` |
| S-TRIAL | `https://docs.stripe.com/billing/subscriptions/trials` |

## 2. Convenções da API

| Tema | Stripe | Chargefy | Transformação | Fonte |
| - | - | - | - | - |
| Base URL | `https://api.stripe.com` | `https://api.chargefy.io/v1` | Trocar o host em toda chamada | S-API, C-OAS |
| Autenticação | HTTP Basic com a chave como usuário, ou `Authorization: Bearer` | Só `Authorization: Bearer <chave>` | Código que usa Basic passa a enviar Bearer | S-API, C-AUTH |
| Chave secreta | `sk_test_...`, `sk_live_...`. Restrita: `rk_test_...`, `rk_live_...` | `ch_test_...`, `ch_live_...`, com escopo `read`, `write` ou `admin` | Variável nova: `CHARGEFY_API_KEY` | S-KEYS, C-AUTH |
| Chave publicável | `pk_test_...`, `pk_live_...` | `pk_test_...`, `pk_live_...` | Mesmo prefixo, valor diferente. Variável nova, sem reaproveitar a da Stripe | S-KEYS, C-AUTH |
| Corpo da requisição | `application/x-www-form-urlencoded` | `application/json` | Reescrever a serialização: `items[0][price]=...` vira `{"items":[{"price":"..."}]}` | S-API, C-OAS |
| Atualização | `POST` no recurso | `POST` no recurso, com merge de campos. Não existem `PUT` nem `PATCH` | Nenhuma | S-API, C-OAS |
| Caminhos | Underscore e barra, como em `payment_intents` e `checkout/sessions` | Hífen, como em `payment-intents` e `checkout-sessions` | Trocar cada caminho pela seção 3 | S-API, C-OAS |
| Datas | Inteiro Unix em segundos: `created`, `current_period_end` | Texto ISO 8601 com fuso: `created_at`, `current_period_end` | Unix para ISO na escrita e ISO para o tipo do banco na leitura | S-API, C-DAT |
| Valores | Inteiro na menor unidade. R$ 149,90 é `14990` | Inteiro em centavos. R$ 149,90 é `14990` | Nenhuma em `brl` | S-API, C-DAT |
| Moeda | Uma por objeto, entre as moedas aceitas pela Stripe | Só `brl`. Outra responde `400 unsupported_currency` | Objeto em outra moeda não é importado | S-PRICE, C-ERR |
| Percentual de desconto | Número decimal: um quarto de desconto é `percent_off: 25` | Basis points inteiros: um quarto de desconto é `percent_off_basis_points: 2500` | Multiplicar por 100 e arredondar para inteiro | S-CPN, C-OAS |
| Versão da API | Versão datada por conta, por SDK ou pelo header `Stripe-Version`. Atual em 2026-12-14: `2026-11-18.endive` | Só `/v1`, sem versão por requisição | O formato exportado da Stripe depende da versão fixada | S-VER, C-OAS |
| Ambiente | Chave de teste ou de produção na mesma URL | Chave de teste ou de produção na mesma URL. O campo `livemode` confirma | Nenhuma | S-KEYS, C-SBX |
| Metadata | Até 50 chaves, chave de até 40 caracteres, valor de até 500. A atualização mescla | Até 50 chaves, chave de 1 a 40 caracteres entre `a-z`, `A-Z`, `0-9`, `_`, `-` e `.`, valor texto de até 500. A atualização substitui o objeto inteiro, exceto em disputa | Renomear chaves fora do padrão. Reservar 4 chaves para o rastreio | S-META, C-MET |
| Limite de requisições | 100 por segundo em produção e 25 por segundo no sandbox | Por chave de organização: 120 consultas e 120 escritas por minuto, 40 chamadas em 10 segundos, 12 consultas idênticas por minuto | Reduzir a concorrência dos scripts e esperar o `Retry-After` | S-RL, C-RL |
| SDK de servidor | Mantidos pela Stripe para Ruby, Python, PHP, Java, Node, Go e .NET | Não existe. REST direto, ou tipos gerados do OpenAPI | Trocar chamadas do SDK por HTTP | S-API, C-OAS |

## 3. Recursos e endpoints

Os caminhos da coluna da Stripe valem em `https://api.stripe.com`. Os da coluna da Chargefy valem em `https://api.chargefy.io`. Eles diferem no separador: underscore e barra na Stripe, hífen na Chargefy.

| Recurso na Stripe (em `api.stripe.com`) | Recurso na Chargefy | O que muda | Fonte |
| - | - | - | - |
| `customers` | `/v1/customers` | `email` obrigatório. Documento vai no próprio cliente | S-CUS, C-OAS |
| `customers/search` | `/v1/customers/search` | Stripe pagina com `page`. Chargefy usa `starting_after` | S-API, C-OAS |
| `customers/{id}/tax_ids` | campos `document` e `document_type` de `/v1/customers` | Um documento por cliente | S-TAX, C-OAS |
| `products` | `/v1/products` | `active` vira `is_active`. `images[]` vira `image_url` | S-PROD, C-OAS |
| `prices` | `/v1/prices` | `product` vira `product_id` na criação | S-PRICE, C-OAS |
| `coupons` | `/v1/discounts` | Percentual em basis points | S-CPN, C-OAS |
| `promotion_codes` | `/v1/discount-codes` | `promotion.coupon` vira `discount_id` | S-PROMO, C-OAS |
| `payment_intents` | `/v1/payment-intents` | Tipos aceitos na criação direta: `credit_card` e `pix` | S-PI, C-OAS |
| `setup_intents` | `/v1/setup-intents` | Só `credit_card` | S-SETI, C-OAS |
| `payment_methods` | `/v1/payment-methods` | Sem criação por API. Listar exige `customer`. Só `metadata` é editável | S-PM, C-OAS |
| `charges` | `/v1/charges` | Somente leitura | S-CH, C-OAS |
| `checkout/sessions` | `/v1/checkout-sessions` | `mode` é calculado pela Chargefy e não é enviado | S-CS, C-OAS |
| `payment_links` | `/v1/payment-links` | `line_items[].price` vira `line_items[].price_id` | S-PL, C-OAS |
| `subscriptions` | `/v1/subscriptions` | Todos os itens com a mesma moeda e o mesmo intervalo | S-SUB, C-OAS |
| `subscription_items` | `/v1/subscription-items` | Mesmo conceito | S-SI, C-OAS |
| `subscription_schedules` | `/v1/subscription-schedules` | Criar, consultar, listar, `cancel` e `release`. Sem rota de atualização no contrato | S-SCH, C-OAS |
| `invoices` | `/v1/invoices` | Ações `finalize`, `pay`, `send`, `void`, `mark_uncollectible`, `issue_boleto` | S-INV, C-OAS |
| prévia de fatura | `/v1/invoice-previews` | Caminho próprio | S-BASIL, C-OAS |
| `billing/meters` e `billing/meter_events` | `/v1/subscription-item-usage-records` | Uso lançado por item de assinatura, não por cliente | S-USO, C-USO |
| `billing_portal/sessions` | `/v1/customer-portal-sessions` | Ações do portal são fixas | S-PORT, C-PORT |
| `refunds` | `/v1/refunds` | Um reembolso em andamento por cobrança | S-REF, C-OAS |
| `disputes` | `/v1/disputes` | Prazo de defesa de 6 dias corridos | S-DIS, C-DISP |
| `payouts` | `/v1/payouts` | Somente leitura. Repasse automático | S-PO, C-PO |
| `balance_transactions` | `/v1/transactions` | Tipos e status próprios | S-BT, C-OAS |
| `balance` | sem equivalente | O saldo é a soma de `net_amount` das transactions | S-API, C-BAL |
| `events` | `/v1/events` | Filtros `type`, `object_type`, `related_object`, `delivery_success`, `created_at[gte]` | S-API, C-OAS |
| `webhook_endpoints` | `/v1/webhook-endpoints` | Sem wildcard. `events_from` é imutável depois da criação | S-API, C-OAS |
| `accounts` | `/v1/organizations` | Cadastro financeiro refeito na Chargefy | S-CON, C-PLAT |
| onboarding hospedado do Connect | `/v1/activation-sessions` | Sessão de ativação por organização | S-CON, C-PLAT |
| `transfers` | sem equivalente | Não há transferência arbitrária entre saldos | S-CON, C-PLAT |
| `application_fees` | `/v1/fee-plans` (somente leitura) | A taxa vem do plano da organização | S-CON, C-PLAT |
| `files` | `/v1/files` | `purpose` próprio de cada uso, como `product_image` e `dispute_evidence` | S-API, C-OAS |

## 4. Objetos importados, campo a campo

### 4.1 Customer

Destino: `POST /v1/customers`. Só `email` é obrigatório.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `customer.id` | string com prefixo `cus_` | `customer.id` | string com prefixo `cus_`, gerada pela Chargefy | Não enviar. Gravar o par no de-para e copiar o ID da Stripe em `metadata.source_id` | S-CUS, C-OAS |
| `customer.object` | string, sempre `customer` | `customer.object` | constante `customer` | Não enviar. Usar em `metadata.source_object` | S-CUS, C-OAS |
| `customer.email` | string, pode ser nulo | `customer.email` | string obrigatória, mínimo 1 caractere, gravada em minúsculas | Copiar. Cliente sem e-mail não é criado: pedir decisão do usuário | S-CUS, C-OAS |
| `customer.name` | string, pode ser nulo | `customer.name` | string ou nulo | Copiar | S-CUS, C-OAS |
| `customer.business_name` | string, pode ser nulo | `customer.billing_name` | string ou nulo: razão social ou nome de cobrança | Copiar quando o cliente for pessoa jurídica | S-CUS, C-OAS |
| `customer.individual_name` | string, pode ser nulo | `customer.name` | string ou nulo | Usar só quando `name` estiver vazio | S-CUS, C-OAS |
| `customer.phone` | string livre, pode ser nulo | `customer.phone` | string no formato internacional, como `+5511999990000`. Número sem `+` é lido como brasileiro | Remover máscara e prefixar `+55` quando faltar o código do país | S-CUS, C-OAS |
| `customer.address.line1` | string, pode ser nulo | `customer.billing_address.line1` | string | Copiar | S-CUS, C-OAS |
| `customer.address.line2` | string, pode ser nulo | `customer.billing_address.line2` | string | Copiar | S-CUS, C-OAS |
| `customer.address.city` | string, pode ser nulo | `customer.billing_address.city` | string | Copiar | S-CUS, C-OAS |
| `customer.address.state` | string livre, pode ser nulo | `customer.billing_address.state` | string. Em `BR`, a sigla da UF, como `SP` | Converter nome de estado para a sigla | S-CUS, C-OAS |
| `customer.address.postal_code` | string, pode ser nulo | `customer.billing_address.postal_code` | string, com ou sem máscara. Precisa combinar com `country` | Copiar. CEP que não existe no país responde `400 postal_code_country_mismatch` | S-CUS, C-ERR |
| `customer.address.country` | string, código de 2 letras, pode ser nulo | `customer.billing_address.country` | string, código ISO de 2 letras, como `BR` | Copiar em maiúsculas | S-CUS, C-OAS |
| `customer.tax_ids.data[].value` com `type` igual a `br_cpf` ou `br_cnpj` | string. Só vem com `expand[]=tax_ids` | `customer.document` | string ou nulo. Máscara aceita e normalizada para dígitos. Único entre clientes ativos da organização | Copiar o primeiro CPF ou CNPJ. Repetido responde `409 customer_document_exists` | S-TAX, C-OAS |
| `customer.tax_ids.data[].type` | enum, com `br_cpf` e `br_cnpj` para documentos brasileiros | `customer.document_type` | `cpf` ou `cnpj`. Se omitido, 11 dígitos é `cpf` e 14 é `cnpj` | `br_cpf` vira `cpf`. `br_cnpj` vira `cnpj`. Tipo de outro país: guardar em `metadata.tax_id_<tipo>` | S-TAX, C-OAS |
| `customer.metadata` | mapa texto para texto, até 50 chaves | `customer.metadata` | mapa texto para texto, até 50 chaves, chave no padrão `[a-zA-Z0-9_\-.]{1,40}` | Copiar, renomear chaves fora do padrão e acrescentar as 4 chaves de rastreio. Com mais de 46 chaves na origem, pedir decisão do usuário | S-META, C-MET |
| `customer.description` | string, pode ser nulo | sem equivalente | não se aplica | Guardar em `metadata.stripe_description`, cortado em 500 caracteres | S-CUS, C-MET |
| `customer.invoice_settings.default_payment_method` | string `pm_...`, pode ser nulo | sem equivalente | O cartão padrão é definido por `POST /v1/payment-methods/{id}/attach` | Não enviar. Usar só para contar clientes com cartão | S-CUS, C-OAS |
| `customer.default_source` | string `card_...` ou `src_...`, pode ser nulo | sem equivalente | não se aplica | Descartar: fonte de pagamento legada, sem destino na Chargefy | S-CUS, C-OAS |
| `customer.balance` | inteiro em centavos. Negativo é crédito do cliente | sem equivalente | não se aplica | Manter no sistema do cliente e pedir decisão para saldo diferente de zero | S-CUS, C-OAS |
| `customer.invoice_credit_balance` | mapa por moeda. Só vem com `expand[]` | sem equivalente | não se aplica | Mesmo tratamento de `balance` | S-CUS, C-OAS |
| `customer.cash_balance` | objeto, pode ser nulo. Só vem com `expand[]` | sem equivalente | não se aplica | Descartar: saldo em dinheiro de transferência bancária, método sem destino | S-CUS, C-OAS |
| `customer.created` | timestamp Unix | `customer.created_at` | texto ISO 8601, gerado na criação | Não enviar. A data original pode ir em `metadata.source_created` | S-CUS, C-OAS |
| `customer.currency` | string, pode ser nulo | sem equivalente | não se aplica | Usar como filtro: cliente com moeda diferente de `brl` pede decisão | S-CUS, C-DAT |
| `customer.customer_account` | string, pode ser nulo | sem equivalente | não se aplica | Descartar: referência interna da Stripe | S-CUS, C-OAS |
| `customer.delinquent` | booleano, pode ser nulo | sem equivalente | não se aplica | Descartar: é derivado das faturas, que ficam na Stripe | S-CUS, C-OAS |
| `customer.discount` | objeto, pode ser nulo | `subscription.discount` | string `disc_...`, aplicada na assinatura | Reaplicar o desconto na assinatura importada | S-CUS, C-OAS |
| `customer.invoice_prefix` | string, pode ser nulo | sem equivalente | não se aplica | Descartar: a numeração de faturas é gerada pela Chargefy | S-CUS, C-OAS |
| `customer.next_invoice_sequence` | inteiro, pode ser nulo | sem equivalente | não se aplica | Descartar pelo mesmo motivo | S-CUS, C-OAS |
| `customer.livemode` | booleano | `customer.livemode` | booleano, definido pela chave usada | Não enviar. Importar só objetos com `livemode: true` para produção | S-CUS, C-SBX |
| `customer.marketing_attributions` | lista de objetos, pode ser nulo | sem equivalente | não se aplica | Manter no sistema do cliente | S-CUS, C-OAS |
| `customer.preferred_locales` | lista de strings, pode ser nulo | sem equivalente | não se aplica | Descartar: as páginas hospedadas da Chargefy são exibidas em português | S-CUS, C-OAS |
| `customer.shipping` | objeto, pode ser nulo | sem equivalente | não se aplica | Manter no sistema do cliente: a Chargefy guarda só o endereço de cobrança | S-CUS, C-OAS |
| `customer.sources` | lista. Só vem com `expand[]` | sem equivalente | não se aplica | Descartar: fontes legadas | S-CUS, C-OAS |
| `customer.subscriptions` | lista. Só vem com `expand[]` | sem equivalente | As assinaturas são objetos próprios: veja 4.6 | Exportar pela listagem de assinaturas, não por aqui | S-CUS, C-OAS |
| `customer.tax` | objeto. Só vem com `expand[]` | sem equivalente | não se aplica | Descartar: a Chargefy não calcula imposto | S-CUS, C-OAS |
| `customer.tax_exempt` | enum, pode ser nulo: `exempt`, `none`, `reverse` | sem equivalente | não se aplica | Descartar pelo mesmo motivo | S-CUS, C-OAS |
| `customer.test_clock` | string, pode ser nulo | sem equivalente | não se aplica | Não importar clientes ligados a relógio de teste | S-CUS, S-TC |
| sem origem | não se aplica | `customer.trade_name` | string ou nulo: nome fantasia, só de exibição | Deixar vazio, ou preencher com dado do sistema do cliente | C-OAS |

### 4.2 Product

Destino: `POST /v1/products`. Só `name` é obrigatório.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `product.id` | string com prefixo `prod_` | `product.id` | string com prefixo `prod_`, gerada pela Chargefy | Não enviar. Gravar no de-para | S-PROD, C-OAS |
| `product.name` | string | `product.name` | string obrigatória, mínimo 1 caractere | Copiar | S-PROD, C-OAS |
| `product.description` | string, pode ser nulo | `product.description` | string ou nulo | Copiar | S-PROD, C-OAS |
| `product.active` | booleano | `product.is_active` | booleano | Produto inativo: criar e depois atualizar com `is_active: false`, ou não importar se nenhum preço dele tiver assinatura ativa | S-PROD, C-OAS |
| `product.images` | lista de URLs | `product.image_url` | URL devolvida por `POST /v1/files` com `purpose=product_image`. URL externa é recusada | Baixar a primeira imagem, enviar para `/v1/files` e usar a URL devolvida | S-PROD, C-OAS |
| `product.default_price` | string `price_...`, pode ser nulo | `product.default_price` | string ou nulo | Depois de criar os preços, marcar o equivalente com `set_as_default: true` | S-PROD, C-OAS |
| `product.marketing_features` | lista de objetos com `name` | `product.marketing_features` | lista de até 15 objetos com `name` de até 80 caracteres | Copiar, cortando em 15 itens e 80 caracteres | S-PROD, C-OAS |
| `product.metadata` | mapa | `product.metadata` | mapa | Copiar e acrescentar as 4 chaves de rastreio | S-META, C-MET |
| `product.statement_descriptor` | string, pode ser nulo | sem equivalente | não se aplica | Manter no sistema do cliente. O descritor da fatura do cartão é assunto da organização | S-PROD, C-OAS |
| `product.tax_code` | string, pode ser nulo | sem equivalente | não se aplica | Descartar: a Chargefy não calcula imposto | S-PROD, C-OAS |
| `product.tax_details` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar pelo mesmo motivo | S-PROD, C-OAS |
| `product.unit_label` | string, pode ser nulo | sem equivalente | não se aplica | Guardar em `metadata.unit_label` | S-PROD, C-MET |
| `product.url` | string, pode ser nulo | sem equivalente | não se aplica | Guardar em `metadata.url` | S-PROD, C-MET |
| `product.shippable` | booleano, pode ser nulo | sem equivalente | não se aplica | Manter no sistema do cliente | S-PROD, C-OAS |
| `product.package_dimensions` | objeto, pode ser nulo | sem equivalente | não se aplica | Manter no sistema do cliente | S-PROD, C-OAS |
| `product.created` | timestamp Unix | `product.created_at` | texto ISO 8601, gerado na criação | Não enviar | S-PROD, C-OAS |
| `product.updated` | timestamp Unix | `product.updated_at` | texto ISO 8601 ou nulo | Não enviar | S-PROD, C-OAS |
| `product.livemode` | booleano | `product.livemode` | booleano | Não enviar | S-PROD, C-OAS |
| sem origem | não se aplica | `product.is_tax_applicable` | booleano, padrão `true` | Deixar o padrão | C-OAS |

### 4.3 Price

Destino: `POST /v1/prices`. Obrigatórios: `product_id`, `currency`, `unit_amount`. Nas duas plataformas o valor do preço é imutável: para mudar, cria-se outro preço.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `price.id` | string com prefixo `price_` | `price.id` | string com prefixo `price_`, gerada pela Chargefy | Não enviar. Gravar no de-para | S-PRICE, C-OAS |
| `price.product` | string `prod_...` | `price.product` | string `prod_...` da Chargefy. Na criação o parâmetro se chama `product_id` | Trocar pelo ID da Chargefy lido no de-para e enviar em `product_id` | S-PRICE, C-OAS |
| `price.unit_amount` | inteiro em centavos, pode ser nulo. R$ 149,90 é `14990` | `price.unit_amount` | número de 0 a 999999999, em centavos. R$ 149,90 é `14990` | Copiar. Nulo indica preço por faixas ou decimal: não importar | S-PRICE, C-OAS |
| `price.unit_amount_decimal` | texto decimal, como `14990.5` | sem equivalente | não se aplica | Preço com fração de centavo pede decisão do usuário: arredondar ou manter fora | S-PRICE, C-OAS |
| `price.currency` | enum de moeda em minúsculas | `price.currency` | `brl`. Outra responde `400 unsupported_currency` | Copiar se for `brl`. Senão, não importar | S-PRICE, C-ERR |
| `price.type` | enum: `one_time` ou `recurring` | `price.type` | `one_time` ou `recurring`. Padrão `one_time` | Copiar | S-PRICE, C-OAS |
| `price.recurring.interval` | enum: `day`, `week`, `month`, `year` | `price.recurring.interval` | `day`, `week`, `month`, `year`. Obrigatório quando `type` é `recurring` | Copiar | S-PRICE, C-OAS |
| `price.recurring.interval_count` | inteiro | `price.recurring.interval_count` | inteiro de 1 a 1460. Máximo por unidade: 1460 dias, 208 semanas, 48 meses, 4 anos | Copiar | S-PRICE, C-OAS |
| `price.recurring.trial_period_days` | inteiro, pode ser nulo | `price.recurring.trial_period_days` | inteiro a partir de 1, ou nulo | Copiar | S-PRICE, C-OAS |
| `price.recurring.usage_type` | `licensed` ou `metered` | `subscription_item.usage_type` | `licensed` ou `metered`, definido no item da assinatura | Levar para o item ao importar a assinatura | S-PRICE, C-OAS |
| `price.recurring.meter` | string `mtr_...`, pode ser nulo | sem equivalente | não se aplica | Uso medido passa a ser lançado por usage record no item. Veja a seção 8 | S-USO, C-USO |
| `price.nickname` | string, pode ser nulo | `price.name` | string ou nulo: rótulo interno | Copiar | S-PRICE, C-OAS |
| `price.active` | booleano | `price.is_active` | booleano, padrão `true` | Copiar. Preço inativo com assinatura ativa precisa existir na Chargefy | S-PRICE, C-OAS |
| `price.tax_behavior` | enum, pode ser nulo: `exclusive`, `inclusive`, `unspecified` | `price.tax_behavior` | `unspecified`, `inclusive`, `exclusive`. É declarativo: não calcula imposto | Copiar | S-PRICE, C-OAS |
| `price.metadata` | mapa | `price.metadata` | mapa | Copiar e acrescentar as 4 chaves de rastreio | S-META, C-MET |
| `price.lookup_key` | string, pode ser nulo | sem equivalente | não se aplica | Guardar em `metadata.lookup_key` e trocar a busca por `lookup_key` no código por uma tabela própria | S-PRICE, C-MET |
| `price.billing_scheme` | enum: `per_unit` ou `tiered` | sem equivalente | A Chargefy só tem preço por unidade | `per_unit`: seguir. `tiered`: não importar e pedir decisão | S-PRICE, C-OAS |
| `price.tiers` | lista de faixas. Só vem com `expand[]` | sem equivalente | não se aplica | Não importar. Registrar como lacuna | S-PRICE, C-OAS |
| `price.tiers_mode` | enum, pode ser nulo | sem equivalente | não se aplica | Não importar. Registrar como lacuna | S-PRICE, C-OAS |
| `price.transform_quantity` | objeto, pode ser nulo | sem equivalente | não se aplica | Não importar. Registrar como lacuna | S-PRICE, C-OAS |
| `price.currency_options` | mapa por moeda. Só vem com `expand[]` | sem equivalente | não se aplica | Descartar: só `brl` | S-PRICE, C-DAT |
| `price.custom_unit_amount` | objeto, pode ser nulo | sem equivalente | não se aplica | Preço de valor livre: usar `price_data` na sessão de checkout, no código | S-PRICE, C-OAS |
| `price.created` | timestamp Unix | `price.created_at` | texto ISO 8601 | Não enviar | S-PRICE, C-OAS |
| `price.livemode` | booleano | `price.livemode` | booleano | Não enviar | S-PRICE, C-OAS |
| sem origem | não se aplica | `price.compare_at_amount` | inteiro de 1 a 999999999 ou nulo: preço de referência exibido no checkout | Deixar vazio | C-OAS |

### 4.4 Coupon para Discount

Destino: `POST /v1/discounts`. Obrigatórios: `name` e `type`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `coupon.id` | string livre ou gerada | `discount.id` | string com prefixo `disc_` | Não enviar. Gravar no de-para | S-CPN, C-OAS |
| `coupon.name` | string, pode ser nulo | `discount.name` | string obrigatória, mínimo 1 caractere | Copiar. Se nulo, usar o `id` do cupom | S-CPN, C-OAS |
| `coupon.percent_off` | número decimal, pode ser nulo. Um quarto de desconto é `25` | `discount.percent_off_basis_points` | inteiro de 1 a 10000, com `type: "percentage"`. Um quarto de desconto é `2500` | Multiplicar por 100 e arredondar | S-CPN, C-OAS |
| `coupon.amount_off` | inteiro em centavos, pode ser nulo. R$ 30,00 é `3000` | `discount.amount_off` | inteiro de 1 a 999999999, com `type: "fixed"`. R$ 30,00 é `3000` | Copiar | S-CPN, C-OAS |
| `coupon.currency` | enum, pode ser nulo | `discount.currency` | `brl`. Obrigatório com `type: "fixed"` e só válido nesse caso | Copiar se for `brl`. Senão, não importar | S-CPN, C-OAS |
| `coupon.duration` | enum: `forever`, `once`, `repeating` | `discount.duration` | `once`, `forever`, `repeating`. Padrão `once` | Copiar | S-CPN, C-OAS |
| `coupon.duration_in_months` | inteiro, pode ser nulo | `discount.duration_in_months` | inteiro a partir de 1. Obrigatório com `repeating` | Copiar | S-CPN, C-OAS |
| `coupon.max_redemptions` | inteiro, pode ser nulo | `discount.max_redemptions` | inteiro a partir de 1 ou nulo | Copiar o saldo: `max_redemptions` menos `times_redeemed` | S-CPN, C-OAS |
| `coupon.times_redeemed` | inteiro | `discount.redemptions_count` | número, calculado pela Chargefy | Não enviar. Começa em zero | S-CPN, C-OAS |
| `coupon.redeem_by` | timestamp Unix, pode ser nulo | `discount.expires_at` | texto ISO 8601 ou nulo | Unix para ISO. Cupom já vencido não é importado | S-CPN, C-OAS |
| `coupon.applies_to` | objeto com `products`. Só vem com `expand[]` | `discount.applies_to` | objeto com `products`: lista de `prod_...` da Chargefy. Lista vazia vale para todos | Trocar cada ID pelo de-para | S-CPN, C-OAS |
| `coupon.valid` | booleano | `discount.valid` | booleano, calculado | Não enviar. Importar só cupom com `valid: true` ou aplicado em assinatura ativa | S-CPN, C-OAS |
| `coupon.metadata` | mapa, pode ser nulo | `discount.metadata` | mapa | Copiar e acrescentar as 4 chaves de rastreio | S-META, C-MET |
| `coupon.currency_options` | mapa por moeda | sem equivalente | não se aplica | Descartar: só `brl` | S-CPN, C-DAT |
| `coupon.custom` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar | S-CPN, C-OAS |
| `coupon.type` | enum, pode ser nulo | `discount.type` | `fixed` ou `percentage`, obrigatório | Definir pelo campo preenchido: `amount_off` é `fixed`, `percent_off` é `percentage` | S-CPN, C-OAS |
| `coupon.created` | timestamp Unix | `discount.created_at` | texto ISO 8601 | Não enviar | S-CPN, C-OAS |
| `coupon.livemode` | booleano | `discount.livemode` | booleano | Não enviar | S-CPN, C-OAS |
| sem origem | não se aplica | `discount.starts_at` | texto ISO 8601 ou nulo | Deixar nulo: vale na hora | C-OAS |
| sem origem | não se aplica | `discount.is_active` | booleano, padrão `true` | Deixar o padrão | C-OAS |

### 4.5 Promotion Code para Discount Code

Destino: `POST /v1/discount-codes`. Obrigatório: `discount_id`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `promotion_code.id` | string com prefixo `promo_` | `discount_code.id` | string com prefixo `dcode_` | Não enviar. Gravar no de-para | S-PROMO, C-OAS |
| `promotion_code.promotion.coupon` | string, ID do cupom | `discount_code.discount` | string `disc_...`. Na criação o parâmetro se chama `discount_id` | Trocar pelo ID da Chargefy lido no de-para e enviar em `discount_id` | S-PROMO, C-OAS |
| `promotion_code.code` | string | `discount_code.code` | string no padrão `^[A-Za-z0-9-]+$`, gravada em maiúsculas e única na organização | Copiar. Código com outro caractere pede decisão do usuário | S-PROMO, C-OAS |
| `promotion_code.active` | booleano | `discount_code.is_active` | booleano, padrão `true` | Copiar. Importar só os ativos | S-PROMO, C-OAS |
| `promotion_code.customer` | string `cus_...`, pode ser nulo | `discount_code.customer` | string `cus_...` da Chargefy ou nulo | Trocar pelo de-para | S-PROMO, C-OAS |
| `promotion_code.expires_at` | timestamp Unix, pode ser nulo | `discount_code.expires_at` | texto ISO 8601 ou nulo. Não pode passar do `expires_at` do desconto | Unix para ISO | S-PROMO, C-OAS |
| `promotion_code.max_redemptions` | inteiro, pode ser nulo | `discount_code.max_redemptions` | inteiro a partir de 1 ou nulo. Não pode passar do limite do desconto | Copiar o saldo: `max_redemptions` menos `times_redeemed` | S-PROMO, C-OAS |
| `promotion_code.times_redeemed` | inteiro | `discount_code.redemptions_count` | número, calculado | Não enviar | S-PROMO, C-OAS |
| `promotion_code.restrictions.first_time_transaction` | booleano | `discount_code.first_time_transaction` | booleano, padrão `false` | Copiar | S-PROMO, C-OAS |
| `promotion_code.restrictions.minimum_amount` | inteiro em centavos, pode ser nulo | `discount_code.minimum_amount` | inteiro a partir de 1 ou nulo | Copiar | S-PROMO, C-OAS |
| `promotion_code.restrictions.minimum_amount_currency` | string, pode ser nulo | `discount_code.minimum_amount_currency` | `brl`. Obrigatório quando há `minimum_amount` | Copiar se for `brl` | S-PROMO, C-OAS |
| `promotion_code.metadata` | mapa, pode ser nulo | `discount_code.metadata` | mapa | Copiar e acrescentar as 4 chaves de rastreio | S-META, C-MET |
| `promotion_code.customer_account` | string, pode ser nulo | sem equivalente | não se aplica | Descartar: referência interna da Stripe | S-PROMO, C-OAS |
| `promotion_code.created` | timestamp Unix | `discount_code.created_at` | texto ISO 8601 | Não enviar | S-PROMO, C-OAS |
| `promotion_code.livemode` | booleano | `discount_code.livemode` | booleano | Não enviar | S-PROMO, C-OAS |
| sem origem | não se aplica | `discount_code.max_redemptions_per_customer` | inteiro a partir de 1 ou nulo | Deixar nulo | C-OAS |

### 4.6 Subscription

Destino: `POST /v1/subscriptions` em modo de importação. Obrigatórios: `customer` e `items`. O modo de importação é acionado por `backdate_start_date` e exige `proration_behavior: "none"`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `subscription.id` | string com prefixo `sub_` | `subscription.id` | string com prefixo `sub_`, gerada pela Chargefy | Não enviar. Gravar no de-para e em `metadata.source_id`. Usar na chave de idempotência `mig-stripe-subscription-<id>` | S-SUB, C-IMP |
| `subscription.customer` | string `cus_...` | `subscription.customer` | string `cus_...` da Chargefy, obrigatória | Trocar pelo de-para | S-SUB, C-OAS |
| `subscription.items.data[].price.id` | string `price_...` | `subscription_item.price` | string `price_...` da Chargefy, ativo e `recurring`. Enviado em `items[].price` | Trocar pelo de-para | S-SUB, C-OAS |
| `subscription.items.data[].quantity` | inteiro, pode ser nulo | `subscription_item.quantity` | inteiro, padrão 1. Enviado em `items[].quantity` | Copiar | S-SI, C-OAS |
| `subscription.items.data[].current_period_start` (a partir de `2025-03-31.basil`) ou `subscription.current_period_start` (versões anteriores) | timestamp Unix | `subscription.backdate_start_date` | texto ISO 8601 no passado. Vira `current_period_start` e `start_date` | Unix para ISO | S-BASIL, C-IMP |
| `subscription.items.data[].current_period_end` (a partir de `2025-03-31.basil`) ou `subscription.current_period_end` (versões anteriores) | timestamp Unix | `subscription.billing_cycle_anchor` | texto ISO 8601 no futuro. Vira `current_period_end` e `next_billing_at` | Unix para ISO. É a data da próxima cobrança | S-BASIL, C-IMP |
| `subscription.billing_cycle_anchor` | timestamp Unix da âncora do ciclo, que pode estar no passado | sem equivalente | O campo de mesmo nome na importação é a próxima cobrança | Não copiar. Usar o fim do período atual, linha acima | S-SUB, C-IMP |
| `subscription.status` | enum de 8 valores | `subscription.status` | enum de 8 valores, definido pela Chargefy conforme os campos enviados | Não enviar. Decide a forma de importação: veja a seção 6 | S-SUB, C-IMP |
| `subscription.trial_end` | timestamp Unix, pode ser nulo | `subscription.trial_end` | texto ISO 8601 no futuro | Unix para ISO, só para assinatura em `trialing`. Vai no lugar de `billing_cycle_anchor` | S-SUB, C-IMP |
| `subscription.trial_start` | timestamp Unix, pode ser nulo | `subscription.trial_start` | texto ISO 8601 ou nulo, definido pela Chargefy. Na importação em trial é igual a `backdate_start_date` | Não enviar com esse nome. Na assinatura em `trialing`, converta Unix para ISO e envie em `backdate_start_date` | S-SUB, C-OAS |
| `subscription.trial_settings.end_behavior.missing_payment_method` | enum: `cancel`, `create_invoice`, `pause` | `subscription.trial_settings` | objeto com `end_behavior.missing_payment_method`: `create_invoice`, `pause` ou `cancel`. Padrão `create_invoice` | Copiar | S-SUB, C-OAS |
| `subscription.start_date` | timestamp Unix | `subscription.start_date` | texto ISO 8601, igual a `backdate_start_date` na importação | Não enviar. A data original da assinatura vai em `metadata.source_start_date` | S-SUB, C-IMP |
| `subscription.canceled_at` | timestamp Unix, pode ser nulo. Com `cancel_at_period_end`, guarda a hora do pedido de cancelamento, não o fim da assinatura | `subscription.canceled_at` | texto ISO 8601 no passado, só na importação como histórico. Vira `canceled_at` e `ended_at` | Usar só quando `ended_at` for nulo. Unix para ISO. A hora do pedido pode ir em `metadata.source_canceled_at`. Pendência P-02 | S-SUB, C-IMP |
| `subscription.ended_at` | timestamp Unix, pode ser nulo. É quando a assinatura terminou | `subscription.ended_at` | texto ISO 8601 ou nulo. Na importação como histórico recebe o valor enviado em `canceled_at` | Unix para ISO, só para assinatura `canceled`. Enviar no campo `canceled_at` do corpo, no lugar de `billing_cycle_anchor` | S-SUB, C-IMP |
| `subscription.cancel_at_period_end` | booleano | `subscription.cancel_at_period_end` | booleano, padrão `false` | Copiar o valor original, lido antes de qualquer ajuste feito para a virada | S-SUB, C-OAS |
| `subscription.cancel_at` | timestamp Unix, pode ser nulo | `subscription.cancel_at` | texto ISO 8601 no futuro. Use só um entre `cancel_at` e `cancel_at_period_end` | Unix para ISO | S-SUB, C-OAS |
| `subscription.cancellation_details` | objeto com `comment`, `feedback`, `reason`, pode ser nulo | `subscription.cancellation_details` | objeto com `comment`, `feedback` e `reason`. `reason` aceita `payment_failed`, `canceled_by_retention_policy`, `cancellation_requested`, `payment_disputed` ou nulo | Não enviar na criação. Guardar o motivo da Stripe em `metadata.source_cancel_reason` para histórico | S-SUB, C-OAS |
| `subscription.collection_method` | enum: `charge_automatically` ou `send_invoice` | `subscription.collection_method` | `charge_automatically` ou `send_invoice`. Sem cartão na importação, fica `send_invoice` | Copiar `send_invoice`. Para `charge_automatically`, depende de haver `default_payment_method` na Chargefy | S-SUB, C-IMP |
| `subscription.days_until_due` | inteiro, pode ser nulo | `subscription.days_until_due` | inteiro. Só aceito com `send_invoice` | Copiar quando `collection_method` for `send_invoice` | S-SUB, C-OAS |
| `subscription.default_payment_method` | string `pm_...`, pode ser nulo | `subscription.default_payment_method` | string `pm_...` criada na Chargefy | Não copiar: o ID da Stripe não vale na Chargefy. Enviar só depois que o cartão existir na Chargefy | S-SUB, C-IMP |
| `subscription.default_source` | string, pode ser nulo | sem equivalente | não se aplica | Descartar: fonte legada | S-SUB, C-OAS |
| `subscription.discounts` | lista de IDs de desconto | `subscription.discount` | um ID `disc_...` | Uma entrada: trocar pelo de-para. Mais de uma: pedir decisão, porque a Chargefy aceita um desconto por assinatura | S-SUB, C-OAS |
| `subscription.pause_collection` | objeto com `behavior` e `resumes_at`, pode ser nulo. Não muda o `status` | `subscription.pause_collection` | objeto com `behavior` e `resumes_at`, enviado na atualização. Não muda o `status` | Importar como ativa e, depois, atualizar com `POST /v1/subscriptions/{id}` | S-SUB, C-SUBS |
| `subscription.schedule` | string `sub_sched_...`, pode ser nulo | `subscription.schedule` | string ou nulo | Recriar o agendamento depois da assinatura, com `POST /v1/subscription-schedules` | S-SUB, C-OAS |
| `subscription.metadata` | mapa | `subscription.metadata` | mapa | Copiar e acrescentar as 4 chaves de rastreio | S-META, C-MET |
| `subscription.currency` | enum de moeda | `subscription.currency` | `brl` | Assinatura em outra moeda não é importada | S-SUB, C-DAT |
| `subscription.description` | string, pode ser nulo | sem equivalente | não se aplica | Guardar em `metadata.stripe_description` | S-SUB, C-MET |
| `subscription.latest_invoice` | string `in_...`, pode ser nulo | `subscription.latest_invoice` | string ou nulo. Na importada ativa nasce `null` | Não enviar. Faturas antigas ficam na Stripe | S-SUB, C-IMP |
| `subscription.payment_settings` | objeto, pode ser nulo | `subscription.payment_settings` | objeto que só carrega o parcelamento escolhido pelo comprador | Não copiar | S-SUB, C-OAS |
| `subscription.pending_setup_intent` | string, pode ser nulo | `subscription.pending_setup_intent` | string ou nulo, definido pela Chargefy | Não enviar | S-SUB, C-OAS |
| `subscription.pending_update` | objeto, pode ser nulo | `subscription.pending_update` | objeto ou nulo | Não importar assinatura com atualização pendente: resolver na Stripe antes | S-SUB, C-OAS |
| `subscription.application_fee_percent` | número, pode ser nulo | sem equivalente | A taxa da plataforma vem do plano de taxas da organização | Manter fora. Assunto de Connect | S-SUB, C-PLAT |
| `subscription.transfer_data` | objeto, pode ser nulo | sem equivalente | não se aplica | Manter fora. Assunto de Connect | S-SUB, C-PLAT |
| `subscription.on_behalf_of` | string `acct_...`, pode ser nulo | sem equivalente | A organização é escolhida pelo header `Organization` da requisição | Criar a assinatura dentro da organização conectada | S-SUB, C-PLAT |
| `subscription.application` | string, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.automatic_tax` | objeto | sem equivalente | não se aplica | Descartar: a Chargefy não calcula imposto | S-SUB, C-OAS |
| `subscription.default_tax_rates` | lista, pode ser nulo | sem equivalente | não se aplica | Descartar pelo mesmo motivo | S-SUB, C-OAS |
| `subscription.billing_cycle_anchor_config` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar: a próxima data já vai em `billing_cycle_anchor` | S-SUB, C-IMP |
| `subscription.billing_mode` | objeto | sem equivalente | não se aplica | Usar como alerta: no modo flexível os itens podem ter períodos diferentes | S-SUB, C-OAS |
| `subscription.billing_schedules` | lista de objetos | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.billing_thresholds` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar: recurso legado de uso | S-SUB, C-OAS |
| `subscription.invoice_settings` | objeto | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.managed_payments` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.next_pending_invoice_item_invoice` | timestamp, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.pending_invoice_item_interval` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.presentment_details` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar: só `brl` | S-SUB, C-OAS |
| `subscription.status_details` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.customer_account` | string, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SUB, C-OAS |
| `subscription.test_clock` | string, pode ser nulo | sem equivalente | não se aplica | Não importar assinatura ligada a relógio de teste | S-SUB, S-TC |
| `subscription.created` | timestamp Unix | `subscription.created_at` | texto ISO 8601 | Não enviar | S-SUB, C-OAS |
| `subscription.livemode` | booleano | `subscription.livemode` | booleano | Não enviar | S-SUB, C-OAS |
| sem origem | não se aplica | `subscription.proration_behavior` | `none`, obrigatório na importação | Enviar sempre `none` | C-IMP |
| sem origem | não se aplica | `subscription.number` | string legível, gerada pela Chargefy | Não enviar. Útil para atendimento | C-OAS |

### 4.7 Subscription Item

Destino: `items[]` do `POST /v1/subscriptions`. Todos os itens precisam ter a mesma moeda e o mesmo intervalo.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `subscription_item.id` | string com prefixo `si_` | `subscription_item.id` | string com prefixo `si_`, gerada pela Chargefy | Não enviar. Gravar no de-para: o `si_` novo é necessário para lançar uso | S-SI, C-OAS |
| `subscription_item.price` | objeto de preço | `subscription_item.price` | string `price_...` ou nulo | Usar `price.id` e trocar pelo de-para | S-SI, C-OAS |
| `subscription_item.quantity` | inteiro, pode ser nulo | `subscription_item.quantity` | número | Copiar. Nulo em item medido: omitir | S-SI, C-OAS |
| `subscription_item.current_period_start` | timestamp Unix | `subscription.backdate_start_date` | texto ISO 8601 | Unix para ISO. Itens com períodos diferentes pedem decisão | S-SI, C-IMP |
| `subscription_item.current_period_end` | timestamp Unix | `subscription.billing_cycle_anchor` | texto ISO 8601 | Unix para ISO. Itens com períodos diferentes pedem decisão | S-SI, C-IMP |
| `subscription_item.metadata` | mapa | `subscription_item.metadata` | mapa | Copiar | S-META, C-MET |
| `subscription_item.discounts` | lista de IDs | `subscription_item.discount` | string ou nulo | Desconto por item pede decisão: na criação o desconto é da assinatura | S-SI, C-OAS |
| `subscription_item.tax_rates` | lista, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SI, C-OAS |
| `subscription_item.billing_thresholds` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SI, C-OAS |
| `subscription_item.billed_until` | timestamp, pode ser nulo | sem equivalente | não se aplica | Descartar | S-SI, C-OAS |
| `subscription_item.current_trial` | objeto, pode ser nulo | sem equivalente | não se aplica | Descartar: o trial é da assinatura | S-SI, C-OAS |
| `subscription_item.subscription` | string `sub_...` | `subscription_item.subscription` | string `sub_...` | Não enviar | S-SI, C-OAS |
| `subscription_item.created` | inteiro Unix | `subscription_item.created_at` | texto ISO 8601 | Não enviar | S-SI, C-OAS |
| sem origem | não se aplica | `subscription_item.usage_type` | `licensed` (padrão) ou `metered` | Vem de `price.recurring.usage_type` | S-PRICE, C-OAS |
| sem origem | não se aplica | `subscription_item.aggregate_usage` | `sum` (padrão), `last_during_period`, `last_ever`, `max` | Definir conforme a regra de agregação do meter na Stripe | S-USO, C-OAS |

## 5. Objetos que só mudam no código, campo a campo

Nada desta seção é importado. As tabelas servem para reescrever chamadas e leituras.

### 5.1 PaymentIntent

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `payment_intent.id` | string com prefixo `pi_` | `payment_intent.id` | string com prefixo `pi_` | Colunas que guardam o ID precisam distinguir a plataforma | S-PI, C-OAS |
| `payment_intent.amount` | inteiro em centavos | `payment_intent.amount` | inteiro obrigatório até 999999999 | Copiar | S-PI, C-OAS |
| `payment_intent.currency` | enum de moeda | `payment_intent.currency` | `brl`. Se omitido, vale a moeda padrão da organização | Enviar `brl` | S-PI, C-OAS |
| `payment_intent.customer` | string `cus_...`, pode ser nulo | `payment_intent.customer` | string `cus_...`. Obrigatório quando há `payment_method` | Trocar pelo de-para | S-PI, C-OAS |
| `payment_intent.payment_method` | string `pm_...`, pode ser nulo | `payment_intent.payment_method` | string `pm_...` criada na Chargefy | Só cartão salvo na Chargefy | S-PI, C-OAS |
| `payment_intent.payment_method_types` | lista de strings, como `["card"]`, `["pix"]`, `["boleto"]` | `payment_intent.payment_method_types` | lista com `credit_card` ou `pix`. Padrão `["credit_card"]` | `card` vira `credit_card`. `boleto` sai daqui: vai para checkout hospedado ou fatura | S-PI, C-OAS |
| `payment_intent.automatic_payment_methods` | objeto, pode ser nulo | sem equivalente | não se aplica | Escolher os métodos de forma explícita | S-PI, C-OAS |
| `confirm` (parâmetro da criação) | booleano | sem equivalente | O parâmetro `confirm` existe na criação, com padrão `false`, e não é campo do objeto | Copiar o parâmetro | S-PI, C-OAS |
| `payment_intent.capture_method` | enum: `automatic`, `automatic_async`, `manual` | `payment_intent.capture_method` | `automatic` ou `manual`. Padrão `automatic` | `automatic_async` vira `automatic` | S-PI, C-OAS |
| `payment_intent.confirmation_method` | enum: `automatic`, `manual` | `payment_intent.confirmation_method` | `automatic` ou `manual` | Copiar | S-PI, C-OAS |
| `payment_intent.setup_future_usage` | enum, pode ser nulo: `off_session`, `on_session` | `payment_intent.setup_future_usage` | `on_session` ou `off_session`, com `customer` e `credit_card` | Copiar | S-PI, C-OAS |
| `payment_intent.payment_method_options` | objeto. O parcelamento fica em `card.installments` | `payment_intent.payment_method_options` | objeto. O parcelamento fica em `credit_card.installments`, com `count` e `interest_payer` (`customer` ou `organization`) | Reescrever. As opções de parcela vêm de `POST /v1/payment-previews` | S-INST, C-PARC |
| `payment_intent.metadata` | mapa | `payment_intent.metadata` | mapa | Copiar | S-META, C-MET |
| `payment_intent.description` | string, pode ser nulo | sem equivalente | não se aplica | Guardar em `metadata.description` | S-PI, C-OAS |
| `payment_intent.receipt_email` | string, pode ser nulo | sem equivalente | não se aplica | O e-mail vem do cliente associado | S-PI, C-OAS |
| `payment_intent.statement_descriptor` | string, pode ser nulo | sem equivalente | não se aplica | Remover do código | S-PI, C-OAS |
| `payment_intent.statement_descriptor_suffix` | string, pode ser nulo | sem equivalente | não se aplica | Remover do código | S-PI, C-OAS |
| `payment_intent.shipping` | objeto, pode ser nulo | sem equivalente | não se aplica | Manter no sistema do cliente | S-PI, C-OAS |
| `payment_intent.application_fee_amount` | inteiro, pode ser nulo | sem equivalente | não se aplica | A taxa vem do plano de taxas da organização | S-CON, C-PLAT |
| `payment_intent.transfer_data` | objeto, pode ser nulo | sem equivalente | não se aplica | Reescrever como venda criada na organização conectada | S-CON, C-PLAT |
| `payment_intent.transfer_group` | string, pode ser nulo | sem equivalente | não se aplica | Remover do código | S-CON, C-PLAT |
| `payment_intent.on_behalf_of` | string `acct_...`, pode ser nulo | sem equivalente | A organização é escolhida pelo header `Organization` da requisição | Enviar o header na requisição | S-CON, C-PLAT |
| `payment_intent.client_secret` | string, pode ser nulo | `payment_intent.client_secret` | string | Entregar ao navegador para o Chargefy.js | S-PI, C-JS |
| `payment_intent.status` | enum de 7 valores | `payment_intent.status` | enum de 7 valores | Mesmos nomes. Veja a seção 6 | S-PI, C-OAS |
| `payment_intent.latest_charge` | string `ch_...`, pode ser nulo | `payment_intent.latest_charge` | string, objeto ou nulo | Copiar a leitura | S-PI, C-OAS |
| `payment_intent.last_payment_error` | objeto, pode ser nulo | `payment_intent.last_payment_error` | objeto ou nulo | Reescrever a leitura dos códigos de erro | S-PI, C-ERR |
| `payment_intent.next_action` | objeto. No Pix: `pix_display_qr_code` com `data`, `image_url_svg`, `image_url_png`, `hosted_instructions_url`, `expires_at` (Unix). No boleto: `boleto_display_details` com `number`, `pdf`, `hosted_voucher_url`, `expires_at` | `payment_intent.next_action` | objeto. No Pix: `pix_display_qr_code` com `qr_code`, `qr_code_url`, `expires_at` (ISO 8601). No boleto: `boleto_display_details` com `number`, `barcode`, `pdf`, `hosted_voucher_url`, `expires_at` | No Pix, `data` vira `qr_code` e a imagem vem de `qr_code_url`. No boleto, mesmos nomes, com `barcode` a mais | S-PIX, C-PIX |
| `payment_intent.canceled_at` | timestamp, pode ser nulo | `payment_intent.canceled_at` | texto ISO 8601 ou nulo | Unix para ISO na leitura | S-PI, C-OAS |
| `payment_intent.cancellation_reason` | enum, pode ser nulo: `abandoned`, `automatic`, `duplicate`, `expired`, `failed_invoice`, `fraudulent`, `requested_by_customer`, `void_invoice` | `payment_intent.cancellation_reason` | `automatic`, `expired`, `duplicate`, `fraudulent`, `requested_by_customer`, `abandoned`, `failed_invoice`, `void_invoice` ou nulo | Mesmos valores | S-PI, C-OAS |
| `payment_intent.created` | timestamp Unix | `payment_intent.created_at` | texto ISO 8601 | Unix para ISO na leitura | S-PI, C-OAS |
| sem origem | não se aplica | `payment_intent.number` | string legível, como `J9N6R8` | Mostrar em telas e atendimento. Não usar como ID | C-OAS |

### 5.2 SetupIntent

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `setup_intent.id` | string com prefixo `seti_` | `setup_intent.id` | string com prefixo `seti_` | Distinguir a plataforma onde o ID for guardado | S-SETI, C-OAS |
| `setup_intent.customer` | string, pode ser nulo | `setup_intent.customer` | string `cus_...`. Opcional na criação, obrigatório na confirmação | Trocar pelo de-para | S-SETI, C-OAS |
| `setup_intent.payment_method_types` | lista de strings | `setup_intent.payment_method_types` | só `["credit_card"]`. A doc manda omitir | Remover do código | S-SETI, C-OAS |
| `setup_intent.usage` | string | `setup_intent.usage` | string, como `off_session` | Ler, sem enviar | S-SETI, C-OAS |
| `setup_intent.client_secret` | string, pode ser nulo | `setup_intent.client_secret` | string | Entregar ao navegador para `confirmSetup` | S-SETI, C-JS |
| `setup_intent.status` | enum de 6 valores | `setup_intent.status` | enum de 6 valores | Mesmos nomes. Veja a seção 6 | S-SETI, C-OAS |
| `setup_intent.mandate` | string, pode ser nulo | sem equivalente | não se aplica | Remover do código | S-SETI, C-OAS |
| `setup_intent.single_use_mandate` | string, pode ser nulo | sem equivalente | não se aplica | Remover do código | S-SETI, C-OAS |
| `setup_intent.metadata` | mapa, pode ser nulo | `setup_intent.metadata` | mapa | Copiar | S-META, C-MET |

### 5.3 PaymentMethod

Anexar um cartão ao cliente com `POST /v1/payment-methods/{id}/attach` também o torna o padrão do cliente na Chargefy. Na Stripe, anexar não troca o padrão. Reveja o código que anexava sem essa intenção.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `payment_method.id` | string com prefixo `pm_` ou `card_` | `payment_method.id` | string com prefixo `pm_` | Não há conversão. O cartão nasce de novo na Chargefy | S-PM, C-OAS |
| `payment_method.type` | string, como `card` | `payment_method.type` | constante `credit_card` | `card` vira `credit_card` | S-PM, C-OAS |
| `payment_method.card` | objeto com `brand`, `last4`, `exp_month`, `exp_year` | `payment_method.card` | objeto com `brand`, `last4`, `exp_month`, `exp_year` | Ler igual | S-PM, C-OAS |
| `payment_method.billing_details` | objeto | `payment_method.billing_details` | objeto derivado do cliente de contexto | Ler, sem enviar | S-PM, C-OAS |
| `payment_method.customer` | string, pode ser nulo | `payment_method.customer` | string ou nulo | Ler igual | S-PM, C-OAS |
| `payment_method.metadata` | mapa | `payment_method.metadata` | mapa. É o único campo editável | Copiar | S-META, C-MET |

### 5.4 Charge

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `charge.id` | string com prefixo `ch_` | `charge.id` | string com prefixo `ch_`. A chave secreta da Chargefy também começa com `ch_` | Nunca tratar texto com `ch_test_` ou `ch_live_` como ID | S-CH, C-OAS |
| `charge.status` | enum: `failed`, `pending`, `succeeded` | `charge.status` | `pending`, `processing`, `succeeded`, `failed`, `canceled` | Tratar os dois valores novos. Veja a seção 6 | S-CH, C-OAS |
| `charge.amount` | inteiro em centavos | `charge.amount` | número em centavos | Ler igual | S-CH, C-OAS |
| `charge.amount_captured` | inteiro em centavos | `charge.amount_captured` | número em centavos | Ler igual | S-CH, C-OAS |
| `charge.amount_refunded` | inteiro em centavos | `charge.amount_refunded` | número em centavos | Ler igual | S-CH, C-OAS |
| `charge.captured` | booleano | `charge.captured` | booleano | Ler igual | S-CH, C-OAS |
| `charge.paid` | booleano | `charge.paid` | booleano | Ler igual | S-CH, C-OAS |
| `charge.refunded` | booleano | `charge.refunded` | booleano | Ler igual | S-CH, C-OAS |
| `charge.disputed` | booleano | `charge.disputed` | booleano | Ler igual | S-CH, C-OAS |
| `charge.failure_code` | string, pode ser nulo | `charge.payment_error` | objeto ou nulo | Reescrever a leitura do motivo da falha | S-CH, C-OAS |
| `charge.failure_message` | string, pode ser nulo | `charge.payment_error` | objeto ou nulo | Reescrever a leitura do motivo da falha | S-CH, C-OAS |
| `charge.outcome` | objeto, pode ser nulo | `charge.payment_error` | objeto ou nulo | Reescrever a leitura do motivo da falha | S-CH, C-OAS |
| `charge.balance_transaction` | string `txn_...`, pode ser nulo | `transaction.source` | string ou nulo: a transação aponta a cobrança | Buscar em `GET /v1/transactions` | S-CH, C-BAL |
| `charge.receipt_url` | string, pode ser nulo | `charge.receipt_url` | string ou nulo | Ler igual | S-CH, C-OAS |
| `charge.payment_method_details` | objeto, pode ser nulo | `charge.payment_method_details` | objeto | Reescrever a leitura dos subcampos | S-CH, C-OAS |
| `charge.created` | timestamp Unix | `charge.created_at` | texto ISO 8601 | Unix para ISO na leitura | S-CH, C-OAS |
| sem origem | não se aplica | `charge.number` | string legível, como `J9N6R8-001` | Mostrar em atendimento | C-OAS |

### 5.5 Checkout Session

Na criação da sessão, três parâmetros mudam de nome e não são campos do objeto: `line_items[].price` vira `line_items[].price_id`, `customer` vira `customer_id` e `discounts[]` vira `discount_id`. O parâmetro `mode` deixa de ser enviado.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `checkout.session.mode` | enum enviado na criação: `payment`, `setup`, `subscription` | `checkout_session.mode` | `subscription` ou `payment`, calculado pelos itens | Remover do corpo. `setup` vira SetupIntent | S-CS, C-OAS |
| `checkout.session.line_items` | lista. Só vem com `expand[]` | `checkout_session.line_items` | lista de objetos. Na criação, cada item leva `price_id` ou `price_data`, e `quantity` | Renomear `price` para `price_id` e trocar pelo de-para | S-CS, C-OAS |
| `checkout.session.customer` | string, pode ser nulo | `checkout_session.customer` | string `cus_...` ou nulo. Na criação o parâmetro se chama `customer_id` | Renomear na criação | S-CS, C-OAS |
| `checkout.session.customer_email` | string, pode ser nulo | `checkout_session.customer_email` | string ou nulo | Copiar | S-CS, C-OAS |
| sem origem | não se aplica | `checkout_session.customer_name` | string ou nulo | Enviar quando o sistema já tiver o dado | C-OAS |
| sem origem | não se aplica | `checkout_session.customer_document` | string ou nulo | Enviar quando o sistema já tiver o dado | C-OAS |
| sem origem | não se aplica | `checkout_session.customer_document_type` | string ou nulo | Enviar quando o sistema já tiver o dado | C-OAS |
| `checkout.session.discounts` | lista de objetos, pode ser nulo | `checkout_session.discount` | string `disc_...` ou nulo. Um desconto por sessão. Na criação o parâmetro se chama `discount_id` | Uma entrada: trocar pelo de-para | S-CS, C-OAS |
| `checkout.session.allow_promotion_codes` | booleano, pode ser nulo | `checkout_session.allow_discount_codes` | booleano | Renomear | S-CS, C-OAS |
| `checkout.session.payment_method_types` | lista de strings: `card`, `pix`, `boleto` nos métodos usados no Brasil | `checkout_session.payment_method_types` | lista: `credit_card`, `pix`, `boleto` | `card` vira `credit_card` | S-CS, C-OAS |
| `checkout.session.ui_mode` | enum, pode ser nulo: `elements`, `embedded_page`, `form`, `hosted_page` | `checkout_session.ui_mode` | `hosted` ou `embedded` | `hosted_page` vira `hosted`. `embedded_page` vira `embedded`. `elements` e `form`: reescrever com Chargefy.js | S-CS, C-OAS |
| `checkout.session.success_url` | string, pode ser nulo | `checkout_session.success_url` | string ou nulo | Copiar | S-CS, C-OAS |
| `checkout.session.cancel_url` | string, pode ser nulo | `checkout_session.cancel_url` | string ou nulo | Copiar | S-CS, C-OAS |
| `checkout.session.client_reference_id` | string, pode ser nulo | `checkout_session.client_reference_id` | string ou nulo | Copiar | S-CS, C-OAS |
| `checkout.session.metadata` | mapa, pode ser nulo | `checkout_session.metadata` | mapa | Copiar | S-META, C-MET |
| `checkout.session.invoice_creation` | objeto, pode ser nulo | `checkout_session.invoice_creation` | booleano | Trocar o objeto por `true` ou `false` | S-CS, C-OAS |
| `checkout.session.payment_method_collection` | enum, pode ser nulo: `always`, `if_required` | `checkout_session.payment_method_collection` | `always` ou `if_required` | Copiar | S-CS, C-OAS |
| `checkout.session.automatic_tax` | objeto | sem equivalente | não se aplica | Remover do corpo | S-CS, C-OAS |
| `checkout.session.custom_fields` | lista de objetos | sem equivalente | não se aplica | Remover do corpo e coletar o dado no sistema do cliente | S-CS, C-OAS |
| `checkout.session.consent_collection` | objeto, pode ser nulo | sem equivalente | não se aplica | Remover do corpo | S-CS, C-OAS |
| `checkout.session.locale` | enum, pode ser nulo | sem equivalente | não se aplica | Remover do corpo: a página é exibida em português | S-CS, C-OAS |
| `checkout.session.status` | enum, pode ser nulo: `complete`, `expired`, `open` | `checkout_session.status` | `open`, `complete`, `expired` | Mesmos nomes | S-CS, C-OAS |
| `checkout.session.payment_status` | enum: `no_payment_required`, `paid`, `unpaid` | `checkout_session.payment_status` | `unpaid`, `paid`, `no_payment_required` | Mesmos nomes | S-CS, C-OAS |
| `checkout.session.expires_at` | timestamp Unix | `checkout_session.expires_at` | texto ISO 8601. A sessão expira em 24 h | Unix para ISO na leitura | S-CS, C-OAS |
| `checkout.session.url` | string, pode ser nulo | `checkout_session.url` | string | Redirecionar igual. Não guardar para reuso | S-CS, C-OAS |

### 5.6 Payment Link

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `payment_link.id` | string com prefixo `plink_` | `payment_link.id` | string com prefixo `plink_` | Links novos, com URL nova | S-PL, C-OAS |
| `payment_link.line_items` | lista. Na criação, cada item leva `price` | `payment_link.line_items` | lista de objetos. Na criação, cada item leva `price_id` | Renomear e trocar pelo de-para | S-PL, C-OAS |
| `payment_link.active` | booleano | `payment_link.is_active` | booleano | Renomear | S-PL, C-OAS |
| `payment_link.url` | string em `buy.stripe.com` | `payment_link.url` | string | Trocar a URL em cada lugar onde o link antigo foi publicado | S-PL, C-OAS |
| `payment_link.allow_promotion_codes` | booleano | `payment_link.allow_discount_codes` | booleano | Renomear | S-PL, C-OAS |
| `payment_link.metadata` | mapa | `payment_link.metadata` | mapa | Copiar | S-META, C-MET |

### 5.7 Invoice

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `invoice.id` | string com prefixo `in_` | `invoice.id` | string com prefixo `inv_` | Faturas antigas não são importadas | S-INV, C-OAS |
| `invoice.status` | enum, pode ser nulo: `draft`, `open`, `paid`, `uncollectible`, `void` | `invoice.status` | `draft`, `open`, `paid`, `uncollectible`, `void` | Mesmos nomes | S-INV, C-OAS |
| `invoice.subscription` (versões anteriores) ou `invoice.parent.subscription_details.subscription` (a partir de `2025-03-31.basil`) | string `sub_...` | `invoice.subscription` | string ou nulo | Reescrever a leitura | S-BASIL, C-OAS |
| `invoice.amount_due` | inteiro em centavos | `invoice.amount_due` | número em centavos | Ler igual | S-INV, C-OAS |
| `invoice.amount_paid` | inteiro em centavos | `invoice.amount_paid` | número em centavos | Ler igual | S-INV, C-OAS |
| `invoice.amount_remaining` | inteiro em centavos | `invoice.amount_remaining` | número em centavos | Ler igual | S-INV, C-OAS |
| `invoice.subtotal` | inteiro em centavos | `invoice.amount_subtotal` | número em centavos | Renomear a leitura | S-INV, C-OAS |
| `invoice.total` | inteiro em centavos | `invoice.amount_total` | número em centavos | Renomear a leitura | S-INV, C-OAS |
| `invoice.hosted_invoice_url` | string, pode ser nulo | `invoice.hosted_invoice_url` | string ou nulo | Ler igual | S-INV, C-OAS |
| `invoice.invoice_pdf` | string, pode ser nulo | `invoice.invoice_pdf_url` | string ou nulo | Renomear a leitura | S-INV, C-OAS |
| `invoice.due_date` | timestamp, pode ser nulo | `invoice.due_date` | texto ISO 8601 completo ou nulo. Data sem hora responde `400` | Unix para ISO | S-INV, C-DAT |
| `invoice.number` | string, pode ser nulo | `invoice.number` | string ou nulo, gerada pela Chargefy | Ler igual | S-INV, C-OAS |
| `invoice.attempt_count` | inteiro | `invoice.attempt_count` | número | Ler igual | S-INV, C-OAS |
| `invoice.collection_method` | enum: `charge_automatically`, `send_invoice` | `invoice.collection_method` | string | Ler igual | S-INV, C-OAS |
| `invoice.customer_email` | string, pode ser nulo | `invoice.customer_email` | string ou nulo | Ler igual | S-INV, C-OAS |
| `invoice.customer_name` | string, pode ser nulo | `invoice.customer_name` | string ou nulo | Ler igual | S-INV, C-OAS |
| `invoice.customer_phone` | string, pode ser nulo | `invoice.customer_phone` | string ou nulo | Ler igual | S-INV, C-OAS |
| `invoice.customer_address` | objeto, pode ser nulo | `invoice.customer_billing_address` | objeto ou nulo | Renomear a leitura | S-INV, C-OAS |
| `invoice.customer_tax_ids` | lista de objetos, pode ser nulo | `invoice.customer_document` | string ou nulo. O tipo vem em `customer_document_type` | Renomear a leitura | S-INV, C-OAS |
| `invoice.billing_reason` | enum, pode ser nulo: `automatic_pending_invoice_item_invoice`, `manual`, `quote_accept`, `subscription`, `subscription_create`, `subscription_cycle`, `subscription_threshold`, `subscription_update`, `upcoming` | `invoice.billing_reason` | string ou nulo | Conferir os valores no contrato antes de comparar | S-INV, C-OAS |
| `invoice.automatic_tax` | objeto | sem equivalente | não se aplica | Remover do código | S-INV, C-OAS |
| `invoice.default_tax_rates` | lista de objetos | sem equivalente | não se aplica | Remover do código | S-INV, C-OAS |
| `invoice.account_tax_ids` | lista de strings, pode ser nulo | sem equivalente | não se aplica | Remover do código | S-INV, C-OAS |
| sem origem | não se aplica | `invoice.allow_late_payment` | booleano: aceita pagamento depois do vencimento | Configurar só se o cliente quiser | C-OAS |
| sem origem | não se aplica | `invoice.interest` | objeto ou nulo: juros por atraso | Configurar só se o cliente quiser cobrar encargos | C-OAS |

### 5.8 Subscription Schedule

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `subscription_schedule.id` | string com prefixo `sub_sched_` | `subscription_schedule.id` | string, gerada pela Chargefy | Recriar depois da assinatura | S-SCH, C-OAS |
| `subscription_schedule.subscription` | string, pode ser nulo | `subscription_schedule.subscription` | string `sub_...` da Chargefy ou nulo | Trocar pelo de-para | S-SCH, C-OAS |
| `subscription_schedule.phases` | lista de objetos | `subscription_schedule.phases` | fases com `start_date`, `end_date` ou `iterations`, `items`, `discount`, `trial_end`, `proration_behavior` | Recriar só as fases futuras, com datas em ISO 8601 | S-SCH, C-OAS |
| `subscription_schedule.end_behavior` | enum: `cancel`, `none`, `release`, `renew` | `subscription_schedule.end_behavior` | `release` ou `cancel`. Padrão `release` | Copiar `release` e `cancel`. `none` e `renew` pedem decisão do usuário | S-SCH, C-OAS |
| `subscription_schedule.status` | enum de 5 valores | `subscription_schedule.status` | enum de 5 valores | Mesmos nomes. Veja a seção 6 | S-SCH, C-OAS |
| `subscription_schedule.default_settings` | objeto | sem equivalente | não se aplica | Levar cada ajuste para dentro da fase | S-SCH, C-OAS |
| `subscription_schedule.metadata` | mapa, pode ser nulo | `subscription_schedule.metadata` | mapa | Copiar e acrescentar as 4 chaves de rastreio | S-META, C-MET |

### 5.9 Refund

Na criação, envie `charge` ou `payment_intent`, nunca os dois. Os parâmetros de Connect `refund_application_fee` e `reverse_transfer` não existem na Chargefy: remova do código.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `refund.id` | string com prefixo `re_` | `refund.id` | string com prefixo `re_` | Distinguir a plataforma onde o ID for guardado | S-REF, C-OAS |
| `refund.charge` | string `ch_...`, pode ser nulo | `refund.charge` | string `ch_...` | Só cobranças feitas na Chargefy | S-REF, C-OAS |
| `refund.payment_intent` | string, pode ser nulo | `refund.payment_intent` | string `pi_...` ou nulo | Só pagamentos feitos na Chargefy | S-REF, C-OAS |
| `refund.amount` | inteiro em centavos | `refund.amount` | inteiro positivo até 999999999 | Copiar | S-REF, C-OAS |
| `refund.reason` | enum, pode ser nulo: `duplicate`, `expired_uncaptured_charge`, `fraudulent`, `requested_by_customer` | `refund.reason` | `duplicate`, `fraudulent`, `requested_by_customer` ou nulo | Copiar os três valores comuns. `expired_uncaptured_charge` é atribuído pela Stripe e não é enviado | S-REF, C-OAS |
| `refund.status` | string, pode ser nulo: `pending`, `requires_action`, `succeeded`, `failed`, `canceled` | `refund.status` | `pending`, `succeeded`, `failed`, `canceled`, `requires_action` | Mesmos nomes | S-REF, C-OAS |
| `refund.metadata` | mapa, pode ser nulo | `refund.metadata` | mapa | Copiar | S-META, C-MET |

### 5.10 Dispute

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `dispute.id` | string. O exemplo da referência usa o prefixo `du_` | `dispute.id` | string com prefixo `dp_` | Disputas antigas continuam na Stripe | S-DIS, C-OAS |
| `dispute.status` | enum de 10 valores | `dispute.status` | enum de 7 valores | Veja a seção 6 | S-DIS, C-OAS |
| `dispute.reason` | string | `dispute.reason` | `duplicate`, `fraudulent`, `product_not_received`, `product_unacceptable`, `credit_not_processed`, `subscription_canceled`, `unrecognized`, `general` ou nulo | Reescrever comparações de motivo | S-DIS, C-OAS |
| `dispute.evidence` | objeto | `dispute.evidence` | objeto com campos nomeados. Arquivos vêm de `POST /v1/files` com `purpose=dispute_evidence` | Reescrever o envio da defesa | S-DIS, C-DISP |
| `dispute.evidence_details` | objeto com `due_by` (timestamp) | `dispute.evidence_details` | objeto com `due_by` em ISO 8601. Prazo de 6 dias corridos a partir da criação | Unix para ISO. Rever alertas de prazo | S-DIS, C-DISP |
| `dispute.balance_transactions` | lista de objetos | `dispute.transactions` | lista de objetos | Renomear a leitura | S-DIS, C-OAS |
| `dispute.metadata` | mapa | `dispute.metadata` | mapa. Na disputa a atualização mescla | Copiar | S-META, C-MET |

### 5.11 Payout

A Stripe permite criar repasse manual pela API. Na Chargefy o repasse é automático e a API só lê: remova o código que cria repasse.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `payout.id` | string com prefixo `po_` | `payout.id` | string com prefixo `po_` | Distinguir a plataforma na conciliação | S-PO, C-OAS |
| `payout.amount` | inteiro em centavos | `payout.amount` | inteiro em centavos | Ler igual | S-PO, C-OAS |
| `payout.status` | string: `paid`, `pending`, `in_transit`, `canceled`, `failed` | `payout.status` | `pending`, `in_transit`, `paid`, `failed`, `canceled` | Mesmos nomes | S-PO, C-OAS |
| `payout.arrival_date` | timestamp Unix | `payout.paid_at` | texto ISO 8601 ou nulo | Renomear a leitura. Unix para ISO | S-PO, C-OAS |
| `payout.automatic` | booleano | `payout.is_automatic` | booleano | Renomear a leitura | S-PO, C-OAS |
| `payout.destination` | string `ba_...` ou `card_...`, pode ser nulo | `payout.payout_account` | string `pa_...` ou nulo | Renomear a leitura | S-PO, C-OAS |
| `payout.failure_code` | string, pode ser nulo | `payout.failure_code` | valores próprios da Chargefy | Reescrever comparações | S-PO, C-OAS |
| `payout.failure_message` | string, pode ser nulo | `payout.failure_message` | string ou nulo | Ler igual | S-PO, C-OAS |

### 5.12 Balance Transaction para Transaction

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `balance_transaction.id` | string com prefixo `txn_` | `transaction.id` | string com prefixo `txn_` | Distinguir a plataforma na conciliação | S-BT, C-OAS |
| `balance_transaction.amount` | inteiro em centavos | `transaction.amount` | número em centavos | Ler igual | S-BT, C-OAS |
| `balance_transaction.fee` | inteiro em centavos | `transaction.fee_amount` | número em centavos | Renomear a leitura | S-BT, C-OAS |
| `balance_transaction.net` | inteiro em centavos | `transaction.net_amount` | número em centavos. Saídas já vêm negativas | Renomear a leitura | S-BT, C-BAL |
| `balance_transaction.available_on` | timestamp Unix | `transaction.available_at` | texto ISO 8601 ou nulo | Renomear. Unix para ISO | S-BT, C-OAS |
| `balance_transaction.type` | enum de 52 valores na versão lida. Em conciliação de vendas aparecem `charge`, `payment`, `refund`, `payment_refund`, `payout`, `adjustment`, `application_fee` | `transaction.type` | `charge`, `refund`, `chargefy_fee`, `platform_fee`, `affiliate_fee`, `adjustment` | Reescrever a classificação. Não há tipo de repasse: use `GET /v1/payouts` | S-BT, C-OAS |
| `balance_transaction.status` | string: `available` ou `pending` | `transaction.status` | `paid`, `pending`, `canceled`, `refunded` | Veja a seção 6 | S-BT, C-OAS |
| `balance_transaction.source` | string, pode ser nulo | `transaction.source` | string ou nulo | Ler igual | S-BT, C-OAS |
| `balance_transaction.fee_details` | lista de objetos | `transaction.fee_details` | lista de objetos | Reescrever a leitura dos subcampos | S-BT, C-OAS |
| `balance_transaction.reporting_category` | string | sem equivalente | não se aplica | Derivar de `transaction.type` | S-BT, C-OAS |
| `balance_transaction.exchange_rate` | número, pode ser nulo | `transaction.exchange_rate` | número ou nulo | Ler igual | S-BT, C-OAS |
| sem origem | não se aplica | `transaction.installment` | número ou nulo: parcela da venda | Tratar venda parcelada, que gera uma transação por parcela | C-OAS |
| sem origem | não se aplica | `transaction.installment_count` | número ou nulo: total de parcelas | Tratar venda parcelada | C-OAS |
| sem origem | não se aplica | `transaction.expected_payout_at` | texto ISO 8601 ou nulo | Usar na previsão de caixa | C-OAS |
| sem origem | não se aplica | `transaction.settled_at` | texto ISO 8601 ou nulo | Usar na conciliação | C-OAS |

### 5.13 Connect: Account para Organization

O Chargefy for Platforms precisa estar habilitado na conta. Confirme com a Chargefy antes de planejar.

O header `Stripe-Account: acct_...` vira o header `Organization: org_...`. Não envie `Organization` nas rotas `/v1/organizations` e `/v1/fee-plans`: a API responde `400`. Tire do código o middleware que envia o header em toda chamada.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| - | - | - | - | - | - |
| `account.id` | string com prefixo `acct_` | `organization.id` | string com prefixo `org_` | Criar com `POST /v1/organizations`. Gravar no de-para | S-CON, C-PLAT |
| documento da empresa ou da pessoa no cadastro da conta | campos do cadastro da Stripe | `organization.document` | CPF de 11 dígitos ou CNPJ de 14, obrigatório. O tipo vai em `document_type`: `cpf` ou `cnpj` | Vem do cadastro do recebedor no sistema do cliente | S-CON, C-OAS |
| nome do negócio no cadastro da conta | string | `organization.name` | string obrigatória | Copiar | S-CON, C-OAS |
| `account.charges_enabled` | booleano | `organization.charges_enabled` | booleano | Não copiar. Depende do cadastro financeiro na Chargefy | S-CON, C-OAS |
| `account.payouts_enabled` | booleano | `organization.payouts_enabled` | booleano | Não copiar. Depende do cadastro financeiro na Chargefy | S-CON, C-OAS |
| `account.requirements` | objeto | `organization.requirements` | objeto com `missing`, `pending_verification`, `errors` | Não copiar. O cadastro é refeito | S-CON, C-PLAT |
| conta bancária externa (`ba_...`) | objeto | `organization.payout_account` | objeto da conta de repasse (`pa_...`) ou nulo | Recadastrar na ativação | S-CON, C-OAS |
| `application_fee_amount` por cobrança | inteiro em centavos | `organization.fee_plan` | string `plan_...`. Na criação aceita também `null` e `"default"`. Com chave de teste não se envia: responde `400 livemode_mismatch` | Trocar o valor por cobrança por um plano de taxas criado no Dashboard | S-CON, C-PLAT |
| `transfer_data.destination` (cobrança com destino) | string `acct_...` | sem equivalente | não se aplica | Reescrever como venda criada na organização conectada | S-CON, C-PLAT |
| transferências com `transfer_group` | objeto | sem equivalente | não se aplica | Sem transferência de valor arbitrário entre saldos | S-CON, C-PLAT |
| divisão percentual com terceiros | calculada pela plataforma | `payment_intent.affiliates` | lista de até 8 itens com `affiliation` (`aff_...`) e `affiliate_fee_rate` de 1 a 10000 basis points | Só para divisão percentual sobre o líquido, com parceiro que tem organização aprovada | S-CON, C-OAS |
| evento de conta conectada, campo `account` | string | `event.organization` | string ou nulo, na raiz do evento. O endpoint é criado com `events_from: "platform"` | Trocar a leitura do campo | S-CON, C-PLAT |

Criar de novo uma organização com o mesmo documento, dentro da mesma plataforma, devolve a mesma organização.

Limites por chave de plataforma: 1.800 consultas e 720 escritas por minuto, 450 chamadas em 10 segundos.

### 5.14 Stripe.js para Chargefy.js

| Stripe | Chargefy | O que muda | Fonte |
| - | - | - | - |
| Script de `https://js.stripe.com` e pacote `@stripe/stripe-js` | Script `https://api.chargefy.io/v1/chargefy.js` | Carregar sempre da origem oficial. Não há pacote npm documentado | S-JS, C-JS |
| `@stripe/react-stripe-js` | sem equivalente | Escrever componentes próprios ou usar o checkout embedded | S-JS, C-JS |
| `loadStripe(pk)` | `Chargefy(pk)` | Chave publicável da Chargefy | S-JS, C-JS |
| Campos de cartão renderizados pela Stripe em iframe | O formulário do cliente coleta os campos e entrega ao SDK em `payment_method_data.card` | Muda a responsabilidade pela tela de cartão | S-JS, C-JS |
| `stripe.confirmPayment`, `stripe.confirmCardPayment` | `chargefy.confirmPayment({ client_secret, payment_method_data })` | Reescrever a chamada | S-JS, C-JS |
| `stripe.confirmSetup`, `stripe.confirmCardSetup` | `chargefy.confirmSetup({ client_secret, payment_method_data })` | Reescrever a chamada | S-JS, C-JS |
| `stripe.retrieveSetupIntent` | `chargefy.retrieveSetupIntent(clientSecret)` | Mesmo nome | S-JS, C-JS |
| `stripe.confirmPixPayment`, `stripe.confirmBoletoPayment` | sem equivalente | Pix: ler `next_action.pix_display_qr_code` na resposta do servidor. Boleto: checkout hospedado ou fatura | S-JS, C-PIX |
| Checkout embutido | `chargefy.createEmbeddedCheckoutPage({ fetchClientSecret, onComplete })` | Liberar `https://pay.chargefy.io` em `frame-src` | S-JS, C-JS |
| SDKs nativos de iOS, Android e React Native | sem equivalente | O app abre o checkout hospedado no navegador do sistema e volta por `success_url` | S-JS, C-JS |

## 6. Status: lista completa

Cada tabela lista todos os valores que a referência da Stripe documenta para o campo, o valor da Chargefy tirado do contrato OpenAPI e a ação de migração.

### 6.1 `subscription.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `incomplete` | `incomplete` | Não importar. A primeira cobrança não foi paga. Concluir ou deixar expirar na Stripe, que encerra em 23 horas |
| `incomplete_expired` | `incomplete_expired` | Não importar. Estado final sem cobrança |
| `trialing` | `trialing` | Importar em trial: `backdate_start_date` no passado e `trial_end` no futuro |
| `active` | `active` | Importar como ativa: `backdate_start_date` no passado e `billing_cycle_anchor` no futuro |
| `past_due` | `past_due` | Pedir decisão do usuário: regularizar na Stripe antes de importar, ou importar como ativa com a próxima data e cobrar a dívida fora da assinatura |
| `unpaid` | `unpaid` | Pedir decisão do usuário, com as mesmas opções de `past_due` |
| `paused` | `paused` | Pedir decisão do usuário. Não há forma documentada de importar em `paused` |
| `canceled` | `canceled` | Opcional. Importar como histórico com `canceled_at` no passado, ou deixar só na Stripe |

### 6.2 `payment_intent.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `requires_payment_method` | `requires_payment_method` | Não importa. Pagamento em aberto termina ou é cancelado na Stripe |
| `requires_confirmation` | `requires_confirmation` | Não importa. Confirmar ou cancelar na Stripe |
| `requires_action` | `requires_action` | Não importa. Aguardar a ação do comprador na Stripe ou cancelar |
| `processing` | `processing` | Não importa. Aguardar o desfecho na Stripe |
| `requires_capture` | `requires_capture` | Não importa. Capturar ou cancelar na Stripe antes de desligar a rota antiga |
| `succeeded` | `succeeded` | Não importa. Histórico fica na Stripe |
| `canceled` | `canceled` | Não importa |

### 6.3 `setup_intent.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `requires_payment_method` | `requires_payment_method` | Não importa. O cadastro de cartão recomeça na Chargefy |
| `requires_confirmation` | `requires_confirmation` | Não importa |
| `requires_action` | `requires_action` | Não importa. A doc da Chargefy diz que o processador atual não produz esse estado no cadastro |
| `processing` | `processing` | Não importa |
| `succeeded` | `succeeded` | Não importa. O cartão salvo na Stripe segue o caminho de cartões |
| `canceled` | `canceled` | Não importa |

### 6.4 `charge.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `succeeded` | `succeeded` | Não importa. Histórico fica na Stripe |
| `pending` | `pending` | Não importa. Aguardar o desfecho na Stripe |
| `failed` | `failed` | Não importa |
| sem valor na Stripe | `processing` | Tratar no código novo: não é desfecho final |
| sem valor na Stripe | `canceled` | Tratar no código novo como cobrança encerrada sem pagamento |

### 6.5 `invoice.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `draft` | `draft` | Não importa. Finalizar ou excluir na Stripe |
| `open` | `open` | Não importa. Pedir decisão: cobrar na Stripe, ou anular lá e emitir de novo na Chargefy |
| `paid` | `paid` | Não importa. Histórico fica na Stripe |
| `uncollectible` | `uncollectible` | Não importa |
| `void` | `void` | Não importa |

### 6.6 `refund.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `pending` | `pending` | Não importa. Acompanhar na Stripe |
| `requires_action` | `requires_action` | Não importa. Acompanhar na Stripe |
| `succeeded` | `succeeded` | Não importa |
| `failed` | `failed` | Não importa |
| `canceled` | `canceled` | Não importa |

### 6.7 `dispute.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `warning_needs_response` | `warning_needs_response` | Não importa. Responder na Stripe |
| `warning_under_review` | `warning_under_review` | Não importa |
| `warning_closed` | `warning_closed` | Não importa |
| `needs_response` | `needs_response` | Não importa. Responder na Stripe dentro do prazo de lá |
| `under_review` | `under_review` | Não importa |
| `won` | `won` | Não importa |
| `lost` | `lost` | Não importa |
| `prevented` | sem equivalente | Não importa. Remover do código novo a comparação com esse valor |
| `appeal_needs_response` | sem equivalente | Não importa. Remover do código novo |
| `appeal_under_review` | sem equivalente | Não importa. Remover do código novo |

### 6.8 `payout.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `pending` | `pending` | Não importa |
| `in_transit` | `in_transit` | Não importa. Aguardar a chegada do repasse da Stripe |
| `paid` | `paid` | Não importa |
| `failed` | `failed` | Não importa. Resolver na Stripe |
| `canceled` | `canceled` | Não importa |

### 6.9 `checkout.session.status` e `payment_status`

| Valor na Stripe | Valor na Chargefy | Ação de migração |
| - | - | - |
| `status: open` | `status: open` | Não importa. Deixar expirar ou expirar pela API da Stripe antes de desligar a rota |
| `status: complete` | `status: complete` | Não importa |
| `status: expired` | `status: expired` | Não importa |
| `payment_status: paid` | `payment_status: paid` | Não importa |
| `payment_status: unpaid` | `payment_status: unpaid` | Não importa. Pix e boleto pendentes são pagos na Stripe |
| `payment_status: no_payment_required` | `payment_status: no_payment_required` | Não importa |

### 6.10 `subscription_schedule.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `not_started` | `not_started` | Recriar na Chargefy depois de importar a assinatura |
| `active` | `active` | Recriar só as fases futuras |
| `completed` | `completed` | Não recriar |
| `released` | `released` | Não recriar. A assinatura segue sozinha |
| `canceled` | `canceled` | Não recriar |

### 6.11 `balance_transaction.status` e `transaction.status`

| Status na Stripe | Status na Chargefy | Ação de migração |
| - | - | - |
| `available` | `paid` | Não importa. Equivalência aproximada, para leitura do extrato novo |
| `pending` | `pending` | Não importa |
| sem valor na Stripe | `canceled` | Tratar no código novo |
| sem valor na Stripe | `refunded` | Tratar no código novo |

### 6.12 Indicadores booleanos

| Valor na Stripe | Valor na Chargefy | Ação de migração |
| - | - | - |
| `product.active: true` | `product.is_active: true` | Importar |
| `product.active: false` | `product.is_active: false` | Importar só se algum preço tiver assinatura ativa |
| `price.active: true` | `price.is_active: true` | Importar |
| `price.active: false` | `price.is_active: false` | Importar só se houver assinatura ativa no preço |
| `coupon.valid: true` | `discount.valid: true` | Importar se ainda for usado ou estiver em assinatura ativa |
| `coupon.valid: false` | `discount.valid: false` | Não importar |
| `promotion_code.active: true` | `discount_code.is_active: true` | Importar |
| `promotion_code.active: false` | `discount_code.is_active: false` | Não importar |

### 6.13 Conta conectada e `organization.activation_status`

A conta da Stripe não tem um status único. Toda organização nasce `not_submitted` na Chargefy, qualquer que seja a situação na Stripe.

| Situação na Stripe | `activation_status` na Chargefy | Ação de migração |
| - | - | - |
| qualquer conta, ao ser recriada | `not_submitted` | Criar com `POST /v1/organizations` e iniciar a ativação |
| conta com cadastro enviado | `in_review` | Aguardar. Acompanhar por `organization.updated` |
| conta com `requirements` pendentes | `action_required` | Ler `requirements.missing` e `requirements.errors` e corrigir |
| conta com `charges_enabled: true` | `active` | Só depois de `active` a organização vende em produção |
| conta recusada | `rejected` | Sem reenvio pela API. Falar com a Chargefy |
| conta desativada | `disabled` | Só o suporte da Chargefy reverte |

## 7. Métodos brasileiros: Pix, boleto e parcelamento

| Tema | Stripe | Chargefy | Ação | Fonte |
| - | - | - | - | - |
| Pix: campos de exibição | `next_action.pix_display_qr_code` com `data`, `image_url_svg`, `image_url_png`, `hosted_instructions_url`, `expires_at` (Unix) | `next_action.pix_display_qr_code` com `qr_code`, `qr_code_url`, `expires_at` (ISO 8601) | Reescrever a tela de Pix | S-PIX, C-PIX |
| Pix: validade do código | Padrão de 14400 segundos (4 horas). Ajustável de 60 a 1209600 segundos com `expires_after_seconds`, ou por `expires_at` | 15 minutos. Sem parâmetro de validade no contrato | Rever textos e temporizadores da tela | S-PIX, C-PIX |
| Pix: código vencido | Confirmar com outro método ou cancelar | `POST /v1/payment-intents/{id}/regenerate_pix`, mantendo o mesmo `id` | Adicionar o botão de gerar novo código | S-PIX, C-PIX |
| Pix: valor aceito | Mínimo de R$ 0,50 por cobrança. Máximo padrão equivalente a US$ 3.000 | O mínimo depende do plano contratado pela conta. Máximo de R$ 9.999.999,99 | Rever validações de valor | S-PIX, C-PIX |
| Pix: reembolso | Total ou parcial, até 90 dias | Total ou parcial, até 90 dias. Depois, `409 refund_period_expired` | Nenhuma | S-PIX, C-PIX |
| Pix recorrente | Pix Automático, com mandato, em assinaturas | A página de Pix da doc diz que não há cobrança automática: cada renovação vira fatura (`send_invoice`) | Assinante de Pix Automático passa a receber fatura. Pendência P-04 | S-PIXA, C-SUBPIX |
| Boleto: criação | PaymentIntent com `payment_method_types: ["boleto"]`, Checkout ou fatura | Checkout hospedado ou `POST /v1/invoices/{id}/issue_boleto`. Não pela criação direta de PaymentIntent | Reescrever o fluxo de boleto | S-BOL, C-BOL |
| Boleto: campos | `next_action.boleto_display_details` com `number`, `pdf`, `hosted_voucher_url`, `expires_at` | Mesmos campos, mais `barcode` | Ler igual | S-BOL, C-BOL |
| Boleto: vencimento | Padrão de 3 dias. De 0 a 60 com `expires_after_days` | 3 dias no checkout. Na fatura, segue o vencimento dela | Rever prazos exibidos | S-BOL, C-BOL |
| Boleto: valor aceito | De R$ 5,00 a R$ 49.999,99 por boleto | De R$ 3,00 a R$ 10.000,00 por boleto | Venda acima de R$ 10.000,00 em boleto precisa de outro método | S-BOL, C-BOL |
| Boleto: reembolso | Não suportado | Não suportado pela Chargefy | Nenhuma | S-BOL, C-BOL |
| Boleto: dados do pagador | `billing_details` com `tax_id` e endereço | Nome, e-mail, documento válido e endereço completo do cliente | Garantir o endereço no cadastro | S-BOL, C-BOL |
| Parcelamento no cartão | A página de parcelamento lista Mastercard Installments, México e Japão. Brasil não aparece | Até 12 ou 21 parcelas conforme o plano. Mínimo de R$ 7,00 por parcela. `interest_payer` é `customer` ou `organization` | Confirmar com o usuário se há parcelamento em uso. Pendência P-05 | S-INST, C-PARC |
| Opções de parcela para a tela | não se aplica | `POST /v1/payment-previews` devolve as opções de parcelamento | Chamar antes de mostrar as parcelas | C-PARC |
| Taxas e prazo de recebimento | A Stripe libera o saldo numa data própria de cada método e repassa por payouts | Mudam em relação à Stripe. Vale a condição contratada pela conta, visível no Dashboard em Configurações, Pagamentos, Taxas e juros. A antecipação existe e é opcional | O usuário confirma a condição dele em `https://chargefy.io/conversar` antes da virada, porque isso afeta o fluxo de caixa no mês da migração | S-PO, C-FEES |

## 8. Comportamentos de Billing

| Tema | Stripe | Chargefy | Ação | Fonte |
| - | - | - | - | - |
| Janela de `incomplete` | 23 horas | 23 horas | Nenhuma | S-SUB, C-SUBS |
| Trial | `trial_period_days`, `trial_end`, `trial_settings` | Mesmos campos. O preço também pode trazer `trial_period_days` | Nenhuma | S-TRIAL, C-OAS |
| Aviso de fim de trial | `customer.subscription.trial_will_end`, 3 dias antes | `subscription.trial.will.end`, 3 dias antes por padrão | Renomear o evento | S-TRIAL, C-SUBS |
| Proration | `proration_behavior`: `create_prorations`, `always_invoice`, `none` | Mesmos valores. Prévia em `POST /v1/invoice-previews` | Nenhuma. Na importação, sempre `none` | S-SUB, C-OAS |
| Uso, modelo atual | Meter ligado ao preço por `recurring.meter`. Eventos de uso agregados por cliente | `POST /v1/subscription-item-usage-records` com `subscription_item`, `quantity`, `action` (`increment` ou `set`) e `timestamp` | O código passa a resolver o `si_...` do cliente antes de lançar | S-USO, C-USO |
| Uso, modelo removido em `2025-03-31.basil` | Usage records por item, com `aggregate_usage` no preço | `usage_type: "metered"` e `aggregate_usage` no item | Mesmo modelo, com outro caminho | S-BASIL, C-USO |
| Novas tentativas | Smart Retries: padrão de até 8 tentativas em 2 semanas. Janelas de 1, 2 ou 3 semanas, 1 ou 2 meses. Regra própria de até 3 tentativas | Padrão de até 8 tentativas em 2 semanas. Janelas de 1, 2 ou 3 semanas, 1 ou 2 meses. Regra própria de até 3 tentativas | Refazer a configuração no Dashboard da Chargefy | S-SR, C-REC |
| Ação final | Cancelar, marcar `unpaid` ou manter `past_due` | As mesmas três | Refazer a escolha | S-SR, C-REC |
| Portal | Configurável: troca de plano, pausa, cancelamento imediato ou no fim do período, pagamento de fatura | Ações fixas: ver assinatura, cancelar no fim do período, gerenciar cartões, editar dados, ver as 5 faturas mais recentes | Troca de plano, pausa e pagamento de fatura saem do portal e vão para o produto do cliente | S-PORT, C-PORT |
| Sessão do portal | Sessão criada pela API de billing portal | `POST /v1/customer-portal-sessions` com `customer`, `flow_data`, `locale`, `return_url` | Reescrever. Link direto vale 30 dias | S-PORT, C-PORT |
| Relógio de teste | Test Clocks | sem equivalente | Testar renovação com preço diário e `trial_end: "now"` | S-TC, C-SBX |

## 9. Recursos da Stripe sem equivalente

Sem contrato público na Chargefy em 2026-12-14. Para cada um, avise o usuário e registre no plano a alternativa ou a remoção:

- Moedas diferentes de `brl`, preços multimoeda e cobrança internacional.
- Stripe Tax, `automatic_tax`, tax rates e tax codes.
- Preços por faixas (`tiered`), `transform_quantity` e `unit_amount_decimal`.
- Meters e meter events no formato da Stripe.
- Itens com intervalos diferentes na mesma assinatura.
- Mais de um desconto na mesma assinatura ou sessão.
- Quotes, credit notes e invoice items avulsos por endpoint próprio.
- Transfers, cobrança com destino, `application_fee_amount` por cobrança e `on_behalf_of`.
- Repasse manual e instantâneo.
- Objeto de saldo.
- Test Clocks.
- Radar, regras de fraude e alertas antecipados de fraude.
- Link, Apple Pay e Google Pay.
- Wildcard em inscrição de webhook.
- SDK de servidor, pacote React e SDKs nativos de mobile.
- Portal com troca de plano, pausa e pagamento de fatura.
- Sigma e Data Pipeline.
- Mandatos de Pix Automático.

## 10. Pendências deste arquivo

- **P-04**: Pix Automático. A doc da API diz que Pix não tem cobrança automática, e o site público anuncia o recurso.
- **P-05**: parcelamento brasileiro na Stripe. A doc da Stripe não lista o Brasil. Confirmar por conta.
- **P-07**: importação de assinatura em `paused`, `past_due` e `unpaid`.
- **P-08**: campos opcionais aceitos no modo de importação, como `discount` e `cancel_at_period_end`.
- **P-09**: saldo de crédito do cliente (`customer.balance`).
- **P-10**: marketplace com valor de repasse variável por venda.
