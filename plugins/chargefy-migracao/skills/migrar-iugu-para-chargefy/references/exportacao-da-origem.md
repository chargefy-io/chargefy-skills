# Exportação da origem: como tirar os dados da Iugu

**Para que serve:** dizer, objeto por objeto, qual chamada da Iugu usar para exportar a base, como paginar, como respeitar o limite, como retomar e quanto tempo leva.

**Quando ler:** na fase 5 (exportação e importação da base), antes de escrever o script de exportação, e de novo antes de cada coorte, para a passada de diferenças.

**Resumo:**

- A exportação é por API: `GET` com `limit` e `start`. A Iugu não publica rota de exportação em arquivo.
- As listas de clientes e de assinaturas só devolvem, por padrão, o que mudou nos últimos 7 dias, e aceitam janela máxima de 90 dias. Sem tratar isso, a exportação sai incompleta sem dar erro.
- Assinaturas: exporte por plano (`plan_identifier`), que não tem janela de data.
- O fim da lista é `items.length < limit`. `totalItems` não serve para isso em clientes e assinaturas.
- Limite publicado: 50 requisições por minuto no ambiente de teste. O de produção não está publicado (P-07). Planeje com 50.
- Os arquivos exportados têm dados pessoais. Ficam em `migracao/export/`, fora do Git, e são apagados no fim.

## Sumário

1. Antes de exportar
2. Regras comuns: autenticação, paginação, limite e erros
3. Subcontas (só plataforma)
4. Clientes
5. Planos
6. Assinaturas
7. Faturas em aberto
8. Cartões salvos (contagem)
9. Gatilhos cadastrados
10. Contestações em andamento
11. Retomada e passada de diferenças
12. Quanto tempo leva
13. Relatórios para conferência
14. Pendências deste arquivo

## 1. Antes de exportar

1. Confirme com o usuário qual conta e qual ambiente serão exportados. Em marketplace, cada subconta tem token próprio e é uma exportação separada.
2. Leia o token de uma variável de ambiente. Use o nome que o projeto já tem. Se não houver, use `IUGU_API_TOKEN`. Não peça o token na conversa e não imprima o valor.
3. Valide o token com uma leitura que não altera nada:

```bash
curl -sS -o /dev/null -w "%{http_code}\n" -u "$IUGU_API_TOKEN:" \
  "https://api.iugu.com/v1/plans?limit=1"
```

`200` é válido. `401`: token ausente, errado, pendente de aprovação ou bloqueado por controle de IP da conta.

4. Crie a pasta de trabalho e tire do Git antes de gravar qualquer arquivo:

```bash
grep -qxF 'migracao/' .gitignore 2>/dev/null || printf 'migracao/\n' >> .gitignore
mkdir -p migracao/export/iugu
```

5. Anote o instante de início da exportação em UTC (por exemplo `2026-12-14T15:00:00Z`). Ele é o teto de todas as janelas e o ponto de partida da passada de diferenças.

A partir de 31/01/2027, um token da Iugu expira 90 dias depois de criado. Se a migração passar desse prazo, planeje a troca do token no meio do período em paralelo.

## 2. Regras comuns: autenticação, paginação, limite e erros

| Tema | Regra | Fonte |
| --- | --- | --- |
| Base | `https://api.iugu.com/v1` | `https://dev.iugu.com/reference/introdução-a-api` |
| Autenticação | HTTP Basic com o token como usuário e senha vazia: `curl -u "$IUGU_API_TOKEN:"` | `https://dev.iugu.com/reference/autenticação` |
| Paginação | `limit` (quantos devolver) e `start` (quantos pular). Os dois funcionam sozinhos. | `https://dev.iugu.com/reference/paginação` |
| Ordem | Clientes, assinaturas, planos e faturas vêm por data de criação, do mais novo para o mais antigo | `https://dev.iugu.com/reference/listar-cliente` |
| Fim da lista | Clientes e assinaturas: `items.length < limit`. Nessas duas listas, `totalItems` é o tamanho da página. | `https://dev.iugu.com/reference/listar-assinaturas` |
| Limite | 50 requisições por minuto no ambiente de teste. Acima disso: `HTTP 429 - Too Many Requests`. Produção: não publicado (P-07). | `https://dev.iugu.com/reference/introdução-a-api` |
| Espera no `429` | A Iugu não publica cabeçalho de espera. Sugestão inicial, ajuste com o usuário: aguarde 60 segundos e repita a mesma página. | Sem fonte |
| Erro de autenticação | `401 Unauthorized` | `https://dev.iugu.com/reference/erros` |
| Recurso inexistente | `404` com `{ "errors": "Subscription Not Found" }` | `https://dev.iugu.com/reference/buscar-assinatura` |
| Datas nos filtros | `AAAA-MM-DDThh:mm:ss-03:00` | `https://dev.iugu.com/reference/listar-cliente` |

Ritmo: uma requisição a cada 1,5 segundo fica em 40 por minuto, abaixo do limite publicado. Sugestão inicial, ajuste com o usuário.

Como a ordem é do mais novo para o mais antigo e o `start` é um deslocamento, um registro criado durante a exportação empurra os outros de página. Por isso toda janela tem teto fixo (`created_at_to` ou `updated_until` igual ao instante de início), o resultado é deduplicado por `id`, e existe a passada de diferenças da seção 11.

## 3. Subcontas (só plataforma)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/marketplace` com o token da conta mestre |
| Filtros | `limit` (até 1.000, padrão 100), `start`, `query` |
| Campos usados | `id` (é o `account_id`), `name`, `verified` |
| Detalhe por conta | `GET https://api.iugu.com/v1/accounts/{id}`: `is_verified?`, `can_receive?` e configurações |
| Fonte | `https://dev.iugu.com/reference/listar-as-subcontas`, `https://dev.iugu.com/reference/informacoes-da-conta` |

```bash
curl -sS -u "$IUGU_API_TOKEN:" "https://api.iugu.com/v1/marketplace?limit=1000&start=0"
```

Os tokens de cada subconta (`live_api_token`, `user_token`) são devolvidos só na criação. Se o projeto os guarda numa tabela, a exportação por subconta lê o token dessa tabela, em memória, sem gravar em arquivo.

## 4. Clientes

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/customers` |
| Filtros | `limit` (até 100), `start`, `created_at_from`, `created_at_to`, `updated_since`, `updated_until`, `query` |
| Janela padrão | Sem filtro de data, só o que foi atualizado nos últimos 7 dias |
| Janela máxima | 90 dias entre `updated_since` e `updated_until` |
| Paginação funda | `start` maior que 100 exige `updated_since` ou `created_at_from`. Sem isso: `400 Bad Request` |
| Campos usados | `id`, `email`, `name`, `cpf_cnpj`, `phone_prefix`, `phone`, `zip_code`, `street`, `number`, `complement`, `district`, `city`, `state`, `notes`, `cc_emails`, `custom_variables`, `payment_methods`, `default_payment_method_id`, `created_at`, `updated_at` |
| Fonte | `https://dev.iugu.com/reference/listar-cliente` |

Estratégia: ande em janelas de 90 dias sobre a data de atualização, do instante de início para trás, até a data de abertura da conta. Pergunte essa data ao usuário. Sem ela, pare depois de 8 janelas vazias seguidas, que são cerca de 2 anos sem nenhum cliente atualizado. Sugestão inicial, ajuste com o usuário.

Duas páginas da mesma janela:

```bash
# Página 1: registros 0 a 99
curl -sS -u "$IUGU_API_TOKEN:" \
  "https://api.iugu.com/v1/customers?limit=100&start=0&updated_since=2026-09-15T12:00:00-03:00&updated_until=2026-12-14T12:00:00-03:00"

# Página 2: registros 100 a 199
curl -sS -u "$IUGU_API_TOKEN:" \
  "https://api.iugu.com/v1/customers?limit=100&start=100&updated_since=2026-09-15T12:00:00-03:00&updated_until=2026-12-14T12:00:00-03:00"
```

Resposta, cortada para os campos usados:

```json
{
  "items": [
    {
      "id": "6A7BE09792BA40CFB13AA504367E5E12",
      "email": "cliente.exemplo@example.com",
      "name": "Cliente Exemplo",
      "cpf_cnpj": "52998224725",
      "phone_prefix": "11",
      "phone": "999990000",
      "zip_code": "01310-100",
      "street": "Avenida Paulista",
      "number": "1000",
      "complement": "Sala 12",
      "district": "Bela Vista",
      "city": "São Paulo",
      "state": "SP",
      "custom_variables": [{ "name": "id_interno", "value": "U-1042" }],
      "payment_methods": [],
      "default_payment_method_id": null,
      "created_at": "2025-04-03T12:04:38-03:00",
      "updated_at": "2026-11-02T09:15:00-03:00"
    }
  ],
  "totalItems": 100
}
```

Se a página 2 voltar com 37 itens, `37 < 100`: a janela acabou. Passe para a janela anterior (`updated_until` igual ao `updated_since` desta).

Grave uma linha JSON por cliente em `migracao/export/iugu/customers.ndjson`. Ao final, remova repetidos por `id`, ficando com o de `updated_at` mais recente.

## 5. Planos

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/plans` |
| Filtros | `limit` (até 1.000, padrão 100), `start`, `query`, `updated_since` |
| Fim da lista | `items.length < limit`. `totalItems` só vem quando há `query`. |
| Campos usados | `id`, `name`, `identifier`, `interval`, `interval_type`, `prices[].value_cents`, `prices[].currency`, `features[]`, `payable_with`, `max_cycles`, `billing_days`, `invoice_max_installments` |
| Fonte | `https://dev.iugu.com/reference/listar-plano` |

```bash
curl -sS -u "$IUGU_API_TOKEN:" "https://api.iugu.com/v1/plans?limit=1000&start=0"
```

```json
{
  "items": [
    {
      "id": "CA1D0620A8434B2CABFF951A72EA70D6",
      "name": "Plano Master",
      "identifier": "master_plan",
      "interval": 1,
      "interval_type": "months",
      "prices": [{ "id": "E11DC66A12414F2DB1EC78A9FDEF0C55", "currency": "BRL", "value_cents": 9900 }],
      "payable_with": ["pix", "credit_card", "bank_slip"],
      "max_cycles": 0,
      "billing_days": 5,
      "invoice_max_installments": null
    }
  ]
}
```

Grave em `migracao/export/iugu/plans.ndjson`. Uma conta com mais de 1.000 planos precisa da segunda página: `start=1000`.

## 6. Assinaturas

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/subscriptions` |
| Filtros | `limit` (até 100), `start`, `plan_identifier`, `customer_id`, `status_filter` (`due`, `active`, `suspended`), `created_at_from`, `created_at_to`, `updated_since`, `updated_until`, `query` |
| Janela padrão | Sem filtro de data, `customer_id` ou `plan_identifier`: só o que foi atualizado nos últimos 7 dias |
| Janela máxima | 90 dias entre `updated_since` e `updated_until`. Não vale com `customer_id` ou `plan_identifier`. |
| Paginação funda | `start` maior que 100 exige `customer_id` ou `plan_identifier`. Sem isso: `400 Bad Request` |
| Campos usados | `id`, `customer_id`, `plan_identifier`, `price_cents`, `currency`, `expires_at`, `cycled_at`, `suspended`, `active`, `in_trial`, `payable_with`, `subitems`, `custom_variables`, `max_cycles`, `cycles_count`, `credits_based`, `two_step`, `suspend_on_invoice_expired`, `recent_invoices`, `created_at`, `updated_at` |
| Fonte | `https://dev.iugu.com/reference/listar-assinaturas` |

Estratégia: uma varredura por plano. Para cada `identifier` exportado na seção 5, pagine até `items.length < limit`. Esse caminho não tem janela de data e aceita `start` acima de 100.

```bash
# Página 1 do plano master_plan
curl -sS -u "$IUGU_API_TOKEN:" \
  "https://api.iugu.com/v1/subscriptions?limit=100&start=0&plan_identifier=master_plan"

# Página 2 do plano master_plan
curl -sS -u "$IUGU_API_TOKEN:" \
  "https://api.iugu.com/v1/subscriptions?limit=100&start=100&plan_identifier=master_plan"
```

```json
{
  "items": [
    {
      "id": "282BF13F9DBF4D3D8C5D344FEA370F78",
      "customer_id": "6A7BE09792BA40CFB13AA504367E5E12",
      "plan_identifier": "master_plan",
      "price_cents": 9900,
      "currency": "BRL",
      "expires_at": "2026-12-20",
      "cycled_at": "2026-11-20",
      "suspended": false,
      "active": true,
      "in_trial": null,
      "payable_with": ["credit_card"],
      "subitems": [],
      "custom_variables": [],
      "max_cycles": 0,
      "cycles_count": 14,
      "credits_based": false,
      "created_at": "2025-10-20T10:00:00-03:00",
      "updated_at": "2026-11-20T10:00:05-03:00"
    }
  ],
  "totalItems": 100
}
```

Assinatura sem plano (por exemplo, baseada em créditos) não aparece na varredura por plano. Faça também uma varredura por janelas de 90 dias, igual à dos clientes, e junte os dois resultados por `id`. A lista não devolve assinatura removida.

Grave em `migracao/export/iugu/subscriptions.ndjson`.

## 7. Faturas em aberto

Faturas não são importadas. A exportação serve para saber o que ainda vai ser pago na Iugu e para não cobrar duas vezes.

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/invoices` |
| Filtros | `limit` (até 100), `start`, `status_filter` (`pending`, `paid`, `canceled`, `partially_paid`, `externally_paid`, `refunded`, `expired`, `authorized`), `customer_id`, `due_date`, `created_at_from`, `created_at_to`, `paid_at_from`, `paid_at_to`, `updated_since`, `query` |
| Fim da lista | A página não descreve o fim da lista de faturas. Use `items.length < limit`. Aqui `totalItems` é o total de faturas da conta, com ou sem filtro. |
| Campos usados | `id`, `status`, `due_date`, `total_cents`, `customer_id`, `subscription_id`, `payable_with`, `secure_url`, `updated_at` |
| Fonte | `https://dev.iugu.com/reference/listar-faturas` |

```bash
curl -sS -u "$IUGU_API_TOKEN:" \
  "https://api.iugu.com/v1/invoices?limit=100&start=0&status_filter=pending"
```

```json
{
  "items": [
    {
      "id": "ACD03D71D16249BAB49FC89EB6F8516F",
      "status": "pending",
      "due_date": "2026-12-20",
      "total_cents": 9900,
      "subscription_id": "282BF13F9DBF4D3D8C5D344FEA370F78",
      "payable_with": "credit_card",
      "secure_url": "https://checkout.iugu.com/invoices/acd03d71-d162-49ba-b49f-c89eb6f8516f-5f0a",
      "updated_at": "2026-12-15T08:00:00-03:00"
    }
  ],
  "totalItems": 18250
}
```

Repita para `status_filter=partially_paid` e `status_filter=authorized`. Grave em `migracao/export/iugu/invoices-abertas.ndjson`.

Atenção ao `billing_days` do plano: a Iugu cria a fatura da renovação esse número de dias antes de `expires_at`. Uma assinatura com fatura `pending` já emitida precisa de decisão antes da importação: cancelar a fatura na Iugu ou deixar esse ciclo ser pago lá e importar com a data do ciclo seguinte.

## 8. Cartões salvos (contagem)

A API da Iugu devolve só dados mascarados do cartão. Não existe exportação de número de cartão por API. O objetivo aqui é contar.

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/customers/{customer_id}/payment_methods` |
| Campos usados | `id`, `item_type`, `data.brand`, `data.last_digits`, `data.month`, `data.year` |
| Fonte | `https://dev.iugu.com/reference/listar-forma-de-pagamento` |

A lista de clientes da seção 4 já traz `payment_methods` e `default_payment_method_id`. Conte por ali e confirme numa amostra de 5 clientes que o usuário sabe que têm cartão. Uma chamada por cliente só vale a pena se a amostra divergir.

Grave só as contagens: clientes com cartão salvo, assinaturas que renovam no cartão, cartões que vencem nos próximos 60 dias. Não grave `last_digits` em arquivo.

## 9. Gatilhos cadastrados

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/web_hooks` |
| Campos usados | `id`, `event`, `url` |
| Eventos possíveis | `GET https://api.iugu.com/v1/web_hooks/supported_events` |
| Fonte | `https://dev.iugu.com/reference/listar-gatilhos`, `https://dev.iugu.com/reference/listar-eventos-disponíveis` |

```bash
curl -sS -u "$IUGU_API_TOKEN:" "https://api.iugu.com/v1/web_hooks"
```

Cada `url` é um sistema que reage a pagamentos. Um destino fora do repositório entra no inventário como sistema externo. O campo `authorization` do gatilho é segredo: não grave a resposta inteira em arquivo.

## 10. Contestações em andamento

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.iugu.com/v1/chargebacks` |
| Filtros | `created_at_from`, `created_at_to`, `status` |
| Campos usados | `id`, `invoice_id`, `status`, `expires_at` |
| Fonte | `https://dev.iugu.com/reference/listar-contestacao` |

```bash
curl -sS -u "$IUGU_API_TOKEN:" "https://api.iugu.com/v1/chargebacks?status=pending"
```

Contestação não migra. A lista entra no plano como trabalho que continua na Iugu depois da virada.

## 11. Retomada e passada de diferenças

Ponto de retomada: depois de cada página gravada, salve em `migracao/export/iugu/checkpoint.json` o objeto, a janela ou o plano, e o próximo `start`.

```json
{
  "iniciado_em": "2026-12-14T15:00:00Z",
  "customers": { "janela_ate": "2026-09-15T12:00:00-03:00", "proximo_start": 300, "concluido": false },
  "plans": { "concluido": true },
  "subscriptions": { "plano": "master_plan", "proximo_start": 1200, "concluido": false }
}
```

Para retomar: leia o arquivo, repita a página do `proximo_start` e siga. Repetir uma página não causa problema, porque o resultado é deduplicado por `id`.

Passada de diferenças, antes de cada coorte:

1. Liste o que mudou desde o início: `updated_since` igual ao instante de início, em clientes e em assinaturas.
2. Para cada assinatura da coorte, leia o estado atual: `GET https://api.iugu.com/v1/subscriptions/{id}`. Um `404` quer dizer que foi removida.
3. Compare `expires_at`, `suspended`, `price_cents` e `plan_identifier` com o arquivo. Diferença atualiza o arquivo antes da importação.
4. Registre no relatório quantos registros mudaram.

## 12. Quanto tempo leva

Conta com o limite publicado de 50 requisições por minuto e ritmo de 40 por minuto.

| Objeto | Requisições | Fórmula |
| --- | --- | --- |
| Clientes | `ceil(N / 100)` mais uma por janela de 90 dias | 100 por página |
| Planos | `ceil(N / 1000)` | 1.000 por página |
| Assinaturas | `ceil(N / 100)` mais uma por plano | 100 por página |
| Faturas em aberto | `ceil(N / 100)` por status | 100 por página |
| Releitura da coorte | uma por assinatura | `GET` por ID |

Exemplo com 8.400 clientes atualizados ao longo de 3 anos, 12 planos, 6.900 assinaturas e 1.300 faturas em aberto:

- Clientes: 84 páginas mais 13 janelas, 97 requisições.
- Planos: 1 requisição.
- Assinaturas: 69 páginas mais 12 planos, 81 requisições.
- Faturas: 13 páginas mais 2 status extras, 15 requisições.
- Total: 194 requisições. A 40 por minuto: cerca de 5 minutos.
- Releitura de uma coorte de 500 assinaturas: 500 requisições, cerca de 13 minutos.

Refaça a conta com os volumes do usuário e escreva o resultado no plano.

## 13. Relatórios para conferência

Use estas rotas para fechar totais com o financeiro do usuário. Elas não entram na importação.

| Rota | Para que serve | Fonte |
| --- | --- | --- |
| `GET https://api.iugu.com/v1/accounts/invoices` | Extrato de faturas por `year`, `month` e `status` | `https://dev.iugu.com/reference/extrato-de-faturas` |
| `GET https://api.iugu.com/v1/accounts/financial` | Extrato financeiro por `year`, `month`, `day`. Só token de produção. | `https://dev.iugu.com/reference/extrato-financeiro` |
| `GET https://api.iugu.com/v1/withdraw_conciliations` | Conciliação de saques | `https://dev.iugu.com/reference/conciliacao-de-saques` |
| `GET https://api.iugu.com/v1/financial_transaction_requests` | Recebíveis futuros que liquidam na Iugu depois da virada | `https://dev.iugu.com/reference/listar-recebiveis` |

Exportação pelo painel: as páginas de `dev.iugu.com` lidas não descrevem exportação de clientes ou assinaturas em arquivo pelo painel (P-18). Se o usuário tiver um arquivo exportado pelo painel, trate como conferência, não como fonte: a importação usa os IDs da API.

## 14. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-07: qual é o limite de requisições da Iugu em produção, e existe cabeçalho de espera no `429`?
- P-08: o que `cycled_at`, `in_trial` e `active: false` significam exatamente?
- P-18: o painel da Iugu exporta clientes e assinaturas em arquivo? Em que formato e com quais colunas?
