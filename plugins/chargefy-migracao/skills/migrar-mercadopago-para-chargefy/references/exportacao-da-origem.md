# Exportação da origem: Mercado Pago

## Para que serve

Dizer como tirar do Mercado Pago cada dado que a migração usa: endpoint exato, filtros, paginação, campos, exemplo de chamada, resposta recortada, como retomar e quanto tempo leva.

## Quando ler

Na Fase 1 (inventário), para contar volumes. Na Fase 5 (importação), antes de cada lote, para exportar e reler os objetos que serão importados.

## Resumo

- Assinaturas e planos saem por busca paginada com `offset` e `limit`. Clientes saem por busca com o filtro `email`. Histórico de pagamentos sai por relatório em CSV.
- A resposta de leitura de uma assinatura não traz `payer_email`: traz `payer_id`. O e-mail do assinante vem do banco do projeto.
- Nenhum endpoint devolve o número completo do cartão. A leitura de cartões traz os seis primeiros dígitos, os quatro últimos, a validade e a bandeira.
- O Mercado Pago não publica o número do limite de requisições destas buscas. Esta skill usa 1 requisição por segundo como ritmo inicial e obedece `Retry-After` quando recebe `429`.
- A exportação é um retrato. Antes de importar cada coorte, releia cada assinatura da coorte, porque `status` e `next_payment_date` mudam.
- Os arquivos exportados têm dados pessoais. Ficam em `migracao/exportacao/`, fora do Git, e são apagados no fim.

## Sumário

1. Regras do exportador
2. Assinaturas
3. Planos
4. Clientes
5. Cartões salvos
6. Cobranças de assinatura
7. Pagamentos pela busca
8. Orders
9. Histórico por relatório
10. Contestações
11. Vendedores de marketplace
12. O que não sai por API
13. Conferência da exportação
14. Pendências deste arquivo

## 1. Regras do exportador

- Leia a credencial de uma variável de ambiente. Os exemplos usam `MP_ACCESS_TOKEN`; se o projeto já usa outro nome, mantenha o nome do projeto. Não imprima o valor e não peça o valor na conversa.
- Use só `GET`, e `POST` apenas para pedir a geração de relatório. A exportação não altera nada na origem.
- Grave um objeto por linha, em JSON Lines, em `migracao/exportacao/<objeto>.jsonl`. Antes de gravar, confirme que `migracao/` está no `.gitignore`.
- Grave o ponto de parada em `migracao/exportacao/estado.json` depois de cada página: objeto, filtro, `offset` da próxima página e total lido.
- Deduplique por `id` ao gravar. Paginação por `offset` repete ou pula itens quando a lista muda durante a leitura.
- Ritmo: 1 requisição por segundo. `Sugestão inicial, ajuste com o usuário`. Em `429`, espere os segundos do header `Retry-After` antes de repetir.
- Datas do Mercado Pago vêm com offset, como `2026-12-14T10:04:58.396-04:00`. Grave como veio e converta para UTC só na importação.

Hosts usados: `https://api.mercadopago.com` para a API e `https://auth.mercadopago.com.br` para a autorização OAuth.

## 2. Assinaturas

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/preapproval/search` |
| Filtros | `status` (um ou mais, separados por vírgula: `pending`, `authorized`, `paused`, `cancelled`), `preapproval_plan_id`, `payer_id`, `payer_email`, `transaction_amount`, `semaphore`, `q` |
| Ordenação | `sort` no formato `campo:asc` ou `campo:desc`. O exemplo da referência usa `payer_id:asc`. |
| Paginação | `offset` e `limit`. A resposta traz `paging.offset`, `paging.limit` e `paging.total`. Os exemplos usam `limit=20`; o máximo não é documentado (pendência P-06). |
| Limite de requisições | Número não publicado (pendência P-06). |
| Leitura de um item | `GET https://api.mercadopago.com/preapproval/{id}` |
| Exportação em arquivo | `GET https://api.mercadopago.com/preapproval/export?collector_id=<user_id>`: devolve um ZIP com um CSV de até 10.000 assinaturas. Aceita `status`, `preapproval_plan_id` e `sort`. |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/subscriptions/search-preapproval/get` |

Campos usados na migração: `id`, `status`, `preapproval_plan_id`, `payer_id`, `payer_first_name`, `payer_last_name`, `external_reference`, `reason`, `auto_recurring.frequency`, `auto_recurring.frequency_type`, `auto_recurring.transaction_amount`, `auto_recurring.currency_id`, `auto_recurring.start_date`, `auto_recurring.end_date`, `auto_recurring.free_trial`, `card_id`, `payment_method_id`, `next_payment_date`, `date_created`, `last_modified`, `summarized.charged_quantity`, `summarized.last_charged_date`, `summarized.semaphore`.

Primeira página:

```bash
curl -sS -G "https://api.mercadopago.com/preapproval/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "status=authorized" \
  --data-urlencode "sort=payer_id:asc" \
  --data-urlencode "offset=0" \
  --data-urlencode "limit=20"
```

Resposta recortada:

```json
{
  "paging": { "offset": 0, "limit": 20, "total": 2150 },
  "results": [
    {
      "id": "2c9380848f1a2b3c018f1a2b3c4d5e6f",
      "status": "authorized",
      "preapproval_plan_id": "2c9380848e5d6c7b018e5d6c7b8a9f01",
      "payer_id": 1054464758,
      "external_reference": "assinante-10482",
      "auto_recurring": {
        "frequency": 1,
        "frequency_type": "months",
        "transaction_amount": 49.9,
        "currency_id": "BRL"
      },
      "card_id": 9040213347,
      "payment_method_id": "visa",
      "next_payment_date": "2027-01-10T10:00:00.000-04:00",
      "date_created": "2026-03-10T10:00:00.000-04:00",
      "summarized": { "charged_quantity": 9, "semaphore": "green" }
    }
  ]
}
```

Segunda página: repita a chamada com `offset=20`. A resposta traz `"paging": { "offset": 20, "limit": 20, "total": 2150 }`. Pare quando `offset` mais a quantidade de itens recebidos for maior ou igual a `paging.total`, ou quando `results` vier vazio.

Como retomar: leia `migracao/exportacao/estado.json`, continue do `offset` gravado e deduplique por `id`. No fim, compare a quantidade de IDs únicos com `paging.total` de uma nova primeira página. Se diferirem, a lista mudou durante a leitura: rode de novo só o status afetado.

O e-mail do assinante: `payer_email` é campo de criação e filtro de busca; não vem na resposta. Cruze `payer_id`, `external_reference` ou `id` com o banco do projeto para obter o e-mail e grave o resultado em `migracao/exportacao/emails.csv`, com o cabeçalho `payer_id,email`. Esse arquivo é a entrada da busca de clientes da seção 4 e da criação de clientes na Chargefy.

Cálculo do tempo, com 2.150 assinaturas `authorized` e `limit=20`:

```text
páginas = teto(2.150 / 20) = 108
tempo   = 108 requisições x 1 segundo = 108 segundos
```

Releitura antes de cada coorte: uma chamada por assinatura da coorte.

```bash
curl -sS "https://api.mercadopago.com/preapproval/2c9380848f1a2b3c018f1a2b3c4d5e6f" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN"
```

Com uma coorte de 50 assinaturas, são 50 requisições e 50 segundos.

## 3. Planos

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/preapproval_plan/search` |
| Filtros | `status` (`active` ou `cancelled`), `q` |
| Ordenação | `sort` com o nome do campo (o exemplo usa `date_created`) e `criteria` (`asc` ou `desc`) |
| Paginação | `offset` e `limit`; resposta com `paging.offset`, `paging.limit`, `paging.total`. Os exemplos usam `limit=20`. |
| Limite de requisições | Número não publicado (pendência P-06). |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/subscriptions/search-preapproval-plan/get` |

Campos usados: `id`, `status`, `reason`, `auto_recurring.frequency`, `auto_recurring.frequency_type`, `auto_recurring.transaction_amount`, `auto_recurring.currency_id`, `auto_recurring.repetitions`, `auto_recurring.billing_day`, `auto_recurring.billing_day_proportional`, `auto_recurring.free_trial`, `external_reference`, `subscribed`.

```bash
curl -sS -G "https://api.mercadopago.com/preapproval_plan/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "status=active" \
  --data-urlencode "sort=date_created" \
  --data-urlencode "criteria=asc" \
  --data-urlencode "offset=0" \
  --data-urlencode "limit=20"
```

Resposta recortada:

```json
{
  "paging": { "offset": 0, "limit": 20, "total": 4 },
  "results": [
    {
      "id": "2c9380848e5d6c7b018e5d6c7b8a9f01",
      "status": "active",
      "reason": "Plano Mensal",
      "auto_recurring": {
        "frequency": 1,
        "frequency_type": "months",
        "transaction_amount": 49.9,
        "currency_id": "BRL"
      },
      "date_created": "2025-08-01T12:00:00.000-04:00"
    }
  ]
}
```

Segunda página: `offset=20`, só quando `paging.total` for maior que 20. Com 4 planos, uma requisição basta.

Assinaturas sem plano associado não aparecem aqui. Os dados de preço delas estão em `auto_recurring` de cada assinatura (seção 2). Agrupe por valor, `frequency` e `frequency_type` para descobrir quantos preços criar.

Planos criados no painel do Mercado Pago aparecem na busca, mas não geram webhook para a aplicação.

## 4. Clientes

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/v1/customers/search` |
| Filtros | `email`. A referência marca `email` como obrigatório. |
| Paginação | A resposta traz `paging.limit`, `paging.offset` e `paging.total`. A referência não lista `limit` e `offset` como parâmetros desta busca. A listagem de todos os clientes sem filtro não é documentada (pendência P-07). |
| Limite de requisições | Número não publicado (pendência P-06). |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/checkout-api-payments/customers/search-customer/get` |

Campos usados: `id`, `email`, `first_name`, `last_name`, `phone.area_code`, `phone.number`, `identification.type`, `identification.number`, `address.zip_code`, `address.street_name`, `address.street_number`, `date_registered`, `description`, `metadata`, `cards`.

Caminho documentado: parta da lista de e-mails do banco do projeto e consulte um por vez.

```bash
curl -sS -G "https://api.mercadopago.com/v1/customers/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "email=cliente.exemplo@example.com"
```

Resposta recortada (o CPF é o de teste documentado pelo Mercado Pago):

```json
{
  "paging": { "limit": 10, "offset": 0, "total": 1 },
  "results": [
    {
      "id": "470183340-Yk3mQp7RtZ2a9B",
      "email": "cliente.exemplo@example.com",
      "first_name": "Cliente",
      "last_name": "Exemplo",
      "phone": { "area_code": "11", "number": "98765-4321" },
      "identification": { "type": "CPF", "number": "12345678909" },
      "date_registered": "2025-03-10T09:15:00.000-04:00",
      "cards": [
        { "id": "9040213347", "last_four_digits": "5682", "expiration_month": 11, "expiration_year": 2030 }
      ]
    }
  ]
}
```

Exemplo de duas consultas seguidas: a primeira com `email=cliente.exemplo@example.com`, a segunda com o próximo e-mail da lista. Não há segunda página por cliente: `paging.total` igual a `1` encerra a consulta. Se `paging.total` for `0`, o cliente não existe na origem: crie o cliente na Chargefy com os dados do banco do projeto.

Como retomar: grave em `estado.json` o índice do último e-mail consultado e continue do seguinte.

Cálculo do tempo, com 3.200 clientes:

```text
requisições = 3.200 (uma por e-mail)
tempo       = 3.200 x 1 segundo = 3.200 segundos = 53 minutos e 20 segundos
```

Projeto que não criou `customer` no Mercado Pago (cobrava só com `payer.email`) não tem o que exportar aqui. Monte os clientes a partir do banco do projeto e do `payer` dos pagamentos.

## 5. Cartões salvos

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/v1/customers/{customer_id}/cards` |
| Filtros e ordenação | Nenhum |
| Paginação | Não documentada: a resposta é a lista de cartões do cliente |
| Limite de requisições | Número não publicado (pendência P-06). |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/checkout-api-payments/cards/get-customer-cards/get` |

Campos usados: `id`, `customer_id`, `first_six_digits`, `last_four_digits`, `expiration_month`, `expiration_year`, `payment_method.id`, `cardholder.name`. Servem para avisar o cliente certo e conferir o recadastro. Não servem para cobrar em outro provedor.

```bash
curl -sS "https://api.mercadopago.com/v1/customers/470183340-Yk3mQp7RtZ2a9B/cards" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN"
```

Resposta recortada:

```json
[
  {
    "id": "9040213347",
    "customer_id": "470183340-Yk3mQp7RtZ2a9B",
    "first_six_digits": "423564",
    "last_four_digits": "5682",
    "expiration_month": 11,
    "expiration_year": 2030,
    "payment_method": { "id": "visa", "payment_type_id": "credit_card" },
    "cardholder": { "name": "CLIENTE EXEMPLO" }
  }
]
```

A busca de clientes da seção 4 já devolve `cards` dentro de cada cliente. Use este endpoint só para o cliente cujo `cards` não veio na busca.

Como retomar: mesma lista de clientes da seção 4; grave o índice do último cliente lido. Tempo: uma requisição por cliente com cartão. Com 1.900 clientes, 1.900 segundos, ou 31 minutos e 40 segundos.

## 6. Cobranças de assinatura

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/authorized_payments/search` |
| Filtros | Ao menos um entre `id`, `payment_id`, `preapproval_id` e `payer_id` |
| Paginação | `offset` (a partir de 0, padrão 0) e `limit` (de 1 a 15, padrão 12) |
| Limite de requisições | Número não publicado (pendência P-06). |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/subscriptions/authorized-payment-search/get` |

Campos usados: `id`, `preapproval_id`, `status` (`scheduled`, `processed`, `recycling`, `cancelled`), `transaction_amount`, `debit_date`, `retry_attempt`, `payment.id`, `payment.status`.

Uso na migração: conferir, antes de importar uma assinatura, que não há cobrança em `recycling`. Não é importado.

```bash
curl -sS -G "https://api.mercadopago.com/authorized_payments/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "preapproval_id=2c9380848f1a2b3c018f1a2b3c4d5e6f" \
  --data-urlencode "offset=0" \
  --data-urlencode "limit=15"
```

Resposta recortada:

```json
{
  "paging": { "offset": 0, "limit": 15, "total": 9 },
  "results": [
    {
      "id": 6114264375,
      "preapproval_id": "2c9380848f1a2b3c018f1a2b3c4d5e6f",
      "status": "processed",
      "transaction_amount": 49.9,
      "debit_date": "2026-12-10T10:00:00.000-04:00",
      "payment": { "id": 87654321098, "status": "approved" }
    }
  ]
}
```

Segunda página: `offset=15`, quando `paging.total` for maior que 15. Como retomar: por assinatura; grave o último `preapproval_id` lido. Tempo: uma requisição por assinatura com até 15 cobranças. Para uma coorte de 50 assinaturas, 50 segundos.

## 7. Pagamentos pela busca

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/v1/payments/search` |
| Alcance | Só pagamentos dos últimos doze meses a partir da data da consulta |
| Filtros | `external_reference`, `range` (`date_created`, `date_last_updated`, `date_approved`, `money_release_date`), `begin_date`, `end_date`, `collector.id`, `payer.id`, `store_id`, `pos_id` |
| Ordenação | `sort` (`date_approved`, `date_created`, `date_last_updated`, `id`, `money_release_date`) e `criteria` (`asc` ou `desc`) |
| Paginação | A resposta traz `paging.total`, `paging.limit` (30 no exemplo) e `paging.offset`. A referência não lista `offset` e `limit` entre os parâmetros. O erro `1000: Number of rows exceeded the limits` existe e o teto não é documentado (pendência P-06). |
| Limite de requisições | Número não publicado. O erro `2001: Already posted the same request in the last minute` existe. |
| Leitura de um item | `GET https://api.mercadopago.com/v1/payments/{id}` |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/checkout-api-payments/search-payments/get` |

Uso na migração: conferências pontuais, por `external_reference` ou por janela de datas curta. Para o histórico inteiro, use o relatório da seção 9.

```bash
curl -sS -G "https://api.mercadopago.com/v1/payments/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "sort=date_created" \
  --data-urlencode "criteria=asc" \
  --data-urlencode "range=date_created" \
  --data-urlencode "begin_date=2026-12-13T00:00:00.000-03:00" \
  --data-urlencode "end_date=2026-12-13T23:59:59.999-03:00"
```

Resposta recortada:

```json
{
  "paging": { "total": 42, "limit": 30, "offset": 0 },
  "results": [
    {
      "id": 87654321098,
      "status": "approved",
      "status_detail": "accredited",
      "transaction_amount": 149.9,
      "currency_id": "BRL",
      "payment_type_id": "credit_card",
      "installments": 3,
      "external_reference": "pedido-10482",
      "date_created": "2026-12-13T10:04:58.396-04:00",
      "money_release_date": "2027-01-12T10:05:02.000-04:00"
    }
  ]
}
```

Duas páginas sem depender de `offset`: quando `paging.total` for maior que `paging.limit`, divida a janela de datas. No exemplo, 42 pagamentos em um dia e 30 por resposta: consulte de `00:00:00.000` a `11:59:59.999` e depois de `12:00:00.000` a `23:59:59.999`. Repita a divisão até cada janela devolver `paging.total` menor ou igual a `paging.limit`.

Como retomar: grave em `estado.json` o `end_date` da última janela concluída. Tempo: uma requisição por janela; com 365 janelas de um dia, 365 segundos, mais as divisões dos dias cheios.

## 8. Orders

| Item | Valor |
| --- | --- |
| Endpoint | `GET https://api.mercadopago.com/v1/orders` |
| Filtros | `begin_date` e `end_date` (obrigatórios, RFC 3339, janela de até 30 dias; `end_date` com no máximo 5 anos de antiguidade), `external_reference`, `type`, `status`, `status_detail`, `payment_method_id`, `payment_method_type` |
| Ordenação | `sort_by` (padrão `created_date`) e `sort_order` (padrão `desc`) |
| Paginação | `page` (mínimo 1) e `page_size` (máximo 100, padrão 20). A resposta traz `paging.total`, `paging.total_pages`, `paging.offset` e `paging.limit`. |
| Limite de requisições | Número não publicado. A resposta `429` traz `Retry-After` e a referência pede espera crescente entre tentativas. |
| Leitura de um item | `GET https://api.mercadopago.com/v1/orders/{id}` |
| Fonte | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/checkout-api/search-order/get` |

```bash
curl -sS -G "https://api.mercadopago.com/v1/orders" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "begin_date=2026-11-15T00:00:00.000Z" \
  --data-urlencode "end_date=2026-12-14T23:59:59.999Z" \
  --data-urlencode "sort_by=created_date" \
  --data-urlencode "sort_order=asc" \
  --data-urlencode "page=1" \
  --data-urlencode "page_size=100"
```

Resposta recortada:

```json
{
  "data": [
    {
      "id": "ORD01KD2Q7M4N8P5R6S9T0V1W2X3Y",
      "status": "processed",
      "status_detail": "accredited",
      "total_amount": "149.90",
      "external_reference": "pedido-10482"
    }
  ],
  "paging": { "total": "254", "total_pages": "3", "offset": "0", "limit": "100" }
}
```

Segunda página: a mesma chamada com `page=2`. Pare quando `page` for igual a `paging.total_pages`. Os números de `paging` chegam como texto.

Como retomar: grave a janela e a última `page` concluída. Tempo, com 12 janelas de 30 dias e 3 páginas por janela: 36 requisições, 36 segundos.

## 9. Histórico por relatório

O histórico não é importado na Chargefy. Exporte para guardar no sistema do cliente e para conciliar o período da virada.

| Relatório | Endpoint de geração | O que traz | Período por arquivo |
| --- | --- | --- | --- |
| Outras operações, tipo `activities_collection` (cobranças) | `POST https://api.mercadopago.com/v1/reporting/operations/activities_collection/statements` | Uma linha por cobrança | Até um ano |
| Outras operações, tipo `activities_after_collection` (pós-cobrança) | `POST https://api.mercadopago.com/v1/reporting/operations/activities_after_collection/statements` | Devoluções, reclamações e contestações | Até um ano |
| Outras operações, tipo `activities_withdraw` (saques) | `POST https://api.mercadopago.com/v1/reporting/operations/activities_withdraw/statements` | Retiradas de saldo | Até um ano |
| Relatório de Liberações | `POST https://api.mercadopago.com/v1/account/release_report` | Movimentos de liberação de saldo, com `SOURCE_ID`, `EXTERNAL_REFERENCE`, `NET_CREDIT_AMOUNT`, `GROSS_AMOUNT` | Até 60 dias |
| Relatório de Dinheiro em conta | `POST https://api.mercadopago.com/v1/account/settlement_report` | Movimentos da conta | Até 60 dias |

Fonte: `https://www.mercadopago.com.br/developers/pt/reference/activities-report/create-report/post`, `https://www.mercadopago.com.br/developers/pt/reference/releases-report/create-report/post` e `https://www.mercadopago.com.br/developers/pt/docs/reports/introduction`.

Pedido do relatório de cobranças de um ano:

```bash
curl -sS -X POST "https://api.mercadopago.com/v1/reporting/operations/activities_collection/statements" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "filters": {
      "creation_date": {
        "range": {
          "gte": "2025-12-15T00:00:00.000-03:00",
          "lte": "2026-12-14T23:59:59.999-03:00"
        }
      }
    },
    "file_format": "application/csv"
  }'
```

Resposta recortada:

```json
{ "result": "ok", "record_id": "6d17e034-6eb3-48fc-a6fa-461e886fa406" }
```

Consulta do status e download:

```bash
curl -sS "https://api.mercadopago.com/v1/reporting/operations/activities_collection/statements/6d17e034-6eb3-48fc-a6fa-461e886fa406" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN"

curl -sS -o migracao/exportacao/activities_collection.csv \
  "https://api.mercadopago.com/v1/reporting/operations/activities_collection/statements/6d17e034-6eb3-48fc-a6fa-461e886fa406/download?format=csv" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN"
```

O `status` da tarefa passa por `pending` e termina em `available`, `failed` ou `empty`. Baixar antes de `available` devolve `409` com `record is not processed`. Arquivo grande chega compactado em ZIP.

Paginação: não há. O relatório é um arquivo por período. Duas partes de exemplo para dois anos de histórico: um pedido de 2024-12-15 a 2025-12-14 e outro de 2025-12-15 a 2026-12-14.

Relatório de Liberações: o corpo leva `begin_date` e `end_date` em UTC com `Z`, a resposta é `202` e o arquivo é baixado por `GET https://api.mercadopago.com/v1/account/release_report/{file_name}`. A lista de arquivos sai de `GET https://api.mercadopago.com/v1/account/release_report/search`, com `offset` e `limit` de 1 a 500. As colunas de data desse relatório usam o fuso GMT-4.

Como retomar: guarde o `record_id` de cada pedido em `estado.json`. Um pedido repetido para o mesmo período enquanto o primeiro roda devolve `REPORT_ALREADY_IN_PROGRESS`. Tempo: a geração é assíncrona e a duração não é documentada; consulte o status no máximo uma vez por minuto.

## 10. Contestações

| Item | Valor |
| --- | --- |
| Endpoints | `GET https://api.mercadopago.com/v1/chargebacks/{id}` e `GET https://api.mercadopago.com/v1/chargebacks/search?payment_id=<id>` |
| Headers | `Authorization` e `X-Caller-Id` com o ID do vendedor |
| Paginação | A busca por pagamento traz `paging.offset`, `paging.limit` e `paging.total` |
| Fonte | `https://www.mercadopago.com.br/developers/pt/docs/checkout-api-payments/payment-management/chargebacks/management` |

Campos usados: `id`, `payments`, `amount`, `reason`, `documentation_status`, `date_documentation_deadline`, `coverage_applied`. Uso na migração: listar os casos abertos que obrigam a manter a conta e o webhook da origem ativos. Não é importado.

```bash
curl -sS -G "https://api.mercadopago.com/v1/chargebacks/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  -H "X-Caller-Id: 470183340" \
  --data-urlencode "payment_id=87654321098"
```

Resposta recortada:

```json
{
  "paging": { "offset": 0, "limit": 10, "total": 1 },
  "results": [
    {
      "id": "234000062890459000",
      "payments": [87654321098],
      "amount": 149.9,
      "documentation_status": "pending",
      "date_documentation_deadline": "2026-12-20T23:59:59.000-04:00"
    }
  ]
}
```

Como retomar: por pagamento; grave o último `payment_id` consultado. Tempo: uma requisição por pagamento contestado.

## 11. Vendedores de marketplace

O Mercado Pago não documenta um endpoint que liste os vendedores conectados à aplicação. A lista está no banco do projeto, na tabela que guarda o token de acesso e o `refresh_token` de cada vendedor.

Para cada vendedor, exporte do banco do projeto: `user_id` do vendedor, nome, documento, e-mail e a comissão praticada (`application_fee` ou `marketplace_fee`). Os dados da conta do vendedor (clientes, planos e assinaturas dele) saem com o token dele, pelas seções 2 a 5, um vendedor por vez. O token de acesso do vendedor vale 180 dias e é renovado com `POST https://api.mercadopago.com/oauth/token` e o `refresh_token`.

Tempo: some o tempo das seções 2 a 5 para cada vendedor.

## 12. O que não sai por API

| Dado | Situação | O que fazer |
| --- | --- | --- |
| Número completo do cartão | Não é devolvido por nenhum endpoint | Recadastro pelo cliente final ou pedido de portabilidade ao suporte do Mercado Pago (pendência P-01). |
| CVV | Não é armazenado | Nada a exportar. |
| Pagamentos com mais de doze meses pela busca | Fora do alcance de `GET https://api.mercadopago.com/v1/payments/search` | Use os relatórios da seção 9 (pendência P-07 para períodos antigos). |
| Links de pagamento criados no painel | Sem endpoint de listagem documentado | Copie a lista do painel (pendência P-17). |
| Lista de vendedores conectados | Sem endpoint documentado | Banco do projeto. |
| E-mail do assinante na leitura da assinatura | A resposta não traz `payer_email` | Banco do projeto. |

## 13. Conferência da exportação

Antes de sair desta etapa, confira:

1. A quantidade de linhas de cada arquivo é igual ao `paging.total` de uma nova consulta com o mesmo filtro.
2. Não há `id` repetido dentro de um arquivo.
3. Toda assinatura `authorized` tem cliente correspondente (por `payer_id` ou pelo e-mail do banco do projeto) e preço correspondente (por `preapproval_plan_id` ou por valor e periodicidade).
4. Nenhuma assinatura da próxima coorte tem `summarized.semaphore` igual a `yellow` ou `red`, nem cobrança em `recycling`.
5. `git status` não lista nenhum arquivo de `migracao/`.

## Pendências deste arquivo

- P-06: número do limite de requisições da API do Mercado Pago e valor máximo de `limit` e `offset` nas buscas.
- P-07: listagem de todos os clientes sem o filtro `email` e histórico de pagamentos com mais de doze meses.
- P-17: listagem por API dos links de pagamento criados no painel.
