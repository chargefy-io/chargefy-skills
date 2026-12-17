# Exportação da Stripe

**Para que serve.** Tirar da Stripe, pela API, os dados que serão importados na Chargefy e os números de conferência, com script retomável e sem expor dado pessoal.

**Quando ler.** Na fase 5 (importação da base), antes de escrever o script. Volte aqui quando a exportação parar no meio ou quando um total não fechar.

**Resumo.**

- São exportados para importação: clientes, produtos, preços, cupons, códigos promocionais e assinaturas. Pagamentos, faturas, reembolsos, disputas, repasses e extrato ficam na Stripe.
- Toda listagem pagina por cursor: `limit` de até 100 e `starting_after` com o ID do último objeto. A ordem é da criação mais recente para a mais antiga.
- O limite é de 100 requisições por segundo por conta em produção e de 25 por segundo por endpoint. O script roda em série, uma página por vez.
- O formato do JSON depende da versão da API. A partir de `2025-03-31.basil` o período da assinatura fica no item, não na assinatura.
- O número do cartão nunca sai pela API. A exportação só traz bandeira, final e validade.
- A exportação contém dado pessoal. Fica fora do Git e é apagada ao fim da migração.

## Sumário

1. O que exportar e o que fica na origem
2. Caminhos de exportação
3. Regras comuns da API
4. A versão da API muda o formato
5. Objeto por objeto
6. Histórico que fica na Stripe
7. Script de exportação retomável
8. Cálculo de tempo
9. Contas conectadas e mais de uma conta
10. Dados pessoais
11. Conferência da exportação
12. Pendências deste arquivo

Todos os endpoints deste arquivo são da Stripe e aparecem com a URL completa, em `https://api.stripe.com`. Os caminhos da Stripe usam underscore e barra. Os da Chargefy usam hífen. Não copie um caminho deste arquivo para uma chamada à Chargefy.

## 1. O que exportar e o que fica na origem

| Dado | Vai para a Chargefy | Como |
| - | - | - |
| Clientes | Sim | Um `POST` por cliente em `https://api.chargefy.io/v1/customers` |
| Produtos e preços | Sim | Recriados. Preços por faixas e em outra moeda não têm destino |
| Cupons e códigos promocionais | Sim, os que ainda valem | Recriados como discounts e discount codes |
| Assinaturas ativas e em trial | Sim | Modo de importação da Chargefy |
| Assinaturas canceladas | Opcional | Como histórico. Depende da pendência P-02 |
| Cartões salvos | Não pela API | Pedido de exportação à Stripe ou recoleta |
| Mandatos de Pix Automático | Não | Nova autorização do pagador |
| Pagamentos, cobranças e faturas pagas | Não | A Chargefy não importa vendas processadas em outro sistema |
| Reembolsos, disputas, repasses e extrato | Não | Ficam na Stripe |
| Contas conectadas | Não | Cada recebedor refaz o cadastro como organização |
| Eventos de webhook | Não | Ficam na Stripe por até 30 dias |

A Stripe documenta que os dados da conta continuam acessíveis pelo Dashboard e pela API depois que a empresa deixa de processar por ela, desde que a conta não seja encerrada nem excluída. Peça ao usuário que não encerre a conta antes do fim da migração e do prazo de reembolsos e disputas das vendas antigas.

Se o produto do cliente mostra histórico de pagamentos ao usuário final, essa tela passa a ler duas fontes. Registre isso no plano.

## 2. Caminhos de exportação

| Caminho | Serve para | Limites |
| - | - | - |
| API de listagem | Clientes, catálogo, cupons e assinaturas. É o caminho dos scripts | Uma página por vez, até 100 objetos por página |
| Search API | Achar subconjuntos por consulta | 20 leituras por segundo. O dado fica pesquisável em menos de 1 minuto. Paginação própria, com `page` |
| Sigma | Contagens, somas e conferência com SQL, com saída em CSV | Somente leitura. Sem custo no sandbox, segundo a página lida. Confira com a Stripe o custo em produção |
| Relatórios do Dashboard | Extrato, repasses e conciliação em CSV | Formato de relatório, não de objeto |
| Reports API | Os mesmos relatórios por API, com `POST https://api.stripe.com/v1/reporting/report_runs` e `report_type` | Assíncrono: o relatório é gerado e depois baixado |
| Exportação do Dashboard | CSV de clientes e de transações | Colunas fixas. Não traz tudo o que a API traz |
| Data Pipeline | Quem já sincroniza a Stripe com um data warehouse | Depende de contratação |
| Pedido de exportação de cartões | Números de cartão, entregues só a outro processador | Processo com o suporte da Stripe |

Use a API para os dados que serão importados e o Sigma ou os relatórios para os totais de conferência. Duas fontes independentes pegam erros que uma só esconde.

## 3. Regras comuns da API

Fontes: `https://docs.stripe.com/api`, `https://docs.stripe.com/api/pagination`, `https://docs.stripe.com/rate-limits`, `https://docs.stripe.com/api/expanding_objects`, `https://docs.stripe.com/keys`. Lidas em 2026-12-14.

### Autenticação

Envie `Authorization: Bearer <chave>`. Para exportar, peça ao usuário uma chave restrita (`rk_live_...`) só com leitura nos recursos da seção 5. A chave secreta completa não é necessária. A chave fica em variável de ambiente, com nome próprio, como `STRIPE_EXPORT_KEY`. Não peça a chave na conversa e não imprima o valor.

### Paginação, com exemplo de duas páginas

Parâmetros: `limit` de 1 a 100 (padrão 10), `starting_after` e `ending_before` com o ID de um objeto. A resposta traz `data` e `has_more`.

Primeira página:

```bash
curl -sS -G "https://api.stripe.com/v1/customers" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d "expand[]=data.tax_ids"
```

```json
{
  "object": "list",
  "url": "/v1/customers",
  "has_more": true,
  "data": [
    { "id": "cus_Q7mZr1BvK4tYcA", "object": "customer", "created": 1797262200, "email": "cliente2@example.com" },
    { "id": "cus_Nf4kT2aQx9LmWp", "object": "customer", "created": 1710080525, "email": "cliente1@example.com" }
  ]
}
```

O exemplo mostra 2 dos 100 objetos da página. Segunda página: repita a chamada com o ID do último objeto recebido.

```bash
curl -sS -G "https://api.stripe.com/v1/customers" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d "expand[]=data.tax_ids" \
  -d starting_after=cus_Nf4kT2aQx9LmWp
```

```json
{
  "object": "list",
  "url": "/v1/customers",
  "has_more": false,
  "data": [
    { "id": "cus_LxW83nHq0PdS5e", "object": "customer", "created": 1699991122, "email": "cliente0@example.com" }
  ]
}
```

`has_more: false` encerra a exportação do recurso. Uma página vazia também encerra.

### Ordem e objetos novos

As listagens devolvem da criação mais recente para a mais antiga. Um objeto criado depois do início da exportação não entra na passada em andamento. Por isso a exportação tem duas passadas: a completa, e a incremental na véspera de cada coorte, com `created[gte]` igual ao início da passada anterior.

### Filtro por data

As listagens da seção 5 aceitam `created` com `gte`, `gt`, `lte` e `lt`, em Unix. Exemplo: `-d "created[gte]=1797206400"` devolve o que foi criado a partir de 2026-12-14T00:00:00Z. O filtro vale para a data de criação. Uma assinatura que mudou de preço ou de status não muda de `created`: a passada incremental relê todas as assinaturas ativas.

### Expansão

`expand[]` devolve objetos relacionados na mesma chamada. Em listagens o caminho começa por `data`, como `expand[]=data.tax_ids`. No cliente, `tax_ids`, `subscriptions` e `sources` só vêm quando pedidos em `expand[]`. Prefira a expansão a uma chamada por objeto: ela gasta uma leitura em vez de cem.

### Limites, com números

| Limite | Valor | Consequência para o script |
| - | - | - |
| Global por conta, em produção | 100 requisições por segundo | A exportação divide esse limite com o tráfego de produção do cliente |
| Global por conta, no sandbox | 25 requisições por segundo | Ensaios no sandbox são mais lentos |
| Por endpoint | 25 requisições por segundo | Uma listagem em série fica muito abaixo disso |
| Search API | 20 leituras por segundo | Não use busca para exportar em massa |
| Simultaneidade global, em produção | 50 requisições em andamento | Listagens e expansões demoram mais: rode uma por vez |
| Cota de leitura | Média de 500 leituras por transação em 30 dias corridos, com mínimo de 10.000 leituras por mês | Uma chamada por cliente estoura a cota em conta de pouco volume. Use listagem e expansão |

Resposta de limite: HTTP `429`, com o header `Stripe-Rate-Limited-Reason` (`global-rate`, `endpoint-rate`, `global-concurrency`, `endpoint-concurrency` ou `resource-specific`). A Stripe orienta repetir com recuo exponencial e variação aleatória. `GET` é seguro para repetir.

### Versão

Fixe a versão em toda chamada com o header `Stripe-Version`. Use a versão que o inventário achou no projeto. Assim o formato exportado é o mesmo que o código do cliente já conhece. A versão corrente em 2026-12-14 é `2026-11-18.endive`.

## 4. A versão da API muda o formato

Mudanças da versão `2025-03-31.basil` que afetam a exportação (fonte: `https://docs.stripe.com/changelog/basil`):

| Dado | Antes de `2025-03-31.basil` | A partir de `2025-03-31.basil` |
| - | - | - |
| Período atual da assinatura | `subscription.current_period_start` e `subscription.current_period_end` | `subscription.items.data[].current_period_start` e `current_period_end` |
| Assinatura da fatura | `invoice.subscription` | `invoice.parent.subscription_details.subscription` |
| Uso medido | Usage records por item, com `aggregate_usage` no preço | Meters. O modelo antigo foi removido |
| Prévia da próxima fatura | Upcoming Invoice | Create Preview Invoice |
| `total_count` em listagens | Disponível por expansão | Removido |

Leia o período nos dois lugares, para o script não depender da versão:

```typescript
type Periodo = { inicio: number; fim: number } | null;

// Devolve o período atual em Unix. Devolve null quando os itens divergem.
function periodoAtual(sub: any): Periodo {
  const itens: any[] = sub.items?.data ?? [];
  const fins = new Set(itens.map((i) => i.current_period_end).filter(Boolean));
  if (fins.size > 1) return null; // itens com períodos diferentes: decisão do usuário
  const item = itens[0];
  const inicio = item?.current_period_start ?? sub.current_period_start;
  const fim = item?.current_period_end ?? sub.current_period_end;
  return inicio && fim ? { inicio, fim } : null;
}
```

Com o modo de cobrança flexível, os itens de uma assinatura têm períodos próprios. A Chargefy exige o mesmo intervalo em todos os itens. Se os itens divergirem, não escolha um: marque a assinatura com `status` igual a `pendente` e `observacao` igual a `itens com períodos diferentes` no de-para, e leve ao usuário.

## 5. Objeto por objeto

Em todos os blocos abaixo valem as regras da seção 3: `limit=100`, cursor `starting_after`, ordem da criação mais recente para a mais antiga, 25 requisições por segundo por endpoint e 100 por conta. A retomada usa o arquivo de cursor descrito na seção 7. O tempo usa a fórmula da seção 8.

### 5.1 Customers

- **Endpoint:** `GET https://api.stripe.com/v1/customers`
- **Filtros e ordem:** `email`, `created[gte|gt|lte|lt]`, `test_clock`. Ordem: criação mais recente primeiro. Clientes excluídos não aparecem.
- **Paginação:** primeira página sem cursor. Segunda página com `starting_after=<id do último cliente>`. Exemplo completo na seção 3.
- **Limite:** 25 requisições por segundo neste endpoint (fonte: `https://docs.stripe.com/rate-limits`).
- **Campos usados:** `id`, `email`, `name`, `business_name`, `individual_name`, `phone`, `address`, `metadata`, `description`, `created`, `currency`, `balance`, `invoice_settings.default_payment_method`, `default_source`, `tax_ids`, `livemode`, `test_clock`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/customers" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d "expand[]=data.tax_ids"
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "cus_Nf4kT2aQx9LmWp",
  "object": "customer",
  "created": 1710080525,
  "email": "cliente1@example.com",
  "name": "Cliente Exemplo Um",
  "phone": "+5511999990000",
  "address": {
    "line1": "Rua Exemplo, 100",
    "line2": null,
    "city": "São Paulo",
    "state": "SP",
    "postal_code": "01310-100",
    "country": "BR"
  },
  "balance": 0,
  "currency": "brl",
  "invoice_settings": { "default_payment_method": "pm_1MqLiJLkdIwHu7ixUEgbFdYF" },
  "livemode": true,
  "metadata": { "plano_interno": "pro" },
  "tax_ids": {
    "object": "list",
    "has_more": false,
    "data": [{ "id": "txi_1MoC8zLkdIwHu7ixEhgWcHzJ", "type": "br_cpf", "value": "529.982.247-25" }]
  }
}
```

- **Retomada:** cursor em `customers.jsonl.cursor`. Ao reiniciar, o script continua de `starting_after=<cursor>`.
- **Tempo:** 48.000 clientes ÷ 100 por página = 480 páginas. A 1 segundo por página, 480 segundos, ou 8 minutos.
- **Decisões antes de importar:** cliente sem `email` (obrigatório na Chargefy), dois clientes com o mesmo CPF ou CNPJ (o documento é único por organização na Chargefy), cliente com `tax_ids.has_more: true` (liste o restante em `GET https://api.stripe.com/v1/customers/{id}/tax_ids`), cliente com `balance` diferente de zero e cliente com `test_clock` preenchido (não importar).

### 5.2 Products

- **Endpoint:** `GET https://api.stripe.com/v1/products`
- **Filtros e ordem:** `active`, `ids`, `shippable`, `created[gte|gt|lte|lt]`. Ordem: criação mais recente primeiro. Sem `active`, a listagem traz ativos e inativos.
- **Paginação:** segunda página com `starting_after=<id do último produto>`, como em `-d starting_after=prod_NWjs8kKbJWmuuc`.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `name`, `description`, `active`, `images`, `default_price`, `marketing_features`, `metadata`, `unit_label`, `url`, `statement_descriptor`, `tax_code`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/products" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "prod_NWjs8kKbJWmuuc",
  "object": "product",
  "active": true,
  "created": 1710080525,
  "default_price": "price_1MoBy5LkdIwHu7ixZhnattbh",
  "description": "Acesso completo, cobrado todo mês",
  "images": ["https://files.example.com/plano-pro.png"],
  "marketing_features": [{ "name": "Usuários ilimitados" }],
  "metadata": {},
  "name": "Plano Pro"
}
```

- **Retomada:** cursor em `products.jsonl.cursor`.
- **Tempo:** 320 produtos ÷ 100 = 4 páginas, ou 4 segundos.

### 5.3 Prices

- **Endpoint:** `GET https://api.stripe.com/v1/prices`
- **Filtros e ordem:** `active`, `currency`, `product`, `type`, `lookup_keys`, `recurring`, `created[gte|gt|lte|lt]`. Sem `active`, a listagem devolve só os preços ativos. Para os inativos, faça uma segunda exportação com `active=false`: um preço arquivado pode ter assinatura ativa.
- **Paginação:** segunda página com `-d starting_after=price_1MoBy5LkdIwHu7ixZhnattbh`.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `product`, `unit_amount`, `unit_amount_decimal`, `currency`, `type`, `recurring.interval`, `recurring.interval_count`, `recurring.trial_period_days`, `recurring.usage_type`, `recurring.meter`, `nickname`, `lookup_key`, `billing_scheme`, `tiers_mode`, `transform_quantity`, `tax_behavior`, `active`, `metadata`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/prices" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d active=true
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "price_1MoBy5LkdIwHu7ixZhnattbh",
  "object": "price",
  "active": true,
  "billing_scheme": "per_unit",
  "currency": "brl",
  "lookup_key": "pro_mensal",
  "nickname": "Pro mensal",
  "product": "prod_NWjs8kKbJWmuuc",
  "recurring": { "interval": "month", "interval_count": 1, "meter": null, "trial_period_days": null, "usage_type": "licensed" },
  "tax_behavior": "unspecified",
  "type": "recurring",
  "unit_amount": 14990,
  "unit_amount_decimal": "14990"
}
```

`unit_amount: 14990` é R$ 149,90.

- **Retomada:** cursores em `prices-ativos.jsonl.cursor` e `prices-inativos.jsonl.cursor`.
- **Tempo:** 900 preços ÷ 100 = 9 páginas, ou 9 segundos por passada.
- **Decisões antes de importar:** `currency` diferente de `brl`, `billing_scheme: "tiered"`, `unit_amount` nulo, `transform_quantity` preenchido e `recurring.meter` preenchido. Nenhum desses tem destino direto. Conte as assinaturas ativas de cada preço com `GET https://api.stripe.com/v1/subscriptions?price=<id>&limit=1`: preço inativo sem assinatura ativa não precisa ser recriado.

### 5.4 Coupons

- **Endpoint:** `GET https://api.stripe.com/v1/coupons`
- **Filtros e ordem:** `created[gte|gt|lte|lt]`. A página lida não declara a ordem desta listagem: não dependa dela.
- **Paginação:** segunda página com `-d starting_after=BEMVINDO25`. O ID do cupom é o texto escolhido na criação ou um ID gerado.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `name`, `percent_off`, `amount_off`, `currency`, `duration`, `duration_in_months`, `max_redemptions`, `times_redeemed`, `redeem_by`, `valid`, `metadata`. Peça `expand[]=data.applies_to` para saber a quais produtos o cupom se limita.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/coupons" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d "expand[]=data.applies_to"
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "BEMVINDO25",
  "object": "coupon",
  "amount_off": null,
  "currency": null,
  "duration": "repeating",
  "duration_in_months": 3,
  "max_redemptions": 500,
  "name": "Boas-vindas",
  "percent_off": 25.0,
  "redeem_by": 1798761599,
  "times_redeemed": 137,
  "valid": true
}
```

- **Retomada:** cursor em `coupons.jsonl.cursor`.
- **Tempo:** 60 cupons cabem em 1 página.
- **Decisões antes de importar:** importe o cupom com `valid: true` e o cupom aplicado em assinatura ativa. O saldo de usos a levar é `max_redemptions` menos `times_redeemed`: no exemplo, 500 menos 137, ou 363.

### 5.5 Promotion Codes

- **Endpoint:** `GET https://api.stripe.com/v1/promotion_codes`
- **Filtros e ordem:** `active`, `code`, `coupon`, `customer`, `created[gte|gt|lte|lt]`. A página lida não declara a ordem desta listagem.
- **Paginação:** segunda página com `-d starting_after=promo_1MiM6KLkdIwHu7ixrIaX4wgn`.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `code`, `active`, `promotion.coupon`, `customer`, `expires_at`, `max_redemptions`, `times_redeemed`, `restrictions.first_time_transaction`, `restrictions.minimum_amount`, `restrictions.minimum_amount_currency`, `metadata`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/promotion_codes" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d active=true
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "promo_1MiM6KLkdIwHu7ixrIaX4wgn",
  "object": "promotion_code",
  "active": true,
  "code": "VOLTA10",
  "customer": null,
  "expires_at": null,
  "max_redemptions": null,
  "promotion": { "type": "coupon", "coupon": "BEMVINDO25" },
  "restrictions": { "first_time_transaction": false, "minimum_amount": null, "minimum_amount_currency": null },
  "times_redeemed": 12
}
```

- **Retomada:** cursor em `promotion_codes.jsonl.cursor`.
- **Tempo:** 200 códigos ÷ 100 = 2 páginas, ou 2 segundos.
- **Decisões antes de importar:** em versões anteriores da API o cupom vinha em outro campo do código promocional. `Conferir no original`, em `https://docs.stripe.com/api/promotion_codes/object`, o campo da versão fixada na conta.

### 5.6 Subscriptions

- **Endpoint:** `GET https://api.stripe.com/v1/subscriptions`
- **Filtros e ordem:** `status`, `customer`, `price`, `collection_method`, `created[gte|gt|lte|lt]`, `current_period_end[gte|gt|lte|lt]`, `current_period_start[gte|gt|lte|lt]`, `test_clock`. Sem `status`, a listagem não devolve as canceladas. Valores de `status`: `active`, `all`, `canceled`, `ended`, `incomplete`, `incomplete_expired`, `past_due`, `paused`, `trialing`, `unpaid`. A página lida não declara a ordem desta listagem.
- **Paginação:** segunda página com `-d starting_after=sub_1MowQVLkdIwHu7ixeRlqHVzs`.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `customer`, `status`, `currency`, `items.data[]` (com `id`, `price.id`, `quantity`, `current_period_start`, `current_period_end`), `start_date`, `billing_cycle_anchor`, `trial_start`, `trial_end`, `trial_settings`, `cancel_at`, `cancel_at_period_end`, `canceled_at`, `ended_at`, `cancellation_details`, `collection_method`, `days_until_due`, `default_payment_method`, `default_source`, `discounts`, `pause_collection`, `pending_update`, `schedule`, `application_fee_percent`, `on_behalf_of`, `transfer_data`, `metadata`, `test_clock`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/subscriptions" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d status=all \
  -d "expand[]=data.discounts"
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "sub_1MowQVLkdIwHu7ixeRlqHVzs",
  "object": "subscription",
  "billing_cycle_anchor": 1755596487,
  "cancel_at": null,
  "cancel_at_period_end": false,
  "canceled_at": null,
  "collection_method": "charge_automatically",
  "currency": "brl",
  "customer": "cus_Nf4kT2aQx9LmWp",
  "default_payment_method": "pm_1MqLiJLkdIwHu7ixUEgbFdYF",
  "discounts": [],
  "items": {
    "object": "list",
    "data": [
      {
        "id": "si_NcLYdDxLHxlFo7",
        "current_period_start": 1795081287,
        "current_period_end": 1797673287,
        "price": { "id": "price_1MoBy5LkdIwHu7ixZhnattbh", "unit_amount": 14990, "currency": "brl" },
        "quantity": 1
      }
    ]
  },
  "metadata": {},
  "pause_collection": null,
  "schedule": null,
  "start_date": 1755596487,
  "status": "active",
  "trial_end": null
}
```

No exemplo, `billing_cycle_anchor` é 2025-08-19T09:41:27Z, no passado. O período atual vai de 2026-11-19T09:41:27Z (`1795081287`) a 2026-12-19T09:41:27Z (`1797673287`). A data que a Chargefy precisa em `billing_cycle_anchor` é o fim do período, `1797673287`, e não a âncora da Stripe.

Com `expand[]=data.discounts`, cada desconto vem como objeto, com o cupom em `source.coupon` e o fim do desconto em `end` (Unix ou nulo).

- **Retomada:** cursor em `subscriptions.jsonl.cursor`.
- **Tempo:** 12.000 assinaturas ÷ 100 = 120 páginas. A 1 segundo por página, 2 minutos.
- **Decisões antes de importar:** classifique cada assinatura pela tabela abaixo.

| Situação na Stripe | Tratamento |
| - | - |
| `active` com cartão | Importa como ativa. O cartão segue o caminho escolhido para cartões |
| `active` com `collection_method: "send_invoice"` | Importa como ativa, cobrada por fatura |
| `trialing` | Importa em trial, com `trial_end` |
| `past_due` ou `unpaid` | Decisão do usuário: regularizar na Stripe antes, ou importar e cobrar a próxima |
| `paused` ou com `pause_collection` preenchido | Decisão do usuário. Não há importação em pausa documentada |
| `incomplete` | Não importar |
| `canceled` ou `incomplete_expired` | Histórico opcional |
| `cancel_at_period_end: true` | Importar e reaplicar o cancelamento agendado, ou não importar se o fim do período chega antes da coorte |
| `schedule` preenchido | Exportar o agendamento e recriar na Chargefy depois da assinatura |
| Paga por Pix Automático | Passa a ser cobrada por fatura. Pendência P-04 |
| Itens com períodos ou intervalos diferentes | Decisão do usuário: dividir em duas assinaturas ou ajustar na Stripe antes |
| `application_fee_percent`, `on_behalf_of` ou `transfer_data` preenchido | É Connect. Segue o plano de plataformas |
| `pending_update` preenchido | Resolver na Stripe antes de importar |
| `test_clock` preenchido | Não importar |

### 5.7 Subscription Schedules

- **Endpoint:** `GET https://api.stripe.com/v1/subscription_schedules`
- **Filtros e ordem:** `customer`, `scheduled`, `created[gte|gt|lte|lt]`, `canceled_at[...]`, `completed_at[...]`, `released_at[...]`. A página lida não declara a ordem desta listagem.
- **Paginação:** segunda página com `-d starting_after=sub_sched_1Mr3YdLkdIwHu7ixjop3qtff`.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `subscription`, `customer`, `status`, `phases`, `current_phase`, `end_behavior`, `metadata`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/subscription_schedules" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "sub_sched_1Mr3YdLkdIwHu7ixjop3qtff",
  "object": "subscription_schedule",
  "customer": "cus_Nf4kT2aQx9LmWp",
  "end_behavior": "release",
  "phases": [
    {
      "start_date": 1795081287,
      "end_date": 1800351687,
      "items": [{ "price": "price_1MoBy5LkdIwHu7ixZhnattbh", "quantity": 1 }]
    }
  ],
  "status": "active",
  "subscription": "sub_1MowQVLkdIwHu7ixeRlqHVzs"
}
```

- **Retomada:** cursor em `subscription_schedules.jsonl.cursor`.
- **Tempo:** 150 agendamentos ÷ 100 = 2 páginas, ou 2 segundos.
- **Decisões antes de importar:** recrie só agendamento com `status` igual a `not_started` ou `active`, e só as fases futuras. `end_behavior` igual a `none` ou `renew` não tem destino: leve ao usuário.

### 5.8 Payment Methods

A API devolve só os dados seguros do cartão. O número completo nunca sai pela API.

- **Endpoint:** `GET https://api.stripe.com/v1/payment_methods`
- **Filtros e ordem:** `customer`, `type`, `allow_redisplay`. A página lida não declara a ordem desta listagem.
- **Paginação:** segunda página com `-d starting_after=pm_1MqLiJLkdIwHu7ixUEgbFdYF`.
- **Limite:** 25 requisições por segundo neste endpoint.
- **Campos usados:** `id`, `type`, `customer`, `card.brand`, `card.last4`, `card.exp_month`, `card.exp_year`.
- **Chamada:**

```bash
curl -sS -G "https://api.stripe.com/v1/payment_methods" \
  -H "Authorization: Bearer $STRIPE_EXPORT_KEY" \
  -H "Stripe-Version: 2026-11-18.endive" \
  -d limit=100 \
  -d type=card
```

- **Resposta (um objeto de `data`, cortado):**

```json
{
  "id": "pm_1MqLiJLkdIwHu7ixUEgbFdYF",
  "object": "payment_method",
  "card": { "brand": "visa", "exp_month": 8, "exp_year": 2028, "last4": "4242" },
  "customer": "cus_Nf4kT2aQx9LmWp",
  "type": "card"
}
```

- **Retomada:** cursor em `payment_methods.jsonl.cursor`.
- **Tempo:** 30.000 cartões ÷ 100 = 300 páginas. A 1 segundo por página, 5 minutos.
- **Uso:** contar clientes com cartão válido, achar cartões vencidos e montar a comunicação de recoleta. Estes dados não são importados.

## 6. Histórico que fica na Stripe

Nada desta tabela é importado na Chargefy. Exporte só se o cliente quer uma cópia própria, para atendimento, contabilidade ou obrigação legal. Todas as listagens usam `limit=100`, `starting_after` e `created[gte|gt|lte|lt]`.

| Recurso | Endpoint | Filtros próprios |
| - | - | - |
| Faturas | `GET https://api.stripe.com/v1/invoices` | `customer`, `subscription`, `status`, `collection_method` |
| Pagamentos | `GET https://api.stripe.com/v1/payment_intents` | `customer` |
| Cobranças | `GET https://api.stripe.com/v1/charges` | `customer`, `payment_intent`, `transfer_group` |
| Reembolsos | `GET https://api.stripe.com/v1/refunds` | `charge`, `payment_intent` |
| Disputas | `GET https://api.stripe.com/v1/disputes` | `charge`, `payment_intent` |
| Repasses | `GET https://api.stripe.com/v1/payouts` | `status`, `destination`, `arrival_date[...]` |
| Extrato | `GET https://api.stripe.com/v1/balance_transactions` | `payout`, `type`, `source`, `currency` |
| Sessões de checkout | `GET https://api.stripe.com/v1/checkout/sessions` | `customer`, `payment_intent`, `payment_link`, `status`, `subscription` |
| Links de pagamento | `GET https://api.stripe.com/v1/payment_links` | `active` |
| Endpoints de webhook | `GET https://api.stripe.com/v1/webhook_endpoints` | nenhum |
| Eventos | `GET https://api.stripe.com/v1/events` | `type`, `types`, `delivery_success`. Só os últimos 30 dias |
| Contas conectadas | `GET https://api.stripe.com/v1/accounts` | nenhum. Lista vazia quando a conta não é plataforma |
| Transferências | `GET https://api.stripe.com/v1/transfers` | `destination`, `transfer_group` |
| Taxas de aplicação | `GET https://api.stripe.com/v1/application_fees` | `charge` |

Use a listagem de endpoints de webhook e a de links de pagamento para completar o inventário: elas mostram URLs e eventos que o código não revela.

Para extrato e repasses, os relatórios itemizados da Reports API (`balance_change_from_activity.itemized.3`, `payouts.itemized.3`, `payout_reconciliation.itemized.5`) entregam em CSV o que a listagem entrega objeto a objeto.

## 7. Script de exportação retomável

O exemplo usa TypeScript com `fetch`, sem dependência. A mesma lógica vale em qualquer linguagem: uma página por vez, um arquivo por recurso, um cursor gravado a cada página.

```typescript
// Exporta um recurso da Stripe em JSONL, de forma retomável.
// A chave vem de variável de ambiente e nunca é impressa.
import { appendFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";

const CHAVE = process.env.STRIPE_EXPORT_KEY; // chave restrita, só leitura
const VERSAO = process.env.STRIPE_API_VERSION ?? "2026-11-18.endive";
const SAIDA = process.env.EXPORT_DIR ?? "migracao/exportacao-stripe"; // pasta fora do Git
const PAUSA_MS = Number(process.env.EXPORT_PAUSA_MS ?? "200");
if (!CHAVE) throw new Error("Defina STRIPE_EXPORT_KEY");
mkdirSync(SAIDA, { recursive: true });

const dormir = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function exportar(nome: string, recurso: string, params: Record<string, string> = {}) {
  const arquivo = `${SAIDA}/${nome}.jsonl`;
  const marca = `${arquivo}.cursor`;
  let cursor = existsSync(marca) ? readFileSync(marca, "utf8").trim() : "";
  if (cursor === "FIM") return; // recurso já exportado
  let tentativa = 0;

  for (;;) {
    const qs = new URLSearchParams({ limit: "100", ...params });
    if (cursor) qs.set("starting_after", cursor);
    const res = await fetch(`https://api.stripe.com/v1/${recurso}?${qs}`, {
      headers: { Authorization: `Bearer ${CHAVE}`, "Stripe-Version": VERSAO },
    });
    if (res.status === 429 || res.status >= 500) {
      tentativa += 1;
      if (tentativa > 8) throw new Error(`${nome}: desisti depois de 8 tentativas (HTTP ${res.status})`);
      await dormir(Math.min(60000, 1000 * 2 ** tentativa) + Math.random() * 1000); // recuo exponencial com variação
      continue; // GET é seguro para repetir
    }
    if (!res.ok) throw new Error(`${nome}: HTTP ${res.status}`); // 401 e 403 param o script
    tentativa = 0;
    const pagina = await res.json();
    for (const obj of pagina.data) appendFileSync(arquivo, JSON.stringify(obj) + "\n");
    if (!pagina.has_more || pagina.data.length === 0) {
      writeFileSync(marca, "FIM");
      console.log(`${nome}: concluído`); // só contagem e estado, nunca o objeto
      return;
    }
    cursor = pagina.data[pagina.data.length - 1].id;
    writeFileSync(marca, cursor); // ponto de retomada
    await dormir(PAUSA_MS);
  }
}

await exportar("products", "products");
await exportar("prices-ativos", "prices", { active: "true" });
await exportar("prices-inativos", "prices", { active: "false" });
await exportar("coupons", "coupons", { "expand[]": "data.applies_to" });
await exportar("promotion_codes", "promotion_codes", { active: "true" });
await exportar("customers", "customers", { "expand[]": "data.tax_ids" });
await exportar("subscriptions", "subscriptions", { status: "all", "expand[]": "data.discounts" });
await exportar("subscription_schedules", "subscription_schedules");
await exportar("payment_methods", "payment_methods", { type: "card" });
```

Como retomar:

1. Rode o mesmo comando de novo. Recurso com cursor `FIM` é pulado. Recurso parado no meio continua do último ID gravado.
2. Se o processo caiu entre gravar a página e gravar o cursor, a página é lida de novo e entra duplicada no arquivo. Ao carregar o JSONL, deduplique por `id`.
3. Para refazer um recurso do zero, apague o `.jsonl` e o `.cursor` dele.
4. Na passada incremental, use outro nome de arquivo e o filtro de data, como `exportar("customers-incremental", "customers", { "created[gte]": "1797206400", "expand[]": "data.tax_ids" })`.

Regras do script:

- Antes de criar a pasta, acrescente `migracao/` ao `.gitignore` e confira com `git check-ignore migracao/`.
- Grave no plano a data e a hora de início de cada passada, em ISO 8601 e em Unix.
- Não registre objetos em log. Registre contagens.
- Rode fora do horário de pico do cliente: a exportação divide o limite da conta com as vendas.

## 8. Cálculo de tempo

Fórmula:

```text
páginas = teto(registros ÷ 100)
tempo   = páginas × intervalo por página
```

O intervalo por página é o tempo de resposta mais a pausa. Sugestão inicial, ajuste com o usuário: 1 segundo por página, com pausa de 200 ms. Isso dá 1 requisição por segundo, 4% do limite de 25 por segundo do endpoint e 1% do limite de 100 por segundo da conta.

Exemplo com os volumes dos blocos da seção 5:

| Recurso | Registros | Páginas | Tempo a 1 s por página |
| - | - | - | - |
| Customers | 48.000 | 480 | 8 min |
| Products | 320 | 4 | 4 s |
| Prices, ativos e inativos | 900 | 9 | 9 s |
| Coupons | 60 | 1 | 1 s |
| Promotion Codes | 200 | 2 | 2 s |
| Subscriptions | 12.000 | 120 | 2 min |
| Subscription Schedules | 150 | 2 | 2 s |
| Payment Methods | 30.000 | 300 | 5 min |
| Total | 91.630 | 918 | 15 min 18 s |

Leituras gastas: 918, contra a cota mínima de 10.000 por mês. Uma chamada por cliente para ler cartões gastaria 48.000 leituras: por isso o script lista os cartões de uma vez.

Troque os registros pelos números do cliente, lidos no Dashboard ou no Sigma, e anote o resultado no plano.

## 9. Contas conectadas e mais de uma conta

- Para ler dados de uma conta conectada, envie o header `Stripe-Account: acct_...` em cada chamada. Sem ele, a listagem devolve os dados da conta da plataforma.
- Liste as contas em `GET https://api.stripe.com/v1/accounts` e rode a exportação uma vez por conta, em pastas separadas: `migracao/exportacao-stripe/<acct_id>/`.
- Se o cliente tem mais de uma conta da Stripe (por marca, por país ou por legado), trate cada uma como uma origem própria: chave própria, pasta própria e arquivo de de-para próprio. IDs de contas diferentes não entram no mesmo arquivo sem a conta registrada na coluna `observacao`.
- Dados do sandbox da Stripe servem para ensaiar o script, não para importar. Confira `livemode: true` antes de importar em produção.

## 10. Dados pessoais

A exportação contém nome, e-mail, telefone, endereço e CPF ou CNPJ. É dado pessoal coberto pela LGPD.

- A pasta de exportação fica fora do Git. Confirme com `git status --short` antes de qualquer commit.
- Guarde em disco cifrado, com acesso restrito a quem executa a migração.
- Não envie arquivos de exportação por e-mail, por chat nem para ferramenta de IA. O agente lê contagens e formatos, não precisa do conteúdo das linhas.
- Não use dados reais de clientes para testar no sandbox da Chargefy. Gere dados fictícios com a mesma forma.
- Apague a pasta ao final da migração e registre a data da exclusão no plano. A cópia de histórico que o cliente decidir manter vai para o armazenamento oficial dele, com a retenção definida por ele.

## 11. Conferência da exportação

Antes de importar, feche estes números com o usuário e anote no plano:

| Conferência | Fonte A | Fonte B |
| - | - | - |
| Total de clientes | Linhas únicas por `id` em `customers.jsonl` | Sigma ou Dashboard |
| Assinaturas por status | Contagem em `subscriptions.jsonl` | Sigma ou Dashboard |
| Receita recorrente mensal | Soma de `unit_amount` vezes `quantity`, normalizada por intervalo | Relatório de Billing do Dashboard |
| Assinaturas por preço | Agrupamento por `price.id` | `GET https://api.stripe.com/v1/subscriptions?price=<id>` |
| Próximas cobranças por dia nos 30 dias seguintes | Agrupamento pelo fim do período | Amostra de 20 assinaturas conferida no Dashboard |
| Clientes sem e-mail, sem documento ou com documento repetido | Script | Revisão manual |
| Clientes com cartão válido | Agrupamento de `payment_methods.jsonl` por `customer` | Amostra de 20 clientes conferida no Dashboard |

Diferença entre as fontes indica filtro errado, versão de API diferente ou objeto criado durante a exportação. Resolva antes de importar.

## 12. Pendências deste arquivo

- **P-02**: importação de assinatura cancelada como histórico depende de `canceled_at`, que está no guia e não está no corpo do contrato.
- **P-04**: assinatura paga por Pix Automático na Stripe.
- **P-08**: como informar na importação o tempo restante de um cupom `repeating` (o campo `end` do desconto na Stripe).
- `Conferir no original`: a ordem das listagens de coupons, promotion codes, subscriptions, subscription schedules e payment methods não está declarada nas páginas lidas. O script não depende da ordem.
