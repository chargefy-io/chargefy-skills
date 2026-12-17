# Mapeamento de objetos: Vindi para Chargefy

**Para que serve:** traduzir cada objeto, campo, status e operação da Vindi para o equivalente da Chargefy, e dizer o que fazer quando não há equivalente.

**Quando ler:** na fase 2 (mapeamento), ao escrever as funções que transformam um registro exportado em corpo de requisição, e sempre que um campo da Vindi aparecer no código sem destino claro.

**Resumo:**

- A Vindi separa plano (recorrência), produto (item) e esquema de preço. A Chargefy junta valor e recorrência no `price`. A unidade de tradução é o item do plano: um `plan_item` vira um `price` recorrente.
- Dinheiro muda de reais em decimal para centavos inteiros. Datas mudam do fuso da conta para instante em UTC.
- `backdate_start_date` recebe o início do período atual (`current_period.start_at`), não o início da assinatura.
- Os IDs da Vindi são inteiros sem prefixo. Guarde o tipo do objeto junto com o ID.
- Sem equivalente na Chargefy: preço por faixa, preço mínimo, desconto do tipo `quantity`, reativação, débito em conta, cartão de débito, PayPal, Bolepix, Pix Automático e nota fiscal.
- Todas as tabelas de status trazem todos os valores que a especificação da Vindi lista.

## Sumário

1. Fontes citadas nas tabelas
2. Convenções que mudam
3. Cliente
4. Produto
5. Plano e item de plano, que viram preço
6. Assinatura
7. Item da assinatura
8. Desconto
9. Fatura (`bill`)
10. Cobrança e transação
11. Perfil de pagamento e métodos
12. Uso medido
13. Split
14. Status: listas completas
15. Operações
16. O que fica fora
17. Pendências deste arquivo

## 1. Fontes citadas nas tabelas

Lidas em 2026-12-14.

| Rótulo na coluna Fonte | Endereço |
| --- | --- |
| Especificação Vindi | `https://vindi.github.io/api-docs/dist/`, com o Swagger em `https://app.vindi.com.br/api/v1/docs` |
| Introdução Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/203020644` |
| Contrato Chargefy | `https://docs.chargefy.io/openapi.json` |
| Importação Chargefy | `https://docs.chargefy.io/payments/import-subscriptions` |
| Metadata Chargefy | `https://docs.chargefy.io/api-reference/metadata` |
| Descontos Chargefy | `https://docs.chargefy.io/products-prices-discounts/create-and-apply-discounts` |

## 2. Convenções que mudam

| Tema | Vindi | Chargefy |
| --- | --- | --- |
| Base | `https://app.vindi.com.br/api/v1`. Sandbox em `https://sandbox-app.vindi.com.br/api/v1` | `https://api.chargefy.io/v1` nos dois ambientes. A chave decide: `ch_test_*` ou `ch_live_*` |
| Autenticação | HTTP Basic, chave como usuário, senha vazia, `:` obrigatório | `Authorization: Bearer` com a chave |
| Chave de navegador | Chave pública, só para `POST /v1/public/payment_profiles` | `pk_test_*` e `pk_live_*`, usadas com o `client_secret` de um recurso |
| IDs | Inteiros, únicos por tipo de objeto. `code` é o identificador externo opcional | Texto com prefixo: `cus_`, `prod_`, `price_`, `sub_`, `si_`, `subsched_`, `disc_`, `inv_`, `pi_`, `ch_`, `pm_`, `seti_`, `re_`, `dp_`, `txn_`, `evt_`, `we_` |
| Dinheiro | Decimal em reais. Enviado como número (`149.9`), devolvido como texto | Inteiro em centavos (`14990`). Moeda `brl` |
| Datas | ISO 8601 no fuso configurado na conta (`2026-12-20T00:00:00.000-03:00`) | ISO 8601, instante em UTC (`2026-12-20T03:00:00Z`) |
| Atualização | `PUT` | `POST` no recurso, que mescla. Não há `PATCH` nem `PUT` |
| Paginação | `page` e `per_page` (até 50), cabeçalhos `Total`, `Per-Page` e `Link` | `limit` (1 a 100), `starting_after`, `ending_before`, envelope com `has_more` |
| Limite de requisições | 120 por minuto, cabeçalhos `Rate-Limit-Limit`, `Rate-Limit-Remaining`, `Rate-Limit-Reset` | 120 consultas e 120 escritas por minuto, rajada de 40 em 10 segundos, `429` com `Retry-After` |
| Idempotência | Não há cabeçalho documentado. `code` único evita duplicar cadastro | Cabeçalho `Idempotency-Key` em `POST` e `DELETE`, válido por 24 horas |
| Erros | `422` com a lista `errors` (`id`, `parameter`, `message`) | `{ "error": { "code", "message", "param", "type", "doc_url" } }` |
| Metadados | `metadata` como objeto livre | `metadata` com até 50 chaves, chave de 1 a 40 caracteres, valor em texto de até 500, um nível |

## 3. Cliente

Vindi `customer` para Chargefy `customer`. Criação com `POST /v1/customers`. Só `email` é obrigatório na Chargefy.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `customer.id` | Inteiro (`1042873`) | `customer.metadata` | Chave `source_id`, texto | Converter para texto. O mesmo valor entra na `Idempotency-Key` e no de-para | Especificação Vindi `Customer`; Metadata Chargefy |
| `customer.code` | Texto opcional, único por conta | `customer.metadata` | Chave `source_code`, texto de até 500 | Copiar quando existir | Introdução Vindi; Metadata Chargefy |
| `customer.name` | Texto, obrigatório | `customer.name` | Texto ou `null` | Copiar | Especificação Vindi `Customer`; Contrato Chargefy `POST /v1/customers` |
| `customer.email` | Texto, opcional | `customer.email` | Texto com pelo menos 1 caractere, obrigatório, gravado em minúsculas, não único | Copiar. Cliente sem e-mail: sem equivalente automático, pede decisão do usuário. Não invente endereço | Especificação Vindi `Customer`; Contrato Chargefy `POST /v1/customers` |
| `customer.registry_code` | Texto com CPF ou CNPJ | `customer.document` | Texto. Máscara aceita e normalizada para dígitos. Único entre clientes ativos da organização | Copiar. Documento repetido devolve `409 customer_document_exists` | Especificação Vindi `Customer`; Contrato Chargefy `POST /v1/customers` |
| `customer.registry_code` (quantidade de dígitos) | 11 ou 14 dígitos | `customer.document_type` | `cpf` ou `cnpj` | Não enviar: a Chargefy infere por 11 ou 14 dígitos | Contrato Chargefy `POST /v1/customers` |
| `customer.phones[].number` | Texto E.164 sem o sinal de mais (`5511975416666`) | `customer.phone` | Texto, gravado como `+5511975416666` | Enviar o primeiro telefone com `phone_type` igual a `mobile`. Número sem `+` é lido como brasileiro | Especificação Vindi `Phone`; Contrato Chargefy `POST /v1/customers` |
| `customer.phones[].phone_type` | `mobile` ou `landline` | sem equivalente | | Usar só para escolher qual telefone enviar. Descartar: a Chargefy guarda um telefone | Especificação Vindi `Phone` |
| `customer.phones[].extension` | Texto de até 6 dígitos | sem equivalente | | Manter no sistema do cliente. Descartar na carga | Especificação Vindi `Phone` |
| `customer.address.street` | Texto | `customer.billing_address` | Subcampo `line1`, texto | Juntar `street` e `number` com vírgula: `Rua das Flores, 100` | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.number` | Texto | `customer.billing_address` | Subcampo `line1`, texto | Entra junto com `street` | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.additional_details` | Texto opcional | `customer.billing_address` | Subcampo `line2`, texto | Juntar com `neighborhood`: `Sala 12, Centro` | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.neighborhood` | Texto | `customer.billing_address` | Subcampo `line2`, texto | Entra junto com `additional_details` | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.zipcode` | Texto | `customer.billing_address` | Subcampo `postal_code`, com ou sem máscara. Com `country` igual a `BR`, 8 dígitos | Copiar. CEP com outro tamanho e país `BR` devolve `400 postal_code_country_mismatch` | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.city` | Texto | `customer.billing_address` | Subcampo `city`, texto | Copiar | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.state` | Sigla ISO 3166-2 (`SP`) | `customer.billing_address` | Subcampo `state`, sigla da UF | Copiar. UF fora das 27 siglas devolve `400 parameter_invalid` | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.address.country` | ISO 3166-1 alpha-2 (`BR`) | `customer.billing_address` | Subcampo `country`, 2 letras | Copiar. Nunca ponha a UF neste campo | Especificação Vindi `Address`; Contrato Chargefy `POST /v1/customers` |
| `customer.notes` | Texto livre, interno | sem equivalente | | Manter no sistema do cliente. Não enviar: observação interna pode ter dado sensível | Especificação Vindi `Customer` |
| `customer.metadata` | Objeto livre | `customer.metadata` | Até 50 chaves, valor em texto de até 500 | Converter valores para texto. Renomear chave com acento, espaço ou mais de 40 caracteres. Reservar 4 chaves para o rastreio | Especificação Vindi `Customer`; Metadata Chargefy |
| `customer.status` | `active`, `inactive` ou `archived` | sem equivalente | | O cliente da Chargefy não tem status. Ver a seção 14 | Especificação Vindi `Customer`; Contrato Chargefy `customer` |
| `customer.created_at` | ISO 8601 no fuso da conta | sem equivalente | | `created_at` da Chargefy é gerado na criação. Guardar a data original em `metadata`, chave `source_created_at`, só se o negócio usa | Especificação Vindi `Customer` |
| `customer.updated_at` | ISO 8601 no fuso da conta | sem equivalente | | Descartar. Serve só para a exportação incremental | Especificação Vindi `Customer` |

Campos da Chargefy sem origem na Vindi: `billing_name` (razão social) e `trade_name` (nome fantasia). Deixe vazios, a menos que o sistema do cliente tenha esses dados.

O contrato da Chargefy descreve que `billing_address` também aceita `street`, `number`, `complement` e `neighborhood`, além dos seis subcampos listados. Se preferir manter os campos separados, valide em modo de teste antes de usar.

## 4. Produto

Vindi `product` para Chargefy `product`. Criação com `POST /v1/products`. Só `name` é obrigatório.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `product.id` | Inteiro (`14`) | `product.metadata` | Chave `source_id`, texto | Converter para texto | Especificação Vindi `Product`; Metadata Chargefy |
| `product.code` | Texto opcional | `product.metadata` | Chave `source_code`, texto | Copiar quando existir | Especificação Vindi `Product`; Metadata Chargefy |
| `product.name` | Texto, obrigatório | `product.name` | Texto, obrigatório | Copiar | Especificação Vindi `Product`; Contrato Chargefy `POST /v1/products` |
| `product.description` | Texto, descrição interna | `product.description` | Texto | Copiar só se o texto puder aparecer para o comprador. Senão, não enviar | Especificação Vindi `Product`; Contrato Chargefy `POST /v1/products` |
| `product.unit` | Texto que descreve a unidade | sem equivalente | | Guardar em `metadata`, chave `unit` | Especificação Vindi `Product` |
| `product.status` | `active`, `inactive` ou `deleted` | `product.is_active` | Booleano. Só existe na atualização | Criar só produto `active` em uso. Para arquivar depois: `POST /v1/products/{id}` com `is_active` falso | Especificação Vindi `Product`; Contrato Chargefy `POST /v1/products/{id}` |
| `product.invoice` | `always` ou `never` | sem equivalente | | Regra de nota fiscal. Manter no sistema fiscal do cliente | Especificação Vindi `Product` |
| `product.pricing_schema` | Objeto com `price`, `schema_type` e faixas | sem equivalente | | O valor não fica no produto. Ver a seção 5 | Especificação Vindi `PricingSchema` |
| `product.metadata` | Objeto livre | `product.metadata` | Até 50 chaves | Converter valores para texto | Especificação Vindi `Product`; Metadata Chargefy |
| `product.created_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `Product` |
| `product.updated_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `Product` |

## 5. Plano e item de plano, que viram preço

Na Vindi o plano define a recorrência e não tem valor. O valor vem dos itens do plano (`plan_items`), cada um com um produto e um esquema de preço. Na Chargefy o `price` carrega valor e recorrência juntos e pertence a um produto. Crie um `price` recorrente para cada `plan_item` em uso, com `POST /v1/prices`. Obrigatórios: `product_id`, `currency` e `unit_amount`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `plan_item.id` | Inteiro (`88`) | `price.metadata` | Chave `source_id`, texto. `source_object` igual a `plan_item` | Converter para texto. Entra na `Idempotency-Key` | Especificação Vindi `PlanItem`; Metadata Chargefy |
| `plan_item.product.id` | Inteiro | `price.product` | ID `prod_*`. Na criação o campo se chama `product_id` | Trocar pelo `prod_*` do de-para | Especificação Vindi `PlanItem`; Contrato Chargefy `POST /v1/prices` |
| `plan_item.pricing_schema.price` | Decimal em reais (`149.9`) | `price.unit_amount` | Inteiro em centavos (`14990`) | Converter por texto, sem ponto flutuante: R$ 149,90 vira `14990` | Especificação Vindi `PricingSchema`; Contrato Chargefy `POST /v1/prices` |
| `plan_item.pricing_schema.schema_type` | `flat`, `per_unit`, `step_usage`, `volume_usage` ou `tier_usage` | `price.unit_amount` | Inteiro em centavos | `flat`: valor fixo, item com `quantity` 1. `per_unit`: valor unitário, `quantity` no item. As três de uso por faixa: sem equivalente, pede decisão | Especificação Vindi `PricingSchema`; Contrato Chargefy `price` |
| `plan_item.pricing_schema.minimum_price` | Decimal em reais | sem equivalente | | Manter a regra no sistema do cliente, ou calcular o valor antes de cobrar | Especificação Vindi `PricingSchema` |
| `plan_item.pricing_schema.pricing_ranges` | Lista de faixas com `start_quantity`, `end_quantity`, `price`, `overage_price` | sem equivalente | | O preço da Chargefy é unitário. Calcular o valor no sistema do cliente e cobrar com `price_data`, ou levar ao time da Chargefy | Especificação Vindi `PricingRange`; Contrato Chargefy `price` |
| `plan_item.cycles` | Inteiro ou nulo | sem equivalente | | Item que vale por N ciclos. Ver a seção 7 | Especificação Vindi `PlanItem` |
| `plan.id` | Inteiro (`12`) | `price.metadata` | Chave `source_plan_id`, texto | Converter para texto | Especificação Vindi `Plan`; Metadata Chargefy |
| `plan.code` | Texto opcional | `price.metadata` | Chave `source_plan_code`, texto | Copiar quando existir | Especificação Vindi `Plan`; Metadata Chargefy |
| `plan.name` | Texto | `price.name` | Texto | Copiar | Especificação Vindi `Plan`; Contrato Chargefy `POST /v1/prices` |
| `plan.interval` | `days` ou `months` | `price.recurring.interval` | `day`, `week`, `month` ou `year` | `days` vira `day`. `months` vira `month` | Especificação Vindi `Plan`; Contrato Chargefy `POST /v1/prices` |
| `plan.interval_count` | Inteiro | `price.recurring.interval_count` | Inteiro. Máximo 1460 em `day` e 48 em `month` | Copiar. Plano anual: `month` com 12. Plano semanal: `day` com 7 | Especificação Vindi `Plan`; Contrato Chargefy `POST /v1/prices` |
| (constante) | | `price.currency` | `brl` | Enviar sempre `brl` | Contrato Chargefy `POST /v1/prices` |
| (constante) | | `price.type` | `one_time` ou `recurring` | Enviar `recurring` | Contrato Chargefy `POST /v1/prices` |
| `plan.billing_trigger_type` | `beginning_of_period`, `end_of_period` ou `day_of_month` | sem equivalente | | O preço não guarda gatilho. A data de cobrança vem da âncora da assinatura. Ver a seção 6 | Especificação Vindi `Plan` |
| `plan.billing_trigger_day` | Inteiro | sem equivalente | | Idem | Especificação Vindi `Plan` |
| `plan.billing_cycles` | Inteiro ou nulo (sem fim) | sem equivalente | | Vai para a assinatura: agendamento com `iterations`. Ver a seção 6 | Especificação Vindi `Plan` |
| `plan.installments` | Inteiro | `subscription.payment_settings` | `payment_method_options.credit_card.installments.plan` com `count` de 2 a 21 | Só em plano com período maior que um mês, com cartão. `1` significa à vista: não enviar | Especificação Vindi `Plan`; Contrato Chargefy `POST /v1/subscriptions` |
| `plan.invoice_split` | Booleano | sem equivalente | | Regra de nota fiscal. Manter no sistema fiscal do cliente | Especificação Vindi `Plan` |
| `plan.description` | Texto, descrição interna | sem equivalente | | Descartar, ou guardar em `metadata`, chave `plan_description` | Especificação Vindi `Plan` |
| `plan.status` | `active`, `inactive` ou `deleted` | `price.is_active` | Booleano | `active` cria com `is_active` verdadeiro. Os outros dois só são criados se houver assinatura ativa usando | Especificação Vindi `Plan`; Contrato Chargefy `POST /v1/prices` |
| `plan.metadata` | Objeto livre | `price.metadata` | Até 50 chaves | Converter valores para texto | Especificação Vindi `Plan`; Metadata Chargefy |
| `plan.interval_name` | Texto gerado | sem equivalente | | Descartar | Especificação Vindi `Plan` |

Regras da Chargefy que afetam o catálogo:

- `currency`, `unit_amount`, `type`, `recurring` e o produto do preço não mudam depois da criação. Para outro valor, crie outro `price` e arquive o antigo com `is_active` falso.
- Todos os itens de uma assinatura precisam ter a mesma moeda e o mesmo intervalo. Uma assinatura da Vindi segue um plano só, o que atende a regra.
- Valor mínimo do preço: `A confirmar` (pendência P-03). Teste em modo de teste todo `unit_amount` abaixo de `500`.

## 6. Assinatura

Vindi `subscription` para Chargefy `subscription`. Criação com `POST /v1/subscriptions`. Obrigatórios: `customer` e `items`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `subscription.id` | Inteiro (`553117`) | `subscription.metadata` | Chave `source_id`, texto | Converter para texto. Entra na `Idempotency-Key` | Especificação Vindi `Subscription`; Metadata Chargefy |
| `subscription.code` | Texto opcional | `subscription.metadata` | Chave `source_code`, texto | Copiar quando existir | Especificação Vindi `Subscription`; Metadata Chargefy |
| `subscription.customer.id` | Inteiro | `subscription.customer` | ID `cus_*` | Trocar pelo `cus_*` do de-para | Especificação Vindi `Subscription`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.plan.id` | Inteiro | `subscription.items` | Lista de itens | Não vira campo. Serve para achar o `price_*` de cada item. Ver a seção 7 | Especificação Vindi `Subscription`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.current_period.start_at` | ISO 8601 no fuso da conta | `subscription.backdate_start_date` | ISO 8601 em UTC, no passado. Vira `current_period_start` e `start_date` | Converter para UTC. É o início do período já cobrado na Vindi | Especificação Vindi `Period::Summary`; Importação Chargefy |
| `subscription.next_billing_at` | ISO 8601 no fuso da conta | `subscription.billing_cycle_anchor` | ISO 8601 em UTC, no futuro. Vira `current_period_end` e `next_billing_at` | Converter para UTC. Sem valor futuro: não importar, tratar à mão | Especificação Vindi `Subscription`; Importação Chargefy |
| (constante) | | `subscription.proration_behavior` | `none` | Enviar sempre `none` na importação | Importação Chargefy |
| `subscription.start_at` | ISO 8601 no fuso da conta | `subscription.metadata` | Chave `source_start_at`, texto | Guardar a data original da assinatura. Não usar em `backdate_start_date` | Especificação Vindi `Subscription`; Importação Chargefy |
| `subscription.current_period.end_at` | ISO 8601 | `subscription.current_period_end` | ISO 8601 em UTC, somente leitura | Não enviar. Usar na verificação: deve bater com a âncora | Especificação Vindi `Period::Summary`; Contrato Chargefy `subscription` |
| `subscription.current_period.cycle` | Inteiro | `subscription.metadata` | Chave `source_cycle`, texto | Guardar. Serve para calcular os ciclos restantes | Especificação Vindi `Period::Summary` |
| `subscription.end_at` | ISO 8601 ou nulo | `subscription.cancel_at` | ISO 8601 em UTC, no futuro | Copiar em UTC quando houver data de término futura | Especificação Vindi `Subscription`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.billing_cycles` | Inteiro ou nulo | sem equivalente | | Ciclos restantes: `billing_cycles` menos `current_period.cycle`. Criar `POST /v1/subscription-schedules` com `iterations` e `end_behavior` igual a `cancel` | Especificação Vindi `Subscription`; Contrato Chargefy `POST /v1/subscription-schedules` |
| `subscription.interval` | `days` ou `months` | `price.recurring.interval` | `day` ou `month` | Vem do preço de cada item | Especificação Vindi `Subscription`; Contrato Chargefy `price` |
| `subscription.interval_count` | Inteiro | `price.recurring.interval_count` | Inteiro | Vem do preço de cada item | Especificação Vindi `Subscription`; Contrato Chargefy `price` |
| `subscription.billing_trigger_type` | `beginning_of_period`, `end_of_period` ou `day_of_month` | sem equivalente | | A Chargefy tem uma âncora só. Usar sempre `next_billing_at` como âncora. `end_of_period`: pendência P-07 | Especificação Vindi `Subscription` |
| `subscription.billing_trigger_day` | Inteiro | sem equivalente | | Preservado pela âncora no dia certo | Especificação Vindi `Subscription` |
| `subscription.installments` | Inteiro | `subscription.payment_settings` | `payment_method_options.credit_card.installments.plan` com `type` igual a `fixed_count`, `interval` igual a `month` e `count` de 2 a 21 | Só em período maior que um mês, sem item medido e com cartão (não vale em assinatura cobrada por fatura). Fora disso a Chargefy devolve `400 subscription_installments_not_supported`. O campo é somente leitura na atualização | Especificação Vindi `Subscription`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.payment_method.code` | Texto (`credit_card`, `bank_slip`) | `subscription.collection_method` | `charge_automatically` ou `send_invoice` | Cartão já salvo na Chargefy: `charge_automatically`. Boleto, Pix ou cartão ainda não recadastrado: `send_invoice` | Especificação Vindi `PaymentMethod::Summary`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.payment_method.code` (boleto e Pix) | Texto | `subscription.days_until_due` | Inteiro, só com `send_invoice`. Padrão `0` | Enviar o prazo de vencimento que o negócio usa | Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.payment_profile.id` | Inteiro ou nulo | `subscription.default_payment_method` | ID `pm_*` | Só depois que o cartão existir na Chargefy. Na importação, omitir | Especificação Vindi `PaymentProfile::Summary`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.metadata` | Objeto livre | `subscription.metadata` | Até 50 chaves | Converter valores para texto | Especificação Vindi `Subscription`; Metadata Chargefy |
| `subscription.subscription_affiliates` | Lista com `affiliate_id`, `amount`, `amount_type` | `subscription.affiliates` | Lista de até 8 itens com `affiliation` e `affiliate_fee_rate` | Ver a seção 13 | Especificação Vindi `SubscriptionAffiliate::Response::Full`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription.invoice_split` | Booleano | sem equivalente | | Regra de nota fiscal. Manter no sistema fiscal do cliente | Especificação Vindi `Subscription` |
| `subscription.pix_automatic_consent_url` | URL | sem equivalente | | Pix Automático não existe no contrato. A assinatura passa a ser cobrada por fatura a cada ciclo | Especificação Vindi `Subscription`; Contrato Chargefy `payment_intent` |
| `subscription.overdue_since` | ISO 8601 ou nulo | sem equivalente | | A importação não cria assinatura em atraso. Ver a seção 14 e a pendência P-06 | Especificação Vindi `Subscription`; Importação Chargefy |
| `subscription.cancel_at` | ISO 8601 ou nulo | `subscription.canceled_at` | ISO 8601 em UTC, no passado | Só para importar histórico cancelado. Campo fora do contrato da operação: pendência P-02 | Especificação Vindi `Subscription`; Importação Chargefy |
| `subscription.status` | `active`, `canceled`, `future` ou `expired` | `subscription.status` | `active`, `paused`, `canceled`, `unpaid`, `past_due`, `incomplete`, `incomplete_expired` ou `trialing` | Não se envia. Resulta dos campos de data. Ver a seção 14 | Especificação Vindi `Subscription`; Contrato Chargefy `subscription` |
| `subscription.created_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `Subscription` |
| `subscription.updated_at` | ISO 8601 | sem equivalente | | Descartar. Serve só para a exportação incremental | Especificação Vindi `Subscription` |

A Vindi não tem período de teste no modelo. Se o cliente simula trial com `start_at` futuro ou com desconto de 100%, use `trial_end` no futuro no lugar da âncora: a assinatura nasce `trialing`.

### Gatilho de cobrança

`billing_trigger_type` diz quando a Vindi cobra o período.

| Valor na Vindi | O que significa | Como fica na Chargefy |
| --- | --- | --- |
| `beginning_of_period` | Pré-pago: cobra no início do período | Igual. A âncora é `next_billing_at` |
| `end_of_period` | Pós-pago: cobra no fim, pelo período que passou | A Chargefy cobra o período que começa. A data e o valor da próxima cobrança ficam iguais, mas o período pago muda de sentido. Decida com o usuário como tratar o último período em caso de cancelamento (pendência P-07) |
| `day_of_month` | Dia fixo do mês, com `billing_trigger_day` | A âncora no dia certo preserva o dia de cobrança |

## 7. Item da assinatura

Vindi `product_item` para Chargefy `subscription_item`, enviado dentro de `items` na criação da assinatura. A resposta da Vindi traz só os 25 primeiros itens. Acima disso, leia `GET /subscriptions/{id}/product_items`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `product_item.id` | Inteiro (`770342`) | `subscription_item.metadata` | Chave `source_id`, texto | Converter para texto | Especificação Vindi `ProductItem`; Contrato Chargefy `POST /v1/subscriptions` |
| `product_item.product.id` | Inteiro | `subscription_item.price` | ID `price_*`, recorrente e ativo | Achar o `price_*` criado para o `plan_item` do mesmo produto e plano | Especificação Vindi `ProductItem`; Contrato Chargefy `POST /v1/subscriptions` |
| `product_item.pricing_schema.price` | Decimal em reais | `subscription_item.price_data` | Objeto com `unit_amount` em centavos, `recurring.interval`, `recurring.interval_count` e `name` | Usar só quando o valor do item difere do `plan_item`, ou o produto não está no plano. Nunca junto com `price` | Especificação Vindi `ProductItem`; Contrato Chargefy `POST /v1/subscriptions` |
| `product_item.quantity` | Inteiro. Padrão 1 | `subscription_item.quantity` | Inteiro. Padrão 1 | Copiar | Especificação Vindi `ProductItem`; Contrato Chargefy `POST /v1/subscriptions` |
| `product_item.status` | `active`, `inactive` ou `deleted` | sem equivalente | | Importar só item `active` | Especificação Vindi `ProductItem` |
| `product_item.cycles` | Inteiro ou nulo (sem fim) | sem equivalente | | Ciclos restantes: `cycles` menos `uses`. Zero: não importar o item. Maior que zero: agendamento com fases, validado em modo de teste (pendência P-12), ou decisão do usuário | Especificação Vindi `ProductItem`; Contrato Chargefy `POST /v1/subscription-schedules` |
| `product_item.uses` | Inteiro | sem equivalente | | Usar no cálculo acima. Descartar depois | Especificação Vindi `ProductItem` |
| `product_item.discounts` | Lista de descontos ativos | `subscription.discount` | ID `disc_*`, um por assinatura | Ver a seção 8 | Especificação Vindi `ProductItem`; Contrato Chargefy `POST /v1/subscriptions` |
| `product_item.created_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `ProductItem` |
| `product_item.updated_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `ProductItem` |

Enviar só o produto no item não funciona na Chargefy: cada item pede `price` ou `price_data`.

## 8. Desconto

Vindi `discount`, ligado a um `product_item`, para Chargefy `discount`. Criação com `POST /v1/discounts`. Obrigatórios: `name` e `type`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `discount.id` | Inteiro | `discount.metadata` | Chave `source_id`, texto | Converter para texto | Especificação Vindi `Discount`; Metadata Chargefy |
| (sem origem) | | `discount.name` | Texto, obrigatório | Montar um nome: `Migrado da Vindi 12,5%` | Contrato Chargefy `POST /v1/discounts` |
| `discount.discount_type` | `percentage`, `amount` ou `quantity` | `discount.type` | `percentage` ou `fixed` | `percentage` vira `percentage`. `amount` vira `fixed`. `quantity`: sem equivalente, converter em valor fixo (preço unitário vezes a quantidade) | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| `discount.percentage` | Decimal de 0.01 a 100 | `discount.percent_off_basis_points` | Inteiro de 1 a 10000 | Multiplicar por 100: `12.5` vira `1250` | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| `discount.amount` | Decimal em reais | `discount.amount_off` | Inteiro em centavos | R$ 10,00 vira `1000`. Enviar `currency` igual a `brl` | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| (constante, só em `fixed`) | | `discount.currency` | `brl` | Enviar junto com `amount_off` | Contrato Chargefy `POST /v1/discounts` |
| `discount.quantity` | Inteiro | sem equivalente | | Converter em valor fixo, ou tirar da quantidade do item | Especificação Vindi `Discount` |
| `discount.cycles` | Inteiro ou nulo (sem fim) | `discount.duration` | `once`, `forever` ou `repeating` | Nulo vira `forever`. `1` vira `once`. Outro valor vira `repeating` | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| `discount.cycles` (maior que 1) | Inteiro de ciclos | `discount.duration_in_months` | Inteiro de meses | Ciclos restantes vezes os meses do intervalo. Os ciclos restantes não vêm na API (pendência P-18) | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| `discount.product_item.product.id` | Inteiro | `discount.applies_to` | Subcampo `products`, lista de `prod_*` | Trocar pelo `prod_*` do de-para, para o desconto valer só naquele produto | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| `discount.status` | `active`, `inactive` ou `deleted` | `discount.is_active` | Booleano | Importar só `active` | Especificação Vindi `Discount`; Contrato Chargefy `POST /v1/discounts` |
| `discount.created_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `Discount` |
| `discount.updated_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `Discount` |

Diferença de regra: na Vindi um item pode ter vários descontos, e cada um é calculado sobre o valor original. Na Chargefy cada cobrança recebe no máximo um desconto. Quando houver mais de um, escolha com o usuário: um desconto único com o efeito somado, ou `price_data` com o valor líquido.

Exemplo: item de R$ 100,00 com dois descontos na Vindi, R$ 10,00 e 50%. A Vindi cobra R$ 40,00. Na Chargefy, crie um desconto `fixed` com `amount_off` igual a `6000`, ou um item com `price_data.unit_amount` igual a `4000`.

## 9. Fatura (`bill`)

Vindi `bill` para Chargefy `invoice`. Faturas já pagas não são importadas. Esta tabela serve para reescrever o código que lê faturas e para recriar fatura pendente como avulsa, com `POST /v1/invoices`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `bill.id` | Inteiro (`9120045`) | `invoice.metadata` | Chave `source_id`, texto | Só em fatura recriada | Especificação Vindi `Bill`; Metadata Chargefy |
| `bill.code` | Texto opcional | `invoice.metadata` | Chave `source_code`, texto | Só em fatura recriada | Especificação Vindi `Bill`; Metadata Chargefy |
| `bill.amount` | Decimal em reais | `invoice.amount_due` | Inteiro em centavos, somente leitura | Na criação, o valor vem de `amount` ou da soma de `line_items` | Especificação Vindi `Bill`; Contrato Chargefy `invoice` |
| `bill.status` | `review`, `pending`, `paid`, `canceled` ou `scheduled` | `invoice.status` | `draft`, `open`, `paid`, `uncollectible` ou `void` | Ver a seção 14 | Especificação Vindi `Bill`; Contrato Chargefy `invoice` |
| `bill.due_at` | ISO 8601 no fuso da conta | `invoice.due_date` | ISO 8601 com hora, em UTC. Data sem hora devolve `400` | Converter para UTC com hora | Especificação Vindi `Bill`; Contrato Chargefy `POST /v1/invoices` |
| `bill.billing_at` | ISO 8601 | sem equivalente | | A fatura da Chargefy nasce na criação. Agendar a criação no sistema do cliente | Especificação Vindi `Bill` |
| `bill.url` | URL da página de pagamento | `invoice.hosted_invoice_url` | URL, somente leitura | Trocar o link enviado ao cliente | Especificação Vindi `Bill`; Contrato Chargefy `invoice` |
| `bill.installments` | Inteiro | `invoice.payment_settings` | `payment_method_options` com parcelamento | Só quando o negócio parcela fatura | Especificação Vindi `Bill`; Contrato Chargefy `POST /v1/invoices` |
| `bill.bill_items[].amount` | Decimal em reais. Desconto vem como item negativo | `invoice.line_items` | Lista. Cada item com `price` ou `price_data` (`currency`, `unit_amount`), `quantity`, `description` e `amount_discount` | Item positivo vira linha. Item negativo vira `amount_discount` na linha correspondente | Especificação Vindi `BillItem`; Contrato Chargefy `POST /v1/invoices` |
| `bill.bill_items[].description` | Texto | `invoice.line_items` | Subcampo `description` | Copiar | Especificação Vindi `BillItem`; Contrato Chargefy `POST /v1/invoices` |
| `bill.bill_items[].quantity` | Inteiro | `invoice.line_items` | Subcampo `quantity` | Copiar | Especificação Vindi `BillItem`; Contrato Chargefy `POST /v1/invoices` |
| `bill.customer.id` | Inteiro | `invoice.customer` | ID `cus_*`, obrigatório | Trocar pelo `cus_*` do de-para | Especificação Vindi `Bill`; Contrato Chargefy `POST /v1/invoices` |
| `bill.subscription.id` | Inteiro ou nulo | `invoice.subscription` | ID `sub_*` ou nulo | Só leitura no código novo. Em fatura recriada, omitir: ela é avulsa | Especificação Vindi `Bill`; Contrato Chargefy `invoice` |
| `bill.period.id` | Inteiro ou nulo | sem equivalente | | Não há objeto de período. O período está em `current_period_start` e `current_period_end` da assinatura | Especificação Vindi `Bill`; Contrato Chargefy `subscription` |
| `bill.charges` | Lista de cobranças | `invoice.latest_charge` | ID `ch_*` da tentativa mais recente | No código novo, ler `invoice.payment_intent` e `invoice.attempt_count` | Especificação Vindi `Bill`; Contrato Chargefy `invoice` |
| `bill.payment_condition.penalty_fee_value` | Decimal | `invoice.late_fee` | Objeto com `type` (`percentage` ou `fixed`) e `value` | Copiar a regra de multa. Conferir a unidade em modo de teste | Especificação Vindi `PaymentCondition`; Contrato Chargefy `POST /v1/invoices` |
| `bill.payment_condition.daily_fee_value` | Decimal, juros ao dia | `invoice.interest` | Objeto com `percent_per_month` | Converter juros ao dia em percentual ao mês | Especificação Vindi `PaymentCondition`; Contrato Chargefy `POST /v1/invoices` |
| `bill.payment_condition.after_due_days` | Inteiro | `invoice.allow_late_payment` | Booleano | Maior que zero vira verdadeiro | Especificação Vindi `PaymentCondition`; Contrato Chargefy `POST /v1/invoices` |
| `bill.payment_condition.payment_condition_discounts` | Lista de descontos de pontualidade | sem equivalente | | Manter a regra no sistema do cliente | Especificação Vindi `PaymentConditionDiscount` |
| `bill.bill_affiliates` | Lista | `invoice.affiliates` | Lista com `affiliation` e `affiliate_fee_rate` | Ver a seção 13 | Especificação Vindi `BillAffiliate::Response::Full`; Contrato Chargefy `POST /v1/invoices` |
| `bill.seen_at` | ISO 8601 | sem equivalente | | Descartar | Especificação Vindi `Bill` |
| `bill.metadata` | Objeto livre | `invoice.metadata` | Até 50 chaves | Converter valores para texto | Especificação Vindi `Bill`; Metadata Chargefy |

Fatura pendente na data da virada: deixe a Vindi terminar de cobrar, ou cancele lá e recrie na Chargefy. Nunca as duas coisas.

## 10. Cobrança e transação

Na Vindi a `charge` agrupa as tentativas de uma fatura, e cada tentativa é uma `transaction`. Na Chargefy o `payment_intent` acompanha o pagamento, e cada tentativa é uma `charge`. Atenção ao nome: `transaction` na Chargefy é lançamento do extrato, não tentativa.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `charge.id` | Inteiro (`8840231`) | `payment_intent.id` | Texto `pi_*` | Não se importa. Coluna nova no banco do cliente para o ID da Chargefy | Especificação Vindi `Charge`; Contrato Chargefy `payment_intent` |
| `charge.amount` | Decimal em reais | `payment_intent.amount` | Inteiro em centavos | Converter ao ler | Especificação Vindi `Charge`; Contrato Chargefy `payment_intent` |
| `charge.status` | `pending`, `paid`, `canceled`, `processing` ou `fraud_review` | `payment_intent.status` | `processing`, `succeeded`, `canceled`, `requires_action`, `requires_payment_method`, `requires_confirmation` ou `requires_capture` | Ver a seção 14 | Especificação Vindi `Charge`; Contrato Chargefy `payment_intent` |
| `charge.due_at` | ISO 8601 | `invoice.due_date` | ISO 8601 em UTC | O vencimento fica na fatura | Especificação Vindi `Charge`; Contrato Chargefy `invoice` |
| `charge.paid_at` | ISO 8601 | `invoice.paid_at` | ISO 8601 em UTC | Em venda sem fatura, usar a data do evento `payment.intent.succeeded` | Especificação Vindi `Charge`; Contrato Chargefy `invoice` |
| `charge.installments` | Inteiro | `payment_intent.installments` | Objeto com o plano de parcelas | Ler no pagamento | Especificação Vindi `Charge`; Contrato Chargefy `payment_intent` |
| `charge.attempt_count` | Inteiro | `invoice.attempt_count` | Inteiro | Em assinatura, as tentativas são contadas na fatura | Especificação Vindi `Charge`; Contrato Chargefy `invoice` |
| `charge.next_attempt` | Data | `invoice.next_payment_attempt` | ISO 8601 em UTC ou nulo | Ler na fatura | Especificação Vindi `Charge`; Contrato Chargefy `invoice` |
| `charge.print_url` | URL do boleto | `payment_intent.next_action` | Objeto com os dados do boleto ou do Pix | Ler o link no pagamento ou em `invoice.hosted_invoice_url` | Especificação Vindi `Charge`; Contrato Chargefy `payment_intent` |
| `charge.last_transaction` | Objeto `transaction` | `payment_intent.latest_charge` | ID `ch_*` | Buscar a tentativa com `GET /v1/charges/{id}` | Especificação Vindi `Charge`; Contrato Chargefy `payment_intent` |
| `charge.payment_method.code` | Texto | `payment_intent.payment_method_types` | Lista com `credit_card`, `pix` ou `boleto` | Ver a seção 11 | Especificação Vindi `PaymentMethod::Summary`; Contrato Chargefy `payment_intent` |
| `transaction.id` | Inteiro | `charge.id` | Texto `ch_*` | Não se importa | Especificação Vindi `Transaction`; Contrato Chargefy `charge` |
| `transaction.transaction_type` | 12 valores | sem equivalente | | Cada tipo vira um objeto diferente. Ver a seção 14 | Especificação Vindi `Transaction` |
| `transaction.status` | `processing`, `success`, `rejected`, `failure`, `timeout`, `waiting`, `canceled` ou `fraud_review` | `charge.status` | `pending`, `processing`, `succeeded`, `failed` ou `canceled` | Ver a seção 14 | Especificação Vindi `Transaction`; Contrato Chargefy `charge` |
| `transaction.amount` | Decimal em reais | `charge.amount` | Inteiro em centavos | Converter ao ler | Especificação Vindi `Transaction`; Contrato Chargefy `charge` |
| `transaction.gateway_message` | Texto | `charge.payment_error` | Objeto com o código e a mensagem da recusa | Decidir pelo código, não pela mensagem | Especificação Vindi `Transaction`; Contrato Chargefy `charge` |
| `transaction.gateway_response_code` | Texto do adquirente | `charge.payment_error` | Objeto | Os códigos mudam. Refazer a tabela de motivos de recusa do sistema | Especificação Vindi `Transaction`; Contrato Chargefy `charge` |
| `transaction.gateway_authorization` | Texto | sem equivalente | | Manter no histórico exportado | Especificação Vindi `Transaction` |
| `transaction.gateway_transaction_id` | Texto. Em boleto, o nosso número | sem equivalente | | Manter no histórico exportado, para conciliação de pagamentos antigos | Especificação Vindi `Transaction` |
| `transaction.gateway.connector` | Texto (nome do conector) | sem equivalente | | Usar no inventário para saber qual adquirente processa. Não migra | Especificação Vindi `Gateway::Summary` |
| `transaction.fraud_detector_score` | Decimal de 0 a 1 | sem equivalente | | Descartar | Especificação Vindi `Transaction` |
| `transaction.fraud_detector_status` | 6 valores | sem equivalente | | Descartar. Não há revisão manual de fraude no contrato | Especificação Vindi `Transaction` |
| `transaction.three_ds_transaction` | Objeto | sem equivalente | | Descartar. A autenticação aparece como `requires_action` no pagamento | Especificação Vindi `ThreeDsTransaction::Summary`; Contrato Chargefy `payment_intent` |

## 11. Perfil de pagamento e métodos

Vindi `payment_profile` para Chargefy `payment_method`. Não há importação: o `payment_method` nasce de um setup intent confirmado no navegador, com o Chargefy.js.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `payment_profile.id` | Inteiro (`330118`) | `payment_method.id` | Texto `pm_*` | Não se importa. Registrar no de-para quando o cliente recadastrar o cartão | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.gateway_token` | Texto, token do cofre da Vindi | sem equivalente | | A API da Chargefy não aceita token de outro cofre. Não enviar | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.token` | Texto, referência interna | sem equivalente | | Descartar | Especificação Vindi `PaymentProfile` |
| `payment_profile.card_number_first_six` | 6 dígitos | `payment_method.card` | Subcampo `bin` | Só para conferir se o cartão recadastrado é o mesmo | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.card_number_last_four` | 4 dígitos | `payment_method.card` | Subcampo `last4` | Usar no aviso ao cliente: "cartão final 4444" | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.card_expiration` | Texto `MM/AA` | `payment_method.card` | Subcampos `exp_month` e `exp_year` | Usar para priorizar o recadastro de cartão perto de vencer | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.holder_name` | Texto | `payment_method.billing_details` | Subcampo `name` | Preenchido pelo comprador no recadastro | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.payment_company.code` | Texto (bandeira ou banco) | `payment_method.card` | Subcampo `brand` | Só para exibição | Especificação Vindi `PaymentCompany`; Contrato Chargefy `payment_method` |
| `payment_profile.customer.id` | Inteiro | `payment_method.customer` | ID `cus_*` | O cartão novo fica ligado ao cliente do de-para | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.status` | `active`, `inactive` ou `deleted` | sem equivalente | | Pedir recadastro só para perfil `active` usado por assinatura da coorte | Especificação Vindi `PaymentProfile` |
| `payment_profile.type` | Texto (`PaymentProfile::CreditCard`) | `payment_method.type` | `credit_card` | Só cartão de crédito tem equivalente | Especificação Vindi `PaymentProfile`; Contrato Chargefy `payment_method` |
| `payment_profile.bank_branch` | Texto | sem equivalente | | Débito em conta não existe no contrato. Mudar o cliente de método | Especificação Vindi `PaymentProfile` |
| `payment_profile.bank_account` | Texto | sem equivalente | | Idem | Especificação Vindi `PaymentProfile` |
| `payment_profile.allow_as_fallback` | Booleano | sem equivalente | | A recuperação da Chargefy usa o cartão padrão da assinatura | Especificação Vindi `PaymentProfile` |
| `payment_profile.renewed_card` | Objeto | sem equivalente | | Atualização automática de cartão: pendência P-09 | Especificação Vindi `PaymentProfile` |

Métodos de pagamento. Os códigos são definidos por conta: liste com `GET /payment_methods` e mapeie cada `code` que aparecer.

| Método na Vindi | Valor na Chargefy | Ação |
| --- | --- | --- |
| Cartão de crédito (`credit_card`) | `credit_card` | Migra, com recadastro ou portabilidade do cartão |
| Boleto (`bank_slip`) | `boleto` | Migra. Em assinatura, por fatura (`send_invoice`) |
| Pix | `pix` | Migra. Em assinatura, por fatura a cada ciclo |
| Pix Automático | sem equivalente | A assinatura passa a ser paga por fatura com Pix, ou o cliente cadastra cartão |
| Bolepix | sem equivalente no contrato | Pendência P-04 |
| Débito em conta (`bank_debit`) | sem equivalente | Mudar o cliente para cartão, Pix ou boleto antes da virada |
| Cartão de débito | sem equivalente no contrato | Pendência P-04 |
| PayPal | sem equivalente | Mudar o cliente de método |
| Dinheiro, com baixa manual | `POST /v1/invoices/{id}/pay` com `paid_out_of_band` verdadeiro | Marca a fatura como paga por fora |

## 12. Uso medido

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `usage.product_item.id` | Inteiro | `subscription_item.id` | Texto `si_*`, enviado em `subscription_item` | O item precisa ter `usage_type` igual a `metered` | Especificação Vindi `Usage`; Contrato Chargefy `POST /v1/subscription-item-usage-records` |
| `usage.quantity` | Inteiro | `subscription_item.quantity` | Inteiro maior ou igual a zero, enviado em `quantity` do registro de uso | Copiar. `action` igual a `increment` soma. `set` substitui | Especificação Vindi `Usage`; Contrato Chargefy `POST /v1/subscription-item-usage-records` |
| `usage.period_id` (parâmetro) | Inteiro | sem equivalente | | A Chargefy usa o período corrente do item. `timestamp` precisa estar dentro dele | Especificação Vindi `Usage`; Contrato Chargefy `POST /v1/subscription-item-usage-records` |
| `usage.description` | Texto | `subscription_item.metadata` | Texto, no `metadata` do registro de uso | Copiar quando o negócio usa | Especificação Vindi `Usage`; Contrato Chargefy `POST /v1/subscription-item-usage-records` |

Uso do período aberto não é importado. Vire assinaturas com uso na troca de período e feche o período na Vindi.

## 13. Split

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `subscription_affiliate.affiliate_id` | Inteiro | `subscription.affiliates` | Subcampo `affiliation`, ID `aff_*` | Trocar pelo ID da parceria ativa na Chargefy. O recebedor precisa aceitar o convite antes | Especificação Vindi `SubscriptionAffiliate::Response::Full`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription_affiliate.amount` com `amount_type` 2 | Percentual | `subscription.affiliates` | Subcampo `affiliate_fee_rate`, inteiro de 1 a 10000 em pontos-base | 30% vira `3000` | Especificação Vindi `SubscriptionAffiliate::Response::Full`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription_affiliate.amount` com `amount_type` 1 | Valor fixo em reais | sem equivalente | | O contrato só tem percentual. Converter em percentual do valor da assinatura, com aceite do usuário (pendência P-08) | Especificação Vindi `SubscriptionAffiliate::Response::Full`; Contrato Chargefy `POST /v1/subscriptions` |
| `subscription_affiliate.status` | Texto | sem equivalente | | Importar só participante ativo | Especificação Vindi `SubscriptionAffiliate::Response::Full` |

Na Chargefy a parceria é criada por convite no Dashboard, em Afiliados. A lista aceita até 8 parceiros por venda. Em plataforma, com Chargefy for Platforms, a parceria entre organizações filhas é criada com `POST /v1/affiliations`.

## 14. Status: listas completas

### Assinatura

| Status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `active`, com `overdue_since` nulo | `active` | Importa como ativa: `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior` igual a `none` |
| `active`, com `overdue_since` preenchido | sem equivalente na importação (`past_due` não é criado pela carga) | Pede decisão do usuário. Opção 1: resolver a fatura na Vindi antes da virada. Opção 2: importar como ativa e cobrar o atraso com fatura avulsa. Pendência P-06 |
| `future` | sem equivalente em `subscription.status`. O agendamento nasce `not_started` | Criar `POST /v1/subscription-schedules` com `customer` e `start_date` no futuro. Validar em modo de teste (pendência P-12) |
| `canceled` | `canceled` | Opcional. Importa como histórico com `canceled_at` no passado (pendência P-02), ou não importa |
| `expired` | `canceled` | Igual a `canceled`. Guardar `expired` em `metadata`, chave `source_status` |

Status que só existem na Chargefy e que o código novo precisa tratar: `trialing`, `incomplete`, `incomplete_expired`, `past_due`, `unpaid` e `paused`.

### Cliente

| Status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `active` | sem equivalente (o cliente não tem status) | Importa |
| `inactive` | sem equivalente | Pede decisão do usuário: importar a base sem assinatura ativa ou deixar na origem |
| `archived` | sem equivalente | Não importa |

Arquivar um cliente na Vindi (`DELETE /customers/{id}`) cancela as assinaturas e as faturas pendentes dele. Não arquive clientes como forma de desligar a origem sem conferir esse efeito.

### Plano, produto, item, desconto, perfil de pagamento e método

Os seis objetos usam os mesmos três valores.

| Status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `active` | `is_active` verdadeiro em `product`, `price` e `discount` | Importa |
| `inactive` | `is_active` falso | Importa só se houver assinatura ativa usando. Senão, não importa |
| `deleted` | sem equivalente | Não importa |

### Fatura (`bill`)

| Status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `review` | `draft` | Não importa. Aprove ou cancele na Vindi antes da virada |
| `scheduled` | sem equivalente | Não importa. Recrie na data com `POST /v1/invoices` |
| `pending` | `open` | Não importa por padrão. Deixe a Vindi cobrar, ou cancele lá e recrie como fatura avulsa |
| `paid` | `paid` | Não importa. Histórico fica na exportação |
| `canceled` | `void` | Não importa |

Valor que só existe na Chargefy: `uncollectible`.

### Cobrança (`charge`)

| Status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `pending` | `requires_action` no `payment_intent` (Pix ou boleto aguardando) ou `requires_payment_method` | Não importa |
| `processing` | `processing` | Não importa |
| `paid` | `succeeded` | Não importa |
| `canceled` | `canceled` | Não importa |
| `fraud_review` | sem equivalente | Não importa. Remova do código o ramo de revisão manual |

### Transação (`transaction.status`)

| Status na Vindi | Valor na Chargefy (`charge.status`) | Ação de migração |
| --- | --- | --- |
| `processing` | `processing` | Não importa |
| `success` | `succeeded` | Não importa |
| `rejected` | `failed` | Não importa. O motivo vem em `payment_error` |
| `failure` | `failed` | Não importa |
| `timeout` | sem equivalente | Não importa. Na Chargefy, resposta sem resultado é o erro `502 payment_result_unconfirmed`: consulte o pagamento, não repita a escrita |
| `waiting` | `pending` | Não importa |
| `canceled` | `canceled` | Não importa |
| `fraud_review` | sem equivalente | Não importa |

### Tipo de transação (`transaction.transaction_type`)

| Tipo na Vindi | Equivalente na Chargefy | Ação de migração |
| --- | --- | --- |
| `charge` | `charge` criada por um `payment_intent` | Não importa |
| `refund` | `refund` (`POST /v1/refunds`) | Não importa |
| `authorization` | `payment_intent` com `capture_method` igual a `manual` | Não importa |
| `pre_authorization` | `payment_intent` com `capture_method` igual a `manual` | Não importa |
| `capture` | `POST /v1/payment-intents/{id}/capture` | Não importa |
| `void` | `POST /v1/payment-intents/{id}/cancel` | Não importa |
| `verify` | `setup_intent`, que valida e salva o cartão sem cobrar | Não importa |
| `register` | sem equivalente (registro de boleto é interno) | Não importa |
| `renew_payment_profile` | sem equivalente | Não importa. Pendência P-09 |
| `update` | sem equivalente | Não importa |
| `create_link` | sem equivalente | Não importa |
| `revoke_authorization` | sem equivalente | Não importa |

### Nota fiscal (`invoice` da Vindi)

| Status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `processing` | sem equivalente | Não importa. A Chargefy não emite nota fiscal |
| `success` | sem equivalente | Não importa |
| `failure` | sem equivalente | Não importa |
| `canceled` | sem equivalente | Não importa |
| `waiting` | sem equivalente | Não importa |
| `processing_cancel` | sem equivalente | Não importa |
| `cancel_failure` | sem equivalente | Não importa |
| `scheduled` | sem equivalente | Não importa |

### Pendência financeira (`issue`) e lotes bancários

| Objeto e status na Vindi | Valor na Chargefy | Ação de migração |
| --- | --- | --- |
| `issue.status` `open` | sem equivalente | Não importa. Resolva na Vindi antes da virada |
| `issue.status` `closed` | sem equivalente | Não importa |
| `issue.issue_type` `charge_underpay` | sem equivalente | Não importa |
| `issue.issue_type` `charge_overpay` | sem equivalente | Não importa |
| `export_batch.status` `processing`, `review`, `exported`, `rejected` | sem equivalente | Não importa. É remessa bancária |
| `import_batch.status` `new`, `processing`, `imported`, `rejected` | sem equivalente | Não importa. É retorno bancário |

## 15. Operações

| Operação | Vindi | Chargefy |
| --- | --- | --- |
| Criar cliente | `POST /customers` | `POST /v1/customers` |
| Atualizar cliente | `PUT /customers/{id}` | `POST /v1/customers/{id}`. `metadata` substitui, não mescla |
| Arquivar cliente | `DELETE /customers/{id}` | `DELETE /v1/customers/{id}` |
| Criar assinatura | `POST /subscriptions` | `POST /v1/subscriptions` |
| Trocar forma de pagamento | `PUT /subscriptions/{id}` com `payment_method_code` e `payment_profile` | `POST /v1/subscriptions/{id}` com `default_payment_method` ou `collection_method` |
| Cancelar agora | `DELETE /subscriptions/{id}`, com `cancel_bills` verdadeiro por padrão | `DELETE /v1/subscriptions/{id}`, com `void_open_invoices` falso por padrão |
| Cancelar no fim do período | sem operação própria na especificação | `POST /v1/subscriptions/{id}` com `cancel_at_period_end` verdadeiro |
| Reativar | `POST /subscriptions/{id}/reactivate` | sem equivalente. Cancelamento agendado pode ser desfeito. `canceled` não volta |
| Fatura avulsa | `POST /bills` | `POST /v1/invoices` |
| Cobrar de novo | `POST /charges/{id}/charge` | `POST /v1/invoices/{id}/pay` com `payment_method` |
| Reembolsar | `POST /charges/{id}/refund` com `amount` e `cancel_bill` | `POST /v1/refunds` com `charge` ou `payment_intent`, `amount` e `reason` |
| Salvar cartão | `POST /payment_profiles` com `gateway_token` | `POST /v1/setup-intents` e `confirmSetup` no Chargefy.js |
| Registrar uso | `POST /usages` | `POST /v1/subscription-item-usage-records` |
| Baixa manual | `POST /transactions` | `POST /v1/invoices/{id}/pay` com `paid_out_of_band` verdadeiro |
| Autoatendimento do assinante | sem portal do assinante na documentação lida | `POST /v1/customer-portal-sessions` |
| Página de pagamento hospedada | Página de pagamento da Vindi | `POST /v1/checkout-sessions` ou `POST /v1/payment-links` |

Reembolso na Chargefy, por meio de pagamento: cartão, sim, enquanto a venda aceitar. Pix, até 90 dias depois do pagamento. Boleto, não: a chamada devolve `422 refund_not_supported`. Pagamento feito pela Vindi continua sendo reembolsado na Vindi.

## 16. O que fica fora

- **Nota fiscal.** O objeto `invoice` da Vindi é nota fiscal. A Chargefy não emite. O handler de `invoice.paid` passa a acionar o emissor do cliente, e o identificador da nota vai em `metadata`.
- **Régua e mensagens.** `notifications` e `messages` (e-mail, SMS e WhatsApp) não migram. A Chargefy envia e-mails de cobrança e de recuperação. SMS e WhatsApp: pendência P-11.
- **Retentativas.** A agenda muda. A Chargefy tenta de novo, por padrão, até 8 vezes em 2 semanas, com ação final configurável. Avise o financeiro.
- **Histórico.** Faturas pagas, cobranças e transações antigas ficam na exportação.

## 17. Pendências deste arquivo

- P-02: `canceled_at` na criação da assinatura não consta no contrato.
- P-03: valor mínimo de `price.unit_amount`.
- P-04: Bolepix e cartão de débito como método na API.
- P-06: importação de assinatura em atraso.
- P-07: assinatura pós-paga de valor fixo.
- P-08: split em valor fixo.
- P-09: atualização automática de cartão.
- P-11: régua por SMS e WhatsApp.
- P-12: agendamento em assinatura importada e início futuro.
- P-18: ciclos restantes de desconto com `cycles`.
