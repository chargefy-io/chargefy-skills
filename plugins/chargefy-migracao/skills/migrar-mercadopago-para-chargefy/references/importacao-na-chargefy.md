# Importação na Chargefy

## Para que serve

Dizer como criar na Chargefy cada objeto que veio do Mercado Pago: endpoint exato, campos obrigatórios e opcionais, de onde sai cada valor, chave de idempotência, metadata, erros por código e conferência logo depois de criar.

## Quando ler

Na Fase 4 (sandbox), para montar o importador e testar com poucos registros. Na Fase 5 (importação), em cada lote. De novo ao retomar uma importação interrompida.

## Resumo

- A Chargefy não tem endpoint de importação em massa. Cada objeto é criado com um `POST`, um por vez.
- A ordem é: organizações filhas (só plataforma), clientes, produtos, preços, assinaturas. Cada objeto precisa do ID do anterior.
- A assinatura é importada por `POST /v1/subscriptions` com `backdate_start_date` no passado e sempre com `proration_behavior: "none"`. O período já pago na origem não é cobrado de novo.
- Toda escrita leva `Idempotency-Key` no formato `mig-mercadopago-<objeto>-<id_na_origem>`. A chave vale 24 horas. Depois disso, quem evita duplicata é o arquivo `migracao/de-para-ids.csv`.
- A chave de organização aceita 120 escritas por minuto. Importar N objetos leva pelo menos N dividido por 120 minutos.
- Histórico de pagamentos não é importado. Cartões não são importados por API.

## Sumário

1. Regras que valem para todo objeto
2. Ordem de importação
3. Organizações filhas
4. Clientes
5. Produtos
6. Preços
7. Assinaturas
8. Erros por código
9. Conferência do lote
10. Retomar uma importação interrompida
11. Cálculo do tempo
12. Pendências deste arquivo

## 1. Regras que valem para todo objeto

**Ambiente.** Tudo começa em sandbox, com chave `ch_test_*`. Escrita em produção só depois de confirmação explícita do usuário. A base é `https://api.chargefy.io/v1` nos dois ambientes; o que muda é a chave.

**Credencial.** Leia a chave da variável `CHARGEFY_API_KEY`, ou do nome que o projeto já usa. Não imprima, não grave em arquivo, não peça o valor na conversa. Crie uma chave só para a migração, com escopo `write`, em Developers → Chaves de API: o limite de requisições é contado por chave, então a migração não disputa cota com a integração que já roda.

**Validação da chave.** Antes de qualquer escrita, faça uma leitura:

```bash
curl -sS "https://api.chargefy.io/v1/customers?limit=1" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY"
```

`200` com `"object": "list"` libera a importação. `401` para tudo: a chave está errada ou revogada.

**Atualização.** A API usa `POST` para criar e para atualizar. Não existe `PUT` nem `PATCH`.

**Chave de idempotência.** Toda escrita (`POST` e `DELETE`) leva o header `Idempotency-Key` no formato:

```text
mig-<origem>-<objeto>-<id_na_origem>
mig-mercadopago-customer-470183340-Yk3mQp7RtZ2a9B
```

- `<origem>` é sempre `mercadopago`.
- `<objeto>` é o objeto criado na Chargefy: `organization`, `customer`, `product`, `price` ou `subscription`. Um plano do Mercado Pago gera um produto e um preço; com o objeto da Chargefy na chave, as duas chamadas têm chaves diferentes.
- `<id_na_origem>` é o ID do objeto no Mercado Pago.
- Segunda escrita sobre o mesmo objeto, como apontar a assinatura para o cartão novo, leva um sufixo com a operação: `mig-mercadopago-subscription-<id>-cartao`. Sem o sufixo, a chave repetida com corpo diferente devolve `400 idempotency_key_reused`.
- A chave tem até 255 caracteres e vale 24 horas depois que a operação termina.
- Repetir a chamada com a mesma chave e o mesmo corpo devolve a resposta guardada, com o header `Idempotent-Replayed: true`. Nada é criado de novo.
- Mesma chave com corpo diferente devolve `400 idempotency_key_reused`. Mesma chave com a primeira chamada ainda em andamento devolve `409 idempotency_key_in_progress`.
- Depois de 24 horas a chave não protege mais. A partir daí, a proteção contra duplicata é o arquivo de de-para: uma linha com `id_chargefy` preenchido nunca é enviada de novo.

**Metadata de rastreio.** Todo objeto importado leva estas quatro chaves em `metadata`:

| Chave | Valor | Exemplo |
| --- | --- | --- |
| `migrated_from` | Nome da origem | `mercadopago` |
| `source_id` | ID do objeto na origem | `2c9380848f1a2b3c018f1a2b3c4d5e6f` |
| `source_object` | Nome do objeto na origem | `preapproval` |
| `migration_batch` | Lote ou coorte da importação | `2026-12-14-coorte-1` |

Limites da metadata: até 50 chaves; chave com 1 a 40 caracteres entre letras sem acento, números, `_`, `-` e `.`; valor com até 500 caracteres; um nível só. Na atualização, enviar `metadata` substitui o objeto inteiro: reenvie as quatro chaves junto com qualquer chave nova.

**Arquivo de de-para.** O estado da importação fica em `migracao/de-para-ids.csv`, no repositório do cliente e fora do Git. Antes de criar o arquivo, adicione `migracao/` ao `.gitignore`. Colunas:

```csv
objeto,id_origem,id_chargefy,status,lote,importado_em,observacao
customer,470183340-Yk3mQp7RtZ2a9B,cus_Q4mT8vK2pLx9RzWn,verificado,2026-12-14-coorte-1,2026-12-14T18:02:11Z,
subscription,2c9380848f1a2b3c018f1a2b3c4d5e6f,sub_L8pX3vN6qR2tW9Ym,importado,2026-12-14-coorte-1,2026-12-14T18:40:03Z,sem cartao: collection_method send_invoice
```

Valores de `status`: `pendente` (linha gravada antes da chamada), `importado` (a Chargefy devolveu o ID), `verificado` (a conferência do lote passou), `falhou` (erro que não se resolve repetindo; o código vai em `observacao`), `ignorado` (decisão de não importar; o motivo vai em `observacao`).

Grave a linha `pendente` antes do `POST` e atualize para `importado` logo depois da resposta. Assim uma queda no meio deixa rastro do que estava em andamento. O campo `observacao` não leva vírgula, aspas nem quebra de linha: use ponto e vírgula.

**Ritmo.** A chave de organização aceita 120 escritas por minuto, 120 consultas por minuto e uma rajada de 40 chamadas em 10 segundos. A chave de plataforma aceita 720 escritas e 1.800 consultas por minuto, com rajada de 450. Importe em série, uma escrita a cada 600 ms (100 por minuto), para deixar margem. O intervalo de 600 ms é `Sugestão inicial, ajuste com o usuário`; o piso é 500 ms.

**Resposta `429`.** O corpo traz `type: "rate_limit_error"` e `code: "rate_limit_exceeded"`. Nada foi criado. Espere os segundos do header `Retry-After` (`10` quando a rajada estourou, `60` nos outros casos) e repita com a mesma `Idempotency-Key`.

**Dados pessoais.** Não escreva o corpo das requisições em log. Registre só o `id_origem`, o `id_chargefy`, o status HTTP, o `error.code` e o header `X-Request-Id`.

## 2. Ordem de importação

| Ordem | Objeto | Por que vem aqui |
| --- | --- | --- |
| 1 | Organizações filhas (só plataforma) | Todo recurso de um vendedor é criado com o header `Organization: org_...`. Sem a organização, não há onde criar clientes, produtos e assinaturas. |
| 2 | Clientes | A assinatura exige `customer` (`cus_...`). |
| 3 | Produtos | O preço exige `product_id` (`prod_...`). |
| 4 | Preços | O item da assinatura exige `price` recorrente e ativo (`price_...`). |
| 5 | Assinaturas | Depende do cliente e do preço. É a única etapa que agenda cobrança. |

Importe todos os clientes e todo o catálogo antes da primeira assinatura. As assinaturas entram por coorte, conforme o plano de virada.

## 3. Organizações filhas

Só para o perfil plataforma ou marketplace. Use a chave de plataforma. Não envie o header `Organization` nesta chamada.

**Endpoint:** `POST /v1/organizations`

| Campo | Obrigatório | De onde vem | Observação |
| --- | --- | --- | --- |
| `name` | Sim | Nome do vendedor no banco do projeto | Nome público inicial. |
| `document` | Sim | CPF ou CNPJ do vendedor no banco do projeto | Com ou sem máscara. Dígito verificador conferido. Em sandbox, use os documentos de teste da tabela abaixo. |
| `document_type` | Não | `cpf` ou `cnpj` | Omitido, é inferido pela quantidade de dígitos. |
| `email` | Não | E-mail do vendedor | |
| `metadata` | Não | Convenção desta skill | `source_id` recebe o `user_id` do vendedor no Mercado Pago; `source_object` recebe `user`. |
| `fee_plan` | Não | Decisão comercial da plataforma | Só com chave `ch_live_*`. Com chave de teste, omita: enviar o campo devolve `400 livemode_mismatch`. |

Chave de idempotência: `mig-mercadopago-organization-<user_id do vendedor>`. O `document` também funciona como chave: repetir a criação com o mesmo CPF ou CNPJ devolve a organização que já existe.

Documentos de teste da sandbox:

| Documento | Resultado da ativação |
| --- | --- |
| `00000000000` ou `00000000000000` | Aprovada: `in_review` e depois `active` |
| `11111111111` ou `11111111111111` | Correção pedida: `action_required` |
| `22222222222` ou `22222222222222` | Recusada: `rejected` |

```bash
curl -sS -X POST "https://api.chargefy.io/v1/organizations" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-organization-470183340" \
  -d '{
    "name": "Loja Exemplo",
    "document": "00000000000000",
    "email": "financeiro@loja-exemplo.example.com",
    "metadata": {
      "migrated_from": "mercadopago",
      "source_id": "470183340",
      "source_object": "user",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

Conferência logo depois de criar: `id` começa com `org_`, `document` tem só dígitos, `activation_status` é `not_submitted` e `metadata.source_id` é o `user_id` enviado.

A organização criada ainda não recebe pagamentos em produção. O cadastro financeiro é feito por sessão hospedada de ativação ou por API (`POST /v1/organizations/{id}` e depois `POST /v1/organizations/{id}/submit`), e o resultado chega em `organization.updated`. Cobrar em produção por uma organização que não está `active` devolve `409 organization_not_activated`. Para o cadastro financeiro em detalhe, use a skill oficial `chargefy-platforms`.

A comissão que a plataforma cobrava por venda (`application_fee` ou `marketplace_fee`) não tem campo por pagamento na Chargefy: a condição do vendedor vem do plano de taxas da organização (pendência P-05).

## 4. Clientes

**Endpoint:** `POST /v1/customers`. Em plataforma, acrescente o header `Organization: org_...`.

| Campo | Obrigatório | De onde vem no Mercado Pago | Transformação |
| --- | --- | --- | --- |
| `email` | Sim | `customer.email`, ou o e-mail do banco do projeto | A Chargefy grava em minúsculas. O e-mail não é único. |
| `name` | Não | `customer.first_name` e `customer.last_name` | Junte com um espaço. |
| `document` | Não | `customer.identification.number` | Com ou sem máscara. É único por organização. |
| `document_type` | Não | `customer.identification.type` | `CPF` vira `cpf`; `CNPJ` vira `cnpj`. Omitido, é inferido pelos dígitos. |
| `phone` | Não | `customer.phone.area_code` e `customer.phone.number` | Junte só os dígitos: `11` e `98765-4321` viram `11987654321`. A Chargefy grava `+5511987654321`. |
| `billing_address.postal_code` | Não | `customer.address.zip_code` | Em `BR`, 8 números. |
| `billing_address.line1` | Não | `customer.address.street_name` e `customer.address.street_number` | Junte com vírgula: `Rua Exemplo, 100`. |
| `billing_address.country` | Não | Fixo | `BR`. Envie sempre que enviar `postal_code`. |
| `metadata` | Não | Convenção desta skill | As quatro chaves de rastreio. |

Qual ID vai em `source_id` e na chave de idempotência, nesta ordem de preferência:

1. `customer.id` do Mercado Pago (`470183340-Yk3mQp7RtZ2a9B`), com `source_object: "customer"`.
2. `payer_id` da assinatura (`1054464758`), com `source_object: "payer"`, quando o projeto nunca criou `customer` na origem.
3. ID do usuário no banco do projeto, com `source_object: "internal_user"`, quando não há nenhum dos dois.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customers" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-customer-470183340-Yk3mQp7RtZ2a9B" \
  -d '{
    "email": "cliente.exemplo@example.com",
    "name": "Cliente Exemplo",
    "document": "52998224725",
    "phone": "11987654321",
    "metadata": {
      "migrated_from": "mercadopago",
      "source_id": "470183340-Yk3mQp7RtZ2a9B",
      "source_object": "customer",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

Resposta recortada:

```json
{
  "id": "cus_Q4mT8vK2pLx9RzWn",
  "object": "customer",
  "email": "cliente.exemplo@example.com",
  "name": "Cliente Exemplo",
  "document": "52998224725",
  "document_type": "cpf",
  "phone": "+5511987654321",
  "livemode": false,
  "metadata": {
    "migrated_from": "mercadopago",
    "source_id": "470183340-Yk3mQp7RtZ2a9B",
    "source_object": "customer",
    "migration_batch": "2026-12-14-coorte-1"
  }
}
```

O CPF do exemplo é o fictício da documentação de sandbox da Chargefy.

Conferência logo depois de criar: `id` começa com `cus_`, `livemode` é `false` em sandbox, `email` igual ao enviado em minúsculas, `metadata.source_id` igual ao ID da origem. Grave `id` no de-para.

Erros próprios deste objeto:

| Resposta | O que significa | O que fazer |
| --- | --- | --- |
| `409 customer_document_exists` | Já existe cliente ativo com esse CPF ou CNPJ na organização | Busque com `GET /v1/customers?document=<documento>`. Se for a mesma pessoa, use o `id` encontrado e grave no de-para com a observação `ja existia`. Não crie outro. |
| `400 parameter_invalid` com `param: "document"` | Dígito verificador inválido | Crie o cliente sem `document`, grave a observação `documento invalido na origem` e avise o usuário. |
| `400 postal_code_country_mismatch` | CEP não combina com o país | Envie `country: "BR"` com CEP de 8 números, ou retire `billing_address`. |
| `400 parameter_invalid` com `param: "billing_address.state"` | UF inválida | Retire `state` ou corrija para a sigla da UF. |

Clientes com o mesmo e-mail: a Chargefy aceita. Não junte dois clientes da origem em um só sem perguntar ao usuário.

## 5. Produtos

**Endpoint:** `POST /v1/products`. Em plataforma, com o header `Organization`.

| Campo | Obrigatório | De onde vem no Mercado Pago | Transformação |
| --- | --- | --- | --- |
| `name` | Sim | `preapproval_plan.reason`, ou `preapproval.reason` em assinatura sem plano | Texto como está. |
| `description` | Não | Catálogo do projeto | |
| `metadata` | Não | Convenção desta skill | `source_object` recebe `preapproval_plan`. |

Chave de idempotência: `mig-mercadopago-product-<id do plano>`.

Assinatura sem plano associado: não há ID de plano. Agrupe as assinaturas por valor, `frequency` e `frequency_type`. Para cada grupo, use como ID de origem o texto `semplano-<valor em centavos>-<frequency>-<frequency_type>`, por exemplo `semplano-4990-1-months`, com `source_object: "preapproval.auto_recurring"`. Confirme os grupos com o usuário antes de criar: é ele quem sabe se dois grupos são o mesmo produto.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/products" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-product-2c9380848e5d6c7b018e5d6c7b8a9f01" \
  -d '{
    "name": "Plano Mensal",
    "metadata": {
      "migrated_from": "mercadopago",
      "source_id": "2c9380848e5d6c7b018e5d6c7b8a9f01",
      "source_object": "preapproval_plan",
      "migration_batch": "2026-12-14-catalogo"
    }
  }'
```

Conferência logo depois de criar: `id` começa com `prod_`, `name` igual ao enviado, `is_active` é `true`.

## 6. Preços

**Endpoint:** `POST /v1/prices`. Em plataforma, com o header `Organization`.

| Campo | Obrigatório | De onde vem no Mercado Pago | Transformação |
| --- | --- | --- | --- |
| `product_id` | Sim | De-para: linha `product` do mesmo plano | `prod_...` |
| `currency` | Sim | `auto_recurring.currency_id` | `BRL` vira `brl`. Outra moeda devolve `400 unsupported_currency`. |
| `unit_amount` | Sim | `auto_recurring.transaction_amount` | Reais com decimais viram centavos inteiros: `49.9` vira `4990`. Converta com arredondamento, nunca com truncamento. |
| `type` | Sim para assinatura | Fixo | `recurring`. O padrão da API é `one_time`. |
| `recurring.interval` | Sim com `type: "recurring"` | `auto_recurring.frequency_type` | `months` vira `month`; `days` vira `day`. |
| `recurring.interval_count` | Não | `auto_recurring.frequency` | Número inteiro. Padrão `1`. Máximo `48` em `month` e `1460` em `day`. |
| `name` | Não | Rótulo interno | Por exemplo `Mensal`. |
| `metadata` | Não | Convenção desta skill | As quatro chaves de rastreio. |

Chave de idempotência: `mig-mercadopago-price-<id do plano>`.

Não envie `recurring.trial_period_days` em preço de migração: o teste grátis de cada assinatura importada vem da data real, em `trial_end`.

Valor, moeda, tipo e recorrência do preço não mudam depois da criação. Preço errado se corrige criando outro e desativando o antigo com `POST /v1/prices/{id}` e `is_active: false`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/prices" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-price-2c9380848e5d6c7b018e5d6c7b8a9f01" \
  -d '{
    "product_id": "prod_H7nB3xW5cY8dKf2M",
    "currency": "brl",
    "unit_amount": 4990,
    "type": "recurring",
    "recurring": { "interval": "month", "interval_count": 1 },
    "name": "Mensal",
    "metadata": {
      "migrated_from": "mercadopago",
      "source_id": "2c9380848e5d6c7b018e5d6c7b8a9f01",
      "source_object": "preapproval_plan",
      "migration_batch": "2026-12-14-catalogo"
    }
  }'
```

Conferência logo depois de criar: `id` começa com `price_`, `unit_amount` igual ao valor da origem multiplicado por 100, `recurring.interval` e `recurring.interval_count` iguais aos da origem, `product` igual ao `prod_...` enviado.

Assinaturas do mesmo plano com valores diferentes (o valor foi alterado em uma assinatura): crie um preço por valor, no mesmo produto, com o ID de origem `<id do plano>-<valor em centavos>`.

O texto do contrato diverge sobre o menor valor positivo aceito em `unit_amount` (pendência P-11). Preço abaixo de R$ 5,00: teste em sandbox antes do lote.

## 7. Assinaturas

**Endpoint:** `POST /v1/subscriptions`. Em plataforma, com o header `Organization`.

A importação é acionada por `backdate_start_date` no passado, sempre com `proration_behavior: "none"`. São três formas:

| Estado na origem | Campo de data enviado | Como nasce na Chargefy |
| --- | --- | --- |
| Ativa | `billing_cycle_anchor` no futuro (próxima cobrança) | `active` |
| Em teste grátis | `trial_end` no futuro (fim do teste) | `trialing` |
| Cancelada, só como histórico | `canceled_at` no passado | `canceled`, sem cobrança, sem renovação e sem webhook |

Datas incoerentes devolvem `400` e nada é criado. A assinatura importada como ativa volta com `latest_invoice: null`: nenhuma cobrança foi feita.

O que fazer com cada `status` do Mercado Pago:

| `preapproval.status` | Ação |
| --- | --- |
| `authorized`, já cobrada | Importar como ativa. |
| `authorized`, com `auto_recurring.free_trial` e `summarized.charged_quantity` igual a `0` | Importar como teste grátis. |
| `pending` | Não importar. O cliente não concluiu a assinatura na origem. Grave `ignorado` e ofereça um checkout novo na Chargefy. |
| `paused` | Não importar em lote. Decida caso a caso com o usuário (pendência P-08). O caminho sem pendência é manter na origem e importar quando o cliente reativar. |
| `cancelled` | Não importar por padrão. O histórico fica no sistema do cliente. Importar como histórico depende das pendências P-03 e P-09. |

Campos da importação de assinatura ativa:

| Campo | Obrigatório | De onde vem no Mercado Pago | Transformação |
| --- | --- | --- | --- |
| `customer` | Sim | De-para: linha `customer` do assinante | `cus_...` |
| `items[].price` | Sim | De-para: linha `price` do plano | `price_...`, recorrente e ativo. Enviar só o produto não funciona. |
| `items[].quantity` | Não | Fixo | `1`. O Mercado Pago não tem quantidade na assinatura. |
| `backdate_start_date` | Sim na importação | `next_payment_date` menos um ciclo | Regra desta skill: subtraia `frequency` unidades de `frequency_type`. Se o resultado for anterior a `date_created`, use `date_created`. Converta para UTC. Precisa estar no passado. |
| `billing_cycle_anchor` | Sim na importação de ativa | `next_payment_date` | Converta para UTC. Precisa estar no futuro. Vira `current_period_end` e `next_billing_at`. |
| `proration_behavior` | Sim na importação | Fixo | `none` |
| `default_payment_method` | Não | Cartão que o cliente já recadastrou na Chargefy | `pm_...`. Sem cartão, não envie. |
| `metadata` | Não | Convenção desta skill | `source_object` recebe `preapproval`. Guarde também `external_reference` quando o projeto usa esse campo. |

Chave de idempotência: `mig-mercadopago-subscription-<id da assinatura>`.

Conversão de data: `2027-01-10T10:00:00.000-04:00` no Mercado Pago é `2027-01-10T14:00:00Z` na Chargefy. Data sem hora devolve `400`.

Sem cartão: não envie `default_payment_method` nem `collection_method`. A assinatura fica em `send_invoice` e, no próximo ciclo, a Chargefy emite uma fatura em aberto, com link de pagamento, enviada ao e-mail do cliente. Com cartão salvo e enviado em `default_payment_method`, a assinatura fica em `charge_automatically` e a Chargefy cobra o cartão na data da âncora.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-subscription-2c9380848f1a2b3c018f1a2b3c4d5e6f" \
  -d '{
    "customer": "cus_Q4mT8vK2pLx9RzWn",
    "items": [{ "price": "price_T2kR9mV4bN7xQ5Lp" }],
    "backdate_start_date": "2026-12-10T14:00:00Z",
    "billing_cycle_anchor": "2027-01-10T14:00:00Z",
    "proration_behavior": "none",
    "metadata": {
      "migrated_from": "mercadopago",
      "source_id": "2c9380848f1a2b3c018f1a2b3c4d5e6f",
      "source_object": "preapproval",
      "migration_batch": "2026-12-14-coorte-1",
      "external_reference": "assinante-10482"
    }
  }'
```

Resposta recortada:

```json
{
  "id": "sub_L8pX3vN6qR2tW9Ym",
  "object": "subscription",
  "status": "active",
  "customer": "cus_Q4mT8vK2pLx9RzWn",
  "collection_method": "send_invoice",
  "start_date": "2026-12-10T14:00:00Z",
  "current_period_start": "2026-12-10T14:00:00Z",
  "current_period_end": "2027-01-10T14:00:00Z",
  "next_billing_at": "2027-01-10T14:00:00Z",
  "latest_invoice": null,
  "livemode": false
}
```

Conferência logo depois de criar, na própria resposta do `POST`:

1. `id` começa com `sub_` e `status` é `active`.
2. `current_period_end` e `next_billing_at` são iguais ao `billing_cycle_anchor` enviado.
3. `current_period_start` é igual ao `backdate_start_date` enviado.
4. `latest_invoice` é `null`.
5. `collection_method` é `send_invoice` quando não houve cartão.

Se um dos cinco itens falhar, pare o lote, grave `falhou` com a divergência e avise o usuário. Não cancele nada na origem.

Teste grátis: troque `billing_cycle_anchor` por `trial_end`, com o valor de `next_payment_date`, e use `date_created` em `backdate_start_date`. A assinatura nasce `trialing`. Sem cartão, ela passa a `past_due` no fim do teste, até a fatura ser paga. O contrato descreve `billing_cycle_anchor` como obrigatório ao importar, e o guia de importação omite o campo no exemplo de teste grátis (pendência P-14): teste em sandbox antes do lote.

Antes de importar uma coorte, releia cada assinatura na origem com `GET https://api.mercadopago.com/preapproval/{id}`. Importe só se `status` ainda é `authorized`, `next_payment_date` está no futuro e não há cobrança em `recycling` em `GET https://api.mercadopago.com/authorized_payments/search?preapproval_id=<id>`. Assinatura com cobrança em nova tentativa fica para a coorte seguinte.

Distância mínima da próxima cobrança: não importe assinatura cuja `next_payment_date` está a menos de 7 dias. `Sugestão inicial, ajuste com o usuário`. O intervalo dá tempo de avisar o cliente e coletar o cartão. Na assinatura sem cartão, a fatura do próximo ciclo sai antes da âncora, com a antecedência configurada em Configurações → Assinaturas e faturas → Assinaturas → Enviar fatura antes da renovação (3 dias por padrão; de 0 a 30).

A importação não desliga a cobrança na origem. Cancelar ou pausar a assinatura no Mercado Pago é um passo separado do plano de virada, feito depois da conferência e com confirmação do usuário.

## 8. Erros por código

O corpo de erro tem o formato `{ "error": { "code", "message", "param", "type", "doc_url", "request_log_url" } }`. Decida pelo `code`, não pela mensagem.

| Resposta | Causa | O que o importador faz |
| --- | --- | --- |
| `400 parameter_missing` | Faltou campo obrigatório; `param` diz qual | Corrige o mapeamento. Não repete sem corrigir. Grava `falhou`. |
| `400 parameter_invalid` | Valor inválido; `param` diz qual | Corrige o valor. Grava `falhou` com o `param`. |
| `400 idempotency_key_reused` | Mesma chave com corpo diferente | Não troca a chave para forçar. Compara o corpo atual com o da primeira chamada e descobre o que mudou. |
| `400 idempotency_key_invalid` | Chave com mais de 255 caracteres | Encurta o ID de origem na chave e registra a regra usada. |
| `400 livemode_mismatch` | Recurso ou campo de um ambiente usado no outro | Confere se a chave e os IDs do de-para são do mesmo ambiente. |
| `400 unsupported_currency` | Moeda diferente de `brl` | Grava `ignorado`. A Chargefy só processa `brl`. |
| `401 unauthorized` ou `401 authentication_failed` | Chave ausente, inválida ou revogada | Para o lote. Pede ao usuário que confira a variável de ambiente. |
| `403 permission_denied` | Chave sem escopo `write`, ou organização filha fora do alcance | Para o lote. |
| `404 resource_missing` | ID de outro ambiente, ou objeto do de-para apagado | Confere a linha do de-para que forneceu o ID. |
| `409 customer_document_exists` | CPF ou CNPJ já cadastrado | Reutiliza o cliente existente (seção 4). |
| `409 idempotency_key_in_progress` | A primeira chamada com a chave ainda está rodando | Espera 5 segundos e repete com a mesma chave. |
| `409 organization_not_activated` | Organização sem cadastro financeiro aprovado, em produção | Para o lote. Conclui a ativação antes. |
| `429 rate_limit_exceeded` | Cota da chave estourou | Espera `Retry-After` segundos e repete com a mesma chave. |
| `500 internal_error` | Falha temporária | Repete com a mesma chave depois de 2, 4 e 8 segundos. Se a quarta tentativa falhar, grava `falhou` com o `X-Request-Id`. |
| `502 payment_result_unconfirmed` | Uma tentativa de cobrança ficou sem resposta final | Não repete a escrita. Consulta o recurso. Não é esperado na importação, que não cobra. |

Timeout de rede sem resposta: repita com a mesma `Idempotency-Key`. Dentro de 24 horas a repetição devolve o mesmo objeto.

## 9. Conferência do lote

Não confira com um `GET` por objeto logo depois de cada `POST`: uma escrita mais uma leitura a cada 500 ms estoura a rajada de 40 chamadas em 10 segundos. Use a resposta do `POST` na hora e, no fim do lote, listagens paginadas.

```bash
curl -sS -G "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  --data-urlencode "status=active" \
  --data-urlencode "created_at[gte]=2026-12-14T00:00:00Z" \
  --data-urlencode "limit=100"
```

A resposta é `{ "object": "list", "data": [...], "has_more": true, "url": "/v1/subscriptions" }`. Para a página seguinte, envie o `id` do último item em `starting_after`. Pare quando `has_more` for `false`. Não existe parâmetro `page`.

Para cada item listado, localize a linha do de-para por `metadata.source_id` e compare:

| O que comparar | Origem | Chargefy |
| --- | --- | --- |
| Quantidade | Linhas do lote no de-para | Itens listados com o mesmo `metadata.migration_batch` |
| Valor | `auto_recurring.transaction_amount` vezes 100, arredondado | `items.data[].unit_amount` |
| Preço | Linha `price` do plano no de-para | `items.data[].price` |
| Próxima cobrança | `next_payment_date` em UTC | `next_billing_at` |
| Cliente | E-mail do assinante | `customer` do de-para |
| Cobrança indevida | Não se aplica | `latest_invoice` igual a `null` |

Quando tudo confere, atualize as linhas para `verificado` e registre os números da conferência no plano. Clientes se conferem com `GET /v1/customers?limit=100`; preços, com `GET /v1/prices?product_id=<prod_id>`.

## 10. Retomar uma importação interrompida

O plano e o de-para são o estado. Para retomar:

1. Leia `migracao/de-para-ids.csv`.
2. Linhas `importado` e `verificado`: não envie de novo.
3. Linhas `pendente` gravadas há menos de 24 horas: repita o `POST` com a mesma `Idempotency-Key`. A Chargefy devolve o objeto já criado ou cria agora.
4. Linhas `pendente` gravadas há mais de 24 horas: a chave não protege mais. Antes de repetir, procure o objeto na Chargefy e compare `metadata.source_id`:
   - cliente: `GET /v1/customers?email=<e-mail>`;
   - produto: `GET /v1/products?limit=100`;
   - preço: `GET /v1/prices?product_id=<prod_id>`;
   - assinatura: `GET /v1/subscriptions?customer=<cus_id>&status=all`;
   - organização: repita `POST /v1/organizations` com o mesmo `document`, que devolve a existente.
   Se achou, grave o `id` e marque `importado`. Se não achou, envie o `POST`.
5. Linhas `falhou`: leia `observacao`, corrija a causa, troque o status para `pendente` e só então repita.
6. Objetos da origem sem linha no de-para: grave `pendente` e siga o fluxo normal.

Reimportação depois de cancelar uma importação errada: a chave original já está ligada ao objeto cancelado. Use a mesma chave com o sufixo `-r2` (depois `-r3`), um lote novo em `migration_batch`, e registre na `observacao` o ID do objeto cancelado. Nunca reimporte sem antes cancelar o objeto errado com `DELETE /v1/subscriptions/{id}`: duas assinaturas ativas para o mesmo cliente cobram duas vezes.

## 11. Cálculo do tempo

Com chave de organização, o teto é 120 escritas por minuto. N objetos levam pelo menos N dividido por 120 minutos.

Exemplo com 3.200 clientes, 4 produtos, 4 preços e 2.150 assinaturas:

```text
escritas       = 3.200 + 4 + 4 + 2.150 = 5.358
tempo mínimo   = 5.358 / 120 = 44,65 minutos (arredonde para 45)
a 600 ms cada  = 5.358 x 0,6 s = 3.215 s = 53 minutos e 35 segundos
```

Refaça a conta com os volumes do inventário e grave o resultado no plano. Com chave de plataforma, o teto é 720 escritas por minuto somando todas as organizações filhas: o mesmo volume leva pelo menos 5.358 / 720 = 7,44 minutos.

O tempo da importação não é o prazo da migração. As assinaturas entram por coorte, em dias diferentes, conforme o plano de virada.

## Pendências deste arquivo

- P-03: `canceled_at` na criação de assinatura. O guia de importação usa o campo; o contrato OpenAPI não o lista no corpo de `POST /v1/subscriptions`.
- P-08: importação de assinatura `paused`.
- P-11: menor valor positivo aceito em `price.unit_amount`.
- P-14: `billing_cycle_anchor` na importação de assinatura em teste grátis.
