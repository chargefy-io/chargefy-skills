# Importação na Chargefy

**Para que serve.** Criar na Chargefy, objeto por objeto, o que foi exportado da Stripe: endpoint exato, campos, origem de cada valor, chave de idempotência, metadata de rastreio, erros por `code`, espera no `429` e conferência logo depois de criar.

**Quando ler.** Na fase 5 (importação da base), no ensaio em sandbox e na carga de cada coorte em produção. De novo ao retomar uma importação interrompida e ao desfazer um lote.

**Resumo.**

- Não existe endpoint de importação em massa. Cada objeto entra por uma chamada `POST` comum, uma por objeto.
- A assinatura entra por `POST /v1/subscriptions` em modo de importação: `backdate_start_date` no passado aciona o modo, sempre com `proration_behavior: "none"`. O período já pago na Stripe não é cobrado de novo.
- Ordem fixa: organizações filhas (só plataforma), clientes, produtos, preços, descontos, assinaturas. Cada passo usa IDs criados no anterior.
- Toda escrita leva `Idempotency-Key` no formato `mig-stripe-<objeto>-<id_na_origem>` e as 4 chaves de rastreio em `metadata`: `migrated_from`, `source_id`, `source_object`, `migration_batch`.
- A chave de idempotência vale 24 horas. Depois disso, quem impede duplicata na retomada é o arquivo `migracao/de-para-ids.csv`, não a chave.
- O limite é de 120 escritas por minuto por chave de organização: N objetos levam no mínimo N ÷ 120 minutos.

Fontes: contrato OpenAPI da Chargefy (`https://docs.chargefy.io/openapi.json`), `https://docs.chargefy.io/payments/import-subscriptions`, `https://docs.chargefy.io/api-reference/idempotency`, `https://docs.chargefy.io/api-reference/rate-limits`, `https://docs.chargefy.io/api-reference/metadata`, `https://docs.chargefy.io/api-reference/errors`, `https://docs.chargefy.io/api-reference/pagination`. Lidas em 2026-12-14.

## Sumário

1. Antes da primeira escrita
2. Regras de toda chamada
3. Limites e cálculo de tempo
4. Ordem de importação e por quê
5. Objeto por objeto
6. Erros por `code`
7. Espera no `429`
8. Dry-run
9. Arquivo de de-para e retomada
10. Conferência do lote
11. Desfazer um lote
12. Plataformas e mais de uma conta
13. Pendências deste arquivo

## 1. Antes da primeira escrita

1. Confirme o ambiente. A chave de teste começa com `ch_test_` e a de produção com `ch_live_`. Toda a importação roda primeiro no sandbox. Produção só com confirmação explícita do usuário, lote por lote.
2. Leia a chave de `CHARGEFY_API_KEY`, ou do nome de variável que o projeto já usa. Não peça a chave na conversa e não a imprima.
3. Valide a chave com uma leitura antes de qualquer escrita:

```bash
curl -sS "https://api.chargefy.io/v1/customers?limit=1" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY"
```

   Resposta `200` com `"object": "list"` indica chave válida. `401` com `code` igual a `unauthorized` ou `authentication_failed` indica chave ausente, inválida, revogada ou expirada: pare e peça ao usuário que corrija a variável.

4. Confira o campo `livemode` do primeiro objeto criado: `false` no sandbox, `true` em produção. Lote de teste com `livemode: true` é erro de variável de ambiente.
5. Acrescente `migracao/` ao `.gitignore` do repositório do cliente e só então crie a pasta. Ela guarda dados pessoais e o estado da migração.
6. Crie `migracao/de-para-ids.csv` com o cabeçalho `objeto,id_origem,id_chargefy,status,lote,importado_em,observacao`.
7. Rode o dry-run da seção 8 e mostre o resumo ao usuário antes de enviar o primeiro `POST`.

## 2. Regras de toda chamada

| Item | Regra | Fonte |
| - | - | - |
| URL base | `https://api.chargefy.io/v1` | OpenAPI |
| Autenticação | Header `Authorization` com `Bearer` e a chave | OpenAPI |
| Corpo | JSON, com `Content-Type: application/json` | OpenAPI |
| Criação e atualização | As duas usam `POST`. A atualização vai em `POST /v1/customers/{id}` e nos caminhos equivalentes dos outros objetos. O contrato não tem `PATCH` nem `PUT` | OpenAPI |
| Sucesso | `200` em criação, atualização e ação | página de erros |
| Valores | Inteiro em centavos. R$ 149,90 é `14990` | OpenAPI |
| Datas | Texto ISO 8601 com fuso, como `2026-12-19T09:41:27Z` | OpenAPI |
| Moeda | `brl`. Outra moeda retorna `400` com `code: "unsupported_currency"` | OpenAPI |
| Plataforma | Chave de plataforma envia o header `Organization` com o `org_...` da organização filha | OpenAPI |
| Rastreio de suporte | Toda resposta traz o header `X-Request-Id`. Grave-o no log de cada falha | página de erros |

### Idempotência

- Envie `Idempotency-Key` em todo `POST` e em todo `DELETE`. O header é opcional na API, mas obrigatório nesta migração: sem ele, uma resposta perdida na rede vira objeto duplicado.
- Formato único: `mig-stripe-<objeto>-<id_na_origem>`, em que `<objeto>` é o tipo na Stripe. Exemplos: `mig-stripe-customer-cus_Nf4kT2aQx9LmWp`, `mig-stripe-product-prod_NWjs8kKbJWmuuc`, `mig-stripe-price-price_1MoBy5LkdIwHu7ixZhnattbh`, `mig-stripe-coupon-BEMVINDO25`, `mig-stripe-promotion_code-promo_1MiM6KLkdIwHu7ixrIaX4wgn`, `mig-stripe-subscription-sub_1MowQVLkdIwHu7ixeRlqHVzs`, `mig-stripe-account-acct_1Nv0FGQ9RKHgCVdK`.
- Tamanho máximo: 255 caracteres. Acima disso a API responde `400` com `code: "idempotency_key_invalid"`. Os exemplos acima têm de 28 a 56 caracteres.
- A chave é única por organização e por ambiente. A mesma chave no sandbox e em produção são chaves distintas.
- Repetição com a mesma chave e o mesmo corpo não executa de novo: devolve a resposta guardada com o header `Idempotent-Replayed: true`. Trate como sucesso e grave o de-para.
- Mesma chave com corpo diferente retorna `400` com `code: "idempotency_key_reused"`.
- Mesma chave com a requisição anterior ainda em andamento retorna `409` com `code: "idempotency_key_in_progress"`. Espere e repita com a mesma chave. Sugestão inicial, ajuste com o usuário: 2 segundos.
- Respostas `5xx`, `409`, `425` e `429` não são guardadas como resultado final: a chave continua utilizável e a repetição executa a operação.
- Em `POST /v1/subscriptions`, uma falha depois da gravação não cria uma segunda assinatura: a repetição com a mesma chave retoma a mesma operação e devolve a mesma assinatura. Um `5xx` nesse endpoint não significa que nada foi criado. Repita com a mesma chave para descobrir o resultado.
- A chave vale 24 horas depois de a operação concluir. Passado esse prazo, a mesma chave cria um objeto novo. Por isso a retomada depois de 24 horas não confia na chave: confia no arquivo de de-para e na reconciliação da seção 9.

Revisão depois de um erro de validação. Um `400` ou um `404` é resultado definitivo: nada foi criado, e a resposta fica guardada na chave. Corrigir o dado muda o corpo, e a mesma chave com corpo novo retorna `idempotency_key_reused` enquanto a chave vale. Para reenviar o objeto corrigido dentro das 24 horas, acrescente um sufixo de revisão: `mig-stripe-customer-cus_Nf4kT2aQx9LmWp-r2`. Anote a revisão na coluna `observacao`. O sufixo vale também depois de `409` com `code: "customer_document_exists"`, que não cria nada. Não use o sufixo depois de `5xx`, de `429`, de `409` com `code: "idempotency_key_in_progress"` ou de queda de rede: nesses casos a operação original pode ter sido concluída, e uma chave nova criaria um segundo objeto.

### Metadata de rastreio

Todo objeto criado pela importação leva estas 4 chaves em `metadata`:

| Chave | Valor | Exemplo |
| - | - | - |
| `migrated_from` | `stripe` | `stripe` |
| `source_id` | ID do objeto na Stripe | `cus_Nf4kT2aQx9LmWp` |
| `source_object` | Tipo do objeto na Stripe | `customer` |
| `migration_batch` | Nome do lote, com data e coorte | `2026-12-14-coorte-1` |

Por que estas chaves existem: elas permitem achar o par de qualquer objeto sem o arquivo de de-para, reconstruir o arquivo a partir da Chargefy e desfazer um lote inteiro pelo nome.

Limites do `metadata` na Chargefy: até 50 chaves por objeto. Nome de chave de 1 a 40 caracteres, só letras sem acento, números, `_`, `-` e `.`. Valor em texto de até 500 caracteres. Um nível só: número, booleano, `null`, lista e objeto são recusados. Fora do limite, a API responde `400` com `code: "invalid_request"` e nada é gravado.

Consequências para dados vindos da Stripe:

- A Stripe também aceita 50 chaves. Somadas as 4 de rastreio, um objeto com 47 chaves ou mais passa do limite. O dry-run conta os objetos com mais de 46 chaves. Com um ou mais, mostre a lista ao usuário e peça a regra de corte por nome de chave.
- Chave da Stripe com espaço, acento ou outro caractere fora da regra precisa de nome novo. Exemplo: `plano antigo` vira `plano_antigo`. Registre cada troca no relatório, porque o código do cliente pode ler essa chave.
- Na atualização, `metadata` substitui o objeto inteiro, não mescla. Para acrescentar uma chave num objeto importado, leia o objeto, monte o mapa completo com as 4 chaves de rastreio e envie tudo. Enviar só a chave nova apaga o rastreio.

## 3. Limites e cálculo de tempo

Limites por chave de API, lidos em `https://docs.chargefy.io/api-reference/rate-limits`:

| Cota | Chave de organização | Chave de plataforma |
| - | - | - |
| Consultas (`GET` e `HEAD`) por minuto | 120 | 1.800 |
| Escritas (`POST` e `DELETE`) por minuto | 120 | 720 |
| Rajada de chamadas em 10 segundos | 40 | 450 |
| A mesma consulta repetida por minuto | 12 | 12 |

A contagem é por chave e é aproximada. Na plataforma, as cotas somam as chamadas feitas com a mesma chave, com ou sem o header `Organization`.

Piso de tempo, com chave de organização:

```text
minutos = objetos ÷ 120
```

Ritmo de trabalho. Cada objeto custa uma escrita e uma leitura de conferência, 2 chamadas. A rajada de 40 chamadas em 10 segundos comporta 20 objetos a cada 10 segundos, o mesmo teto de 120 por minuto, sem folga. Sugestão inicial, ajuste com o usuário: 100 objetos por minuto, um objeto a cada 0,6 segundo, o que dá 33 chamadas a cada 10 segundos.

Exemplo com os volumes do exemplo de exportação:

| Objeto | Registros | Piso (÷ 120) | No ritmo sugerido (÷ 100) |
| - | - | - | - |
| Clientes | 48.000 | 400 min (6 h 40 min) | 480 min (8 h) |
| Produtos | 320 | 2 min 40 s | 3 min 12 s |
| Preços | 900 | 7 min 30 s | 9 min |
| Descontos | 60 | 30 s | 36 s |
| Códigos de desconto | 200 | 1 min 40 s | 2 min |
| Assinaturas | 12.000 | 100 min (1 h 40 min) | 120 min (2 h) |
| Total | 61.480 | 512 min 20 s (8 h 32 min 20 s) | 614 min 48 s (10 h 14 min 48 s) |

Troque os registros pelos números do cliente e anote o resultado no plano. Três formas de reduzir o tempo:

- Importar só os clientes que têm assinatura a migrar. Com 11.400 clientes, o piso dos clientes cai de 400 para 95 minutos.
- Dividir o lote em dias, um por coorte. A divisão não aumenta o risco de duplicata, porque o de-para guarda o estado.
- Pedir à Chargefy um limite temporário para a janela da migração. A documentação lida não descreve esse pedido: pendência P-15.

Duas chaves da mesma organização têm cotas independentes. Não use isso para dobrar o ritmo sem combinar com a Chargefy: o limite protege o checkout de todas as organizações, segundo a própria página.

## 4. Ordem de importação e por quê

| Ordem | Objeto na Stripe | Objeto na Chargefy | Depende de | Por quê |
| - | - | - | - | - |
| 1 | Connected Account (`acct_...`) | `organization` (`org_...`) | nada | Só para plataforma. Todo objeto de um vendedor é criado dentro da organização filha, com o header `Organization` |
| 2 | Customer (`cus_...`) | `customer` (`cus_...`) | 1, em plataforma | A assinatura exige `customer`. O código de desconto restrito a um cliente também |
| 3 | Product (`prod_...`) | `product` (`prod_...`) | 1, em plataforma | O preço exige `product_id` |
| 4 | Price (`price_...`) | `price` (`price_...`) | 3 | O item da assinatura exige um preço ativo e `recurring` |
| 5 | Coupon e Promotion Code | `discount` (`disc_...`) e `discount_code` (`dcode_...`) | 2 e 3 | `applies_to.products` usa `prod_...` da Chargefy, e o código pode apontar para um `cus_...`. Só entra quando a exportação tem cupom válido ou aplicado em assinatura ativa |
| 6 | Subscription (`sub_...`) | `subscription` (`sub_...`) | 2, 4 e 5 | O corpo leva `customer`, `items[].price` e, quando há cupom, `discount` |

Depois das assinaturas, sem escrita de importação: leia os itens com `GET /v1/subscription-items` e grave os pares `si_...` no de-para. O código que lança uso medido ou altera quantidade precisa do `si_...` novo.

Vendas e pagamentos já processados na Stripe não são importados. Faturas, cobranças, reembolsos, disputas e repasses antigos continuam consultáveis na Stripe.

## 5. Objeto por objeto

Os campos de cada objeto e a transformação de cada um estão na tabela de campos da skill. Aqui fica o que a chamada exige.

### 5.1 Organização filha (só plataforma)

- **Endpoint:** `POST /v1/organizations`, com chave de plataforma e sem o header `Organization`.
- **Obrigatórios:** `name` e `document` (CPF com 11 dígitos ou CNPJ com 14, com ou sem máscara, conferido pelo dígito verificador).
- **Opcionais usados na migração:** `email`, `website`, `billing_name`, `billing_address`, `fee_plan`, `metadata`.
- **De onde vem cada valor:** `name` e `email` vêm da conta conectada exportada. O `document` não está garantido na exportação da Stripe: peça ao usuário a planilha de vendedores com CPF ou CNPJ. `fee_plan` só é aceito com chave de produção: com chave de teste, omita o campo, senão a API responde `400` com `code: "livemode_mismatch"`.
- **Chave de idempotência:** `mig-stripe-account-<acct_id>`.
- **Metadata:** as 4 chaves, com `source_object` igual a `account`.
- **Repetição:** uma chamada repetida com o mesmo CPF ou CNPJ, na mesma plataforma e no mesmo ambiente, devolve a organização que já existe, sem alterar o perfil dela.
- **Erros próprios:** `400` quando o documento tem quantidade de dígitos errada, sequência repetida ou dígito verificador incorreto. `400` com `code: "invalid_request"` e `param: "Organization"` quando o header `Organization` é enviado. `403` com `code: "permission_denied"` quando a credencial não é uma chave de plataforma. `409` com `code: "resource_state_conflict"` quando a plataforma está inativa.
- **Conferência:** `GET /v1/organizations/{id}`. Confira `document`, `metadata.source_id`, `livemode` e `activation_status`. Uma organização recém-criada nasce `not_submitted`, com `requirements.missing` listando o que falta no cadastro financeiro. Criar a organização não envia nem aprova o cadastro. Em produção, a ativação é um processo à parte, com dados e documentos do vendedor, e precisa terminar antes da importação das assinaturas dessa organização.
- **Ambiente:** a organização filha existe em um ambiente só. Criada com chave de teste, não é encontrada pela chave de produção (`404` com `code: "resource_missing"`). O mesmo CNPJ recebe um `org_...` no sandbox e outro em produção.
- **De-para:** `objeto` igual a `account`, `id_origem` com o `acct_...`, `id_chargefy` com o `org_...`.

No sandbox, o documento de teste define o resultado do cadastro: `00000000000` ou `00000000000000` aprova, `11111111111` ou `11111111111111` pede correção, `22222222222` ou `22222222222222` recusa, e qualquer outro documento fica em análise. No sandbox, `charges_enabled` é `true` desde a criação: a organização de teste aceita a importação antes de o cadastro ser aprovado. Fonte: `https://docs.chargefy.io/platforms/test-in-sandbox`.

### 5.2 Cliente

- **Endpoint:** `POST /v1/customers`.
- **Obrigatório:** `email`.
- **Opcionais usados na migração:** `name`, `phone`, `document`, `document_type`, `billing_name`, `billing_address` (`line1`, `line2`, `city`, `state`, `postal_code`, `country`), `trade_name`, `metadata`.
- **De onde vem cada valor:** `email`, `name`, `phone` e `address` do Customer exportado. `document` vem do Tax ID do cliente na Stripe, tipos `br_cpf` e `br_cnpj`, que só aparece na exportação feita com `expand[]=data.tax_ids`.
- **Chave de idempotência:** `mig-stripe-customer-<cus_id>`.
- **Metadata:** as chaves do cliente na Stripe, mais as 4 de rastreio, com `source_object` igual a `customer`. A data original pode ir em `source_created`.

Regras que mudam o resultado:

- Cliente sem `email` na Stripe não entra: é o único campo obrigatório. Liste esses clientes e peça o e-mail ao usuário. Não fabrique endereço.
- O `email` não é único na Chargefy, e é gravado em minúsculas.
- O `document` é único por organização entre clientes ativos. A Stripe não tem essa regra, então dois Customers com o mesmo CPF são comuns. O segundo `POST` retorna `409` com `code: "customer_document_exists"`. Não repita. Leve a decisão ao usuário: unir os dois num só cliente da Chargefy (as duas linhas do de-para apontam para o mesmo `cus_...`) ou importar o segundo sem `document`.
- O dry-run agrupa a exportação por documento e lista os repetidos antes da primeira escrita, para a decisão ser tomada uma vez.
- Telefone sem `+` é lido como brasileiro: `(11) 99999-0000` vira `+5511999990000`. O que não for reconhecido como telefone é gravado como enviado.
- Em `billing_address`, `country` vai em duas letras e precisa combinar com `postal_code`: CEP de 8 números só com `BR`. Fora disso, `400` com `code: "postal_code_country_mismatch"`. Com `country: "BR"`, `state` aceita só a sigla de uma das 27 UFs: `São Paulo` retorna `400` com `code: "parameter_invalid"`, `SP` passa.
- Endereço incompleto ou inválido na origem: envie o cliente sem `billing_address` e anote `endereco pendente` em `observacao`. O endereço entra depois, por `POST /v1/customers/{id}`.

**Chamada:**

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customers" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-customer-cus_Nf4kT2aQx9LmWp" \
  -H "Content-Type: application/json" \
  -d '{
    "email": "cliente1@example.com",
    "name": "Cliente Exemplo Um",
    "phone": "+5511999990000",
    "document": "529.982.247-25",
    "billing_address": {
      "line1": "Rua Exemplo, 100",
      "city": "São Paulo",
      "state": "SP",
      "postal_code": "01310-100",
      "country": "BR"
    },
    "metadata": {
      "migrated_from": "stripe",
      "source_id": "cus_Nf4kT2aQx9LmWp",
      "source_object": "customer",
      "migration_batch": "2026-12-14-coorte-1",
      "source_created": "2024-03-10T14:22:05Z"
    }
  }'
```

**Resposta, recortada:**

```json
{
  "id": "cus_GHvNJie3UpSB8a68",
  "object": "customer",
  "email": "cliente1@example.com",
  "document": "52998224725",
  "document_type": "cpf",
  "phone": "+5511999990000",
  "livemode": false,
  "metadata": {
    "migrated_from": "stripe",
    "source_id": "cus_Nf4kT2aQx9LmWp",
    "source_object": "customer",
    "migration_batch": "2026-12-14-coorte-1",
    "source_created": "2024-03-10T14:22:05Z"
  },
  "created_at": "2026-12-14T15:30:00Z"
}
```

- **Conferência:** `GET /v1/customers/{id}`. Compare `email` em minúsculas, `document` só com dígitos, `metadata.source_id` igual ao `cus_...` da Stripe e `livemode` igual ao ambiente esperado.
- **De-para:** `customer,cus_Nf4kT2aQx9LmWp,cus_GHvNJie3UpSB8a68,verificado,2026-12-14-coorte-1,2026-12-14T15:30:00Z,`.

O prefixo `cus_` é igual nas duas plataformas. Só o de-para diz de que lado um ID está.

### 5.3 Produto

- **Endpoint:** `POST /v1/products`.
- **Obrigatório:** `name`.
- **Opcionais usados na migração:** `description`, `is_tax_applicable`, `marketing_features` (até 15 itens, `name` de até 80 caracteres), `metadata`.
- **De onde vem cada valor:** `name`, `description` e `marketing_features` do Product exportado. Imagem não é copiada por URL: `image` e `image_url` só aceitam arquivo enviado à Chargefy. Deixe sem imagem e registre no relatório.
- **Chave de idempotência:** `mig-stripe-product-<prod_id>`.
- **Metadata:** as 4 chaves, com `source_object` igual a `product`.
- **Preços:** crie os preços à parte, na seção 5.4, e não em `prices[]` dentro do produto. Um preço por chamada dá uma chave de idempotência e uma linha de de-para por `price_...` da Stripe.
- **Produto inativo na Stripe:** importe só se algum preço dele estiver em assinatura a migrar. Depois da criação, desative com `POST /v1/products/{id}` e `is_active: false`.
- **Erros próprios:** `400` com `code: "invalid_request"` para `name` ausente, `metadata` que não é objeto ou `marketing_features` fora do limite.
- **Conferência:** `GET /v1/products/{id}`. Compare `name`, `is_active` e `metadata.source_id`.
- **De-para:** `objeto` igual a `product`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/products" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-product-prod_NWjs8kKbJWmuuc" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Plano Pro",
    "description": "Acesso completo, cobrança mensal",
    "metadata": {
      "migrated_from": "stripe",
      "source_id": "prod_NWjs8kKbJWmuuc",
      "source_object": "product",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

A resposta traz `"id": "prod_MR4Wsq1PN633CAEv"`, `"is_active": true` e `"default_price": null`.

### 5.4 Preço

- **Endpoint:** `POST /v1/prices`.
- **Obrigatórios:** `product_id`, `currency` e `unit_amount`. Com `type: "recurring"`, também `recurring.interval`.
- **Opcionais usados na migração:** `type` (`one_time` ou `recurring`, padrão `one_time`), `recurring.interval_count`, `recurring.trial_period_days`, `tax_behavior`, `name`, `is_active`, `set_as_default`, `metadata`.
- **De onde vem cada valor:** `product_id` vem do de-para do produto. `unit_amount`, `currency`, `type` e `recurring` vêm do Price exportado. `name` recebe o `nickname` da Stripe. O `lookup_key` da Stripe não tem campo próprio: grave em `metadata.lookup_key`.
- **Chave de idempotência:** `mig-stripe-price-<price_id>`.
- **Metadata:** as 4 chaves, com `source_object` igual a `price`.

Regras que mudam o resultado:

- Só `brl`. Preço em outra moeda não entra: `400` com `code: "unsupported_currency"`.
- `recurring.interval` aceita `day`, `week`, `month`, `year`. Teto de `interval_count`: 1460 em `day`, 208 em `week`, 48 em `month`, 4 em `year`.
- O valor é imutável. Para corrigir um preço criado com valor errado, crie outro e desative o primeiro com `DELETE /v1/prices/{id}`.
- Preço por faixas, com `transform_quantity` ou com fração de centavo não tem equivalente: não importe e leve ao usuário.
- Valor positivo abaixo de `500`: a descrição da operação diz `0` ou a partir de `500`, e a descrição do campo diz que valores positivos começam em `1`. Teste no sandbox antes do lote. Pendência P-21.
- Para o preço padrão do produto na Stripe (`default_price`), envie `set_as_default: true`.
- Preço inativo na Stripe que ainda tem assinatura: crie ativo, importe as assinaturas e só então desative com `POST /v1/prices/{id}` e `is_active: false`. A criação da assinatura exige preço ativo.
- **Erros próprios:** `404` com `code: "resource_missing"` quando o `product_id` não existe nesta organização: o de-para do produto está errado ou é de outro ambiente.
- **Conferência:** `GET /v1/prices/{id}`. Compare `unit_amount`, `currency`, `type`, `recurring.interval`, `recurring.interval_count`, `product` e `metadata.source_id`.
- **De-para:** `objeto` igual a `price`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/prices" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-price-price_1MoBy5LkdIwHu7ixZhnattbh" \
  -H "Content-Type: application/json" \
  -d '{
    "product_id": "prod_MR4Wsq1PN633CAEv",
    "currency": "brl",
    "unit_amount": 14990,
    "type": "recurring",
    "recurring": { "interval": "month", "interval_count": 1 },
    "name": "Mensal",
    "set_as_default": true,
    "metadata": {
      "migrated_from": "stripe",
      "source_id": "price_1MoBy5LkdIwHu7ixZhnattbh",
      "source_object": "price",
      "migration_batch": "2026-12-14-coorte-1",
      "lookup_key": "pro_mensal"
    }
  }'
```

A resposta traz `"id": "price_rb78CHEQPo13Gahd"`, `"unit_amount": 14990` e `"product": "prod_MR4Wsq1PN633CAEv"`.

### 5.5 Desconto e código de desconto

- **Endpoints:** `POST /v1/discounts` para o Coupon e `POST /v1/discount-codes` para o Promotion Code.
- **Obrigatórios do desconto:** `name` e `type`. Com `type: "percentage"`, `percent_off_basis_points` (de 1 a 10000). Com `type: "fixed"`, `amount_off` e `currency`. O formato errado para o `type` retorna `400`.
- **Opcionais do desconto:** `duration` (`once`, `forever`, `repeating`, padrão `once`), `duration_in_months` (obrigatório com `repeating`), `expires_at`, `max_redemptions`, `applies_to.products`, `metadata`.
- **Obrigatório do código:** `discount_id`.
- **Opcionais do código:** `code`, `customer`, `expires_at`, `max_redemptions`, `minimum_amount`, `minimum_amount_currency`, `first_time_transaction`, `is_active`, `metadata`.
- **De onde vem cada valor:** `percent_off` da Stripe vezes 100 vira `percent_off_basis_points`: `25` vira `2500`. `redeem_by` vira `expires_at`. `max_redemptions` recebe o saldo: limite menos `times_redeemed`. Os IDs de `applies_to.products` e o `customer` do código vêm do de-para.
- **Chaves de idempotência:** `mig-stripe-coupon-<coupon_id>` e `mig-stripe-promotion_code-<promo_id>`.
- **Metadata:** as 4 chaves, com `source_object` igual a `coupon` ou `promotion_code`.

Regras que mudam o resultado:

- O `code` aceita letras, números e hífen, é gravado em maiúsculas e é único na organização. Código repetido retorna `409`. Na Stripe, dois Promotion Codes com o mesmo texto podem existir quando só um está ativo: importe só os ativos.
- `expires_at` do código não pode passar do `expires_at` do desconto, e `max_redemptions` do código não pode passar do limite do desconto. Fora disso, `400`.
- Todo ID em `applies_to.products` precisa ser de produto ativo da organização. ID desconhecido retorna `400`.
- `discount_id` ou `customer` que não existe na organização retorna `404`.
- A Chargefy aceita um desconto por assinatura. Assinatura da Stripe com mais de um cupom pede decisão do usuário.
- Cupom `repeating` já em curso: o campo `end` do desconto na Stripe diz quando ele termina. O contrato da Chargefy não mostra como informar o tempo que resta na importação. Pendência P-08.
- **Conferência:** `GET /v1/discounts/{id}` e `GET /v1/discount-codes/{id}`. Compare `type`, o campo de valor, `duration`, `expires_at`, `valid` igual a `true` e `metadata.source_id`.
- **De-para:** `objeto` igual a `coupon` ou `promotion_code`.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/discounts" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-coupon-BEMVINDO25" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Boas-vindas 25%",
    "type": "percentage",
    "percent_off_basis_points": 2500,
    "duration": "repeating",
    "duration_in_months": 3,
    "expires_at": "2026-12-31T23:59:59Z",
    "max_redemptions": 363,
    "metadata": {
      "migrated_from": "stripe",
      "source_id": "BEMVINDO25",
      "source_object": "coupon",
      "migration_batch": "2026-12-14-coorte-1"
    }
  }'
```

No exemplo, o cupom da Stripe tinha limite de 500 e 137 usos: o saldo enviado é 363.

### 5.6 Assinatura

- **Endpoint:** `POST /v1/subscriptions`.
- **Obrigatórios pelo contrato:** `customer` e `items`, com pelo menos um item. Cada item leva `price` (um `price_...` ativo e `recurring`) ou `price_data`, nunca os dois.
- **Obrigatórios no modo de importação:** `backdate_start_date` no passado, `proration_behavior` igual a `none`, e um destes três campos, conforme o estado na Stripe:

| Estado na Stripe | Campo enviado | Regra da data | Como nasce na Chargefy |
| - | - | - | - |
| Ativa | `billing_cycle_anchor` | no futuro: é a próxima cobrança | `active`, com `latest_invoice: null` |
| Em período de teste | `trial_end` | no futuro: é o fim do teste | `trialing`, com `trial_start` igual a `backdate_start_date` |
| Cancelada, só histórico | `canceled_at` | no passado: é a data do cancelamento | `canceled`. Não gera cobrança, renovação nem webhook |

- **Opcionais usados na migração:** `items[].quantity`, `default_payment_method`, `collection_method`, `days_until_due`, `discount`, `cancel_at`, `cancel_at_period_end`, `trial_settings`, `metadata`.
- **Chave de idempotência:** `mig-stripe-subscription-<sub_id>`.
- **Metadata:** as chaves da assinatura na Stripe, mais as 4 de rastreio, com `source_object` igual a `subscription`. A data original de início pode ir em `source_start_date`.

De onde vem cada valor:

| Campo no corpo | Valor | Origem na exportação |
| - | - | - |
| `customer` | `cus_...` da Chargefy | de-para de `subscription.customer` |
| `items[].price` | `price_...` da Chargefy | de-para de `items.data[].price.id` |
| `items[].quantity` | inteiro | `items.data[].quantity` |
| `backdate_start_date` | início do período já pago | `items.data[].current_period_start` a partir da versão `2025-03-31.basil`, ou `current_period_start` nas versões anteriores. Em teste, `trial_start`. No histórico de cancelada, `start_date` |
| `billing_cycle_anchor` | próxima cobrança | `items.data[].current_period_end` a partir da versão `2025-03-31.basil`, ou `current_period_end` nas versões anteriores |
| `trial_end` | fim do teste | `trial_end` |
| `canceled_at` | data em que a assinatura terminou | `ended_at`. Se for nulo, `canceled_at`. Na Stripe, `canceled_at` guarda a hora do pedido quando o cancelamento foi agendado para o fim do período |
| `proration_behavior` | `none` | fixo |
| `discount` | `disc_...` da Chargefy | de-para do cupom em `discounts` |
| `default_payment_method` | `pm_...` da Chargefy | só quando o cartão já existe na Chargefy. O `pm_...` da Stripe não vale |

Cuidado com o nome igual: `billing_cycle_anchor` na Stripe é a âncora do ciclo e pode estar no passado. Na importação da Chargefy, o campo de mesmo nome é a data da próxima cobrança e precisa estar no futuro. Copiar o campo da Stripe retorna `400`. Use o fim do período atual.

Datas incoerentes são recusadas com `400`, sem criar nada: `backdate_start_date` no futuro, `billing_cycle_anchor` ou `trial_end` no passado, `canceled_at` no futuro, ou `proration_behavior` diferente de `none`.

Decisão por `status` da Stripe:

| `status` na Stripe | O que fazer |
| - | - |
| `active` | Importar com `billing_cycle_anchor` |
| `trialing` | Importar com `trial_end` |
| `canceled` | Importar com `canceled_at` só se o usuário quiser o histórico. Senão, ignorar e gravar `ignorado` no de-para |
| `past_due`, `unpaid` | Fora do lote automático. O guia de importação cobre ativa, em teste e cancelada. Decisão do usuário: regularizar na Stripe antes de importar, ou importar como ativa com a próxima data e cobrar a dívida fora da assinatura. Pendência P-07 |
| `paused` | Fora do lote automático. Não há forma documentada de importar em `paused`. Decisão do usuário. Pendência P-07 |
| `incomplete`, `incomplete_expired` | Não importar: a primeira cobrança não foi concluída na Stripe |

Com ou sem cartão:

- Sem `default_payment_method`, a assinatura fica em `collection_method: "send_invoice"`. No próximo ciclo a Chargefy gera uma fatura em aberto e a envia por e-mail ao cliente, com link de pagamento por Pix, boleto ou cartão. A fatura sai antes da data: o padrão é 3 dias antes, configurável de 0 a 30 no Dashboard, em Configurações, Assinaturas e faturas, Assinaturas, Enviar fatura antes da renovação (dias).
- A importada como `active` continua `active` enquanto a fatura não vence. Vencida sem pagamento, passa para `past_due`.
- A importada em teste, sem cartão no fim do teste, passa para `past_due` até a fatura ser paga, com o padrão `trial_settings.end_behavior.missing_payment_method` igual a `create_invoice`.
- Com `default_payment_method`, a assinatura fica em `charge_automatically` e a Chargefy cobra o cartão na data.
- Quando o cliente cadastra um cartão pelo link de atualização ou pelo portal, a assinatura passa sozinha para `charge_automatically`.
- Importe com antecedência. No exemplo abaixo, a próxima cobrança é em 2026-12-19 e hoje é 2026-12-14: com o padrão de 3 dias, a fatura sai em 2026-12-16, e sobram 2 dias para coletar o cartão antes do e-mail.

**Chamada, assinatura ativa sem cartão:**

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-subscription-sub_1MowQVLkdIwHu7ixeRlqHVzs" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_GHvNJie3UpSB8a68",
    "items": [{ "price": "price_rb78CHEQPo13Gahd", "quantity": 1 }],
    "backdate_start_date": "2026-11-19T09:41:27Z",
    "billing_cycle_anchor": "2026-12-19T09:41:27Z",
    "proration_behavior": "none",
    "metadata": {
      "migrated_from": "stripe",
      "source_id": "sub_1MowQVLkdIwHu7ixeRlqHVzs",
      "source_object": "subscription",
      "migration_batch": "2026-12-14-coorte-1",
      "source_start_date": "2025-08-19T09:41:27Z"
    }
  }'
```

Na Stripe, a mesma assinatura tinha `current_period_start` igual a `1795081287`, `current_period_end` igual a `1797673287` e `billing_cycle_anchor` igual a `1755596487`, que é 2025-08-19T09:41:27Z, no passado.

**Resposta, recortada:**

```json
{
  "id": "sub_UsVYW1H9wWd7iaFt",
  "object": "subscription",
  "status": "active",
  "collection_method": "send_invoice",
  "customer": "cus_GHvNJie3UpSB8a68",
  "start_date": "2026-11-19T09:41:27Z",
  "current_period_start": "2026-11-19T09:41:27Z",
  "current_period_end": "2026-12-19T09:41:27Z",
  "next_billing_at": "2026-12-19T09:41:27Z",
  "default_payment_method": null,
  "latest_invoice": null,
  "livemode": false
}
```

**Em período de teste:** troque `billing_cycle_anchor` por `trial_end`.

```json
{
  "customer": "cus_GHvNJie3UpSB8a68",
  "items": [{ "price": "price_rb78CHEQPo13Gahd" }],
  "backdate_start_date": "2026-12-05T12:00:00Z",
  "trial_end": "2026-12-26T09:41:27Z",
  "proration_behavior": "none"
}
```

**Cancelada, só histórico:** troque `billing_cycle_anchor` por `canceled_at`.

```json
{
  "customer": "cus_GHvNJie3UpSB8a68",
  "items": [{ "price": "price_rb78CHEQPo13Gahd" }],
  "backdate_start_date": "2026-05-02T18:00:00Z",
  "canceled_at": "2026-06-21T18:00:00Z",
  "proration_behavior": "none"
}
```

Os dois corpos acima também levam as 4 chaves de rastreio em `metadata`, omitidas aqui para encurtar.

Duas divergências entre o guia de importação e o contrato, a testar no sandbox antes do lote:

- `canceled_at` aparece no guia e na descrição da operação, mas não está na lista de propriedades do corpo no contrato. Pendência P-02.
- O contrato marca `billing_cycle_anchor` como obrigatório ao importar, e o guia mostra a importação em teste sem esse campo. Pendência P-03.

**Conferência:** `GET /v1/subscriptions/{id}`, logo depois de criar. Compare:

| Campo | Esperado |
| - | - |
| `status` | `active`, `trialing` ou `canceled`, conforme a forma usada |
| `current_period_start` | igual a `backdate_start_date` |
| `current_period_end` e `next_billing_at` | iguais a `billing_cycle_anchor`, ou a `trial_end` na assinatura em teste |
| `latest_invoice` | `null`: nenhuma cobrança foi feita |
| `collection_method` | `send_invoice` sem cartão, `charge_automatically` com cartão |
| `customer` | o `cus_...` do de-para |
| `metadata.source_id` | o `sub_...` da Stripe |
| `livemode` | `false` no sandbox, `true` em produção |

Depois, `GET /v1/subscription-items` com o parâmetro `subscription` igual ao `sub_...` novo. Compare `price` e `quantity` de cada item e grave os pares `si_...` no de-para, com `objeto` igual a `subscription_item`.

Qualquer diferença: marque a linha como `falhou`, pare o lote e mostre a diferença ao usuário. Não siga importando com conferência falhando.

**De-para:** `subscription,sub_1MowQVLkdIwHu7ixeRlqHVzs,sub_UsVYW1H9wWd7iaFt,verificado,2026-12-14-coorte-1,2026-12-14T15:30:00Z,sem cartao`.

Campos que só entram depois da criação, por `POST /v1/subscriptions/{id}`: `pause_collection`, para a assinatura que estava com cobrança pausada na Stripe, e `default_payment_method` com `collection_method: "charge_automatically"`, quando o cartão é coletado depois.

## 6. Erros por `code`

O corpo de erro tem `error.type`, `error.code`, `error.message`, `error.param` e `error.request_log_url`. Decida pelo `code`, nunca pelo texto de `message`, que muda.

| HTTP e `code` | Quando aparece na importação | Ação do script |
| - | - | - |
| `400 parameter_missing` | Campo obrigatório ausente, como `email` no cliente. `param` diz qual | Marcar `falhou` com o `param`. Não repetir. Corrigir o dado e reenviar com sufixo de revisão |
| `400 parameter_invalid` | Valor recusado, como `billing_address.state` fora das 27 UFs | Igual à linha acima |
| `400 invalid_request` | `metadata` fora do limite, combinação proibida de campos, data incoerente na importação | Igual à linha acima. A `message` diz qual limite falhou |
| `400 postal_code_country_mismatch` | CEP não combina com `country` | Reenviar sem `billing_address`, com sufixo de revisão, e anotar `endereco pendente` |
| `400 unsupported_currency` | Preço ou desconto fora de `brl` | Marcar `ignorado` e listar no relatório |
| `400 amount_too_large` | Valor acima de `999999999` | Marcar `falhou` e levar ao usuário |
| `400 livemode_mismatch` | `fee_plan` enviado com chave de teste | Omitir `fee_plan` no sandbox |
| `400 idempotency_key_reused` | Mesma chave, corpo diferente | O corpo mudou entre tentativas. Achar por quê. Se foi correção de dado, usar o sufixo de revisão |
| `400 idempotency_key_invalid` | Chave com mais de 255 caracteres | Erro do script. Corrigir o formato |
| `401 unauthorized` | Header `Authorization` ausente ou vazio | Parar o lote. Corrigir a variável de ambiente |
| `401 authentication_failed` | Chave inválida, revogada ou expirada | Parar o lote e pedir chave nova ao usuário |
| `403 permission_denied` | Chave sem escopo, ou organização filha fora do alcance | Parar o lote. Conferir o escopo e o header `Organization` |
| `404 resource_missing` | ID do de-para não existe: outro ambiente ou outra organização | Parar o lote. O de-para mistura sandbox e produção, ou organizações |
| `409 customer_document_exists` | Outro cliente ativo com o mesmo `document` | Não repetir. Decisão do usuário: unir ou importar sem documento |
| `409 idempotency_key_in_progress` | A tentativa anterior ainda roda | Esperar 2 segundos e repetir com a mesma chave |
| `409 organization_not_activated` | A organização ainda não recebe pagamentos em produção | Parar o lote. Concluir a ativação antes das assinaturas |
| `429 rate_limit_exceeded` | Cota da chave excedida. Nada foi criado | Esperar o `Retry-After` e repetir com a mesma chave |
| `500 internal_error` | Falha temporária | Repetir com a mesma chave, com espera crescente: 2, 4, 8, 16 e 32 segundos. Depois de 5 tentativas, marcar `falhou` e guardar o `X-Request-Id` |
| `502 payment_result_unconfirmed` | Resultado de pagamento sem confirmação. Não é esperado na importação, que não cobra | Não repetir a escrita. Consultar o objeto e levar ao usuário |

Recusas de cartão (`402` com `type: "card_error"`) não fazem parte da importação: nenhuma das três formas tenta cobrança. Um `402` indica que o corpo não acionou o modo de importação. Confira `backdate_start_date` e `proration_behavior`.

Os valores de espera e o número de tentativas no `500` são sugestão inicial, ajuste com o usuário.

## 7. Espera no `429`

A chamada que passa do limite volta `429`, com `type: "rate_limit_error"`, `code: "rate_limit_exceeded"` e o header `Retry-After` em segundos. Ela não chega a ser processada.

| Cota que acabou | `Retry-After` | Trecho da `message` |
| - | - | - |
| Rajada de 10 segundos | `10` | `requests in a short burst` |
| Escritas por minuto | `60` | `write requests` |
| Consultas por minuto | `60` | `read requests` |
| A mesma consulta repetida | `60` | `identical read requests` |

Regra do script:

1. Leia o header `Retry-After`. Se ele faltar, use 60.
2. Espere esse tempo mais um atraso aleatório de até 1 segundo, para que chamadas paradas juntas não voltem juntas.
3. Repita com a mesma `Idempotency-Key` e o mesmo corpo.
4. Três `429` seguidos no mesmo objeto indicam ritmo acima do limite: reduza para 60 objetos por minuto e siga. O número é sugestão inicial, ajuste com o usuário.

A conferência lê cada objeto uma vez, então não esbarra na cota de consulta repetida. Um laço que consulta o mesmo ID várias vezes por minuto esbarra: 12 por minuto.

## 8. Dry-run

O dry-run é o modo padrão do script de importação. Ele não envia `POST` nem `DELETE`. Escrita só com a opção explícita `--executar`.

O que o dry-run faz, nesta ordem:

1. Valida a chave com `GET /v1/customers?limit=1` e informa o ambiente.
2. Lê a exportação e o de-para.
3. Monta o corpo de cada objeto, com as transformações da tabela de campos.
4. Valida localmente o que a API validaria: campo obrigatório, limite de `metadata`, formato das chaves, moeda, datas da importação (passado e futuro em relação à hora da execução), CEP e UF.
5. Lista os bloqueios por tipo: clientes sem `email`, documentos repetidos, objetos com mais de 46 chaves de `metadata`, preços fora de `brl`, assinaturas com mais de um cupom, assinaturas com itens de períodos diferentes, assinaturas em `past_due`, `unpaid` ou `paused`.
6. Calcula o tempo: objetos a criar ÷ 100 por minuto, e o piso ÷ 120.
7. Imprime o resumo e grava `migracao/dry-run-<lote>.json` com um corpo por linha, sem enviar nada.

Exemplo de resumo:

```text
lote: 2026-12-14-coorte-1   ambiente: sandbox (ch_test_)
clientes      a criar 1.200   já no de-para 0   bloqueados 7 (5 sem email, 2 documento repetido)
produtos      a criar 12      já no de-para 0   bloqueados 0
preços        a criar 31      já no de-para 0   bloqueados 1 (moeda usd)
assinaturas   a criar 1.180   já no de-para 0   bloqueados 20 (14 past_due, 6 com 2 cupons)
escritas previstas: 2.423     piso: 20 min 12 s     no ritmo sugerido: 24 min 14 s
```

Mostre o resumo ao usuário. Bloqueio não resolvido fica fora do lote e entra no relatório com o motivo.

## 9. Arquivo de de-para e retomada

O arquivo `migracao/de-para-ids.csv` é o estado da migração. Colunas, nesta ordem:

| Coluna | Conteúdo | Exemplo |
| - | - | - |
| `objeto` | Tipo na Stripe: `account`, `customer`, `product`, `price`, `coupon`, `promotion_code`, `subscription`, `subscription_item` | `subscription` |
| `id_origem` | ID na Stripe | `sub_1MowQVLkdIwHu7ixeRlqHVzs` |
| `id_chargefy` | ID na Chargefy, vazio enquanto não criado | `sub_UsVYW1H9wWd7iaFt` |
| `status` | `pendente` (ainda não criado: aguardando envio, resposta ou decisão), `importado` (criado, sem conferência), `verificado` (criado e conferido), `falhou` (erro de validação ou conferência que não bateu), `ignorado` (fora da migração), `revertido` (desfeito) | `verificado` |
| `lote` | Valor de `migration_batch` | `2026-12-14-coorte-1` |
| `importado_em` | Data ISO 8601 da resposta `200` | `2026-12-14T15:30:00Z` |
| `observacao` | Sem vírgula. Hora da tentativa (`tentativa=2026-12-14T15:29:58Z`), revisão da chave (`rev=2`), motivo de falha com `code` e `X-Request-Id`, motivo de bloqueio, decisão do usuário | `sem cartao` |

Sequência de gravação por objeto, que torna a retomada segura:

1. Grave a linha como `pendente` antes do `POST`, com a hora da tentativa em `observacao`. Objeto bloqueado à espera de decisão também fica `pendente`, com o motivo e sem hora de tentativa: ele nunca foi enviado.
2. Envie o `POST` com a chave de idempotência.
3. Na resposta `200`, grave `id_chargefy`, `importado_em` e `status` igual a `importado`. Grave no disco a cada objeto, não ao fim do lote.
4. Faça a leitura de conferência. Se bater, `verificado`. Se não bater, `falhou`.

Retomada depois de uma interrupção:

1. Leia o de-para. Linhas `importado`, `verificado`, `ignorado` e `revertido` não são reenviadas.
2. Para linhas `pendente` com tentativa há menos de 24 horas: reenvie com a mesma chave e o mesmo corpo. Se o objeto já tinha sido criado, a API devolve a resposta guardada com `Idempotent-Replayed: true`.
3. Para linhas `pendente` com tentativa há 24 horas ou mais, ou sem hora conhecida: a chave não protege mais. Reconcilie antes de reenviar.
4. Para linhas `falhou` sem `id_chargefy`: leia a `observacao`, corrija a causa e reenvie com sufixo de revisão. Para linhas `falhou` com `id_chargefy`, o objeto existe: refaça só a conferência e resolva a diferença por atualização, sem criar de novo.

Reconciliação. Reconstrói os pares a partir do `metadata` gravado na Chargefy. Liste cada recurso com `limit=100` e `starting_after`, até `has_more` igual a `false`, e indexe por `metadata.source_id` os objetos com `metadata.migrated_from` igual a `stripe`:

| Objeto | Listagem | Observação |
| - | - | - |
| Clientes | `GET /v1/customers` | Para um cliente só, filtre por `email` ou por `document` |
| Produtos | `GET /v1/products` com `is_active=all` | Sem o filtro, só os ativos |
| Preços | `GET /v1/prices` com `is_active=all` | Sem o filtro, só os ativos |
| Descontos | `GET /v1/discounts` com `is_active=all` | Sem o filtro, só os ativos |
| Códigos | `GET /v1/discount-codes` | |
| Assinaturas | `GET /v1/subscriptions` com `status=all` | Sem o filtro, as canceladas não aparecem |
| Organizações | `GET /v1/organizations` | Só com chave de plataforma |

Custo da reconciliação: 48.000 clientes são 480 páginas, 4 minutos a 120 consultas por minuto. Cada página é uma consulta diferente por causa do cursor, então a cota de consulta repetida não se aplica.

Um `source_id` que aparece em dois objetos da Chargefy é uma duplicata. Pare, mostre os dois IDs ao usuário e desfaça o mais novo pela seção 11.

Quando a retomada acontece em outra sessão do agente: o plano preenchido e o de-para são toda a memória. Leia os dois antes de qualquer chamada e não refaça fases já marcadas como concluídas no plano.

## 10. Conferência do lote

Ao fim de cada lote, antes de avançar a coorte:

| Conferência | Como medir | Esperado |
| - | - | - |
| Contagem por objeto | Linhas `verificado` no de-para contra a listagem da Chargefy filtrada por `metadata.migration_batch` | Iguais |
| Falhas | Linhas `falhou` | Zero, ou cada uma com decisão do usuário anotada |
| Receita recorrente do lote | Soma de `unit_amount` vezes `quantity` das assinaturas ativas, normalizada por intervalo | Igual à soma do mesmo lote na exportação |
| Próximas cobranças | `next_billing_at` de cada assinatura contra o fim do período na Stripe | Iguais, ao segundo |
| Nenhuma cobrança feita | `latest_invoice` em todas as assinaturas do lote | `null` |
| Ambiente | `livemode` em uma amostra de 20 objetos | `false` no sandbox, `true` em produção |
| Amostra manual | 20 assinaturas abertas no Dashboard da Chargefy, lado a lado com a Stripe | Cliente, plano, valor e próxima cobrança iguais |

O tamanho da amostra é sugestão inicial, ajuste com o usuário. Registre os números no plano da migração.

## 11. Desfazer um lote

Desfazer serve para o sandbox e para um lote de produção que ainda não cobrou ninguém. Peça confirmação explícita ao usuário antes de qualquer `DELETE` em produção.

| Objeto | Chamada | Efeito | Webhook |
| - | - | - | - |
| Assinatura | `DELETE /v1/subscriptions/{id}`, com `void_open_invoices: true` quando há fatura em aberto | Cancela na hora. O registro continua, com `status: "canceled"` | `subscription.canceled` |
| Código de desconto | `DELETE /v1/discount-codes/{id}` | Remove se nunca foi aplicado. Senão, desativa com `is_active: false` | |
| Desconto | `DELETE /v1/discounts/{id}` | Remove se nunca foi aplicado. Senão, desativa com `is_active: false` | |
| Preço | `DELETE /v1/prices/{id}` | Remove se nunca foi usado. Senão, arquiva com `is_active: false` | `price.updated` no arquivamento |
| Produto | `DELETE /v1/products/{id}` | Remove se nunca foi usado. Senão, arquiva com `is_active: false` | `product.updated` no arquivamento |
| Cliente | `DELETE /v1/customers/{id}` | Some das listagens e da consulta por ID. O histórico financeiro é preservado internamente | `customer.deleted` |
| Organização filha | `DELETE /v1/organizations/{id}`, sem o header `Organization` | Só para organização nunca ativada e sem transação real em produção | |

Regras:

- Ordem inversa da importação: assinaturas, códigos, descontos, preços, produtos, clientes, organizações.
- Use `Idempotency-Key` também no `DELETE`: `mig-stripe-desfazer-<objeto>-<id_na_origem>`.
- Preço e produto usados por uma assinatura, mesmo cancelada, não são removidos: ficam arquivados. A resposta mostra qual dos dois aconteceu: `deleted: true` ou o objeto com `is_active: false`.
- A assinatura cancelada não volta a ficar ativa. Para importar de novo o mesmo `sub_...` da Stripe, grave a linha antiga como `revertido`, crie uma linha nova e use sufixo de revisão na chave.
- O `DELETE` da assinatura dispara `subscription.canceled`. O handler do cliente não pode revogar acesso por esse evento durante o desfazer: a assinatura continua valendo na Stripe. Antes de desfazer, confirme que o handler consulta o de-para e ignora objetos do lote em reversão.
- Grave `revertido` no de-para, com a data em `observacao`.
- A unicidade do documento vale entre clientes ativos, segundo o contrato. Antes de contar com isso, confirme no sandbox que o mesmo CPF pode ser criado de novo depois da remoção do cliente.

Em produção, depois que a primeira cobrança de uma assinatura importada foi feita pela Chargefy, não use este caminho. A volta passa a ser a de `references/plano-de-virada.md`, seção 6, assinatura por assinatura.

## 12. Plataformas e mais de uma conta

- Plataforma: cada conta conectada da Stripe vira uma organização filha. Todos os objetos do vendedor são criados com a chave de plataforma e o header `Organization` igual ao `org_...` dele. Sem o header, o objeto nasce na organização da própria plataforma.
- Um arquivo de de-para por organização filha, em `migracao/<org_id>/de-para-ids.csv`, ou um arquivo só com o `org_...` registrado em `observacao`. Os IDs de clientes e preços se repetem em formato entre organizações, e um `404` com `code: "resource_missing"` é o sintoma de ID usado na organização errada.
- A chave de plataforma tem 720 escritas por minuto somadas entre todas as organizações. O cálculo de tempo usa o total de objetos de todas elas: 61.480 objetos levam no mínimo 85 minutos e 23 segundos.
- Mais de uma conta da Stripe indo para a mesma organização da Chargefy: use uma pasta e um de-para por conta de origem, e registre a conta em `metadata.source_account`. O ID de cupom é escolhido pelo usuário na Stripe e pode se repetir entre contas: confira antes do lote e, havendo repetição, decida com o usuário qual cupom vale. Dois clientes com o mesmo documento, um em cada conta, caem na regra do `409` da seção 5.2.
- Sandbox e produção têm IDs diferentes para o mesmo objeto. Use um de-para por ambiente: `migracao/sandbox/de-para-ids.csv` e `migracao/producao/de-para-ids.csv`. O de-para do sandbox não serve para produção.

## 13. Pendências deste arquivo

- **P-02**: `A confirmar`. O corpo de `POST /v1/subscriptions` aceita `canceled_at`? O guia de importação usa o campo, e o contrato OpenAPI não o lista nas propriedades do corpo. Responde o produto da Chargefy. Até lá, teste a forma cancelada no sandbox antes de qualquer lote de histórico.
- **P-03**: `A confirmar`. `billing_cycle_anchor` é exigido na importação em teste? O contrato diz que o campo é obrigatório ao importar, e o guia mostra a forma em teste só com `trial_end`. Responde o produto da Chargefy.
- **P-07**: `A confirmar`. Como importar uma assinatura que está `past_due`, `unpaid` ou `paused` na Stripe? O guia cobre ativa, em teste e cancelada. Responde o produto da Chargefy.
- **P-08**: `A confirmar`. O modo de importação aceita `discount`, `cancel_at`, `cancel_at_period_end` e `items[].quantity` junto com `backdate_start_date`? E como informar o tempo que resta de um cupom `repeating` em curso? O contrato lista os campos na criação comum, sem exemplo no modo de importação. Responde o produto da Chargefy.
- **P-15**: `A confirmar`. Existe aumento temporário do limite de escritas para uma migração, e como pedir? Responde o produto da Chargefy, pelo canal `https://chargefy.io/conversar`.
- **P-21**: `A confirmar`. `POST /v1/prices` aceita `unit_amount` entre `1` e `499`? A descrição da operação diz `0` ou a partir de `500`, e a descrição do campo diz que valores positivos começam em `1`. Responde o produto da Chargefy.
