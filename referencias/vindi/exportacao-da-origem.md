# Exportação da Vindi

**Para que serve:** extrair da Vindi, pela API e pelos relatórios do painel, os dados que a migração usa, de forma retomável e dentro do limite de requisições.

**Quando ler:** na fase 5, antes de escrever o script de exportação, e sempre que uma listagem da Vindi vier incompleta, lenta ou com `429`.

**Resumo:**

- Não existe exportação em massa pela API. A extração é feita lista a lista, com `per_page` de até 50 registros.
- O limite é de 120 requisições por minuto. No máximo 6.000 registros por minuto em lista simples.
- Pagine por faixa de `id` (`query=id>=N`, ordenado por `id`). Assim a exportação pode parar e voltar do ponto certo.
- Listas dentro de assinatura, plano e fatura vêm cortadas em 25 itens. Há um endpoint para buscar o resto.
- `export_batches` não é exportação de dados. É remessa bancária.
- A exportação tem dados pessoais. Grave em `migracao/exportacao/`, fora do Git, e apague ao final.

## Sumário

1. Fontes citadas
2. Regras gerais da API
3. Paginação, com exemplo de duas páginas
4. Limite de requisições e conta de tempo
5. O que exportar, em que ordem
6. Exportação por objeto
7. Script de exportação retomável
8. Atualizar antes de importar
9. Relatórios do painel
10. O que a exportação não traz
11. Conferências antes de seguir
12. Pendências deste arquivo

## 1. Fontes citadas

Lidas em 2026-12-14.

| Rótulo | Endereço |
| --- | --- |
| Especificação Vindi | `https://vindi.github.io/api-docs/dist/`, com o Swagger em `https://app.vindi.com.br/api/v1/docs` |
| Introdução Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/203020644` |
| Filtros Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/204163150` |
| Limite Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/204075034` |
| Códigos HTTP Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/203063084` |
| Relatórios Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/222116147` |
| Remessa Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/360001856212` |

## 2. Regras gerais da API

| Item | Regra | Fonte |
| --- | --- | --- |
| Base de produção | `https://app.vindi.com.br/api/v1` | Introdução Vindi |
| Base de sandbox | `https://sandbox-app.vindi.com.br/api/v1`. É uma conta separada, com dados e chave próprios | Especificação Vindi |
| Autenticação | HTTP Basic. A chave privada vai no usuário e a senha fica vazia. O separador `:` é obrigatório: sem ele a resposta é `401` | Introdução Vindi |
| Onde fica a chave | Painel, em Configurações, Dados da empresa, Chaves de acesso | Introdução Vindi |
| Protocolo | Só HTTPS. Requisição HTTP não é redirecionada | Introdução Vindi |
| Formato | JSON. `Content-Type: application/json` em `POST` e `PUT` | Introdução Vindi |
| Datas | ISO 8601 no fuso configurado na conta | Introdução Vindi |
| Dinheiro | Valores monetários vêm como texto, em reais | Introdução Vindi |
| IP de origem | A Vindi orienta usar IP fixo para as requisições de integração | Introdução Vindi |

Leia a chave da variável `VINDI_API_KEY`. Nunca escreva a chave na URL nem no código.

Confirme a conta antes de exportar. A resposta diz a qual empresa a chave pertence:

```bash
curl -sS -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/merchants/current"
```

Forma do corpo das respostas: `A confirmar` (pendência P-14). A especificação declara as listas como uma lista na raiz. Um exemplo oficial de criação mostra o objeto dentro de uma chave com o nome do recurso (`payment_profile`). O script deve aceitar as duas formas:

```typescript
// Aceita lista na raiz ou dentro de uma chave com o nome do recurso.
function extrairLista(corpo: unknown, recurso: string): any[] {
  if (Array.isArray(corpo)) return corpo;
  const dentro = (corpo as Record<string, unknown>)?.[recurso];
  return Array.isArray(dentro) ? dentro : [];
}
```

## 3. Paginação, com exemplo de duas páginas

Parâmetros: `page` (padrão 1) e `per_page` (padrão 25, máximo 50). A resposta traz três cabeçalhos: `Total` (registros em todas as páginas), `Per-Page` e `Link` (URLs relacionadas). A Vindi recomenda seguir o cabeçalho `Link`.

Página 1:

```bash
curl -sS -D - -o migracao/exportacao/customers-p1.json -u "$VINDI_API_KEY:" \
  "https://app.vindi.com.br/api/v1/customers?page=1&per_page=25&sort_by=id&sort_order=asc"
```

Cabeçalhos da resposta, como no exemplo oficial:

```text
Total: 72
Per-Page: 25
Link: <https://app.vindi.com.br/api/v1/customers?page=3>; rel="last", <https://app.vindi.com.br/api/v1/customers?page=2>; rel="next"
```

Página 2: a URL marcada com `rel="next"`. O exemplo oficial mostra só `page` na URL do `Link`. Mantenha os seus parâmetros e troque só o número da página:

```bash
curl -sS -D - -o migracao/exportacao/customers-p2.json -u "$VINDI_API_KEY:" \
  "https://app.vindi.com.br/api/v1/customers?page=2&per_page=25&sort_by=id&sort_order=asc"
```

Com `Total: 72` e `Per-Page: 25`, são 3 páginas: 25, 25 e 22 registros. Pare quando o `Link` não trouxer `rel="next"` ou quando a página vier com menos registros que `Per-Page`.

### Paginação por faixa de `id`, que permite retomar

A paginação por `page` muda de lugar se um registro novo entra durante a exportação, e não diz de onde continuar depois de uma queda. Use o filtro por `id`, que é atributo de busca em todas as listas principais. O artigo de filtros traz o exemplo `id>=1020`.

```bash
# Primeira página: do começo.
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/customers" \
  --data-urlencode "query=id>=1" \
  -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"

# Segunda página: a partir do último id recebido, mais 1.
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/customers" \
  --data-urlencode "query=id>=1042923" \
  -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"
```

Regras:

- O conteúdo de `query` precisa ir codificado na URL. `--data-urlencode` faz isso.
- Guarde o último `id` de cada lista. Para retomar, peça `id>=` último `id` mais 1.
- Pare quando a página vier com menos de 50 registros.
- Combine filtros com espaço, que vale como `AND`: `status=active id>=1042923`.

Operadores do `query`:

| Operador | Significado | Exemplo oficial |
| --- | --- | --- |
| `:` | Contém, sem diferenciar maiúsculas nem acentos. Não vale para `code`, `registry_code` e `email` | `name:paulo` |
| `=` | Igual. Em data, cobre o dia inteiro | `code=42` |
| `>` e `>=` | Maior, maior ou igual | `created_at>=2015-03-01`, `id>=1020` |
| `<` e `<=` | Menor, menor ou igual | `id<=200` |
| `-` ou `NOT` | Negação | `-status:active` |
| `AND`, `OR` e `()` | Combinação e agrupamento. Sem operador, vale `AND` | `(status:active AND name:paulo) OR name:mariana` |

Data com hora vai entre aspas: `updated_at>="2026-12-14 00:00:00"`. Sem hora, a Vindi considera 00:00:00.

## 4. Limite de requisições e conta de tempo

| Item | Valor | Fonte |
| --- | --- | --- |
| Limite padrão | 120 requisições por minuto | Limite Vindi |
| O que conta | Todo tipo de requisição, inclusive as inválidas que devolvem `422` | Limite Vindi |
| Cabeçalhos de acompanhamento | `Rate-Limit-Limit`, `Rate-Limit-Remaining` e `Rate-Limit-Reset` (horário Unix, em UTC) | Limite Vindi |
| Ao estourar | `429`, com o cabeçalho `Retry-After` em segundos | Limite Vindi |
| Aumento temporário | Pedido por formulário ao suporte, com CNPJ, limite desejado, período, motivo e quais APIs. Se aprovado, vale por até uma semana | Limite Vindi |
| Escopo do limite (conta, chave ou IP) | `A confirmar` (pendência P-16) | |

Como o escopo não está documentado, trate o limite como da conta inteira: a exportação disputa o mesmo limite com a integração que está em produção. Exporte fora do horário de pico e a 100 requisições por minuto (Sugestão inicial, ajuste com o usuário).

Conta de tempo. Cada página traz 50 registros:

```text
requisições = soma de (registros de cada lista ÷ 50, arredondado para cima) + extras
minutos     = requisições ÷ ritmo por minuto
```

Extras: uma requisição por assinatura, plano ou fatura com mais de 25 itens.

Exemplo com 48.000 clientes, 12.000 assinaturas, 40 planos e 60 produtos:

| Lista | Registros | Requisições |
| --- | --- | --- |
| Clientes | 48.000 | 960 |
| Assinaturas | 12.000 | 240 |
| Perfis de pagamento | 9.500 | 190 |
| Planos e produtos | 100 | 2 |
| Total | | 1.392 |

A 100 requisições por minuto: 1.392 ÷ 100 = 14 minutos. No limite de 120: 1.392 ÷ 120 = 11,6 minutos. O histórico de faturas e transações pesa mais: 600.000 faturas são 12.000 requisições, ou 2 horas a 100 por minuto.

## 5. O que exportar, em que ordem

A ordem segue a dependência: catálogo antes de assinaturas, clientes antes de assinaturas.

| Ordem | Objeto | Endpoint (relativo à base) | Para que serve na migração |
| --- | --- | --- | --- |
| 1 | Conta | `GET /merchants/current` | Confirmar a conta e o ambiente |
| 2 | Métodos de pagamento | `GET /payment_methods` | Traduzir cada `code` para o método da Chargefy |
| 3 | Produtos | `GET /products` | Criar os produtos |
| 4 | Planos e itens de plano | `GET /plans` e `GET /plans/{id}/plan_items` | Criar os preços recorrentes |
| 5 | Clientes | `GET /customers` | Criar os clientes |
| 6 | Assinaturas e itens | `GET /subscriptions` e `GET /subscriptions/{id}/product_items` | Criar as assinaturas |
| 7 | Perfis de pagamento | `GET /payment_profiles` | Planejar o recadastro de cartões. Não migra |
| 8 | Faturas em aberto | `GET /bills` | Decidir o destino de cada fatura pendente |
| 9 | Histórico: faturas, cobranças, transações | `GET /bills`, `GET /charges`, `GET /transactions` | Consulta e conciliação. Não migra |
| 10 | Períodos e uso | `GET /periods` e `GET /periods/{id}/usages` | Só se há cobrança por uso |
| 11 | Notas fiscais | `GET /invoices` | Histórico fiscal. Não migra |
| 12 | Notificações | `GET /notifications` | Saber quais mensagens a Vindi envia ao cliente |
| 13 | Participantes do split | `GET /affiliates` | Só no perfil de plataforma com split |

Descontos não têm listagem própria. Eles vêm dentro de cada item da assinatura, em `product_items[].discounts`, e só os ativos.

## 6. Exportação por objeto

Em todos os exemplos, o registro mostrado é fictício e reduzido aos campos que a migração usa.

### 6.1 Produtos

- **Endpoint:** `GET /products`.
- **Atributos de busca e de ordenação:** `id`, `name`, `code`, `status`, `invoice`, `unit`, `pricing_schema_id`, `created_at`, `updated_at`, `schema_type`, `price`.
- **Filtro:** nenhum. Exporte todos os status, porque um produto inativo pode estar em assinatura ativa.
- **Campos usados:** `id`, `name`, `code`, `unit`, `status`, `description`, `pricing_schema`, `metadata`.
- **Como retomar:** último `id` gravado.

```bash
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/products" \
  --data-urlencode "query=id>=1" -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"
```

```json
{
  "id": 14,
  "name": "Plano Pro",
  "code": "pro",
  "unit": null,
  "status": "active",
  "description": null,
  "invoice": "always",
  "pricing_schema": { "id": 9901, "price": "149.9", "schema_type": "flat", "pricing_ranges": [] },
  "metadata": {}
}
```

### 6.2 Planos e itens de plano

- **Endpoint:** `GET /plans`. Para plano com 25 itens em `plan_items`, também `GET /plans/{id}/plan_items`.
- **Atributos de busca e de ordenação:** `id`, `installments`, `name`, `interval_count`, `interval`, `billing_cycles`, `code`, `status`, `billing_trigger_day`, `billing_trigger_type`, `created_at`, `updated_at`.
- **Filtro:** nenhum.
- **Campos usados:** `id`, `name`, `code`, `interval`, `interval_count`, `billing_trigger_type`, `billing_trigger_day`, `billing_cycles`, `installments`, `status`, `plan_items[].id`, `plan_items[].product.id`, `plan_items[].pricing_schema`, `plan_items[].cycles`.
- **Como retomar:** último `id` gravado.

```json
{
  "id": 12,
  "name": "Plano Pro Mensal",
  "code": "pro-mensal",
  "interval": "months",
  "interval_count": 1,
  "billing_trigger_type": "beginning_of_period",
  "billing_trigger_day": 0,
  "billing_cycles": null,
  "installments": 1,
  "status": "active",
  "plan_items": [
    {
      "id": 88,
      "cycles": null,
      "product": { "id": 14, "name": "Plano Pro", "code": "pro" },
      "pricing_schema": { "id": 9902, "price": "149.9", "schema_type": "flat", "pricing_ranges": [] }
    }
  ]
}
```

### 6.3 Clientes

- **Endpoint:** `GET /customers`.
- **Atributos de busca e de ordenação:** `id`, `name`, `status`, `code`, `email`, `registry_code`, `created_at`, `updated_at`.
- **Filtro:** nenhum na exportação. A decisão sobre `inactive` e `archived` é tomada na importação.
- **Campos usados:** `id`, `name`, `email`, `registry_code`, `code`, `status`, `metadata`, `address`, `phones`.
- **Como retomar:** último `id` gravado.

```bash
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/customers" \
  --data-urlencode "query=id>=1" -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"
```

```json
{
  "id": 1042873,
  "name": "Cliente Exemplo",
  "email": "cliente@example.com",
  "registry_code": "52998224725",
  "code": "crm-8841",
  "status": "active",
  "created_at": "2025-03-10T14:22:05.000-03:00",
  "updated_at": "2026-11-02T09:01:44.000-03:00",
  "metadata": {},
  "address": {
    "street": "Rua das Flores", "number": "100", "additional_details": "Sala 12",
    "zipcode": "01310100", "neighborhood": "Centro", "city": "São Paulo",
    "state": "SP", "country": "BR"
  },
  "phones": [{ "id": 5501, "phone_type": "mobile", "number": "5511999990000", "extension": null }]
}
```

### 6.4 Assinaturas e itens

- **Endpoint:** `GET /subscriptions`. Para assinatura com 25 itens em `product_items`, também `GET /subscriptions/{id}/product_items`.
- **Atributos de busca e de ordenação:** `status`, `id`, `code`, `installments`, `customer_id`, `interval`, `interval_count`, `billing_trigger_day`, `billing_trigger_type`, `billing_cycles`, `plan_id`, `payment_method_id`, `start_at`, `cancel_at`, `overdue_since`, `created_at`, `updated_at`, `end_at`.
- **Filtros úteis:** `status=active` para a base viva. `status=future` para as que ainda não começaram. `overdue_since != null` para as inadimplentes. `plan_id=12` para montar uma coorte por plano.
- **Campos usados:** `id`, `code`, `status`, `start_at`, `end_at`, `next_billing_at`, `overdue_since`, `cancel_at`, `interval`, `interval_count`, `billing_trigger_type`, `billing_trigger_day`, `billing_cycles`, `installments`, `customer.id`, `plan.id`, `product_items`, `payment_method.code`, `payment_profile.id`, `current_period`, `metadata`, `subscription_affiliates`.
- **Como retomar:** último `id` gravado.

```bash
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/subscriptions" \
  --data-urlencode "query=status=active id>=1" \
  -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"
```

```json
{
  "id": 553117,
  "code": null,
  "status": "active",
  "start_at": "2025-03-20T00:00:00.000-03:00",
  "end_at": null,
  "next_billing_at": "2026-12-20T00:00:00.000-03:00",
  "overdue_since": null,
  "cancel_at": null,
  "interval": "months",
  "interval_count": 1,
  "billing_trigger_type": "beginning_of_period",
  "billing_trigger_day": 0,
  "billing_cycles": null,
  "installments": 1,
  "customer": { "id": 1042873, "name": "Cliente Exemplo", "email": "cliente@example.com", "code": "crm-8841" },
  "plan": { "id": 12, "name": "Plano Pro Mensal", "code": "pro-mensal" },
  "product_items": [
    {
      "id": 770342, "status": "active", "uses": 21, "cycles": null, "quantity": 1,
      "product": { "id": 14, "name": "Plano Pro", "code": "pro" },
      "pricing_schema": { "id": 9902, "price": "149.9", "schema_type": "flat", "pricing_ranges": [] },
      "discounts": []
    }
  ],
  "payment_method": { "id": 31, "public_name": "Cartão de crédito", "code": "credit_card" },
  "payment_profile": { "id": 330118, "card_number_last_four": "4444", "card_expiration": "08/29" },
  "current_period": {
    "id": 4410233, "cycle": 21,
    "billing_at": "2026-11-20T00:00:00.000-03:00",
    "start_at": "2026-11-20T00:00:00.000-03:00",
    "end_at": "2026-12-19T23:59:59.000-03:00",
    "duration": 2591999
  },
  "metadata": {}
}
```

### 6.5 Perfis de pagamento

- **Endpoint:** `GET /payment_profiles`.
- **Atributos de busca e de ordenação:** `id`, `customer_id`, `card_number_first_six`, `card_number_last_four`, `card_expiration`, `payment_company_id`, `payment_method_id`, `status`, `type`, `created_at`, `registry_code`, `bank_account`, `bank_branch`, `updated_at`.
- **Filtro:** `status=active type=PaymentProfile::CreditCard`, que é o exemplo da especificação para achar cartão de crédito ativo.
- **Campos usados:** `id`, `customer.id`, `card_number_last_four`, `card_expiration`, `payment_company.code`, `status`, `type`.
- **Não grave em disco:** `token`, `gateway_token`, `holder_name`, `registry_code`, `bank_branch` e `bank_account`. A migração não usa esses campos, e guardar menos reduz o risco.
- **Como retomar:** último `id` gravado.

```bash
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/payment_profiles" \
  --data-urlencode "query=status=active type=PaymentProfile::CreditCard id>=1" \
  -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"
```

```json
{
  "id": 330118,
  "status": "active",
  "type": "PaymentProfile::CreditCard",
  "card_number_last_four": "4444",
  "card_expiration": "08/29",
  "payment_company": { "id": 2, "name": "Mastercard", "code": "mastercard" },
  "customer": { "id": 1042873 }
}
```

A resposta não traz o número do cartão. Só os 6 primeiros e os 4 últimos dígitos.

### 6.6 Faturas em aberto

- **Endpoint:** `GET /bills`. Para fatura com 25 itens em `bill_items`, também `GET /bills/{id}/bill_items`.
- **Atributos de busca e de ordenação:** `id`, `code`, `installments`, `period_id`, `subscription_id`, `customer_id`, `amount`, `status`, `payment_method_id`, `seen_at`, `due_at`, `billing_at`, `created_at`, `updated_at`.
- **Filtro:** `status=pending`, depois `status=review`, depois `status=scheduled`. São os três status que ainda podem gerar cobrança.
- **Campos usados:** `id`, `code`, `amount`, `status`, `due_at`, `billing_at`, `url`, `customer.id`, `subscription.id`, `period.id`, `bill_items`, `charges`.
- **Como retomar:** último `id` gravado, por status.

```bash
curl -sS -G -u "$VINDI_API_KEY:" "https://app.vindi.com.br/api/v1/bills" \
  --data-urlencode "query=status=pending id>=1" \
  -d "sort_by=id" -d "sort_order=asc" -d "per_page=50"
```

```json
{
  "id": 9120045,
  "code": null,
  "amount": "149.9",
  "status": "pending",
  "due_at": "2026-12-20T23:59:59.000-03:00",
  "billing_at": "2026-12-20T00:00:00.000-03:00",
  "customer": { "id": 1042873 },
  "subscription": { "id": 553117 },
  "period": { "id": 4410234, "cycle": 22 },
  "bill_items": [{ "id": 77120, "amount": "149.9", "quantity": 1, "description": null, "product": { "id": 14 } }],
  "charges": [{ "id": 8840231, "amount": "149.9", "status": "pending", "attempt_count": 0, "payment_method": { "code": "credit_card" } }]
}
```

### 6.7 Histórico: faturas, cobranças e transações

Não é importado. Exporte para consulta, conciliação e para saber em qual adquirente cada pagamento foi feito.

| Lista | Endpoint | Filtro por período | Campos usados |
| --- | --- | --- | --- |
| Faturas | `GET /bills` | `created_at>=2025-01-01 id>=1` | `id`, `amount`, `status`, `due_at`, `customer.id`, `subscription.id` |
| Cobranças | `GET /charges` | `created_at>=2025-01-01 id>=1` | `id`, `amount`, `status`, `paid_at`, `installments`, `bill.id`, `customer.id`, `payment_method.code` |
| Transações | `GET /transactions` | `created_at>=2025-01-01 id>=1` | `id`, `transaction_type`, `status`, `amount`, `gateway_response_code`, `gateway_transaction_id`, `gateway.connector`, `created_at` |

Atributos de busca de `GET /charges`: `id`, `customer_id`, `bill_id`, `amount`, `payment_method_id`, `due_at`, `paid_at`, `installments`, `attempt_count`, `next_attempt`, `status`, `created_at`, `updated_at`.

Atributos de busca de `GET /transactions`: `id`, `customer_id`, `charge_id`, `gateway_id`, `connector`, `payment_method_id`, `transaction_type`, `amount`, `installments`, `status`, `import_batch_id`, `export_batch_id`, `gateway_authorization`, `gateway_transaction_id`, `fraud_detector_score`, `fraud_detector_status`, `fraud_detector_id`, `created_at`, `updated_at`, `gateway_response_code`.

Decida com o usuário quantos meses de histórico guardar. A conta de tempo da seção 4 mostra o custo.

### 6.8 Períodos e uso

- **Endpoint:** `GET /periods`, com `query=subscription_id=553117`. Uso do período: `GET /periods/{id}/usages`.
- **Atributos de busca e de ordenação:** `id`, `billing_at`, `subscription_id`, `start_at`, `end_at`, `cycle`, `duration`, `created_at`, `updated_at`.
- **Campos usados:** `id`, `cycle`, `start_at`, `end_at`, `billing_at`, e de cada uso `quantity`, `description`, `product_item.id`.
- **Quando exportar:** só se o inventário mostrou `POST /usages`. O período atual de cada assinatura já vem em `current_period`.

### 6.9 Notas fiscais, notificações e participantes do split

| Lista | Endpoint | Atributos de busca | Uso |
| --- | --- | --- | --- |
| Notas fiscais | `GET /invoices` | `id`, `customer_id`, `bill_id`, `integration_id`, `status`, `integration_invoice_id`, `integration_reference`, `issued_at`, `created_at`, `integration_type` | Histórico fiscal e descobrir qual integração emite as notas |
| Notificações | `GET /notifications` | `id` | Listar as mensagens ativas da régua, para avisar o usuário do que o cliente final recebe da Vindi |
| Participantes do split | `GET /affiliates` | não listados na especificação | Montar a lista de recebedores que precisam de parceria na Chargefy |

## 7. Script de exportação retomável

O script grava um arquivo por lista, com um registro por linha, e um arquivo de estado com o último `id`. Rodar de novo continua de onde parou.

```typescript
import { appendFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";

const BASE = (process.env.VINDI_API_URI ?? "https://app.vindi.com.br/api/v1").replace(/\/+$/, "");
const PASTA = "migracao/exportacao";
const ESTADO = `${PASTA}/_estado.json`;
const RITMO_POR_MINUTO = 100; // Sugestão inicial, ajuste com o usuário.

const basic = Buffer.from(`${process.env.VINDI_API_KEY}:`).toString("base64");
const espera = (ms: number) => new Promise((ok) => setTimeout(ok, ms));

async function buscar(caminho: string, parametros: Record<string, string>): Promise<any> {
  const url = `${BASE}${caminho}?${new URLSearchParams(parametros)}`;
  for (let tentativa = 1; tentativa <= 5; tentativa++) {
    const resposta = await fetch(url, { headers: { Authorization: "Basic " + basic } });
    if (resposta.status === 429) {
      const segundos = Number(resposta.headers.get("Retry-After") ?? "60");
      await espera(segundos * 1000);
      continue;
    }
    if (resposta.status >= 500) {
      await espera(tentativa * 5000);
      continue;
    }
    if (!resposta.ok) throw new Error(`Vindi ${resposta.status} em ${caminho}`);
    if (resposta.headers.get("Rate-Limit-Remaining") === "0") {
      const volta = Number(resposta.headers.get("Rate-Limit-Reset") ?? "0") * 1000;
      await espera(Math.max(0, volta - Date.now()) + 1000);
    }
    return resposta.json();
  }
  throw new Error(`Vindi sem resposta em ${caminho}`);
}

function extrairLista(corpo: unknown, recurso: string): any[] {
  if (Array.isArray(corpo)) return corpo;
  const dentro = (corpo as Record<string, unknown>)?.[recurso];
  return Array.isArray(dentro) ? dentro : [];
}

async function exportar(recurso: string, filtro = "", limpar = (registro: any) => registro) {
  mkdirSync(PASTA, { recursive: true });
  const estado = existsSync(ESTADO) ? JSON.parse(readFileSync(ESTADO, "utf8")) : {};
  let ultimoId: number = estado[recurso]?.ultimo_id ?? 0;
  if (estado[recurso]?.concluido) return;

  for (;;) {
    const corpo = await buscar(`/${recurso}`, {
      query: `${filtro} id>=${ultimoId + 1}`.trim(),
      sort_by: "id",
      sort_order: "asc",
      per_page: "50",
    });
    const lista = extrairLista(corpo, recurso);
    for (const registro of lista) {
      appendFileSync(`${PASTA}/${recurso}.jsonl`, JSON.stringify(limpar(registro)) + "\n");
      ultimoId = registro.id;
    }
    const concluido = lista.length < 50;
    estado[recurso] = { ultimo_id: ultimoId, concluido };
    writeFileSync(ESTADO, JSON.stringify(estado, null, 2));
    if (concluido) break;
    await espera(60_000 / RITMO_POR_MINUTO);
  }
}

// Perfis de pagamento: grava só o que a migração usa.
const soCartao = (p: any) => ({
  id: p.id,
  status: p.status,
  type: p.type,
  customer_id: p.customer?.id,
  card_number_last_four: p.card_number_last_four,
  card_expiration: p.card_expiration,
  payment_company: p.payment_company?.code,
});

await exportar("payment_methods");
await exportar("products");
await exportar("plans");
await exportar("customers");
await exportar("subscriptions", "status=active");
await exportar("payment_profiles", "status=active type=PaymentProfile::CreditCard", soCartao);
```

O que o script garante:

- **Retomada.** O estado guarda o último `id` de cada lista. Depois de uma queda, a próxima execução pede `id>=` último mais 1.
- **Limite.** Espera o `Retry-After` no `429`, espera a volta do limite quando `Rate-Limit-Remaining` chega a zero, e mantém o ritmo configurado.
- **Dados mínimos.** A função `limpar` tira do registro o que a migração não usa.
- **Sem segredo no disco.** A chave vem de `VINDI_API_KEY` e não é gravada.

Para o sandbox, defina `VINDI_API_URI` com a base de sandbox e use a chave da conta de sandbox. `VINDI_API_URI` é o nome que o SDK PHP oficial da Vindi usa. Se o projeto já tem outro nome, mantenha o do projeto.

Assinaturas, planos e faturas com exatamente 25 itens na lista interna precisam de uma segunda chamada: `GET /subscriptions/{id}/product_items`, `GET /plans/{id}/plan_items` ou `GET /bills/{id}/bill_items`. Faça essa chamada depois da exportação principal e some ao arquivo.

## 8. Atualizar antes de importar

A exportação é um retrato. A base continua mudando na Vindi enquanto a migração corre.

1. **Passada incremental.** Antes de cada carga, exporte o que mudou desde o início da exportação anterior: `query` igual a `updated_at>="2026-12-14 00:00:00"`, com a data e a hora no fuso da conta. Substitua os registros antigos pelos novos.
2. **Releitura por assinatura.** Logo antes de importar uma assinatura, leia a versão atual com `GET /subscriptions/{id}`. Confira `status`, `next_billing_at`, `current_period.start_at` e `overdue_since`. Assinatura cancelada depois da exportação não deve ser importada como ativa.
3. **Congelamento da coorte.** No dia da virada da coorte, não altere plano, item nem forma de pagamento dessas assinaturas na Vindi.

## 9. Relatórios do painel

O painel da Vindi exporta relatórios em planilha. Servem como segunda fonte, para conferir contagens, e como caminho para quem não tem acesso à API.

| Relatório | Filtros | Uso na migração |
| --- | --- | --- |
| Clientes | Data de cadastro (no máximo 3 meses por vez), status, inadimplência, saldo | Conferir a contagem de clientes por status. O saldo do cliente só aparece no arquivo exportado |
| Perfis de pagamento | 4 últimos ou 6 primeiros dígitos do cartão | Localizar um cliente pelo cartão |
| Faturas | Emissão, vencimento, status, método de pagamento, ID e código da fatura, ID e código do cliente, parcelas | Conferir faturas em aberto na data da virada |
| Notas fiscais | Geração, emissão, status, ID do cliente, código externo, número | Histórico fiscal |
| Períodos não faturados | Período | Achar assinatura que ficou sem cobrança |
| Assinaturas | Filtros do painel | Conferir a contagem de assinaturas por status e por plano |
| Transações | Filtros do painel | Conferir valores por período |

Como exportar: no menu lateral, Relatórios, escolha o relatório, aplique os filtros e clique em Exportar. Na exportação total, o arquivo chega por e-mail. Trate o arquivo como dado pessoal: salve em `migracao/exportacao/` e apague ao final.

O relatório de clientes aceita no máximo 3 meses de cadastro por exportação. Uma base com 5 anos de cadastros pede 20 exportações. Por isso a API é o caminho principal.

## 10. O que a exportação não traz

| Item | Por quê | O que fazer |
| --- | --- | --- |
| Número do cartão | A API devolve só os 6 primeiros e os 4 últimos dígitos | Recadastro ou portabilidade do cofre, tratada com os times |
| Descontos já aplicados | `product_items[].discounts` lista só os ativos | Ler o desconto de cada fatura antiga em `bill_items[].discount`, se o histórico importa |
| Ciclos restantes de um desconto | O objeto traz `cycles`, não quantos já foram usados | Pendência P-18 |
| Itens além do 25º | Listas internas são cortadas | Segunda chamada, descrita na seção 7 |
| Configurações do painel | Régua, retentativas, integrações de nota fiscal e adquirentes não têm exportação única | Anotar à mão, com o usuário, a partir do painel |
| Remessa bancária | `export_batches` e `import_batches` são arquivos de remessa e de retorno de banco | Não usar como exportação de dados |

## 11. Conferências antes de seguir

- [ ] `Total` do cabeçalho de cada lista bate com o número de linhas do arquivo.
- [ ] Contagem de clientes e de assinaturas ativas bate com o relatório do painel.
- [ ] Nenhuma assinatura ativa aponta para cliente, plano ou produto ausente na exportação.
- [ ] Toda assinatura ativa tem `next_billing_at` e `current_period.start_at`.
- [ ] Soma do valor mensal das assinaturas ativas calculada e anotada no plano. Ela será comparada com a soma na Chargefy depois da carga.
- [ ] Lista de assinaturas com `overdue_since` preenchido separada para decisão.
- [ ] Lista de `payment_method.code` distintos anotada, com a contagem de assinaturas por método.
- [ ] `migracao/` está no `.gitignore`.

## 12. Pendências deste arquivo

- P-14: forma do corpo das listagens e número de casas decimais dos valores em texto.
- P-15: limite de profundidade da paginação por `page`.
- P-16: escopo do limite de 120 requisições por minuto.
- P-18: ciclos restantes de um desconto com `cycles`.
