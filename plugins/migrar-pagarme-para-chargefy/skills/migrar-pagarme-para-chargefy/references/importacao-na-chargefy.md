# Importação da base na Chargefy

## Para que serve

Criar na Chargefy, pela API, o que foi exportado do Pagar.me: organizações filhas, clientes, produtos, preços e assinaturas. Traz o endpoint de cada objeto, os campos obrigatórios e opcionais do contrato, a origem de cada valor, o tratamento de erro por código e a conferência logo depois de criar.

## Quando ler

- Na fase 4 (sandbox), para importar uma amostra com a chave de teste.
- Na fase 5 (importação da base), antes de escrever ou rodar o script.
- Quando um lote parar no meio, devolver `429` ou criar registro repetido.

## Resumo

- Não existe endpoint de importação em lote. Cada objeto é criado com uma chamada `POST` comum.
- Assinatura existente entra por `POST /v1/subscriptions` com `backdate_start_date` e `proration_behavior` igual a `none`. Nada é cobrado na importação.
- Toda criação leva `Idempotency-Key` no formato `mig-pagarme-<objeto>-<id_na_origem>` e quatro chaves de `metadata`: `migrated_from`, `source_id`, `source_object`, `migration_batch`.
- A chave de idempotência vale 24 horas. Depois disso, quem impede a duplicata é o arquivo `migracao/de-para-ids.csv`.
- O limite é de 120 escritas por minuto por chave de organização: N objetos levam pelo menos N / 120 minutos.
- A ordem é fixa: organizações filhas, clientes, produtos, preços, assinaturas. Cada passo depende do ID criado no anterior.

## Sumário

1. Regras de toda importação
2. Ordem e dependências
3. Organizações filhas (só plataformas)
4. Clientes
5. Produtos
6. Preços
7. Descontos
8. Assinaturas
9. Erros por código
10. Tempo de importação
11. Conferência do lote
12. Como desfazer
13. Pendências deste arquivo

Fatos conferidos em 2026-12-14 no contrato OpenAPI (`https://docs.chargefy.io/openapi.json`) e nas páginas `https://docs.chargefy.io/payments/import-subscriptions`, `https://docs.chargefy.io/migrate`, `https://docs.chargefy.io/api-reference/idempotency`, `https://docs.chargefy.io/api-reference/rate-limits`, `https://docs.chargefy.io/api-reference/metadata` e `https://docs.chargefy.io/api-reference/errors`.

## 1. Regras de toda importação

### Chave e ambiente

- A chave fica em `CHARGEFY_API_KEY`, ou no nome de variável que o projeto já usa. Não peça a chave na conversa e não imprima.
- Comece com chave de teste (`ch_test_*`). A importação real, com `ch_live_*`, só roda depois da confirmação explícita do usuário.
- Antes da primeira escrita, valide a chave com uma leitura:

```bash
curl -sS "https://api.chargefy.io/v1/customers?limit=1" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY"
```

Resposta `200` com lista vazia também é válida. Confira `livemode` em qualquer objeto devolvido: `false` é teste, `true` é produção. Não deduza o ambiente pelo prefixo de um ID.

- IDs de teste e de produção são distintos. O de-para de sandbox não serve para produção: use um arquivo por ambiente, `migracao/de-para-ids.sandbox.csv` no sandbox e `migracao/de-para-ids.csv` em produção.

### Idempotência

- Cabeçalho `Idempotency-Key` em todo `POST` e `DELETE`. Formato: `mig-pagarme-<objeto>-<id_na_origem>`. Exemplo: `mig-pagarme-subscription-sub_Hd5Kp9WmRs3TqY8f`.
- Limite: 255 caracteres. Acima disso, `400 idempotency_key_invalid`.
- A chave é única por organização e por ambiente, e expira 24 horas depois de a operação concluir.
- Mesma chave e mesmo corpo: a API devolve a resposta guardada, com o cabeçalho `Idempotent-Replayed: true`. Nada é criado de novo.
- Mesma chave e corpo diferente: `400 idempotency_key_reused`. Um resultado definitivo (`2xx` ou `4xx`) fica guardado. Para reenviar com o corpo corrigido dentro das 24 horas, confirme no de-para e por leitura que nada foi criado e use a chave com sufixo de revisão: `mig-pagarme-subscription-sub_Hd5Kp9WmRs3TqY8f-r2`.
- `5xx`, `409`, `425` e `429` não viram resultado final: repita com a mesma chave.
- **Depois de 24 horas, a chave não protege mais.** O que impede a duplicata ao retomar é o arquivo de de-para: o script consulta o arquivo antes de cada criação e pula o que já tem `id_chargefy`.

### Metadata de rastreio

Todo objeto importado leva estas quatro chaves, além das que vieram da origem:

| Chave | Valor | Exemplo |
| - | - | - |
| `migrated_from` | `pagarme` | `pagarme` |
| `source_id` | ID do objeto no Pagar.me, como texto | `sub_Hd5Kp9WmRs3TqY8f` |
| `source_object` | Tipo do objeto no Pagar.me | `customer`, `plan`, `plan_item`, `subscription`, `recipient` |
| `migration_batch` | Lote | `2026-12-14-coorte-1` |

Limites de `metadata`: até 50 chaves; chave de 1 a 40 caracteres; valor texto de até 500 caracteres; um nível. Violação devolve `400`. Não grave em `metadata` dado de cartão, chave de API, nem dado pessoal que tem campo próprio (CPF, CNPJ, e-mail, telefone, endereço).

A API não filtra por `metadata`. As chaves servem para conferir um objeto aberto e para auditoria. A busca de duplicata usa o de-para e os filtros `document` e `email` de `GET /v1/customers`.

### Arquivo de de-para

Caminho no repositório do cliente: `migracao/de-para-ids.csv`, fora do Git. Colunas, nesta ordem:

```csv
objeto,id_origem,id_chargefy,status,lote,importado_em,observacao
customer,cus_Lm3Qk8ZtYp2RvN7b,cus_Qm7Rt2Xv9Lp4Zk1N,criado,2026-12-14-base,2026-12-14T15:02:11-03:00,
```

| Coluna | Conteúdo |
| - | - |
| `objeto` | Objeto na Chargefy: `organization`, `customer`, `product`, `price`, `discount`, `subscription` |
| `id_origem` | ID no Pagar.me |
| `id_chargefy` | ID devolvido pela Chargefy; vazio enquanto não criado |
| `status` | `pendente`, `criado`, `reutilizado`, `erro`, `ignorado`, `desfeito` |
| `lote` | O mesmo valor de `migration_batch` |
| `importado_em` | ISO 8601 com fuso |
| `observacao` | Código de erro, motivo de `ignorado`, ou a organização filha no formato `org=org_Wd6Lf1ZkHy9GtB3q` |

Regra de escrita: grave a linha com `pendente` antes da chamada e atualize para `criado` logo depois da resposta `200`, com o `id` devolvido. Uma linha `pendente` ao retomar significa chamada sem resposta conhecida: repita com a mesma chave se passaram menos de 24 horas; senão, procure o objeto antes (seção 11).

### Ritmo e `429`

- Chave de organização: 120 leituras por minuto, 120 escritas por minuto, 40 chamadas a cada 10 segundos e 12 leituras idênticas por minuto. Chave de plataforma: 1.800, 720 e 450, com as mesmas 12 leituras idênticas.
- A contagem é por chave e é aproximada. Use 1 escrita a cada 600 ms (100 por minuto). Com uma leitura antes de cada escrita, são 200 chamadas por minuto, 33 a cada 10 segundos.
- Em `429`, leia o cabeçalho `Retry-After`: `10` quando a rajada acabou, `60` nas outras cotas. Espere esse tempo mais um atraso aleatório de até 2 segundos e repita com a mesma chave. A chamada recusada não criou nada.
- Rode um único processo por chave. Dois processos com a mesma chave dividem a cota.
- Não importe pelo MCP: ele faz 30 escritas por minuto por conexão e não tem envio em lote. Use o MCP para consultar e conferir.

### Simulação

O script aceita `--dry-run`. Nesse modo ele lê a exportação e o de-para, valida cada registro (campos obrigatórios, datas, limites de `metadata`) e imprime o que criaria, sem nenhuma escrita. Rode a simulação antes de cada lote e leve o resumo ao usuário.

## 2. Ordem e dependências

| Passo | Objeto | Depende de | Por quê |
| - | - | - | - |
| 1 | Organizações filhas | Chave de plataforma | Só para plataformas. Todo o resto é criado dentro de uma organização, com o cabeçalho `Organization` |
| 2 | Clientes | Organização | `POST /v1/subscriptions` exige `customer` com um `cus_*` existente |
| 3 | Produtos | Organização | `POST /v1/prices` exige `product_id` |
| 4 | Preços | Produtos | O item da assinatura exige um `price` recorrente e ativo |
| 5 | Descontos | Organização | Só se alguma assinatura tem desconto ativo: `subscription.discount` recebe um `disc_*` |
| 6 | Assinaturas | Clientes, preços e descontos | Usa os IDs dos passos anteriores, lidos do de-para |

Clientes, produtos e preços podem ser importados inteiros antes da primeira coorte: não cobram nada e não mudam a experiência do cliente. Assinaturas entram por coorte.

## 3. Organizações filhas (só plataformas)

**Endpoint:** `POST /v1/organizations`, com chave de plataforma de escopo `platform_admin` e sem o cabeçalho `Organization`.

| Campo | Obrigatório | Origem do valor |
| - | - | - |
| `name` | Sim | `recipient.name` |
| `document` | Sim | `recipient.document`; CPF com 11 dígitos ou CNPJ com 14, conferido pelo dígito verificador |
| `document_type` | Não | Inferido pelo número de dígitos; se enviado, `cpf` ou `cnpj` |
| `email` | Não | `recipient.email` |
| `metadata` | Não | Chaves de rastreio, com `source_object` igual a `recipient` |
| `fee_plan` | Não | `plan_*` do plano de taxas; só com chave de produção. Com chave de teste devolve `400 livemode_mismatch` |
| `billing_address`, `billing_name`, `branding_settings`, `website`, `support_label`, `support_url`, `terms_text`, `terms_url`, `socials`, `avatar_url`, `billing_additional_info` | Não | Dados que o usuário fornecer; não vêm do Pagar.me |

**Idempotência:** `Idempotency-Key: mig-pagarme-organization-rp_Ek3Vq7ZnHs5TdC9x`. Além disso, o documento funciona como chave dentro da plataforma e do ambiente: repetir a criação com o mesmo CPF ou CNPJ devolve a organização existente.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/organizations" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-pagarme-organization-rp_Ek3Vq7ZnHs5TdC9x" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Vendedor Exemplo 01",
    "document": "00000000000000",
    "email": "vendedor01@example.com",
    "metadata": {
      "migrated_from": "pagarme",
      "source_id": "rp_Ek3Vq7ZnHs5TdC9x",
      "source_object": "recipient",
      "migration_batch": "2026-12-14-base"
    }
  }'
```

`00000000000000` é o CNPJ de teste que o sandbox aprova. `11111111111111` simula pedido de correção e `22222222222222`, recusa definitiva.

**Conferência logo depois:** a resposta traz `id` com prefixo `org_` e `activation_status`. Criar não ativa. A organização só recebe pagamentos com `activation_status` igual a `active`.

**Ativação:** não é importada. Cada organização passa pelo cadastro financeiro da Chargefy, por um destes caminhos:

- sessão hospedada: `POST /v1/activation-sessions` com `organization` e `return_url`; o responsável preenche na página da Chargefy;
- por API: grave os dados com `POST /v1/organizations/{id}` e envie com `POST /v1/organizations/{id}/submit` quando `requirements.missing` estiver vazio.

O resultado chega pelo evento `organization.updated`. Consulte o estado com `GET /v1/organizations/{id}`. Dados bancários e documentos do recebedor não são copiados do Pagar.me por esta skill: o responsável da organização declara na ativação.

Nos passos seguintes, toda chamada dessa organização leva o cabeçalho `Organization: org_Wd6Lf1ZkHy9GtB3q`, com a chave de plataforma.

## 4. Clientes

**Endpoint:** `POST /v1/customers`.

| Campo | Obrigatório | Origem do valor |
| - | - | - |
| `email` | Sim | `customer.email`. Gravado em minúsculas. Não é único |
| `name` | Não | `customer.name` |
| `document` | Não | `customer.document`, só quando `document_type` é `CPF` ou `CNPJ`. Único por organização |
| `document_type` | Não | `cpf` ou `cnpj`, em minúsculas |
| `phone` | Não | `+` seguido de `country_code`, `area_code` e `number` de `phones.mobile_phone`. Ex.: `+5511999990000` |
| `billing_address` | Não | Objeto com `line1`, `line2`, `city`, `state`, `postal_code`, `country`, montado a partir de `customer.address`. A descrição da operação também aceita `street`, `number`, `complement` e `neighborhood`, que o schema não lista (P-29). Com `country` `BR`: `state` é a sigla da UF e `postal_code` tem 8 dígitos |
| `billing_name` | Não | Razão social, quando difere de `name` |
| `trade_name` | Não | Nome fantasia, para cliente com CNPJ |
| `metadata` | Não | `customer.metadata` que cabe nos limites, mais as chaves de rastreio |

**Antes de criar:**

1. Procure `id_origem` no de-para. Se já tem `id_chargefy`, pule.
2. Se o cliente tem documento, consulte `GET /v1/customers` com o filtro `document`. Lista vazia: siga para a criação. Cliente encontrado: grave o `id` no de-para com `status` `reutilizado` e não crie.
3. Cliente sem e-mail: grave `ignorado` com a observação `sem email` e leve a lista ao usuário.

**Idempotência:** `Idempotency-Key: mig-pagarme-customer-cus_Lm3Qk8ZtYp2RvN7b`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customers" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-pagarme-customer-cus_Lm3Qk8ZtYp2RvN7b" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "cliente01@example.com",
    "name": "Cliente Exemplo 01",
    "document": "52998224725",
    "document_type": "cpf",
    "phone": "+5511999990000",
    "billing_address": {
      "line1": "Av. General Justo, 375",
      "line2": "8º andar",
      "street": "Av. General Justo",
      "number": "375",
      "complement": "8º andar",
      "neighborhood": "Centro",
      "city": "Rio de Janeiro",
      "state": "RJ",
      "postal_code": "20021130",
      "country": "BR"
    },
    "metadata": {
      "migrated_from": "pagarme",
      "source_id": "cus_Lm3Qk8ZtYp2RvN7b",
      "source_object": "customer",
      "migration_batch": "2026-12-14-base"
    }
  }'
```

**Resposta (recortada):**

```json
{
  "id": "cus_Qm7Rt2Xv9Lp4Zk1N",
  "object": "customer",
  "email": "cliente01@example.com",
  "document": "52998224725",
  "document_type": "cpf",
  "phone": "+5511999990000",
  "livemode": false,
  "metadata": { "migrated_from": "pagarme", "source_id": "cus_Lm3Qk8ZtYp2RvN7b", "source_object": "customer", "migration_batch": "2026-12-14-base" },
  "created_at": "2026-12-14T18:02:11Z"
}
```

**Erros próprios deste objeto:**

| Resposta | Significado | O que fazer |
| - | - | - |
| `400 parameter_missing` com `param` `email` | Cliente sem e-mail | Não repita. Marque `ignorado` e peça o e-mail ao usuário |
| `400 postal_code_country_mismatch` | CEP não combina com o país informado | Reenvie sem `billing_address`, com chave de sufixo `-r2`, e liste o cliente para correção de endereço |
| `400 parameter_invalid` com `param` em `billing_address.state` | Com `country` `BR`, o estado não é uma das 27 siglas de UF | Mesma ação |
| `409 customer_document_exists` | Já existe cliente com esse CPF ou CNPJ na organização | Consulte `GET /v1/customers` com `document` e grave o cliente encontrado como `reutilizado` |

**Conferência logo depois:** `id` começa com `cus_`; `livemode` é o do ambiente esperado; `email` é o da origem em minúsculas; `document` tem só dígitos; `metadata.source_id` é o `id_origem`. Qualquer diferença: marque `erro` e pare o lote.

## 5. Produtos

**Endpoint:** `POST /v1/products`. Um plano do Pagar.me vira um produto.

| Campo | Obrigatório | Origem do valor |
| - | - | - |
| `name` | Sim | `plan.name` |
| `description` | Não | `plan.description` |
| `metadata` | Não | `plan.metadata` que cabe, mais as chaves de rastreio, com `source_object` igual a `plan` |
| `image`, `image_url`, `is_tax_applicable`, `marketing_features`, `prices`, `default_price_index` | Não | Não vêm do Pagar.me. Não envie na importação |

**Idempotência:** `Idempotency-Key: mig-pagarme-product-plan_Vx4Hn8QeTz2LbM6c`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/products" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-pagarme-product-plan_Vx4Hn8QeTz2LbM6c" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Plano Pro Mensal",
    "metadata": {
      "migrated_from": "pagarme",
      "source_id": "plan_Vx4Hn8QeTz2LbM6c",
      "source_object": "plan",
      "migration_batch": "2026-12-14-base"
    }
  }'
```

**Conferência logo depois:** `id` começa com `prod_`; `name` igual ao da origem; `is_active` verdadeiro. Plano `inactive` ou `deleted` que precisa existir por causa de assinatura ativa: crie e desative em seguida com `POST /v1/products/{id}` e `is_active` falso, depois de criar os preços e importar as assinaturas que dependem dele.

Assinatura avulsa, sem plano: crie um produto por serviço vendido. Use como `id_origem` o ID do primeiro item de assinatura que representa esse serviço e registre a regra no plano.

## 6. Preços

**Endpoint:** `POST /v1/prices`. Um item de plano vira um preço.

| Campo | Obrigatório | Origem do valor |
| - | - | - |
| `product_id` | Sim | `prod_*` do de-para do plano |
| `currency` | Sim | `brl` |
| `unit_amount` | Sim | `plan.items.pricing_scheme.price`, inteiro em centavos, sem conversão. Ex.: `18990` (R$ 189,90) |
| `type` | Não | `recurring` (o padrão é `one_time`) |
| `recurring.interval` | Sim, quando `type` é `recurring` | `plan.interval`: `day`, `week`, `month`, `year` |
| `recurring.interval_count` | Não | `plan.interval_count`, inteiro a partir de 1; máximo `day` 1460, `week` 208, `month` 48, `year` 4 |
| `recurring.trial_period_days` | Não | `plan.trial_period_days`, quando maior que zero |
| `name` | Não | `plan.items.name` |
| `metadata` | Não | Chaves de rastreio, com `source_object` igual a `plan_item` |
| `is_active`, `set_as_default`, `tax_behavior`, `compare_at_amount` | Não | Não vêm do Pagar.me |

**Idempotência:** `Idempotency-Key: mig-pagarme-price-pi_Gc7Ys3NfKw9ReA5t`. O `pi_` aqui é o ID do item de plano no Pagar.me.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/prices" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-pagarme-price-pi_Gc7Ys3NfKw9ReA5t" \
  -H "Content-Type: application/json" \
  -d '{
    "product_id": "prod_Ht5Wn9KcQz3LxE7m",
    "currency": "brl",
    "unit_amount": 18990,
    "type": "recurring",
    "recurring": { "interval": "month", "interval_count": 1 },
    "name": "Licença Pro",
    "metadata": {
      "migrated_from": "pagarme",
      "source_id": "pi_Gc7Ys3NfKw9ReA5t",
      "source_object": "plan_item",
      "migration_batch": "2026-12-14-base"
    }
  }'
```

**Regras:**

- Valor, moeda e ciclo de um preço não mudam depois de criado. Preço criado com erro: crie outro, com chave de sufixo `-r2`, e desative o errado.
- O preço precisa ter a mesma moeda e o mesmo ciclo da assinatura que vai usá-lo.
- Assinatura cujo item tem valor diferente do item do plano: crie um preço para esse valor, com `id_origem` igual ao `si_*` do item, ou envie `price_data` no item da assinatura.
- `A confirmar` (P-13): valor mínimo de `unit_amount`. Até a resposta, teste no sandbox qualquer preço abaixo de `500` (R$ 5,00) antes do lote.
- `scheme_type` diferente de `unit`: não importe. Leve ao usuário (P-17).

**Conferência logo depois:** `id` começa com `price_`; `unit_amount` igual ao da origem; `recurring.interval` e `recurring.interval_count` iguais aos do plano; `product` é o `prod_*` esperado.

## 7. Descontos

Só para assinaturas com desconto ainda ativo na origem.

**Endpoint:** `POST /v1/discounts`.

| Campo | Obrigatório | Origem do valor |
| - | - | - |
| `name` | Sim | Texto que identifique a origem. Ex.: `Migrado: 10% por 3 meses` |
| `type` | Sim | `percentage` ou `fixed` |
| `percent_off_basis_points` | Sim, com `percentage` | `discounts.value` vezes 100. Ex.: `10` vira `1000` |
| `amount_off` e `currency` | Sim, com `fixed` | Centavos e `brl` |
| `duration` | Não | `forever` sem `cycles`; `repeating` com `cycles`; o padrão `once` vale só para a primeira cobrança |
| `duration_in_months` | Sim, com `repeating` | Ciclos que faltam, convertidos em meses |
| `metadata` | Não | Chaves de rastreio, com `source_object` igual a `discount` |

**Idempotência:** `Idempotency-Key: mig-pagarme-discount-<id_do_desconto_na_origem>`.

Teste no sandbox quantas cobranças o desconto cobre em uma assinatura importada antes de usar em produção: a contagem de meses em assinatura criada com `backdate_start_date` não está descrita nas páginas lidas.

## 8. Assinaturas

**Endpoint:** `POST /v1/subscriptions`. A presença de `backdate_start_date` liga o modo de importação.

### Três formas

| Estado na origem | Campos de data | Nasce como | Efeito |
| - | - | - | - |
| Ativa | `backdate_start_date` (passado) e `billing_cycle_anchor` (futuro) | `active` | Nenhuma cobrança agora; `latest_invoice` vem `null`; a primeira cobrança ocorre na âncora |
| Em trial | `backdate_start_date` (passado) e `trial_end` (futuro), sem `billing_cycle_anchor` | `trialing` | `trial_start` igual a `backdate_start_date`; a primeira cobrança ocorre no fim do trial |
| Cancelada (histórico) | `backdate_start_date` (passado) e `canceled_at` (passado), sem `billing_cycle_anchor` | `canceled` | Registro inerte: não gera cobrança, renovação nem webhook |

Em todas, `proration_behavior` é obrigatório e vale `none`. Datas incoerentes devolvem `400` e nada é criado.

### Campos

| Campo | Obrigatório | Origem do valor |
| - | - | - |
| `customer` | Sim | `cus_*` do de-para de `subscription.customer.id` |
| `items` | Sim | Um item por item ativo da assinatura: `price` com o `price_*` do de-para, `quantity` igual à da origem |
| `backdate_start_date` | Sim, na importação | `subscription.current_cycle.start_at`. No legado, `current_period_start` |
| `billing_cycle_anchor` | Sim, para ativa | `subscription.next_billing_at`. No legado, `current_period_end` |
| `trial_end` | Sim, para trial | Fim do trial. No legado, `current_period_end` de assinatura `trialing` |
| `canceled_at` | Sim, para histórico | `subscription.canceled_at` |
| `proration_behavior` | Sim, na importação | Sempre `none` |
| `default_payment_method` | Não | `pm_*` do cartão já salvo na Chargefy. Sem ele, a assinatura fica em `send_invoice` |
| `days_until_due` | Não | `subscription.boleto_due_days`, só quando a assinatura fica em `send_invoice`. Padrão `0`: vence na virada |
| `discount` | Não | `disc_*` criado na seção 7 |
| `cancel_at` | Não | Data de término combinada, quando a origem tem número fixo de cobranças |
| `cancel_at_period_end` | Não | `true` quando o cliente já pediu cancelamento para o fim do período |
| `trial_settings` | Não | `end_behavior.missing_payment_method`: `create_invoice` (padrão), `pause` ou `cancel` |
| `payment_settings` | Não | Parcelamento, só em ciclo maior que um mês e com cartão |
| `affiliates` | Não | Divisão percentual, só com afiliação ativa |
| `metadata` | Não | `subscription.metadata` que cabe, mais as chaves de rastreio |
| `collection_method` | Não | Não envie na importação. O resultado vem do cartão: sem `default_payment_method`, `send_invoice`; com ele, `charge_automatically` |
| `payment_behavior`, `add_invoice_items`, `trial_period_days` | Não | Não se aplicam à importação |

**Idempotência:** `Idempotency-Key: mig-pagarme-subscription-sub_Hd5Kp9WmRs3TqY8f`. Em `POST /v1/subscriptions`, um `5xx` não significa que nada foi criado: repetir com a mesma chave retoma a mesma operação e devolve a mesma assinatura.

### Ativa, sem cartão na Chargefy

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-pagarme-subscription-sub_Hd5Kp9WmRs3TqY8f" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_Qm7Rt2Xv9Lp4Zk1N",
    "items": [{ "price": "price_Zr4Kd8WnTc2MvH6p", "quantity": 1 }],
    "backdate_start_date": "2026-12-01T00:00:00Z",
    "billing_cycle_anchor": "2027-01-01T00:00:00Z",
    "proration_behavior": "none",
    "metadata": {
      "migrated_from": "pagarme",
      "source_id": "sub_Hd5Kp9WmRs3TqY8f",
      "source_object": "subscription",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

**Resposta (recortada):**

```json
{
  "id": "sub_Ny3Xc7LpVb9RtK5w",
  "object": "subscription",
  "status": "active",
  "collection_method": "send_invoice",
  "days_until_due": 0,
  "default_payment_method": null,
  "current_period_start": "2026-12-01T00:00:00Z",
  "current_period_end": "2027-01-01T00:00:00Z",
  "next_billing_at": "2027-01-01T00:00:00Z",
  "start_date": "2026-12-01T00:00:00Z",
  "latest_invoice": null,
  "livemode": false
}
```

### Ativa, com cartão já salvo na Chargefy

Acrescente `"default_payment_method": "pm_Fb6Qs2ZjWn8TdY4c"` ao corpo. A assinatura fica em `charge_automatically` e a Chargefy cobra o cartão na âncora.

### Em trial

Troque `billing_cycle_anchor` por `trial_end`:

```json
{
  "customer": "cus_Qm7Rt2Xv9Lp4Zk1N",
  "items": [{ "price": "price_Zr4Kd8WnTc2MvH6p" }],
  "backdate_start_date": "2026-12-10T00:00:00Z",
  "trial_end": "2026-12-24T00:00:00Z",
  "proration_behavior": "none"
}
```

A resposta traz `status` igual a `trialing`. Sem cartão, a assinatura em trial passa a `past_due` no fim do trial, até a fatura ser paga.

### Cancelada, para histórico

Troque `billing_cycle_anchor` por `canceled_at`:

```json
{
  "customer": "cus_Qm7Rt2Xv9Lp4Zk1N",
  "items": [{ "price": "price_Zr4Kd8WnTc2MvH6p" }],
  "backdate_start_date": "2026-05-02T18:00:00Z",
  "canceled_at": "2026-06-21T18:00:00Z",
  "proration_behavior": "none"
}
```

`A confirmar` (P-27): o schema da requisição no OpenAPI não lista `canceled_at` em `properties`; o guia de importação e a descrição da operação usam o campo. Um cliente tipado gerado do contrato não aceita o campo sem ajuste de tipo. Teste no sandbox antes de importar histórico.

### O que acontece depois da importação

| Situação | O que a Chargefy faz |
| - | - |
| Ativa em `send_invoice` | Emite a fatura do próximo ciclo antes da âncora, com a antecedência configurada em Configurações, Assinaturas e faturas, Assinaturas, Enviar fatura antes da renovação (de 0 a 30 dias; padrão 3). A fatura vai por e-mail ao cliente, com Pix, boleto ou cartão na página hospedada. A assinatura continua `active` |
| Ativa em `charge_automatically` | Cobra o cartão na âncora. Recusa abre a recuperação: a assinatura vai a `past_due`, a fatura segue `open` e a agenda padrão faz até 8 novas tentativas em 2 semanas |
| Fatura de `send_invoice` vence sem pagamento | A assinatura vai a `past_due` e chega `subscription.updated`. O desfecho depois disso é configuração da organização |
| Cliente salva um cartão pelo portal | Os próximos ciclos passam a ser cobrados nesse cartão. A fatura já aberta continua disponível até ser paga |
| Cancelada (histórico) | Nada |

Importe com antecedência. O guia oficial pede para não importar perto da próxima cobrança, para haver tempo de coletar o cartão antes do primeiro ciclo.

A importação dispara `subscription.created` para assinaturas ativas e em trial. Se o handler novo envia e-mail de boas-vindas ou libera acesso nesse evento, faça-o ignorar assinaturas com `metadata.migrated_from` igual a `pagarme`.

### Erros próprios deste objeto

| Resposta | Significado | O que fazer |
| - | - | - |
| `400` com `param` `backdate_start_date` | Data no futuro | A assinatura ainda não começou: vá para a coorte seguinte ao início |
| `400` com `param` `billing_cycle_anchor` | Data no passado | A exportação ficou velha: a origem já cobrou esse ciclo. Exporte a assinatura de novo |
| `400` com `param` `trial_end` | Trial já acabou | Exporte de novo e importe como ativa |
| `400` com `param` `proration_behavior` | Faltou `none` | Corrija o script |
| `400` em `items` | Preço avulso, inativo ou de outro ciclo | Confira o de-para do preço e o ciclo do plano |
| `404 resource_missing` | `cus_*` ou `price_*` não existe nesta organização e neste ambiente | De-para de outro ambiente ou de outra organização |
| `409 organization_not_activated` | A organização não pode receber pagamentos | Pare o lote e conclua a ativação |

### Conferência logo depois

Compare a resposta com a origem, campo a campo:

| Campo na resposta | Deve ser |
| - | - |
| `status` | `active`, `trialing` ou `canceled`, conforme a forma usada |
| `current_period_start` | Igual a `backdate_start_date` enviado |
| `current_period_end` e `next_billing_at` | Iguais a `billing_cycle_anchor` enviado |
| `latest_invoice` | `null` |
| `collection_method` | `send_invoice` sem cartão; `charge_automatically` com cartão |
| `customer` | O `cus_*` do de-para |
| `livemode` | O do ambiente esperado |

Qualquer diferença: marque `erro`, pare o lote e não cancele nada na origem.

## 9. Erros por código

Vale para todos os objetos. Toda resposta traz o cabeçalho `X-Request-Id`: grave-o no log do script.

| HTTP | `error.code` | Repetir? | Ação |
| - | - | - | - |
| `400` | `parameter_missing`, `parameter_invalid` | Não | Grave `erro` com `error.param` e `error.message`; corrija o dado |
| `400` | `idempotency_key_reused` | Não | Mesma chave com corpo diferente: confira o de-para e leia o objeto antes de usar chave com sufixo `-r2` |
| `400` | `idempotency_key_invalid` | Não | Chave com mais de 255 caracteres |
| `400` | `livemode_mismatch` | Não | Objeto ou campo de um ambiente usado no outro |
| `401` | `unauthorized`, `authentication_failed` | Não | Pare o lote: chave ausente ou inválida |
| `403` | `permission_denied` | Não | Pare o lote: a chave não tem escopo `write`, ou falta `platform_admin` |
| `404` | `resource_missing` | Não | ID inexistente neste ambiente ou nesta organização |
| `409` | `customer_document_exists` | Não | Consulte por `document` e reutilize |
| `409` | `idempotency_key_in_progress` | Sim | Espere 5 segundos e repita com a mesma chave |
| `409` | `organization_not_activated`, `organization_disabled` | Não | Pare o lote |
| `422` | `fee_plan_below_minimum`, `installment_plan_not_allowed` | Não | Corrija o dado |
| `429` | `rate_limit_exceeded` | Sim | Espere o `Retry-After` (`10` ou `60` segundos) mais até 2 segundos aleatórios; mesma chave |
| `500` | `internal_error` | Sim | Mesma chave; espere 2, 4, 8, 16 e 32 segundos; pare na quinta falha |
| `502` | `payment_result_unconfirmed` | Nunca | Não se espera em importação, que não cobra. Se ocorrer, consulte o recurso e aguarde o webhook |

Para ver o que foi enviado e devolvido em uma chamada que falhou, consulte `GET /v1/requests` com os filtros `status=failed`, `method=POST` e `path=/v1/subscriptions`.

## 10. Tempo de importação

Regra: em série, com chave de organização, no máximo 120 criações por minuto. N objetos levam pelo menos N / 120 minutos. No ritmo recomendado de 100 por minuto, N / 100.

| Base | Escritas | Mínimo (120 por minuto) | No ritmo recomendado (100 por minuto) |
| - | - | - | - |
| 1.840 clientes, 4 produtos, 6 preços, 1.320 assinaturas | 3.170 | 26,4 minutos | 31,7 minutos |
| 10.000 clientes e 8.000 assinaturas | 18.000 | 150 minutos (2 h 30 min) | 180 minutos (3 h) |
| 50.000 clientes e 30.000 assinaturas | 80.000 | 667 minutos (11 h 7 min) | 800 minutos (13 h 20 min) |

Cada `429` de rajada custa 10 segundos; de cota por minuto, 60 segundos. A consulta por `document` antes de cada cliente usa a cota de leitura, separada da de escrita.

Com chave de plataforma, a cota de escrita é de 720 por minuto, somada entre todas as organizações filhas que usam a mesma chave: 80.000 escritas levam pelo menos 111 minutos.

`A confirmar` (P-14): para bases acima de 50.000 objetos, pergunte ao time da Chargefy, em `https://chargefy.io/conversar`, se há aumento temporário do limite ou importação assistida.

## 11. Conferência do lote

Ao fim de cada lote, antes de qualquer ação na origem:

| Conferência | Como | Passa quando |
| - | - | - |
| Linhas do de-para | Conte por `objeto` e `status` | Zero `pendente` e zero `erro` sem decisão |
| Total de assinaturas | Pagine `GET /v1/subscriptions` com `status=active`, `created_at[gte]` igual ao início do lote e `limit=100` | Contagem igual ao número de linhas `criado` de assinatura no lote |
| Amostra | Leia `GET /v1/subscriptions/{id}` de 20 assinaturas escolhidas ao acaso, ou de todas se o lote tem menos de 20 | Datas, cliente, itens e `metadata.source_id` iguais à origem |
| Valor recorrente | Some `unit_amount` vezes `quantity` dos itens importados e compare com a soma na origem | Diferença igual a zero centavos |
| Próximas cobranças | Agrupe `next_billing_at` por dia nos dois lados | Mesma contagem por dia |
| Duplicatas | Procure `id_origem` repetido com dois `id_chargefy` no de-para | Zero |

Linha `pendente` depois de 24 horas: procure o objeto antes de recriar. Para cliente, `GET /v1/customers` com `document` ou `email`. Para assinatura, `GET /v1/subscriptions` com o filtro `customer` e compare `metadata.source_id` de cada resultado.

## 12. Como desfazer

Sempre com confirmação explícita do usuário em produção.

| Objeto | Chamada | Efeito | Cuidado |
| - | - | - | - |
| Assinatura | `DELETE /v1/subscriptions/{id}` | Cancela agora; o registro continua, com `status` `canceled` | Dispara `subscription.canceled`. O handler novo não pode cortar acesso de cliente que voltou para a origem |
| Cliente | `DELETE /v1/customers/{id}` | O cliente sai das listagens e da consulta por ID | Dispara `customer.deleted`. Desfaça antes as assinaturas dele |
| Preço | `DELETE /v1/prices/{id}` | Remove se nunca foi usado; se já foi usado, arquiva com `is_active` falso | A resposta diz qual dos dois ocorreu: `deleted` verdadeiro ou o objeto completo |
| Produto | `DELETE /v1/products/{id}` | Mesma regra do preço | Mesma leitura da resposta |
| Organização filha | Não desfaça por esta skill | Em produção, a exclusão só vale para organização nunca ativada e sem transação real | Fale com o time da Chargefy |

Depois de desfazer, atualize a linha do de-para para `desfeito`. Não apague a linha: ela impede que o próximo lote trate o objeto como novo sem decisão.

Desfazer uma assinatura só é seguro antes do cancelamento na origem. Depois dele, o caminho de volta é recriar a assinatura no Pagar.me, com o cartão que ainda está lá.

## 13. Pendências deste arquivo

Cada item está marcado `A confirmar`. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-13 (produto da Chargefy): qual é o valor mínimo de `price.unit_amount`? A descrição de `POST /v1/prices` cita inteiro `0` ou a partir de `500`; o schema traz mínimo `0`.
- P-14 (time da Chargefy): há aumento temporário do limite de escritas ou importação assistida para bases grandes? A partir de qual volume?
- P-15 (produto da Chargefy): como importar uma assinatura inadimplente? As três formas criam `active`, `trialing` ou `canceled`. Até a resposta, regularize ou cancele na origem antes de importar.
- P-27 (produto da Chargefy): `canceled_at` não aparece em `properties` no schema de `POST /v1/subscriptions`, mas o guia e a descrição da operação usam o campo. Vale o guia?
- P-28 (produto da Chargefy): na importação em trial sem cartão, enviar `collection_method` igual a `send_invoice` devolve `400`? O contrato diz que `send_invoice` não aceita trial; o guia de importação diz que a assinatura em trial sem cartão fica em `send_invoice`. Até a resposta, não envie o campo.
- P-29 (produto da Chargefy): `street`, `number`, `complement` e `neighborhood` de `billing_address` aparecem na descrição de `POST /v1/customers` e não no schema. De qual campo sai o bairro que o boleto exige? Até a resposta, envie os dois formatos e emita um boleto de teste no sandbox antes de migrar quem paga por boleto.
