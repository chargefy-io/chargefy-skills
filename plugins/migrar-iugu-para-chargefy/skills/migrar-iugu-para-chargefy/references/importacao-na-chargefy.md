# Importação na Chargefy

**Para que serve:** dizer, objeto por objeto, qual chamada da Chargefy cria cada registro, de onde vem cada valor, como repetir sem duplicar e como conferir logo depois de criar.

**Quando ler:** na fase 5 (exportação e importação da base), antes de escrever o script de importação e antes de cada coorte.

**Resumo:**

- Não existe endpoint de importação em lote. A importação é um laço de chamadas `POST`, uma por registro.
- Ordem fixa: organizações filhas (só plataforma), clientes, produtos, preços, assinaturas. Cada passo depende do ID criado no anterior.
- Assinatura importada é um `POST /v1/subscriptions` comum com `backdate_start_date` e `proration_behavior: "none"`. Nada é cobrado na importação.
- A chave de idempotência (`Idempotency-Key`) vale 24 horas. Depois disso ela não protege mais: o que impede duplicar na retomada é o arquivo `migracao/de-para-ids.csv`.
- Chave de organização: 120 escritas por minuto. `N` registros levam no mínimo `N / 120` minutos.
- Histórico de faturas, pagamentos e reembolsos não é importado. Cartões não são copiados.

## Sumário

1. Regras que valem para todos os objetos
2. Ordem e dependências
3. Organizações filhas (só plataforma)
4. Clientes
5. Produtos
6. Preços
7. Assinaturas
8. Erros e o que fazer com cada um
9. Quanto tempo leva
10. Retomada
11. Conferência final da coorte
12. Pendências deste arquivo

## 1. Regras que valem para todos os objetos

### 1.1 Chave e ambiente

- Leia a chave de `CHARGEFY_API_KEY`, ou do nome que o projeto já usa. Não peça a chave na conversa e não imprima o valor.
- A URL é a mesma em teste e em produção. Quem decide é a chave: `ch_test_...` ou `ch_live_...`. Confira o prefixo antes de cada lote e pare se for `ch_live_` sem confirmação explícita do usuário.
- Valide a chave com uma leitura antes de qualquer escrita:

```bash
curl -sS "https://api.chargefy.io/v1/customers?limit=1" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY"
```

Lista vazia com `200` é válida. `401`: chave ausente, revogada ou expirada. `403`: escopo ou organização. Com chave de teste, os objetos vêm com `livemode: false`.

- Plataforma: envie também o cabeçalho `Organization: org_...` em toda chamada que cria ou lê dados de uma organização filha. O cabeçalho não é aceito em `POST /v1/organizations` nem em `GET /v1/fee-plans`.

### 1.2 Chave de idempotência

Formato único: `mig-<origem>-<objeto>-<id>`, com o ID do registro na origem.

| Objeto | Exemplo de `Idempotency-Key` |
| --- | --- |
| Organização | `mig-iugu-organization-70CA234077134ED0BF2E0E46B0EDC36F` |
| Cliente | `mig-iugu-customer-6A7BE09792BA40CFB13AA504367E5E12` |
| Produto | `mig-iugu-product-CA1D0620A8434B2CABFF951A72EA70D6` |
| Preço | `mig-iugu-price-CA1D0620A8434B2CABFF951A72EA70D6-9900` |
| Assinatura | `mig-iugu-subscription-282BF13F9DBF4D3D8C5D344FEA370F78` |

Regras do cabeçalho na Chargefy:

- Vale em `POST` e `DELETE`. Até 255 caracteres. Única por organização e por ambiente.
- Mesma chave e mesmo corpo: a API devolve a resposta guardada, com o cabeçalho `Idempotent-Replayed: true`.
- Mesma chave e corpo diferente: `400 idempotency_key_reused`.
- Requisição anterior ainda rodando: `409 idempotency_key_in_progress`.
- A chave expira 24 horas depois de a operação concluir. **Depois de 24 horas, repetir a mesma chave cria um registro novo.** Por isso o script consulta o de-para antes de cada `POST` e pula o que já tem `id_chargefy`.
- Um resultado `2xx` ou `4xx` fica guardado. Depois de um `400` de validação, reenviar o corpo corrigido com a mesma chave devolve `400 idempotency_key_reused`. Para reenviar antes de 24 horas, acrescente um sufixo de revisão (`mig-iugu-customer-6A7BE09792BA40CFB13AA504367E5E12-r2`) e anote o sufixo em `observacao`.
- `5xx`, `409` e `429` não ficam guardados: repita com a mesma chave.

### 1.3 Metadata de rastreio

Todo objeto importado leva estas quatro chaves em `metadata`:

| Chave | Valor | Exemplo |
| --- | --- | --- |
| `migrated_from` | Sempre `iugu` | `iugu` |
| `source_id` | ID do registro na Iugu | `6A7BE09792BA40CFB13AA504367E5E12` |
| `source_object` | Tipo do registro na Iugu: `account`, `customer`, `plan` ou `subscription` | `customer` |
| `migration_batch` | Nome do lote, com data e coorte | `2026-12-14-coorte-1` |

Limites de `metadata`: até 50 chaves, chave de 1 a 40 caracteres (letras sem acento, números, `_`, `-`, `.`), valor texto de até 500 caracteres, um nível só. Número vai como texto: `"14"`, não `14`. Acima do limite a API devolve `400` com `code: "invalid_request"` e nada é gravado.

Atualizar `metadata` troca o objeto inteiro, não mescla. Para acrescentar uma chave depois, leia o objeto, junte as chaves e envie todas.

Não guarde regra de negócio em `metadata`. Ele serve para ligar registros, não para decidir comportamento.

### 1.4 Arquivo de de-para

O estado da importação é `migracao/de-para-ids.csv`, no repositório do cliente e fora do Git. Antes de criar o arquivo, garanta a linha `migracao/` no `.gitignore`.

```csv
objeto,id_origem,id_chargefy,status,lote,importado_em,observacao
customer,6A7BE09792BA40CFB13AA504367E5E12,cus_QiCDEd21hLKBQKpM,verificado,2026-12-14-coorte-1,2026-12-14T15:02:11Z,
product,CA1D0620A8434B2CABFF951A72EA70D6,prod_MR4Wsq1PN633CAEv,verificado,2026-12-14-coorte-1,2026-12-14T15:10:40Z,plan_identifier=master_plan
price,CA1D0620A8434B2CABFF951A72EA70D6-9900,price_rb78CHEQPo13Gahd,verificado,2026-12-14-coorte-1,2026-12-14T15:10:41Z,
subscription,282BF13F9DBF4D3D8C5D344FEA370F78,sub_SjGBCQXo6DDSQ97Z,importado,2026-12-14-coorte-1,2026-12-14T15:40:03Z,send_invoice sem cartao
```

| Coluna | Conteúdo |
| --- | --- |
| `objeto` | `organization`, `customer`, `product`, `price` ou `subscription` |
| `id_origem` | ID na Iugu. No preço: ID do plano, hífen, valor em centavos. |
| `id_chargefy` | ID devolvido pela Chargefy. Vazio enquanto não importado. |
| `status` | `pendente`, `importado`, `verificado`, `erro` ou `ignorado` |
| `lote` | O mesmo valor de `migration_batch` |
| `importado_em` | Instante ISO 8601 em UTC |
| `observacao` | Motivo do erro, `X-Request-Id`, decisão tomada. Com mais de uma conta Iugu: `conta=<account_id>`. |

Grave a linha logo depois de cada resposta `200`, antes da chamada seguinte. Um script que acumula em memória e grava no fim perde o estado numa queda.

### 1.5 Simulação primeiro

O script nasce em modo de simulação (`--dry-run`), que é o padrão: lê a exportação, monta os corpos, valida formatos e mostra quantos `POST` faria, sem chamar a API. O modo real exige a opção `--executar`. Rode na ordem: simulação, ambiente de teste com `ch_test_...`, produção por coorte.

### 1.6 Cliente HTTP

A Chargefy não distribui SDK de servidor. Use `fetch` ou o cliente HTTP do projeto. Para ter tipos em TypeScript a partir do contrato:

```bash
npx openapi-typescript https://docs.chargefy.io/openapi.json -o src/chargefy-api.d.ts
```

Use os tipos com `openapi-fetch`. Em outra linguagem, o OpenAPI Generator lê o mesmo contrato. Atenção: o campo `canceled_at` da importação de histórico não está no corpo de `POST /v1/subscriptions` do contrato, então um cliente tipado não o aceita sem ajuste (P-02).

## 2. Ordem e dependências

| Ordem | Objeto | Depende de | Por quê |
| --- | --- | --- | --- |
| 1 | Organização filha (só plataforma) | Nada | Todo o resto é criado dentro de uma organização, pelo cabeçalho `Organization`. Registro criado na organização errada não muda de dono. |
| 2 | Cliente | Organização | A assinatura exige `customer`. |
| 3 | Produto | Organização | O preço exige `product_id`. |
| 4 | Preço | Produto | A assinatura exige `items[].price`. |
| 5 | Assinatura | Cliente e preço | Precisa do `cus_*` e do `price_*` da mesma organização e do mesmo ambiente. |

Um `cus_*` criado com chave de teste não existe em produção. O de-para de teste e o de produção são arquivos diferentes: `migracao/de-para-ids.teste.csv` e `migracao/de-para-ids.csv`.

## 3. Organizações filhas (só plataforma)

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/organizations`, com chave de plataforma de escopo `platform_admin`, sem o cabeçalho `Organization` |
| Obrigatórios | `name`, `document` |
| Opcionais usados | `document_type`, `email`, `fee_plan`, `metadata` |
| De onde vêm | `name`: nome da subconta em `GET https://api.iugu.com/v1/marketplace`. `document`: CPF ou CNPJ do cadastro da subconta, que a plataforma guarda. `fee_plan`: ID do plano de taxas escolhido com o time da Chargefy. |
| Idempotência | `document` é a chave dentro da plataforma e do ambiente: repetir o documento devolve a mesma organização. Envie também `Idempotency-Key: mig-iugu-organization-<account_id>`. |
| Conferência | `GET /v1/organizations/{id}`: confira `name`, `document`, `fee_plan` e `activation_status` |

```bash
curl -sS -X POST "https://api.chargefy.io/v1/organizations" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-iugu-organization-70CA234077134ED0BF2E0E46B0EDC36F" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Escola Exemplo",
    "document": "00000000000000",
    "metadata": {
      "migrated_from": "iugu",
      "source_id": "70CA234077134ED0BF2E0E46B0EDC36F",
      "source_object": "account",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

No sandbox, o documento decide o resultado da ativação: `00000000000000` (CNPJ) ou `00000000000` (CPF) aprova, `11111111111111` pede ação, `22222222222222` rejeita. Em produção o documento tem de ser real, com dígito verificador válido.

Criar a organização não ativa o cadastro financeiro. Clientes e assinaturas daquela organização só são importados depois de `activation_status: "active"`. Uma organização excluída não é reaproveitada: o mesmo documento cria outra, com outro `org_*`.

## 4. Clientes

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/customers` |
| Obrigatórios | `email` |
| Opcionais usados | `name`, `phone`, `document`, `billing_address` (`line1`, `line2`, `city`, `state`, `postal_code`, `country`), `metadata` |
| De onde vêm | Linha do cliente em `migracao/export/iugu/customers.ndjson` |
| Idempotência | `Idempotency-Key: mig-iugu-customer-<id>` |
| Respostas do contrato | `200`, `400`, `401`, `409`, `429` |
| Conferência | `GET /v1/customers/{id}`: compare `email` (em minúsculas), `document` (só dígitos) e `metadata.source_id` |

Transformações:

| Campo enviado | Valor |
| --- | --- |
| `email` | `email` da Iugu. A Chargefy grava em minúsculas. |
| `name` | `name` |
| `phone` | `+55` + `phone_prefix` + `phone`. Sem telefone na origem, não envie o campo. |
| `document` | `cpf_cnpj` só com dígitos. Sem documento na origem, não envie o campo. |
| `billing_address.line1` | `street` + `, ` + `number` |
| `billing_address.line2` | `complement` + `, ` + `district`, sem o que estiver vazio |
| `billing_address.city`, `.state`, `.postal_code` | `city`, `state`, `zip_code` |
| `billing_address.country` | `BR` |
| `metadata` | As quatro chaves de rastreio, `source_created_at` e as `custom_variables` com nome normalizado |

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customers" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-iugu-customer-6A7BE09792BA40CFB13AA504367E5E12" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "cliente.exemplo@example.com",
    "name": "Cliente Exemplo",
    "phone": "+5511999990000",
    "document": "52998224725",
    "billing_address": {
      "line1": "Avenida Paulista, 1000",
      "line2": "Sala 12, Bela Vista",
      "city": "São Paulo",
      "state": "SP",
      "postal_code": "01310-100",
      "country": "BR"
    },
    "metadata": {
      "migrated_from": "iugu",
      "source_id": "6A7BE09792BA40CFB13AA504367E5E12",
      "source_object": "customer",
      "migration_batch": "2026-12-14-coorte-1",
      "source_created_at": "2025-04-03T12:04:38-03:00",
      "id_interno": "U-1042"
    }
  }'
```

Casos que param o registro:

- `409 customer_document_exists`: já existe um cliente com o mesmo documento nesta organização. Busque com `GET /v1/customers?document=52998224725`. Se for o mesmo cliente (importação anterior ou duplicado na Iugu), grave no de-para o `cus_*` encontrado e siga. Se for outra pessoa, marque `erro` e pergunte ao usuário.
- E-mail vazio na Iugu: `email` é obrigatório na Chargefy. Marque `erro` e peça ao usuário o e-mail ou a decisão de não importar (`ignorado`).
- CPF ou CNPJ com dígito verificador errado: valide no script antes de enviar. Envie sem `document` só com decisão do usuário, porque boleto exige documento.

Para achar um cliente já importado sem o de-para: `GET /v1/customers?email=cliente.exemplo@example.com` (igualdade exata, sem diferenciar maiúsculas) ou `GET /v1/customers?document=52998224725`.

## 5. Produtos

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/products` |
| Obrigatórios | `name` |
| Opcionais usados | `description`, `marketing_features`, `metadata` |
| De onde vêm | Linha do plano em `migracao/export/iugu/plans.ndjson`: `name`, `features[].name` |
| Idempotência | `Idempotency-Key: mig-iugu-product-<id do plano>` |
| Conferência | `GET /v1/products/{id}`: compare `name` e `metadata.plan_identifier` |

```bash
curl -sS -X POST "https://api.chargefy.io/v1/products" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-iugu-product-CA1D0620A8434B2CABFF951A72EA70D6" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Plano Master",
    "marketing_features": [{ "name": "Acesso VIP" }],
    "metadata": {
      "migrated_from": "iugu",
      "source_id": "CA1D0620A8434B2CABFF951A72EA70D6",
      "source_object": "plan",
      "migration_batch": "2026-12-14-coorte-1",
      "plan_identifier": "master_plan"
    }
  }'
```

Importe só os planos que têm assinatura na coorte ou que seguem à venda. `marketing_features` aceita até 15 itens, com nome de até 80 caracteres.

## 6. Preços

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/prices` |
| Obrigatórios | `product_id`, `currency`, `unit_amount` |
| Opcionais usados | `type`, `recurring` (`interval`, `interval_count`), `metadata` |
| De onde vêm | `product_id`: `prod_*` do de-para. `unit_amount`: `price_cents` das assinaturas daquele plano. `recurring.interval`: `interval_type` sem o `s` final. `recurring.interval_count`: `interval`. |
| Idempotência | `Idempotency-Key: mig-iugu-price-<id do plano>-<valor em centavos>` |
| Conferência | `GET /v1/prices/{id}`: compare `unit_amount`, `recurring.interval` e `recurring.interval_count` |

Um preço por combinação de plano e valor. Agrupe as assinaturas exportadas por `plan_identifier` e `price_cents`. Cada grupo é um preço. Se um plano de R$ 99,00 tem 40 assinaturas antigas a R$ 79,00, são dois preços no mesmo produto: `9900` e `7900`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/prices" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-iugu-price-CA1D0620A8434B2CABFF951A72EA70D6-9900" \
  -H "Content-Type: application/json" \
  -d '{
    "product_id": "prod_MR4Wsq1PN633CAEv",
    "currency": "brl",
    "unit_amount": 9900,
    "type": "recurring",
    "recurring": { "interval": "month", "interval_count": 1 },
    "metadata": {
      "migrated_from": "iugu",
      "source_id": "CA1D0620A8434B2CABFF951A72EA70D6",
      "source_object": "plan",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

Limites do contrato: `interval_count` até 1.460 em `day`, 208 em `week`, 48 em `month` e 4 em `year`. `unit_amount` de `0` a `999999999`. Sem `type: "recurring"`, o preço nasce avulso e a assinatura é recusada. Os campos financeiros de um preço não mudam depois: preço errado se corrige criando outro e desativando o primeiro (`is_active: false`).

## 7. Assinaturas

### 7.1 As três formas

A importação é acionada por `backdate_start_date`. `proration_behavior` é sempre `"none"`.

| Estado na Iugu | Campos enviados | Nasce como | O que acontece depois |
| --- | --- | --- | --- |
| Ativa | `backdate_start_date` (passado), `billing_cycle_anchor` (futuro), `proration_behavior: "none"` | `active`, com `latest_invoice: null` | Na data da âncora, a Chargefy gera a primeira fatura do ciclo novo |
| Em trial | `backdate_start_date` (passado), `trial_end` (futuro), `proration_behavior: "none"` | `trialing` | No fim do trial, gera a fatura. Sem cartão, a assinatura passa para `past_due` até a fatura ser paga. |
| Histórico cancelado | `backdate_start_date` (passado), `canceled_at` (passado), `proration_behavior: "none"` | `canceled` | Nada: sem cobrança, sem renovação e sem webhook |

Datas incoerentes devolvem `400` e nada é criado: `backdate_start_date` no futuro, `billing_cycle_anchor` ou `trial_end` no passado, `canceled_at` no futuro, ou `proration_behavior` diferente de `none`.

### 7.2 Contrato

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/subscriptions` |
| Obrigatórios pelo contrato | `customer`, `items` |
| Obrigatórios na importação | `backdate_start_date`, `proration_behavior`, e um entre `billing_cycle_anchor`, `trial_end` e `canceled_at` |
| Opcionais usados | `items[].quantity`, `default_payment_method`, `cancel_at`, `discount`, `affiliates`, `metadata` |
| Idempotência | `Idempotency-Key: mig-iugu-subscription-<id>`. Um `5xx` nesta rota não quer dizer que nada foi criado: repita com a mesma chave, que retoma a mesma operação e devolve a mesma assinatura. |
| Conferência | `GET /v1/subscriptions/{id}`: compare `status`, `current_period_start`, `current_period_end`, `next_billing_at`, `collection_method` e `metadata.source_id` |

De onde vem cada valor:

| Campo enviado | Origem | Regra |
| --- | --- | --- |
| `customer` | `customer_id` da assinatura | `cus_*` do de-para. Sem linha, pare este registro. |
| `items[0].price` | `plan_identifier` e `price_cents` | `price_*` do de-para, pelo par plano e valor |
| `items[n]` | `subitems[]` com `recurrent: true` | Um item por subitem, com `price_data` (`currency`, `unit_amount`, `recurring.interval`) e `quantity` |
| `backdate_start_date` | `expires_at` menos um intervalo do plano | Instante no passado. Exemplo: `expires_at` `2026-12-20`, plano mensal, vira `2026-11-20T12:00:00Z`. |
| `billing_cycle_anchor` | `expires_at` | Instante no futuro: `2026-12-20T12:00:00Z` |
| `trial_end` | `expires_at`, quando `in_trial` é `true` | Instante no futuro. Não envie `billing_cycle_anchor` junto. |
| `canceled_at` | Data da suspensão ou do fim, guardada no banco do cliente | Instante no passado. A lista da Iugu não devolve essa data: use `updated_at` da assinatura suspensa só com aceite do usuário. |
| `proration_behavior` | Fixo | `none` |
| `default_payment_method` | `pm_*` novo do cliente, se ele já recadastrou o cartão | Com o campo, a assinatura fica `charge_automatically` |
| `days_until_due` | Decisão do usuário | Não envie na criação. Depois de importar sem cartão, defina o prazo com `POST /v1/subscriptions/{id}` e `days_until_due`. O padrão é `0`: a fatura vence na emissão. Com `charge_automatically` o campo devolve `400`. |
| `metadata` | Fixo e `custom_variables` | As quatro chaves de rastreio, `source_created_at` e `source_cycles_count` |

Sem `default_payment_method`, a assinatura importada fica em `send_invoice`: no próximo ciclo a Chargefy gera uma fatura em aberto, com a antecedência configurada na organização (de 0 a 30 dias, padrão 3), e envia ao cliente. Não envie `collection_method: "send_invoice"` numa importação em trial: o contrato recusa trial com esse valor explícito.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-iugu-subscription-282BF13F9DBF4D3D8C5D344FEA370F78" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_QiCDEd21hLKBQKpM",
    "items": [{ "price": "price_rb78CHEQPo13Gahd" }],
    "backdate_start_date": "2026-11-20T12:00:00Z",
    "billing_cycle_anchor": "2026-12-20T12:00:00Z",
    "proration_behavior": "none",
    "metadata": {
      "migrated_from": "iugu",
      "source_id": "282BF13F9DBF4D3D8C5D344FEA370F78",
      "source_object": "subscription",
      "migration_batch": "2026-12-14-coorte-1",
      "source_created_at": "2025-10-20T10:00:00-03:00",
      "source_cycles_count": "14"
    }
  }'
```

Resposta, cortada:

```json
{
  "id": "sub_SjGBCQXo6DDSQ97Z",
  "object": "subscription",
  "status": "active",
  "collection_method": "send_invoice",
  "current_period_start": "2026-11-20T12:00:00Z",
  "current_period_end": "2026-12-20T12:00:00Z",
  "next_billing_at": "2026-12-20T12:00:00Z",
  "start_date": "2026-11-20T12:00:00Z",
  "latest_invoice": null,
  "livemode": false
}
```

### 7.3 Regras de corte antes de importar

1. Releia a assinatura na Iugu logo antes (`GET https://api.iugu.com/v1/subscriptions/{id}`). Se `expires_at`, `suspended` ou `price_cents` mudou desde a exportação, use o valor novo.
2. Não importe assinatura com fatura `pending` já emitida para o ciclo que a Chargefy vai assumir. Cancele a fatura na Iugu ou deixe esse ciclo lá e importe com a data do ciclo seguinte.
3. Importe com antecedência. Sugestão inicial, ajuste com o usuário: no mínimo 7 dias antes de `billing_cycle_anchor`, para dar tempo de o cliente cadastrar o cartão. Antes disso a fatura por `send_invoice` já pode ter saído.
4. Depois de importar e conferir, desligue a cobrança daquela assinatura na Iugu no mesmo lote: `POST https://api.iugu.com/v1/subscriptions/{id}/suspend`. Uma assinatura ativa nos dois lados cobra o cliente duas vezes. A suspensão é ação em produção e exige confirmação explícita do usuário. A página da rota não diz que a suspensa para de gerar faturas: teste antes com o token de teste da Iugu e releia `recent_invoices` no dia da renovação (P-21).
5. A data da próxima cobrança não muda por update: `billing_cycle_anchor` no update só aceita `unchanged` ou `now`. Âncora errada se corrige cancelando (`DELETE /v1/subscriptions/{id}`) e importando de novo, com sufixo de revisão na chave e linha nova no de-para.

### 7.4 Depois que o cliente cadastra o cartão

Pelo portal do cliente, o cartão salvo passa a valer para os próximos ciclos da assinatura que era paga por fatura. Num fluxo próprio com setup intent, faça a troca por API:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions/sub_SjGBCQXo6DDSQ97Z" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-iugu-subscription-282BF13F9DBF4D3D8C5D344FEA370F78-cartao" \
  -H "Content-Type: application/json" \
  -d '{ "default_payment_method": "pm_3FnF2oJH3xBjRqB4", "collection_method": "charge_automatically" }'
```

A fatura que já estiver aberta continua disponível até ser paga.

## 8. Erros e o que fazer com cada um

O envelope é `{ "error": { "code", "message", "param", "type", "doc_url", "request_log_url" } }`. Toda resposta traz o cabeçalho `X-Request-Id`: grave em `observacao` quando houver erro.

| HTTP | `code` | Quando acontece | O que o script faz |
| --- | --- | --- | --- |
| `400` | `parameter_missing` | Falta campo obrigatório | Marca `erro` com `param`. Não repete o mesmo corpo. |
| `400` | `parameter_invalid` | Formato ou valor recusado, inclusive datas incoerentes de importação | Marca `erro` com `param` e `message`. Corrige a transformação e reenvia com sufixo de revisão. |
| `400` | `invalid_request` | `metadata` fora do limite, ou cabeçalho `Organization` onde não vale | Marca `erro`. Corrige o corpo. |
| `400` | `unsupported_currency` | Moeda diferente de `brl` | Marca `erro`. A Chargefy só aceita `brl`. |
| `400` | `postal_code_country_mismatch` | CEP não combina com `country` | Marca `erro`. Corrige o CEP ou envia sem endereço. |
| `400` | `idempotency_key_reused` | Mesma chave com corpo diferente em 24 horas | Não cria nada. Confere o de-para. Se o registro não existe, reenvia com sufixo de revisão. |
| `400` | `idempotency_key_invalid` | Chave com mais de 255 caracteres | Corrige a montagem da chave. |
| `401` | `unauthorized` ou `authentication_failed` | Chave ausente, revogada ou expirada | Para o lote inteiro. Não tenta a próxima linha. |
| `403` | `permission_denied` | Escopo insuficiente ou organização errada | Para o lote inteiro. |
| `404` | `resource_missing` | `cus_*` ou `price_*` não existe nesta organização ou neste ambiente | Marca `erro`. Quase sempre é de-para de outro ambiente. |
| `409` | `customer_document_exists` | Documento já cadastrado na organização | Busca o cliente por `document` e decide: reaproveitar ou perguntar ao usuário. |
| `409` | `idempotency_key_in_progress` | A requisição anterior com a mesma chave ainda roda | Espera 5 segundos e repete a mesma chave e o mesmo corpo. |
| `409` | `organization_not_activated` ou `organization_disabled` | A organização não pode cobrar | Para o lote daquela organização. |
| `429` | `rate_limit_exceeded` | Cota estourada. Nada foi processado. | Espera os segundos do cabeçalho `Retry-After` (`10` para rajada, `60` para a cota do minuto) e repete a mesma chave e o mesmo corpo. |
| `500` | `internal_error` | Falha do servidor | Repete com a mesma chave, até 5 vezes, com espera de 2, 4, 8, 16 e 32 segundos. Depois disso para o lote. |
| `502` | `payment_result_unconfirmed` | O resultado de uma cobrança não foi confirmado | Não repete a escrita. Consulta o recurso. A importação não cobra, então este erro indica chamada fora do roteiro. |

Tempo esgotado sem resposta: repita com a mesma chave. Se a primeira tentativa concluiu, a resposta guardada volta com `Idempotent-Replayed: true`.

## 9. Quanto tempo leva

Limites por chave de API:

| Cota | Chave de organização | Chave de plataforma |
| --- | --- | --- |
| Leituras (`GET` e `HEAD`) por minuto | 120 | 1.800 |
| Escritas (`POST` e `DELETE`) por minuto | 120 | 720 |
| Rajada de chamadas em 10 segundos | 40 | 450 |
| A mesma consulta repetida por minuto | 12 | 12 |

Com 120 escritas por minuto, `N` criações levam no mínimo `N / 120` minutos. A importação é serial: paralelizar não ajuda, porque a cota é por chave.

Ritmo: uma escrita e uma leitura de conferência a cada 600 milissegundos dá 100 escritas e 100 leituras por minuto, e 34 chamadas a cada 10 segundos, abaixo da rajada de 40. Sugestão inicial, ajuste com o usuário.

Exemplo com 8.400 clientes, 12 produtos, 15 preços e 6.900 assinaturas:

- Total de escritas: 8.400 + 12 + 15 + 6.900 = 15.327.
- Piso teórico: 15.327 / 120 = 127,7. No mínimo 128 minutos.
- No ritmo sugerido de 100 por minuto: 154 minutos, cerca de 2 horas e 34 minutos.
- Com chave de plataforma (720 escritas por minuto): 15.327 / 720 = 21,3. No mínimo 22 minutos, somando todas as organizações na mesma chave.

Refaça a conta com os volumes do usuário e escreva o resultado no plano. Se o MCP da Chargefy estiver ligado com a mesma chave de API, cada chamada dele também consome as cotas de escrita e de rajada. Não importe a base pelo MCP: ele aceita 30 escritas por minuto por conexão e não tem envio em lote. Use REST.

## 10. Retomada

1. Leia `migracao/de-para-ids.csv`. Monte um índice por `objeto` e `id_origem`.
2. Para cada registro da exportação: se o índice tem `id_chargefy`, pule. Se o status é `importado` e não `verificado`, faça só a leitura de conferência.
3. Para os que restam, siga a ordem da seção 2.
4. Linha com `erro`: leia `observacao`, corrija a causa e reenvie. Se a chave original foi usada há menos de 24 horas, use o sufixo de revisão.
5. Registro sem linha no de-para, mas que pode ter sido criado (queda entre a resposta e a gravação): antes do `POST`, busque na Chargefy. Cliente: `GET /v1/customers?document=` ou `GET /v1/customers?email=`. Assinatura: `GET /v1/subscriptions?customer=cus_...` e compare `metadata.source_id`. Achou: grave a linha e pule.

A regra em uma frase: a chave de idempotência cobre a repetição nas primeiras 24 horas; o de-para cobre para sempre.

## 11. Conferência final da coorte

| Conferência | Como | Critério |
| --- | --- | --- |
| Contagem de clientes | Linhas `customer` com `verificado` contra clientes da coorte na exportação | Diferença zero, descontados os `ignorado` |
| Contagem de assinaturas por status | `GET /v1/subscriptions?status=active`, depois `trialing` e `canceled`, paginando com `starting_after` | Igual à contagem da exportação por estado |
| Valor recorrente | Soma de `unit_amount` vezes `quantity` das assinaturas ativas importadas | Igual à soma de `price_cents` e subitens recorrentes na exportação, em centavos |
| Próximas cobranças | `next_billing_at` de cada assinatura contra `expires_at` | Mesmo dia civil em Brasília em 100% dos registros |
| Nada cobrado | `latest_invoice` de cada assinatura importada | `null` em 100% das importadas como ativas |
| Amostra manual | 20 assinaturas escolhidas ao acaso, abertas no Dashboard | Sugestão inicial, ajuste com o usuário |
| Cobrança desligada na origem | `GET https://api.iugu.com/v1/subscriptions/{id}` de cada assinatura da coorte | `suspended: true` em 100% |

Preencha o modelo de relatório de verificação com esses números antes de pedir o aceite da coorte.

## 12. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-02: `canceled_at` está na página de importação e na descrição de `POST /v1/subscriptions`, mas não no corpo da operação no contrato OpenAPI. O campo é aceito como documentado?
- P-08: na Iugu, qual campo traz o fim do trial, e o que `cycled_at` significa exatamente?
- P-10: `add_invoice_items` tem efeito numa assinatura importada, que não gera primeira fatura?
- P-21: na Iugu, a assinatura suspensa deixa de gerar faturas? A página da rota de suspensão não descreve o efeito.
