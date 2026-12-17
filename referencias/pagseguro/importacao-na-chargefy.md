# Importação na Chargefy

## Para que serve

Diz, objeto por objeto, como criar na Chargefy o que saiu da origem: chamada exata, campos obrigatórios e opcionais, de onde vem cada valor, chave de idempotência, metadados de rastreio, tratamento por código de erro e verificação logo depois de criar.

## Quando ler

- Na Fase 3, para calcular o tempo de importação com o volume do cliente.
- Na Fase 5, antes de escrever e ensaiar o script de importação.
- Na Fase 7, antes de importar cada coorte em produção.
- Quando uma escrita devolver erro ou quando a importação for retomada depois de parar.

## Resumo

- Não existe endpoint de importação em massa. A importação usa os endpoints normais, um registro por chamada.
- Assinatura importada é um `POST /v1/subscriptions` com `backdate_start_date` e `proration_behavior: "none"`. Nada é cobrado na importação.
- Ordem: organizações filhas (só plataforma), clientes, produtos, preços, assinaturas.
- A `Idempotency-Key` protege por 24 horas. Depois disso, quem impede duplicata numa retomada é o arquivo de de-para de IDs, não a chave.
- Com chave de organização, o teto é de 120 escritas por minuto: N objetos levam no mínimo N dividido por 120 minutos.
- Todo objeto importado leva quatro metadados: `migrated_from`, `source_id`, `source_object` e `migration_batch`.

## Sumário

1. Legenda das fontes
2. O que entra e o que não entra
3. Ordem e dependências
4. Convenções únicas
5. Regras de toda escrita
6. Tratamento por código de erro
7. Organizações filhas (só plataforma)
8. Clientes
9. Produtos
10. Preços
11. Assinaturas
12. De onde tirar as datas na origem
13. Simulação, retomada e verificação
14. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Fonte `CF-*` foi lida no contrato OpenAPI ou em página lida por inteiro. Fonte `PB-*` foi lida por resumo automático e leva `Conferir no original`.

| Código | Fonte |
| --- | --- |
| CF-OAS | Contrato `https://docs.chargefy.io/openapi.json` |
| CF-MIG | `https://docs.chargefy.io/migrate` |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| CF-IDEM | `https://docs.chargefy.io/api-reference/idempotency` |
| CF-RL | `https://docs.chargefy.io/api-reference/rate-limits` |
| CF-ERR | `https://docs.chargefy.io/api-reference/errors` |
| CF-META | `https://docs.chargefy.io/api-reference/metadata` |
| CF-SBX | `https://docs.chargefy.io/api-reference/sandbox` e `https://docs.chargefy.io/platforms/test-in-sandbox` |
| CF-ORG | `https://docs.chargefy.io/platforms/connected-organizations` |
| CF-SK | Skills oficiais em `https://docs.chargefy.io/.well-known/skills/` |
| PB-20 | `https://developer.pagbank.com.br/reference/objeto-assinatura` |
| PB-21 | `https://developer.pagbank.com.br/reference/listar-faturas-de-assinatura` |
| PB-L4 | `https://developer.pagbank.com.br/v1.0/docs/recorrencia-guia-fluxo-consulta` |

## 2. O que entra e o que não entra

| Entra | Não entra |
| --- | --- |
| Clientes | Vendas e pagamentos já processados na origem |
| Produtos e preços | Faturas antigas |
| Assinaturas ativas, em trial e canceladas | Cartões salvos e tokens |
| Organizações filhas, recriadas | Disputas, reembolsos e saldos da origem |

O guia de migração da Chargefy diz que vendas e pagamentos já processados em outro sistema não são importados. Os cartões são coletados de novo antes da primeira renovação. Fonte: CF-MIG.

## 3. Ordem e dependências

| Ordem | Objeto | Depende de | Por quê |
| --- | --- | --- | --- |
| 1 | Organizações filhas (só plataforma) | Nada | Cliente, catálogo e assinatura pertencem a uma organização. Sem o `org_*`, não há onde criar o resto |
| 2 | Clientes | Organização, em plataforma | A assinatura exige `customer` com um `cus_*` que já existe |
| 3 | Produtos | Organização, em plataforma | O preço exige `product_id` com um `prod_*` que já existe |
| 4 | Preços | Produtos | O item da assinatura exige um `price_*` recorrente e ativo |
| 5 | Assinaturas | Clientes e preços | Usa o `cus_*` e o `price_*` gravados no de-para |

Antes das assinaturas, recrie com `POST /v1/discounts` os descontos que assinaturas vivas ainda usam. Cada etapa grava o de-para antes de a próxima começar.

## 4. Convenções únicas

| Assunto | Convenção | Exemplo |
| --- | --- | --- |
| Chave de idempotência | `mig-pagseguro-<objeto>-<id_na_origem>`. Formato geral: `mig-<origem>-<objeto>-<id>` | `mig-pagseguro-customer-CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B` |
| `metadata.migrated_from` | Sempre `pagseguro` | `"migrated_from": "pagseguro"` |
| `metadata.source_id` | ID do objeto na origem | `"source_id": "SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E"` |
| `metadata.source_object` | Tipo do objeto na origem: `customer`, `order.customer`, `sender`, `plan`, `subscription`, `pre_approval`, `account` | `"source_object": "subscription"` |
| `metadata.migration_batch` | Data e nome do lote | `"migration_batch": "2026-12-14-coorte-1"` |
| Arquivo de estado | `migracao/de-para-ids.csv` no repositório do cliente, fora do Git | Colunas: `objeto,id_origem,id_chargefy,status,lote,importado_em,observacao` |
| Ensaio em sandbox | Mesmo formato, em `migracao/sandbox/de-para-ids.csv` | IDs de teste não existem em produção e não se misturam |
| Variáveis de ambiente | `CHARGEFY_API_KEY` e `CHARGEFY_WEBHOOK_SECRET`, salvo se o projeto já usa outros nomes | `CHARGEFY_API_KEY=ch_test_...` |

Quando a origem não dá ID ao objeto, use o ID do registro no banco do cliente. É o caso do comprador embutido no pedido da API de Pedidos e do comprador do legado. Nunca ponha CPF, CNPJ ou e-mail na chave: ela aparece em log.

Valores da coluna `objeto` do de-para: `organization`, `customer`, `product`, `price`, `subscription`, `discount`. Valores da coluna `status`: `criado`, `reaproveitado`, `pendente`, `erro`, `fora_da_coorte`, `revertido`.

Limites de `metadata`: até 50 chaves. Chave de 1 a 40 caracteres, com letras sem acento, números, `_`, `-` e `.`. Valor sempre em texto de até 500 caracteres. Um nível só. Em atualização, `metadata` substitui o objeto inteiro, não mescla. A exceção é a disputa. Fonte: CF-META.

## 5. Regras de toda escrita

- Antes da primeira escrita, valide a chave com uma leitura: `GET /v1/customers?limit=1`. Lista vazia com `200` é resposta válida.
- Comece com chave `ch_test_*`. Teste e produção usam a mesma URL. A chave define o ambiente, e dados de teste não aparecem em produção. Na virada, tudo é recriado com `ch_live_*`.
- Envie `Idempotency-Key` em todo `POST`. Até 255 caracteres. A chave é única por organização e por ambiente.
- A chave vale por 24 horas depois de a operação concluir. Depois disso, repetir a chamada cria outro registro. Por isso, quem impede duplicata numa retomada é o arquivo de de-para de IDs, não a chave. Consulte o de-para antes de cada escrita.
- Resposta repetida vem com o header `Idempotent-Replayed: true`. Conte como já importado, não como novo.
- Um erro `4xx` definitivo fica guardado na chave. Depois de corrigir o registro, a mesma chave com corpo novo devolve `400 idempotency_key_reused`. Como nada foi criado na primeira tentativa, acrescente o sufixo `-r2` à chave e anote na coluna `observacao`.
- Em `POST /v1/subscriptions`, um `5xx` não quer dizer que nada foi criado. Repita com a mesma chave: a Chargefy retoma a mesma operação e devolve a mesma assinatura.
- Erros `5xx`, `409`, `425` e `429` não ficam guardados como resultado final. A chave continua utilizável.
- Não deduza o corpo da requisição a partir do objeto de resposta. Exemplo: a sessão de checkout responde `customer` e recebe `customer_id`.
- Registre no log só `code`, `param`, o status HTTP e o `X-Request-Id`. Nunca o corpo da requisição, que tem dados pessoais, nem a chave.

Limite de requisições, por chave de API:

| Cota | Chave de organização | Chave de plataforma |
| --- | --- | --- |
| Leituras por minuto | 120 | 1.800 |
| Escritas por minuto | 120 | 720 |
| Rajada em 10 segundos | 40 | 450 |
| A mesma leitura repetida por minuto | 12 | 12 |

Ao passar do limite, a resposta é `429`, com `type` `rate_limit_error`, `code` `rate_limit_exceeded` e o header `Retry-After`: `10` quando acabou a rajada e `60` nos outros casos. Espere o número de segundos do `Retry-After` e repita com a mesma chave. Fonte: CF-RL.

Conta do tempo: uma importação em série com chave de organização faz no máximo 120 escritas por minuto. N objetos levam no mínimo N dividido por 120 minutos. Exemplo com 8.000 clientes, 12 produtos, 12 preços e 6.500 assinaturas: 14.524 escritas dividido por 120 dá 121 minutos, no mínimo. Refaça a conta com o volume real do cliente e ponha o resultado no plano.

Ritmo prático: 2 escritas por segundo, com 500 milissegundos entre chamadas. A verificação por leitura usa a cota de leituras, que é separada, mas divide a rajada de 40 chamadas em 10 segundos com as escritas.

## 6. Tratamento por código de erro

Os erros vêm como `{ "error": { "code", "message", "param", "type", "doc_url" } }`. Fonte: CF-ERR.

| Resposta | Quando aparece na importação | O que o script faz |
| --- | --- | --- |
| `400 parameter_missing` | Faltou campo obrigatório | Não repete. Grava `erro` com o `param`. Corrija o registro e use a chave com sufixo `-r2` |
| `400 parameter_invalid` | Data sem fuso, documento com dígito verificador errado, UF que não combina com o CEP | Não repete. Grava `erro` com o `param`. Corrija o registro |
| `400` em data de importação | `backdate_start_date` no futuro, `billing_cycle_anchor` no passado, `trial_end` no passado ou `canceled_at` no futuro | Nada foi criado. Recalcule a data na exportação |
| `400 idempotency_key_reused` | Mesma chave com corpo diferente | Não troque o corpo às cegas. O registro mudou entre execuções: confira e use o sufixo `-r2` |
| `400 idempotency_key_invalid` | Chave com mais de 255 caracteres | Corrija o gerador da chave |
| `400 unsupported_currency` | Moeda diferente de `brl` | Corrija a conversão |
| `400 amount_too_large` | Valor acima do teto da moeda | Registro vai para a lista de lacunas |
| `400 livemode_mismatch` | `fee_plan` enviado com chave de teste | Remova `fee_plan` no sandbox |
| `401 unauthorized` | Header `Authorization` ausente | Pare tudo. A variável de ambiente não foi carregada |
| `401 authentication_failed` | Chave inválida, expirada ou revogada | Pare tudo. Peça ao usuário para conferir a chave |
| `403 permission_denied` | Chave sem escopo de escrita, ou organização filha fora do alcance | Pare tudo. Peça chave com o escopo certo |
| `404 resource_missing` | `cus_*` ou `price_*` de outro ambiente | Confira se o de-para lido é o do ambiente da chave |
| `409 customer_document_exists` | O documento já pertence a outro cliente ativo | Busque com `GET /v1/customers?document=`, reaproveite o `cus_*` e grave `reaproveitado` |
| `409 idempotency_key_in_progress` | A mesma escrita ainda está processando | Espere 2 segundos e repita com a mesma chave |
| `409 organization_not_activated` | A organização não pode receber em produção | Pare. Conclua o cadastro financeiro antes |
| `409 organization_disabled` ou `403 organization_disabled` | Organização inabilitada | Pare e fale com a Chargefy |
| `429 rate_limit_exceeded` | Cota esgotada | Espere o `Retry-After` e repita com a mesma chave |
| `500 internal_error` | Falha temporária | Repita com a mesma chave, com esperas de 2, 4, 8, 16 e 32 segundos. Depois de 5 falhas, grave `erro` com o `X-Request-Id` |
| `502 payment_result_unconfirmed` | Só em chamadas que cobram. Não aparece na importação sem cobrança | Nunca repita a escrita. Consulte o recurso e espere o webhook |

## 7. Organizações filhas (só plataforma)

Só para quem usava Connect ou split com várias contas. Na Chargefy, o modelo é o Chargefy for Platforms, com chave de plataforma.

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/organizations` |
| Obrigatórios | `document` (CPF com 11 dígitos ou CNPJ com 14), `name` |
| Opcionais usados | `document_type`, `email`, `website`, `billing_address`, `metadata`, `fee_plan` (só em produção) |
| Origem dos valores | Conta `ACCO_` da origem, ou a tabela de vendedores do banco do cliente |
| Chave de idempotência | `mig-pagseguro-organization-<id da conta na origem>` |
| Metadados | `migrated_from`, `source_id`, `source_object` igual a `account`, `migration_batch` |
| Cadastro financeiro | `POST /v1/activation-sessions` com `organization` e `return_url`. A URL inicial expira em 60 segundos: crie na hora de redirecionar o vendedor |
| Verificação | `GET /v1/organizations/{id}` e leia `activation_status`. Só `active` recebe em produção |
| Fonte | CF-OAS, CF-ORG, CF-SK |

- Criar de novo com o mesmo documento devolve a mesma organização, sem duplicar.
- Não envie o header `Organization` ao criar, listar, consultar ou atualizar organizações. Envie o header nas chamadas feitas em nome da organização filha: clientes, produtos, preços e assinaturas dela.
- No sandbox, o CNPJ `00000000000000` e o CPF `00000000000` são aprovados e passam de `in_review` para `active`.
- A divisão da venda usa `affiliates` com um `aff_*` criado em `POST /v1/affiliations`. A afiliada precisa ter cadastro financeiro aprovado. Comece o cadastro dos vendedores cedo: é o caminho crítico de um marketplace.

## 8. Clientes

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/customers` |
| Obrigatórios | `email` |
| Opcionais usados | `name`, `document`, `document_type`, `phone`, `billing_address`, `billing_name`, `trade_name`, `metadata` |
| Origem dos valores | `migracao/export/clientes.jsonl` |
| Chave de idempotência | `mig-pagseguro-customer-<id_origem>` |
| Metadados | `migrated_from`, `source_id`, `source_object`, `migration_batch` |
| Verificação | A resposta traz `id` com prefixo `cus_`, `document` só com dígitos e `metadata.source_id` igual ao enviado |
| Fonte | CF-OAS |

De onde vem cada campo:

| Campo enviado | Valor |
| --- | --- |
| `email` | `email` do arquivo intermediário. A Chargefy grava em minúsculas |
| `name` | `nome` |
| `document` | `documento`. Máscara é aceita e normalizada |
| `document_type` | Omitido. A Chargefy infere por 11 ou 14 dígitos |
| `phone` | `telefone`, no formato `+5511999990000` |
| `billing_address` | `endereco`, com `line1`, `line2`, `city`, `state`, `postal_code` e `country` igual a `BR` |
| `metadata` | Os quatro metadados de rastreio |

Duplicatas:

1. Consulte o de-para pelo `id_origem`. Se já existe com `criado` ou `reaproveitado`, pule.
2. Em `409 customer_document_exists`, busque com `GET /v1/customers?document=` e o documento só com dígitos.
3. Achou um cliente: reaproveite o `cus_*`, grave `reaproveitado` no de-para e acrescente os metadados de rastreio. Como `metadata` substitui o objeto inteiro, leia o `metadata` atual, junte as quatro chaves e envie tudo em `POST /v1/customers/{id}`.
4. Não achou: grave `erro` e pergunte ao usuário. Dois assinantes da origem com o mesmo documento é caso de negócio, não de código.

E-mail não é único na Chargefy. Duplicata por e-mail passa sem erro, então deduplique na exportação.

O boleto exige endereço completo: rua, bairro, cidade, estado e CEP. Cliente que paga por boleto e não tem endereço entra na lista de pendências do plano.

## 9. Produtos

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/products` |
| Obrigatórios | `name` |
| Opcionais usados | `description`, `metadata` |
| Origem dos valores | `migracao/export/planos.jsonl`, agrupado por produto com o usuário. Sem agrupamento definido, crie um produto por plano |
| Chave de idempotência | `mig-pagseguro-product-<id_origem do plano>` |
| Metadados | `migrated_from`, `source_id`, `source_object` igual a `plan`, `migration_batch` |
| Verificação | A resposta traz `id` com prefixo `prod_` e `name` igual ao enviado |
| Fonte | CF-OAS |

O endpoint aceita `prices[]` na mesma chamada. Esta skill cria produto e preço em chamadas separadas, para que cada um tenha a própria chave de idempotência e a própria linha no de-para.

## 10. Preços

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/prices` |
| Obrigatórios | `product_id`, `currency`, `unit_amount` |
| Opcionais usados | `type`, `recurring.interval`, `recurring.interval_count`, `recurring.trial_period_days`, `name`, `metadata` |
| Origem dos valores | `migracao/export/planos.jsonl` e o `prod_*` do de-para |
| Chave de idempotência | `mig-pagseguro-price-<id_origem do plano>` |
| Metadados | `migrated_from`, `source_id`, `source_object` igual a `plan`, `migration_batch` |
| Verificação | `GET /v1/prices?product_id=` com o `prod_*`: confira `unit_amount`, `type` igual a `recurring` e `recurring.interval` |
| Fonte | CF-OAS |

- `type` tem padrão `one_time`. Envie `type: "recurring"` sempre, senão o preço nasce avulso e o item da assinatura devolve `400`.
- `recurring.interval` aceita `day`, `week`, `month` e `year`. Trimestral é `month` com `interval_count` 3. Semestral é `month` com `interval_count` 6.
- Os campos de valor do preço são imutáveis. Valor errado pede preço novo. Para tirar um preço de uso, atualize com `is_active` falso.
- O preço precisa ter a mesma moeda e o mesmo ciclo da assinatura que vai apontar para ele.
- Assinatura com valor negociado, diferente do plano, usa `price_data` no item em vez de um preço de catálogo.
- Valor mínimo do preço: `A confirmar`. O contrato traz três textos diferentes. Veja a pendência P-16 e teste no sandbox o menor plano do cliente antes de importar.

## 11. Assinaturas

| Item | Valor |
| --- | --- |
| Chamada | `POST /v1/subscriptions` |
| Obrigatórios | `customer`, `items` |
| Obrigatórios na importação | `backdate_start_date`, `proration_behavior` igual a `none`, e um entre `billing_cycle_anchor`, `trial_end` e `canceled_at` |
| Opcionais usados | `default_payment_method`, `discount`, `cancel_at`, `days_until_due`, `metadata` |
| Origem dos valores | `migracao/export/assinaturas.jsonl` e os IDs do de-para |
| Chave de idempotência | `mig-pagseguro-subscription-<id_origem>` |
| Metadados | `migrated_from`, `source_id`, `source_object` igual a `subscription` ou `pre_approval`, `migration_batch` |
| Fonte | CF-IMP, CF-OAS |

Exemplo da chamada. Assinatura ativa na origem:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-pagseguro-subscription-SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_e2wcu85THLyw1Q53",
    "items": [{ "price": "price_rb78CHEQPo13Gahd" }],
    "backdate_start_date": "2026-12-10T09:00:00-03:00",
    "billing_cycle_anchor": "2027-01-10T09:00:00-03:00",
    "proration_behavior": "none",
    "metadata": {
      "migrated_from": "pagseguro",
      "source_id": "SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E",
      "source_object": "subscription",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

Para as outras duas formas, troque `billing_cycle_anchor` por `trial_end` (no futuro) ou por `canceled_at` (no passado).

As três formas:

| Estado na origem | Campo de data enviado | Nasce como | Efeito |
| --- | --- | --- | --- |
| Ativa | `billing_cycle_anchor`, no futuro | `active` | A Chargefy cobra a partir do próximo ciclo |
| Em trial | `trial_end`, no futuro | `trialing` | `trial_start` fica igual a `backdate_start_date` |
| Cancelada | `canceled_at`, no passado | `canceled` | Registro inerte: sem cobrança, sem renovação e sem webhook |

De onde vem cada campo:

| Campo enviado | Valor |
| --- | --- |
| `customer` | `id_chargefy` do de-para para o `cliente_id_origem` |
| `items[].price` | `id_chargefy` do de-para para o `plano_id_origem`, objeto `price` |
| `backdate_start_date` | `inicio_periodo_atual`, instante ISO 8601 com fuso, no passado |
| `billing_cycle_anchor` | `proxima_cobranca`, no futuro |
| `trial_end` | `fim_trial`, no futuro |
| `canceled_at` | `cancelada_em`, no passado |
| `proration_behavior` | `none`, fixo |
| `metadata` | Os quatro metadados de rastreio |

Validações que devolvem `400` sem criar nada: `backdate_start_date` no futuro, `billing_cycle_anchor` no passado, `trial_end` no passado, `canceled_at` no futuro e `proration_behavior` diferente de `none`.

Depois da importação:

- A resposta de uma assinatura ativa traz `latest_invoice` igual a `null`. Nada foi cobrado.
- `backdate_start_date` vira `current_period_start` e `start_date`. `billing_cycle_anchor` vira `current_period_end` e `next_billing_at`.
- Sem cartão, a assinatura fica em `collection_method` `send_invoice`. No próximo ciclo a Chargefy gera uma fatura em aberto, enviada ao cliente antes da âncora, e ele paga pelo link em `hosted_invoice_url`.
- Com cartão, em `default_payment_method` com um `pm_*`, fica em `charge_automatically` e a cobrança do ciclo é automática.
- Assinatura importada como `active` e sem cartão continua `active`. Importada em trial e sem cartão passa para `past_due` no fim do trial, até a fatura ser paga.

Verificação logo depois de criar, com os dados da própria resposta:

1. `status` é o esperado para a forma usada: `active`, `trialing` ou `canceled`.
2. `latest_invoice` é `null`.
3. `current_period_end` é igual à data enviada em `billing_cycle_anchor` ou em `trial_end`.
4. `collection_method` é `send_invoice` quando não há cartão.
5. `metadata.source_id` é igual ao `id_origem`.

Se algum item falhar, grave `erro` no de-para com a observação e pare o lote. Não corrija cancelando e recriando sem o usuário saber.

Cuidados:

- Importe com folga. Assinatura com próxima cobrança muito perto não dá tempo de recoletar o cartão. Sugestão inicial, ajuste com o usuário: só entra na coorte quem tem a próxima cobrança a 10 dias ou mais.
- Importar não cancela nada na origem. O cancelamento na origem é um passo separado, com confirmação do usuário, depois da verificação.
- O campo `canceled_at` está descrito na página de importação e na descrição da operação, mas não aparece nas propriedades do corpo no contrato OpenAPI. Veja a pendência P-18 e ensaie a forma cancelada no sandbox antes de usar em produção.

## 12. De onde tirar as datas na origem

| Campo da importação | Recorrência atual | Recorrência legada | Fonte |
| --- | --- | --- | --- |
| `billing_cycle_anchor` | `next_invoice_at` da assinatura | Data da próxima ordem de pagamento com status 1 (Agendada), em `GET https://ws.pagseguro.uol.com.br/pre-approvals/{preApprovalCode}/payment-orders` | PB-20, PB-L4, Conferir no original |
| `backdate_start_date` | Data da última fatura paga, em `GET https://sandbox.api.assinaturas.pagseguro.com/subscriptions/{subscription_id}/invoices?status=PAID`, ou `next_invoice_at` menos um intervalo do plano | Data da última ordem de pagamento com status 5 (Paga) | PB-21, PB-L4, Conferir no original |
| `trial_end` | `next_invoice_at` quando o status é `TRIAL` | Não se aplica | PB-20, Conferir no original |
| `canceled_at` | Data da última mudança de status | `lastEventDate` da adesão | PB-20, PB-L4, Conferir no original |

Sempre que uma data for calculada e não lida, marque o registro com `data_derivada` verdadeiro no arquivo intermediário e inclua uma amostra desses casos na verificação manual. Toda data precisa de fuso: use o horário da última cobrança ou, sem ele, um horário fixo combinado com o usuário, como `09:00:00-03:00`.

## 13. Simulação, retomada e verificação

O script de importação tem três modos:

| Modo | O que faz | Escreve na Chargefy? |
| --- | --- | --- |
| `--dry-run` | Lê o arquivo intermediário, valida cada registro e imprime o que faria: campos obrigatórios, datas no lado certo do presente, documento com dígito verificador válido | Não |
| Sandbox | Grava com chave `ch_test_*` e preenche `migracao/sandbox/de-para-ids.csv` | Sim, em teste |
| Produção | Grava com chave `ch_live_*`, por coorte, só com confirmação explícita do usuário | Sim |

Retomada: antes de cada registro, o script lê o de-para.

| Status no de-para | O que o script faz |
| --- | --- |
| `criado` ou `reaproveitado` | Pula |
| `pendente` | Tenta com a chave original |
| `erro` com menos de 24 horas e erro `5xx` ou `429` | Tenta de novo com a mesma chave |
| `erro` com `4xx` definitivo | Só depois de o registro ser corrigido, com a chave e o sufixo `-r2` |
| `erro` com mais de 24 horas | Antes de criar, busca o objeto na Chargefy pelo documento ou pela lista filtrada, para não duplicar |
| `fora_da_coorte` | Pula neste lote |
| `revertido` | Pula. Só importa de novo a pedido do usuário, com a chave e o sufixo `-r2`: dentro de 24 horas, a chave original devolve a resposta guardada da assinatura já cancelada |

Verificação ao final de cada coorte:

- Contagem por objeto e por status: origem contra Chargefy. Liste com `GET /v1/subscriptions?status=all&limit=100` e pagine com `starting_after`.
- Soma do valor recorrente mensal: origem contra Chargefy.
- Próxima cobrança: compare `next_billing_at` com `proxima_cobranca` registro a registro. Diferença esperada: zero.
- Amostra manual de pelo menos 20 registros, com todos os casos de data derivada e de valor negociado até esse número.
- Cruze pelo `metadata.source_id`. Nenhum `id_origem` pode aparecer em dois objetos da Chargefy.

Tempo da verificação: 6.500 assinaturas a 100 por página são 65 leituras. Cabe em 1 minuto na cota de 120 leituras por minuto.

## 14. Pendências deste arquivo

- P-04. `A confirmar` com o suporte do PagBank: qual campo marca o início do período corrente da assinatura? Hoje `backdate_start_date` é derivado.
- P-16. `A confirmar` com o produto da Chargefy: qual é o valor mínimo de `unit_amount` de um preço? O resumo de `POST /v1/prices` diz inteiro `0` ou a partir de `500`, o campo diz que valores positivos começam em `1`, e a página de erros diz que um item de R$ 0,50 é válido.
- P-18. `A confirmar` com o produto da Chargefy: `canceled_at` é aceito no corpo de `POST /v1/subscriptions`? A página de importação diz que sim e o contrato OpenAPI não lista o campo.
- P-19. `A confirmar` com o produto da Chargefy: existe importação assistida ou em lote feita pelo time, para bases grandes? Canal: `https://chargefy.io/conversar`.
- P-20. `A confirmar` com o produto da Chargefy: o cliente final recebe algum e-mail no momento da importação da assinatura, ou só na primeira fatura?
- P-21. `A confirmar` com o produto da Chargefy: há limite de quão antigo `backdate_start_date` pode ser?
