# Exportação da base do Pagar.me

## Para que serve

Tirar do Pagar.me, por API e pela Dashboard, os dados que entram na Chargefy: clientes, planos, assinaturas e recebedores. Traz o endpoint, os filtros, a paginação, o limite de chamadas, os campos usados, um exemplo e o cálculo de tempo de cada objeto.

## Quando ler

- Na fase 3 (plano), para estimar o tempo de exportação e pedir os acessos certos.
- Na fase 5 (importação da base), antes de escrever o script de exportação.
- Quando a exportação parar no meio e for preciso retomar.

## Resumo

- A Core v5 lista por `page` e `size`. O tamanho máximo de `size` e a ordenação não estão documentados (P-03): o laço termina quando `data` volta vazio.
- O limite é de 200 `GET` por minuto em clientes, assinaturas, faturas, cobranças e pedidos, e de 100 por minuto em `/recipients`. A conta de teste aceita 10 chamadas por segundo.
- O exemplo oficial da listagem de clientes não traz documento, telefone nem endereço (P-04). Planeje uma leitura por cliente até confirmar.
- O objeto `paging` muda de formato entre listagens e o campo `next` do exemplo aponta para outro host. Monte a próxima URL você mesmo.
- A exportação contém dados pessoais. Ela fica em `migracao/export/`, fora do Git, e é apagada no fim.
- Número de cartão não é exportado por API. Esta skill não lida com número de cartão.

## Sumário

1. Antes de exportar
2. Regras comuns da Core v5
3. Clientes
4. Planos
5. Assinaturas
6. Recebedores
7. Faturas em aberto, cobranças e pedidos
8. Cartões
9. Legado v1 a v4
10. Exportação pela Dashboard
11. Conferência da exportação
12. Registros criados depois da exportação
13. Pendências deste arquivo

Fatos conferidos em 2026-12-14. Fontes: `https://docs.pagar.me/reference/paginação-1`, `https://docs.pagar.me/reference/rate-limit`, `https://docs.pagar.me/reference/erros-1`, `https://docs.pagar.me/reference/autenticação-2` e as páginas de listagem citadas em cada seção.

## 1. Antes de exportar

1. Confirme a geração da API com o usuário. Base na Core v5: siga as seções 2 a 8. Base no legado: seção 9.
2. A chave fica em variável de ambiente. Use `PAGARME_SECRET_KEY`, ou o nome que o projeto já usa. Não peça a chave na conversa, não imprima e não grave em arquivo.
3. A exportação lê dados pessoais de produção. Peça confirmação explícita ao usuário antes da primeira chamada com chave de produção.
4. Se a allowlist de IP da conta estiver ativa, rode a exportação de um IP cadastrado. Fora da lista a API devolve `403`.
5. Crie a pasta e tire-a do Git antes de gravar qualquer arquivo:

```bash
mkdir -p migracao/export
grep -qxF 'migracao/' .gitignore 2>/dev/null || printf '\nmigracao/\n' >> .gitignore
git check-ignore -q migracao/export && echo "ok: migracao/ fora do Git"
```

6. Teste a chave com uma leitura de um item. A resposta `200` prova que a chave e o IP servem:

```bash
curl -sS -o /dev/null -w "%{http_code}\n" -u "$PAGARME_SECRET_KEY:" \
  "https://api.pagar.me/core/v5/customers?page=1&size=1"
```

Arquivos gerados, um objeto JSON por linha:

| Arquivo | Conteúdo |
| - | - |
| `migracao/export/customers.jsonl` | Clientes, com documento, telefones e endereço |
| `migracao/export/plans.jsonl` | Planos com itens |
| `migracao/export/subscriptions.jsonl` | Assinaturas com itens, descontos, incrementos e ciclo atual |
| `migracao/export/recipients.jsonl` | Recebedores (só para plataformas) |
| `migracao/export/checkpoint.json` | Última página concluída de cada objeto |

## 2. Regras comuns da Core v5

| Regra | Valor | Fonte |
| - | - | - |
| URL base | `https://api.pagar.me/core/v5`, igual em teste e produção | `https://docs.pagar.me/reference/autenticação-2` |
| Autenticação | Basic Auth com a chave secreta como usuário e senha vazia: `curl -u "$PAGARME_SECRET_KEY:"` | Mesma página |
| Paginação padrão | `page` (padrão 1) e `size` (padrão 10) | `https://docs.pagar.me/reference/paginação-1` |
| Paginação por cursor | `forward_cursor` e `size`; primeira chamada sem cursor; termina quando `forward_cursor` volta `null`; não volta página | Mesma página |
| Tamanho máximo de `size` | `A confirmar` (P-03) | Não documentado |
| Ordenação | `A confirmar` (P-03): nenhuma listagem lida documenta ordem ou parâmetro de ordenação | Não documentado |
| Limite em produção | Por minuto, por rota: ver cada seção | `https://docs.pagar.me/reference/rate-limit` |
| Limite em teste | 10 chamadas por segundo em qualquer rota | Mesma página |
| Estouro do limite | HTTP `429`, descrito como contagem de requisições pelo IP | `https://docs.pagar.me/reference/erros-1` |
| Erros | `401` chave inválida; `403` bloqueio por IP ou domínio; `404` recurso inexistente; `422` parâmetros inválidos; `500` erro interno | Mesma página |

Como o `429` é contado pelo IP, uma exportação que sai do mesmo IP da aplicação disputa o limite com o tráfego de produção. Rode de outro IP cadastrado ou fora do horário de pico, a 1 chamada a cada 400 ms (150 por minuto), abaixo dos 200.

Laço de paginação, igual para todos os objetos:

1. Peça `page=1` com o `size` escolhido. Comece com `size=100`.
2. Se a primeira página trouxer menos itens que o `size` pedido, peça a página 2. Se ela vier com itens, a API limitou o tamanho da página: use como `size` o número de itens que veio na primeira e recomece da página 1. Se vier vazia, a lista acabou.
3. Grave cada item em uma linha do arquivo `.jsonl`. Depois grave a página concluída em `checkpoint.json`.
4. Some 1 em `page` e repita.
5. Pare quando `data` voltar vazio. Não use `paging` para decidir: o formato muda entre listagens (`total` em clientes, faturas e recebedores; `total_items`, `current_page` e `total_pages` em planos e assinaturas).
6. Não siga `paging.next`. No exemplo oficial de clientes ele vale `https://api.pagar.me:4443/core/v1/customers?page=2&size=10`, outro host e outra versão.
7. Em `429`, espere 60 segundos e repita a mesma página. Em `500`, repita com espera de 5, 15 e 45 segundos e pare na terceira falha.

Como retomar, igual para todos os objetos: leia `checkpoint.json`, recomece da última página concluída (repita essa página, não a seguinte) e, ao gravar, ignore `id` que já está no arquivo. A repetição cobre o caso de um registro novo ter deslocado as páginas.

## 3. Clientes

**Endpoint:** `GET https://api.pagar.me/core/v5/customers` e, por cliente, `GET https://api.pagar.me/core/v5/customers/{customer_id}`.

**Filtros e ordenação:** `name`, `document` (até 16 caracteres), `email`, `gender` (`male`, `female`), `code`, `page`, `size`. Não há filtro por data de criação. Ordenação: P-03.

**Paginação, duas páginas:**

```bash
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/customers?page=1&size=100"
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/customers?page=2&size=100"
```

**Limite:** 200 `GET` por minuto em `/customers` e 200 por minuto em `/customers/*`. Fonte: `https://docs.pagar.me/reference/rate-limit`.

**Campos usados:** `id`, `name`, `email`, `document`, `document_type`, `type`, `phones.mobile_phone`, `phones.home_phone`, `address`, `code`, `metadata`, `created_at`.

**Resposta da listagem (recortada, dados fictícios):**

```json
{
  "data": [
    {
      "id": "cus_Lm3Qk8ZtYp2RvN7b",
      "name": "Cliente Exemplo 01",
      "email": "cliente01@example.com",
      "delinquent": false,
      "created_at": "2025-03-10T14:22:05Z",
      "updated_at": "2026-11-02T09:15:40Z"
    }
  ],
  "paging": { "total": 1840 }
}
```

O exemplo oficial da listagem traz só `id`, `name`, `gender`, `email`, `delinquent`, `created_at` e `updated_at`. `A confirmar` (P-04): a listagem devolve `document`, `phones` e `address`? Confira na primeira página real. Se não vier, leia cada cliente:

```bash
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/customers/cus_Lm3Qk8ZtYp2RvN7b"
```

**Resposta do cliente (recortada, dados fictícios):**

```json
{
  "id": "cus_Lm3Qk8ZtYp2RvN7b",
  "name": "Cliente Exemplo 01",
  "email": "cliente01@example.com",
  "document": "52998224725",
  "document_type": "CPF",
  "type": "individual",
  "delinquent": false,
  "address": {
    "id": "addr_Pz6Wn2KdRt8XvB4m",
    "line_1": "375, Av. General Justo, Centro",
    "line_2": "8º andar",
    "zip_code": "20021130",
    "city": "Rio de Janeiro",
    "state": "RJ",
    "country": "BR",
    "status": "active"
  },
  "phones": { "mobile_phone": { "country_code": "55", "area_code": "11", "number": "999990000" } },
  "metadata": { "plano_interno": "pro" },
  "created_at": "2025-03-10T14:22:05Z"
}
```

Outros endereços do cliente: `GET https://api.pagar.me/core/v5/customers/{customer_id}/addresses`, com `page` e `size`. Só leia se o sistema usa mais de um endereço por cliente.

**Como retomar:** regra comum da seção 2. Na leitura por cliente, retome pelo último `id` gravado em `customers.jsonl`.

**Tempo:** com 1.840 clientes e `size=100`, a listagem são 19 chamadas. A 150 por minuto, menos de 1 minuto. Se a P-04 exigir leitura por cliente, são 1.840 chamadas: 1.840 / 150 = 12,3 minutos. Para 50.000 clientes: 500 chamadas de listagem (3,4 minutos) mais 50.000 leituras (333 minutos, 5 horas e 33 minutos).

## 4. Planos

**Endpoint:** `GET https://api.pagar.me/core/v5/plans`.

**Filtros e ordenação:** `name`, `status` (`active`, `inactive`, `deleted`), `created_since`, `created_until`, `page`, `size`. Ordenação: P-03.

**Paginação, duas páginas:**

```bash
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/plans?page=1&size=100"
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/plans?page=2&size=100"
```

**Limite:** `/plans` não está na tabela de limites (P-03). Trate como 100 por minuto, o menor valor da tabela para listagem, até confirmar.

**Campos usados:** `id`, `name`, `description`, `currency`, `interval`, `interval_count`, `billing_type`, `billing_days`, `minimum_price`, `installments`, `payment_methods`, `trial_period_days`, `statement_descriptor`, `status`, `metadata`, e de cada item: `id`, `name`, `description`, `quantity`, `cycles`, `status`, `pricing_scheme.scheme_type`, `pricing_scheme.price`.

**Resposta (recortada, dados fictícios):**

```json
{
  "data": [
    {
      "id": "plan_Vx4Hn8QeTz2LbM6c",
      "name": "Plano Pro Mensal",
      "currency": "BRL",
      "interval": "month",
      "interval_count": 1,
      "billing_type": "prepaid",
      "installments": [1],
      "status": "active",
      "items": [
        {
          "id": "pi_Gc7Ys3NfKw9ReA5t",
          "name": "Licença Pro",
          "cycles": null,
          "status": "active",
          "pricing_scheme": { "price": 18990, "scheme_type": "unit" }
        }
      ],
      "metadata": {}
    }
  ],
  "paging": { "total_items": 4, "current_page": 1, "total_pages": 1 }
}
```

`18990` são centavos: R$ 189,90.

**Como retomar:** regra comum. A lista de planos cabe em poucas páginas; em caso de falha, exporte de novo do início.

**Tempo:** 40 planos com `size=100` são 1 chamada. Exporte também os planos `inactive` e `deleted`: uma assinatura ativa pode apontar para eles.

## 5. Assinaturas

**Endpoint:** `GET https://api.pagar.me/core/v5/subscriptions` e, para conferir uma assinatura, `GET https://api.pagar.me/core/v5/subscriptions/{subscription_id}`.

**Filtros e ordenação:** `status` (`active`, `canceled`, `future`), `code` (até 52 caracteres), `billing_type` (`prepaid`, `postpaid`, `exact_day`), `customer_id`, `plan_id`, `card_id`, `next_billing_since`, `next_billing_until`, `created_since`, `created_until`, `page`, `size`. Ordenação: P-03.

**Paginação, duas páginas, só assinaturas ativas:**

```bash
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/subscriptions?status=active&page=1&size=100"
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/subscriptions?status=active&page=2&size=100"
```

Para montar uma coorte pela data da próxima cobrança:

```bash
curl -sS -G -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/subscriptions" \
  --data-urlencode "status=active" \
  --data-urlencode "next_billing_since=2027-01-10T00:00:00Z" \
  --data-urlencode "next_billing_until=2027-01-20T23:59:59Z" \
  --data-urlencode "page=1" --data-urlencode "size=100"
```

**Limite:** 200 `GET` por minuto em `/subscriptions` e 200 por minuto em `/subscriptions/*`. Fonte: `https://docs.pagar.me/reference/rate-limit`.

**Campos usados:** `id`, `code`, `status`, `payment_method`, `currency`, `interval`, `interval_count`, `billing_type`, `billing_day`, `minimum_price`, `installments`, `boleto_due_days`, `start_at`, `current_cycle.start_at`, `current_cycle.end_at`, `next_billing_at`, `canceled_at`, `customer.id`, `plan.id`, `items`, `discounts`, `increments`, `split`, `metadata`, e o cartão.

O cartão aparece com dois nomes: a página do objeto chama o campo de `card`; o exemplo oficial da listagem traz `credit_card`. Leia os dois.

**Resposta (recortada, dados fictícios):**

```json
{
  "data": [
    {
      "id": "sub_Hd5Kp9WmRs3TqY8f",
      "code": "assinatura-10482",
      "status": "active",
      "payment_method": "credit_card",
      "currency": "BRL",
      "interval": "month",
      "interval_count": 1,
      "billing_type": "prepaid",
      "installments": 1,
      "start_at": "2025-06-01T00:00:00Z",
      "current_cycle": { "start_at": "2026-12-01T00:00:00Z", "end_at": "2026-12-31T23:59:59Z" },
      "next_billing_at": "2027-01-01T00:00:00Z",
      "customer": { "id": "cus_Lm3Qk8ZtYp2RvN7b", "email": "cliente01@example.com" },
      "credit_card": { "id": "card_Nf2Jw6TbZq8LcS4h", "exp_month": 8, "exp_year": 2029, "status": "active" },
      "discounts": [ { "cycles": 3, "value": 10, "discount_type": "percentage" } ],
      "increments": [],
      "items": [
        {
          "id": "si_Bt8Lz2QcYf6HnW3k",
          "description": "Licença Pro",
          "quantity": 1,
          "status": "active",
          "pricing_scheme": { "price": 18990, "scheme_type": "unit" }
        }
      ],
      "metadata": {}
    }
  ],
  "paging": { "total_items": 1320, "current_page": 1, "total_pages": 14 }
}
```

No exemplo oficial, cada desconto e cada incremento traz também um `id`; o do incremento usa o prefixo `inc_`.

**Como retomar:** regra comum. Exporte `active` e `future` em passadas separadas, cada uma com a própria linha em `checkpoint.json`. `canceled` só entra se o usuário quer o histórico de canceladas na Chargefy.

**Tempo:** 1.320 assinaturas ativas com `size=100` são 14 chamadas, menos de 1 minuto a 150 por minuto. Com `size=10`, se a API limitar a página, são 132 chamadas: 132 / 150 = 0,9 minuto.

## 6. Recebedores

Só para plataformas e marketplaces.

**Endpoint:** `GET https://api.pagar.me/core/v5/recipients`.

**Filtros e ordenação:** só `page` e `size`. Ordenação: P-03.

**Paginação, duas páginas:**

```bash
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/recipients?page=1&size=100"
curl -sS -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/recipients?page=2&size=100"
```

**Limite:** 100 `GET` por minuto em `/recipients` e 150 por minuto em `/recipients/*`. Fonte: `https://docs.pagar.me/reference/rate-limit`. Use 1 chamada a cada 800 ms (75 por minuto).

**Campos usados:** `id`, `name`, `email`, `document`, `type`, `status`, `code`, `description`, `metadata`. Os dados bancários (`default_bank_account`) não são importados por esta skill: sirva-se deles só para conferir, com o responsável, a conta que ele declara na ativação.

**Resposta (recortada, dados fictícios):**

```json
{
  "data": [
    {
      "id": "rp_Ek3Vq7ZnHs5TdC9x",
      "name": "Vendedor Exemplo 01",
      "email": "vendedor01@example.com",
      "document": "00000000000000",
      "type": "company",
      "status": "active",
      "transfer_settings": { "transfer_enabled": true, "transfer_interval": "Daily", "transfer_day": 0 },
      "metadata": {}
    }
  ],
  "paging": { "total": 86 }
}
```

**Como retomar:** regra comum.

**Tempo:** 86 recebedores com `size=100` são 1 chamada. 5.000 recebedores são 50 chamadas: 50 / 75 = 0,7 minuto.

## 7. Faturas em aberto, cobranças e pedidos

Histórico não é importado na Chargefy. Exporte estes objetos só para arquivo e para conferência.

| Objeto | Endpoint | Filtros | Limite por minuto | Para que exportar |
| - | - | - | - | - |
| Faturas | `GET https://api.pagar.me/core/v5/invoices` | `status` (`pending`, `paid`, `canceled`, `scheduled`, `failed`), `customer_id`, `subscription_id`, `due_since`, `due_until`, `created_since`, `created_until`, `page`, `size` | 200 | Saber quais assinaturas têm fatura `pending` ou `failed`: elas não entram na coorte até a fatura ser resolvida |
| Cobranças | `GET https://api.pagar.me/core/v5/charges` | `code`, `status`, `payment_method`, `customer_id`, `order_id`, `created_since`, `created_until`, `page`, `size` | 200 | Arquivo para suporte, reembolso e disputa depois do desligamento |
| Pedidos | `GET https://api.pagar.me/core/v5/orders` | `code`, `status` (`pending`, `paid`, `canceled`, `failed`), `customer_id`, `created_since`, `created_until`, `page`, `size` | 200 | Arquivo |
| Recebíveis | `GET https://api.pagar.me/core/v5/payables` | Não lidos em detalhe | 700 | Conciliação do saldo que ainda liquida na origem |
| Webhooks enviados | `GET https://api.pagar.me/core/v5/hooks` | `status` (`pending`, `sent`, `failed`), `webhook_event`, `created_since`, `created_until`, `page`, `size` | 50 | Contar eventos por tipo dos últimos 30 dias, para comparar com a Chargefy |
| Links de pagamento | `GET https://sdx-api.pagar.me/core/v5/paymentlinks` | `name`, `status` (`building`, `active`, `cancelled`, `expired`), `created_since`, `created_until`, `page`, `per_page` (máximo 30) | Não documentado | Lista dos links ativos a recriar |

Faturas que seguram uma coorte:

```bash
curl -sS -G -u "$PAGARME_SECRET_KEY:" "https://api.pagar.me/core/v5/invoices" \
  --data-urlencode "status=failed" --data-urlencode "page=1" --data-urlencode "size=100"
```

Tempo: 120.000 cobranças com `size=100` são 1.200 chamadas: 1.200 / 150 = 8 minutos. Para arquivo de histórico, use janelas de um mês com `created_since` e `created_until`: cada janela retoma sozinha se falhar.

## 8. Cartões

Não existe exportação de número de cartão por API. O que a API mostra é o que serve para planejar a recoleta:

- o cartão de cada assinatura, no campo `card` ou `credit_card` da própria assinatura: `id`, validade (`exp_month`, `exp_year`), `status` e, no exemplo oficial, `masked_number`;
- a rota para listar os cartões de um cliente está `A confirmar` (P-05). As páginas lidas documentam criar (`POST /customers/{customer_id}/cards`) e editar um cartão, não listar.

Grave em `migracao/export/` só `subscription_id`, `customer_id`, `card_id`, validade e `status`. Não grave `masked_number`: ele não é usado na migração.

## 9. Legado v1 a v4

Base no legado: URL `https://api.pagar.me/1/`. A autenticação aceita a API key como usuário do Basic Auth, com senha `x`:

```bash
curl -sS -u "$PAGARME_API_KEY:x" "https://api.pagar.me/1/customers?count=1000"
```

| Objeto | Endpoint | Filtros lidos | Paginação |
| - | - | - | - |
| Clientes | `GET https://api.pagar.me/1/customers` | `name`, `date_created`, `created_at`, `id`, `birthday` | `count` (padrão 10, máximo 1000) com `page`, ou `cursor` |
| Planos | `GET https://api.pagar.me/1/plans` | `id`, `amount`, `days`, `name`, `trial_days`, `date_created` | Igual |
| Assinaturas | `GET https://api.pagar.me/1/subscriptions` | `id`, `payment_method`, `card_brand`, `card_last_digits`, `current_period_start`, `current_period_end`, `status`, `date_created`, `date_updated`, `metadata` | Igual |
| Transações | `GET https://api.pagar.me/1/transactions` | `status`, `date_created`, `date_updated`, `amount`, `subscription_id`, `payment_method` | Igual |

Regras do legado:

- `page` e `cursor` não podem ser usados juntos. Com cursor, a primeira chamada vai sem ele; o valor da próxima página vem no cabeçalho de resposta `x-cursor-nextpage`.
- Filtros de data usam Unix em milissegundos e aceitam os prefixos `>`, `<`, `>=` e `<=`. Exemplo: `date_created=>=1796083200000`.
- A resposta é uma lista JSON, sem envelope `data`.
- O limite por rota do legado não foi lido (P-03). Use 1 chamada por segundo.

Duas páginas com cursor:

```bash
curl -sS -D migracao/export/headers.txt -u "$PAGARME_API_KEY:x" \
  "https://api.pagar.me/1/subscriptions?count=1000&status=paid"
CURSOR=$(grep -i '^x-cursor-nextpage:' migracao/export/headers.txt | tr -d '\r' | cut -d' ' -f2)
curl -sS -u "$PAGARME_API_KEY:x" \
  "https://api.pagar.me/1/subscriptions?count=1000&status=paid&cursor=$CURSOR"
```

Resposta de assinatura do legado (recortada, dados fictícios):

```json
[
  {
    "object": "subscription",
    "id": 482913,
    "status": "paid",
    "payment_method": "credit_card",
    "current_period_start": "2026-12-01T03:00:00.000Z",
    "current_period_end": "2026-12-31T03:00:00.000Z",
    "plan": { "object": "plan", "id": 166235, "amount": 18990, "days": 30, "name": "Plano Pro", "trial_days": 0 },
    "customer": { "object": "customer", "id": 233406, "email": "cliente01@example.com" }
  }
]
```

Tempo: 20.000 assinaturas com `count=1000` são 20 chamadas, 20 segundos a 1 por segundo.

Se o Pagar.me já migrou as assinaturas legadas para a v5, exporte pela v5. O campo `code` de cada assinatura guarda o ID antigo, e o arquivo de de-para entregue pelo Pagar.me traz `v4_subscription_id` e `v5_subscription_id`.

## 10. Exportação pela Dashboard

| O que | Onde | Formato | Fonte |
| - | - | - | - |
| Transações | Menu lateral Transações, botão Exportar tabela; o filtro de data vem em 7 dias por padrão e pode ser alterado; a tela pede as colunas | Excel (XLSX) ou CSV | `https://pagarme.helpjuice.com/pt_BR/p1-manual-da-dashboard/transa%C3%A7%C3%B5es-como-extrair-relat%C3%B3rios-de-transa%C3%A7%C3%B5es` |
| Extrato financeiro (legado) | Menu lateral, opção extrato, botão Exportar Tabela; mostra o que foi pago e o saldo a receber | Tabela exportada | `https://docs.pagar.me/v4/docs/extração-via-dashboard` |
| Transações (legado) | Vendas, Transações, botão Exportar Tabela | Tabela exportada | Mesma página |
| Clientes, planos e assinaturas | `A confirmar` (P-07) | `A confirmar` | Não documentado nas páginas lidas |

Use a exportação da Dashboard para o arquivo financeiro e para conferir totais. Para clientes, planos e assinaturas, a fonte desta skill é a API.

## 11. Conferência da exportação

Rode antes de importar. Cada linha é um critério objetivo.

| Conferência | Como | Passa quando |
| - | - | - |
| Total por objeto | Linhas do `.jsonl` contra o total devolvido em `paging` na primeira página | Diferença igual a zero, ou explicada por registros criados durante a exportação |
| IDs repetidos | Conte `id` distintos em cada arquivo | Distintos igual ao número de linhas |
| Cliente sem e-mail | Conte clientes com `email` vazio | Lista entregue ao usuário: a Chargefy exige `email` |
| Documento | Conte por `document_type` | `PASSPORT` e documento vazio listados como exceção |
| Documento repetido | Agrupe clientes por `document` | Cada grupo com mais de um cliente tem decisão: unir ou importar um só com documento |
| Assinatura por status | Conte por `status` e por `payment_method` | Números batem com a Dashboard do Pagar.me |
| Assinatura sem cliente exportado | Cruze `customer.id` com `customers.jsonl` | Zero |
| Assinatura sem plano exportado | Cruze `plan.id` e itens com `plans.jsonl` | Zero, ou assinatura avulsa identificada |
| Datas | `next_billing_at` maior que o instante da importação; `current_cycle.start_at` menor | Assinaturas fora da regra listadas: entram em outra coorte |
| Recurso sem destino | Conte assinaturas com `billing_type` diferente de `prepaid`, com `increments`, com `minimum_price` ou com `scheme_type` diferente de `unit` | Lista com decisão do usuário para cada grupo |

## 12. Registros criados depois da exportação

A origem continua vendendo durante a migração.

- Assinaturas e planos: rode de novo com `created_since` igual ao instante de início da exportação anterior, em UTC. Exemplo: `created_since=2026-12-14T12:00:00Z`.
- Clientes: a listagem não tem filtro de data. Rode a listagem inteira de novo e importe só os `id` que não estão no de-para.
- Mudança em registro já exportado (troca de plano, de cartão ou de valor): só aparece em nova leitura. Por isso cada coorte é exportada de novo, só as assinaturas dela, imediatamente antes da importação.
- Depois da virada de uma coorte, nenhuma assinatura dela deve mudar na origem. Bloqueie a edição no seu sistema para as assinaturas que constam no de-para.

Ao terminar a migração, apague `migracao/export/` e confirme com o usuário onde fica o arquivo de histórico que ele decidiu guardar.

## 13. Pendências deste arquivo

Cada item está marcado `A confirmar`. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-03 (suporte do Pagar.me): qual é o valor máximo de `size` nas listagens da Core v5? Qual é a ordenação padrão e ela pode ser definida? Quais listagens aceitam `forward_cursor`? Qual é o limite por minuto de `GET /plans` e das rotas de listagem do legado?
- P-04 (suporte do Pagar.me): os itens de `GET /customers` trazem `document`, `phones` e `address`, ou é preciso ler cada cliente em `GET /customers/{customer_id}`?
- P-05 (suporte do Pagar.me): qual é a rota da v5 para listar os cartões de um cliente? Quais rotas leem descontos, incrementos e uso de uma assinatura?
- P-07 (suporte do Pagar.me): a Dashboard exporta clientes, planos e assinaturas? Em qual tela e em qual formato?
