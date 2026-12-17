# Mapeamento de objetos: Iugu para Chargefy

**Para que serve:** dizer, campo a campo e status a status, o que cada objeto da Iugu vira na Chargefy e o que fazer com o que não tem destino.

**Quando ler:** na fase 2 (mapeamento), antes de escrever qualquer código novo de cobrança, e sempre que um campo do inventário não tiver destino claro.

**Resumo:**

- A Iugu gira em torno da fatura. A Chargefy separa payment intent, fatura e assinatura. Código que lê "status da fatura" para tudo precisa escolher o objeto certo.
- Plano da Iugu vira dois objetos: `product` e `price`. Assinatura aponta para `price`.
- IDs da Iugu têm 32 caracteres e não têm prefixo. IDs da Chargefy têm prefixo (`cus_`, `sub_`, `inv_`). O de-para fica no repositório do cliente.
- Datas mudam de dia civil (`2026-12-20`) para instante com fuso (`2026-12-20T12:00:00Z`). Valores continuam em centavos.
- Há 17 itens da Iugu sem equivalente no contrato da Chargefy. Cada um está na seção 15 com a ação concreta.
- Tudo aqui foi lido em 2026-12-14. O lado Chargefy vem do contrato OpenAPI. O lado Iugu vem das páginas de `dev.iugu.com`.

## Sumário

1. Como ler as tabelas
2. Diferença de modelo
3. Convenções da API lado a lado
4. Cliente
5. Forma de pagamento salva
6. Plano vira produto e preço
7. Assinatura
8. Fatura
9. Cobrança direta vira payment intent
10. Pix, boleto, multa, juros e desconto
11. Cartão e parcelamento
12. Reembolso
13. Contestação (chargeback)
14. Subconta, split, saque e antecipação
15. O que não tem equivalente
16. Pendências deste arquivo

## 1. Como ler as tabelas

As tabelas de campos têm seis colunas fixas. Uma linha por campo.

- `Origem (objeto.campo)`: campo da Iugu, como aparece no corpo ou na resposta da API.
- `Chargefy (objeto.campo)`: campo do contrato da Chargefy. `sem equivalente` quer dizer que o contrato não tem destino. Nesse caso a coluna `Transformação` traz a ação.
- `Fonte`: `I:` é um caminho em `https://dev.iugu.com/` (por exemplo, `I: reference/criar-cliente` é `https://dev.iugu.com/reference/criar-cliente`). `C:` é uma operação ou um objeto do contrato `https://docs.chargefy.io/openapi.json`, ou um caminho em `https://docs.chargefy.io/`.

Atenção ao nome dos campos da Chargefy: o campo de entrada nem sempre tem o nome do campo de resposta. Exemplo: `POST /v1/prices` recebe `product_id`, e o objeto `price` devolve `product`. Monte o corpo pelo contrato da operação, nunca pelo objeto de resposta.

## 2. Diferença de modelo

Na Iugu quase tudo gera uma fatura (`invoice`): a cobrança direta (`POST /v1/charge`) cria uma fatura, e cada ciclo de assinatura cria uma fatura. O status do dinheiro mora na fatura.

A Chargefy separa os papéis:

- `payment_intent` (`pi_*`): a intenção de cobrar um valor. É o objeto de uma venda avulsa por API.
- `charge` (`ch_*`): cada tentativa concreta de mover dinheiro.
- `invoice` (`inv_*`): o documento de cobrança com vencimento. Toda renovação de assinatura tem uma.
- `subscription` (`sub_*`): a recorrência, que aponta para um ou mais `price`.

Consequência prática: nas vendas avulsas o código passa a ler o payment intent. Na recorrência, lê a assinatura e a fatura.

Cuidado com o prefixo `ch_`: ele identifica uma cobrança (`charge`) e também começa as chaves secretas (`ch_test_`, `ch_live_`). Um ID de cobrança nunca tem `test_` nem `live_` depois do prefixo.

## 3. Convenções da API lado a lado

| Tema | Iugu | Chargefy | Fonte |
| --- | --- | --- | --- |
| Base | `https://api.iugu.com/v1` | `https://api.chargefy.io/v1` | I: reference/introdução-a-api. C: openapi.json |
| Autenticação | Token de API por HTTP Basic (token como usuário, senha vazia), por Bearer ou pelo parâmetro `api_token` | Cabeçalho `Authorization` com `Bearer` e a chave | I: reference/autenticação. C: api-reference/introduction |
| Teste e produção | Decidido pelo token: `test_token` ou `live_token` | Decidido pela chave: `ch_test_*` ou `ch_live_*`. A URL é a mesma. | I: reference/autenticação. C: api-reference/sandbox |
| Chave de front | `account_id` em `Iugu.setAccountID` | Chave publicável `pk_test_*` ou `pk_live_*` | I: docs/tokenizacao-de-cartao-de-credito. C: payments/save-card-for-later |
| Operações sensíveis | Assinatura RSA nos cabeçalhos `Request-Time`, `Signature` e `X-Signature-Token-Id` | Escopos da chave: `read`, `write`, `admin`. Plataforma: `platform_admin`. | I: docs/segurança. C: api-reference/introduction |
| Conta filha | Token próprio por subconta (`live_api_token`, `test_api_token`, `user_token`) | Uma chave de plataforma mais o cabeçalho `Organization: org_...` | I: reference/criar-subconta. C: POST /v1/organizations |
| Validade da chave | A partir de 31/01/2027, o token expira 90 dias depois de criado | Escolhida na criação: 1 dia, 7 dias, 30 dias ou sem expiração (padrão) | I: changelog/30112026-nova-política-de-expiração-dos-tokens-de-api. C: api-reference/introduction |
| Verbos | `GET`, `POST`, `PUT`, `DELETE` | `GET`, `POST` (cria e atualiza por mescla), `DELETE`. Não há `PUT` nem `PATCH`. | I: reference/introdução-a-api. C: openapi.json |
| Valores | Centavos (`price_cents`, `total_cents`, `value_cents`). Há campos formatados como texto (`"R$ 10,00"`) e o saque usa reais (`amount: 500.0`). | Inteiro em centavos (`amount`, `unit_amount`). Campos `_rate` em pontos-base (`3000` é 30%). | I: reference/listar-assinaturas, reference/pedido-de-saque. C: POST /v1/prices |
| Moeda | `BRL` | Só `brl`. Outra moeda devolve `400 unsupported_currency`. | I: reference/listar-plano. C: api-reference/errors |
| Datas | Dia civil `AAAA-MM-DD` em `due_date` e `expires_at`. Instantes com fuso `-03:00` em `created_at`. | Instante ISO 8601 com `Z` ou com offset. Data sem hora devolve `400`. | I: reference/listar-faturas. C: POST /v1/invoices |
| Paginação | `start` (quantos pular) e `limit`. Resposta com `items` e `totalItems`. | Cursor: `starting_after`, `ending_before`, `limit` de 1 a 100 (padrão 10). Resposta com `data` e `has_more`. | I: reference/paginação. C: api-reference/pagination |
| Idempotência | Cabeçalho `Idempotency-Key`, 24 horas, em rotas listadas (criar fatura, assinatura, cliente, cobrança direta, transferência) | Cabeçalho `Idempotency-Key` em `POST` e `DELETE`, até 255 caracteres, 24 horas | I: reference/chave-de-idempotência. C: api-reference/idempotency |
| Erros | `{ "errors": ... }`, com texto ou com objeto por campo | `{ "error": { "code", "message", "param", "type", "doc_url", "request_log_url" } }` | I: reference/erros. C: api-reference/errors |
| Limite de requisições | 50 por minuto no ambiente de teste. O limite de produção não está publicado (P-07). | Chave de organização: 120 leituras e 120 escritas por minuto, rajada de 40 em 10 segundos. `429` com `Retry-After`. | I: reference/introdução-a-api. C: api-reference/rate-limits |

## 4. Cliente

Na Iugu, `email` e `name` são obrigatórios. Na Chargefy, só `email`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `customer.id` | Texto de 32 caracteres sem prefixo (`6A7BE09792BA40CFB13AA504367E5E12`) | `customer.id` | Texto com prefixo `cus_` (`cus_QiCDEd21hLKBQKpM`) | Gerado pela Chargefy. Grave o par no de-para e o ID antigo em `metadata.source_id`. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.email` | Texto (`cliente@example.com`) | `customer.email` | Texto, obrigatório, gravado em minúsculas, não é único | Copie. | I: reference/criar-cliente. C: POST /v1/customers |
| `customer.name` | Texto, obrigatório | `customer.name` | Texto, opcional | Copie. | I: reference/criar-cliente. C: POST /v1/customers |
| `customer.cpf_cnpj` | Texto, com ou sem máscara (`11343675030`) | `customer.document` | Só dígitos: 11 (CPF) ou 14 (CNPJ). Único por organização. | Remova pontos, barra e hífen. Valide os dígitos verificadores antes de enviar. Repetido devolve `409 customer_document_exists`. | I: reference/criar-cliente. C: POST /v1/customers |
| `customer.cpf_cnpj` (tipo) | Não há campo de tipo | `customer.document_type` | `cpf` ou `cnpj` | Não envie: a Chargefy infere pelos 11 ou 14 dígitos. | C: POST /v1/customers |
| `customer.phone_prefix` | Texto com o DDD (`11`) | `customer.phone` | Texto em formato internacional (`+5511972312345`) | Monte `+55` + `phone_prefix` + `phone`. Número sem `+` é lido como brasileiro. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.phone` | Texto com o número (`972312345`) | `customer.phone` | Idem | Entra na mesma concatenação. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.zip_code` | Texto (`13056-344`) | `customer.billing_address.postal_code` | Texto, com ou sem máscara. Precisa combinar com `country`. | Copie. CEP que não combina com o país devolve `400 postal_code_country_mismatch`. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.street` | Texto (`Rua Antônio Nunes`) | `customer.billing_address.line1` | Texto | Junte `street` e `number`: `Rua Antônio Nunes, 60`. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.number` | Texto (`60`) | `customer.billing_address.line1` | Texto | Entra na mesma junção. Não há campo só para o número. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.complement` | Texto (`APTO 1702`) | `customer.billing_address.line2` | Texto | Junte `complement` e `district`: `APTO 1702, Vila Nova`. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.district` | Texto (bairro) | `customer.billing_address.line2` | Texto | Entra na mesma junção. Não há campo só para o bairro. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.city` | Texto (`Campinas`) | `customer.billing_address.city` | Texto | Copie. | I: reference/listar-cliente. C: POST /v1/customers |
| `customer.state` | Texto com a UF (`SP`) | `customer.billing_address.state` | Sigla da UF | Copie. | I: reference/listar-cliente. C: POST /v1/customers |
| (sem campo na Iugu) | Não se aplica | `customer.billing_address.country` | Código ISO de 2 letras (`BR`) | Envie `BR` para endereço brasileiro. | C: POST /v1/customers |
| `customer.notes` | Texto livre | `customer.metadata` | Texto de até 500 caracteres por chave | Grave na chave `notes`. Corte em 500 caracteres e registre no relatório os clientes cortados. | I: reference/listar-cliente. C: api-reference/metadata |
| `customer.custom_variables[]` | Lista de `{ "name": "My-var", "value": "var" }` | `customer.metadata` | Objeto de um nível, até 50 chaves, chave de 1 a 40 caracteres (`a-z`, `A-Z`, `0-9`, `_`, `-`, `.`), valor texto | Cada item vira uma chave. Troque espaço e acento do `name` por `_`. Registre no plano as chaves renomeadas. Quatro chaves já ficam ocupadas pela convenção de migração. | I: reference/criar-cliente. C: api-reference/metadata |
| `customer.cc_emails` | Texto com e-mails de cópia | sem equivalente | Não se aplica | Guarde no banco do cliente. Se a cópia for obrigatória, o sistema do cliente envia o próprio e-mail a partir de `invoice.finalized` (P-12). | I: reference/criar-cliente. C: POST /v1/customers |
| `customer.default_payment_method_id` | ID de 32 caracteres | sem equivalente | Não se aplica | Não migra. O cartão padrão nasce quando o cliente cadastra um cartão na Chargefy (`POST /v1/payment-methods/{id}/attach`). | I: reference/listar-cliente. C: POST /v1/payment-methods/{id}/attach |
| `customer.payment_methods[]` | Lista com dados mascarados do cartão | sem equivalente | Não se aplica | Não migra por API. Use para contar quantos clientes têm cartão salvo. | I: reference/listar-forma-de-pagamento. C: payments/save-card-for-later |
| `customer.proxy_payments_from_customer_id` | ID de 32 caracteres | sem equivalente | Não se aplica | Cartão compartilhado entre subcontas não existe. Cada organização tem os próprios clientes e cartões. | I: docs/compartilhar-forma-de-pagamento. C: POST /v1/customers |
| `customer.created_at` | Instante com fuso (`2025-04-03T12:04:38-03:00`) | `customer.metadata` | Texto | A Chargefy grava `created_at` com a data da importação. Guarde a data original na chave `source_created_at`. | I: reference/listar-cliente. C: POST /v1/customers |

Duplicados: se a Iugu tem dois clientes com o mesmo CPF ou CNPJ, o segundo `POST` na Chargefy devolve `409 customer_document_exists`. Decida antes da importação: fundir os dois num `cus_*` (os dois IDs antigos apontam para ele no de-para) ou corrigir o cadastro na origem.

## 5. Forma de pagamento salva

Um cartão salvo na Iugu não vira `pm_*` por chamada de API. Esta tabela serve para reescrever o fluxo de cadastro de cartão, não para copiar cartões.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `payment_method.id` | Texto de 32 caracteres sem prefixo | `payment_method.id` | Texto com prefixo `pm_` (`pm_3FnF2oJH3xBjRqB4`) | Não há conversão. O `pm_*` nasce de um `setup_intent` confirmado pelo próprio cliente. | I: reference/criar-forma-de-pagamento. C: POST /v1/setup-intents |
| `payment_method.token` | Token de uso único criado pelo iugu.js | `setup_intent.client_secret` | Texto devolvido por `POST /v1/setup-intents` | Troque `Iugu.createPaymentToken` por `confirmSetup` do Chargefy.js com o `client_secret`. | I: docs/tokenizacao-de-cartao-de-credito. C: payments/save-card-for-later |
| `payment_method.item_type` | `credit_card` | `payment_method.type` | `credit_card` é o único tipo salvo | Sem mudança de valor. | I: reference/criar-forma-de-pagamento. C: POST /v1/setup-intents |
| `payment_method.data.brand` | Texto (bandeira) | `payment_method.card.brand` | Texto (`visa`, `mastercard`) | Leia do novo `pm_*`. Não copie da Iugu. | I: reference/listar-forma-de-pagamento. C: payments/save-card-for-later |
| `payment_method.data.last_digits` | Texto com 4 dígitos | `payment_method.card.last4` | Texto com 4 dígitos | Leia do novo `pm_*`. | I: reference/listar-forma-de-pagamento. C: payments/save-card-for-later |
| `payment_method.data.month` | Número do mês | `payment_method.card.exp_month` | Número | Leia do novo `pm_*`. | I: reference/listar-forma-de-pagamento. C: payments/save-card-for-later |
| `payment_method.data.year` | Número do ano | `payment_method.card.exp_year` | Número | Leia do novo `pm_*`. | I: reference/listar-forma-de-pagamento. C: payments/save-card-for-later |
| `payment_method.data.holder_name` | Texto | `payment_method.billing_details.name` | Texto | Informado pelo cliente em `billing_details.name` no `confirmSetup`. | I: reference/listar-forma-de-pagamento. C: payments/save-card-for-later |
| `payment_method.set_as_default` | Booleano | sem equivalente | Não se aplica | Chame `POST /v1/payment-methods/{id}/attach` com `customer`: o cartão vira o padrão do cliente. | I: reference/criar-forma-de-pagamento. C: POST /v1/payment-methods/{id}/attach |
| `payment_method.description` | Texto livre | `payment_method.metadata` | Objeto de texto | Grave na chave `description`, se o produto exibe esse nome. | I: reference/criar-forma-de-pagamento. C: POST /v1/setup-intents |

Remover cartão: na Iugu é `DELETE /v1/customers/{customer_id}/payment_methods/{id}`. Na Chargefy é `POST /v1/payment-methods/{id}/detach`. O contrato não tem `DELETE` de payment method.

## 6. Plano vira produto e preço

Crie um `product` por plano e um `price` recorrente por combinação de plano e valor em uso.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `plan.id` | Texto de 32 caracteres (`CA1D0620A8434B2CABFF951A72EA70D6`) | `product.id` | Texto com prefixo `prod_` (`prod_MR4Wsq1PN633CAEv`) | Gerado. Grave no de-para com `objeto=product`. | I: reference/listar-plano. C: POST /v1/products |
| `plan.name` | Texto (`Plano Master`) | `product.name` | Texto, obrigatório | Copie. | I: reference/criar-plano. C: POST /v1/products |
| `plan.identifier` | Texto escolhido pelo cliente (`master_plan`) | `product.metadata` | Objeto de texto | Grave na chave `plan_identifier`. A Chargefy não tem identificador escolhido pelo cliente: o `price_*` é gerado. | I: reference/criar-plano. C: POST /v1/products |
| `plan.interval_type` | `weeks` ou `months` | `price.recurring.interval` | `day`, `week`, `month` ou `year` | `weeks` vira `week`. `months` vira `month`. | I: reference/criar-plano. C: POST /v1/prices |
| `plan.interval` | Inteiro de 1 a 599 | `price.recurring.interval_count` | Inteiro. Teto: 208 em `week`, 48 em `month`, 4 em `year`. | Copie. `months` com `interval` 12, 24, 36 ou 48 pode virar `year` com 1, 2, 3 ou 4. Acima do teto não há destino: seção 15. | I: reference/criar-plano. C: POST /v1/prices |
| `plan.prices[].value_cents` | Inteiro em centavos (`9900` é R$ 99,00) | `price.unit_amount` | Inteiro em centavos, de 0 a 999999999 | Copie. Mesma unidade. | I: reference/listar-plano. C: POST /v1/prices |
| `plan.prices[].currency` | `BRL` | `price.currency` | `brl` | Passe para minúsculas. | I: reference/listar-plano. C: POST /v1/prices |
| (sem campo na Iugu) | Não se aplica | `price.type` | `one_time` (padrão) ou `recurring` | Envie `recurring`. Sem isso o preço nasce avulso e a assinatura recusa. | C: POST /v1/prices |
| `plan.payable_with` | Lista com `pix`, `credit_card`, `bank_slip` | sem equivalente | Não se aplica | O preço não guarda meio de pagamento. A escolha vai para `subscription.collection_method`. | I: reference/criar-plano. C: POST /v1/prices |
| `plan.features[]` | Lista de `{ "name", "identifier", "value" }` | `product.marketing_features[]` | Lista de `{ "name" }`, até 15 itens, nome de até 80 caracteres | Copie só o `name`. É texto de vitrine. A regra de acesso por funcionalidade continua no sistema do cliente, lida de `identifier` e `value`. | I: reference/listar-plano. C: POST /v1/products |
| `plan.billing_days` | Inteiro: dias antes do vencimento em que a fatura nasce | sem equivalente | Não se aplica | Na Chargefy é configuração da organização, de 0 a 30 dias, padrão 3, e vale para renovação por fatura. Ajuste no Dashboard, em Configurações, Assinaturas e faturas, Assinaturas. | I: reference/criar-plano. C: payments/import-subscriptions |
| `plan.max_cycles` | Inteiro. `0` é sem fim. | `subscription.cancel_at` | Instante ISO 8601 no futuro | Calcule por assinatura. Veja a linha de `max_cycles` na seção 7. | I: reference/criar-plano. C: POST /v1/subscriptions |
| `plan.invoice_max_installments` | Inteiro de 1 a 12 | `subscription.payment_settings` | Objeto com `payment_method_options.credit_card.installments.plan` (`type: "fixed_count"`, `interval: "month"`, `count` de 2 a 21) | Só para assinatura nova com parcelamento fixo. O número de parcelas escolhido pelo comprador a cada fatura não tem destino. | I: reference/criar-plano. C: POST /v1/subscriptions |

Regras do preço na Chargefy que mudam a migração:

- `price.unit_amount` aceita de `0` a `999999999`. Valor positivo pode começar em `1`. O mínimo cobrável é validado no pagamento, não no cadastro: um valor baixo demais devolve `400 amount_too_small` na hora de cobrar.
- Os campos financeiros de um preço não mudam depois de criado. Para mudar o valor, crie outro preço e desative o antigo com `is_active: false`.
- Todos os itens de uma assinatura precisam da mesma moeda e do mesmo intervalo.

## 7. Assinatura

### 7.1 Campos

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `subscription.id` | Texto de 32 caracteres (`282BF13F9DBF4D3D8C5D344FEA370F78`) | `subscription.id` | Texto com prefixo `sub_` (`sub_SjGBCQXo6DDSQ97Z`) | Gerado. Grave no de-para e em `metadata.source_id`. | I: reference/listar-assinaturas. C: POST /v1/subscriptions |
| `subscription.customer_id` | Texto de 32 caracteres | `subscription.customer` | `cus_*`, obrigatório | Troque pelo `cus_*` do de-para. Sem linha no de-para, não importe a assinatura. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.plan_identifier` | Texto escolhido pelo cliente (`basicplan`) | `subscription.items[].price` | `price_*` de um preço recorrente | Troque pelo `price_*` do de-para, buscado por plano e valor. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.price_cents` | Inteiro em centavos (`1000` é R$ 10,00) | `price.unit_amount` | Inteiro em centavos | Define qual preço usar. Se for diferente do valor do plano, crie um segundo preço no mesmo produto. | I: reference/listar-assinaturas. C: POST /v1/prices |
| `subscription.expires_at` | Dia civil (`2026-12-20`) | `subscription.billing_cycle_anchor` | Instante ISO 8601 no futuro (`2026-12-20T12:00:00Z`) | Acrescente a hora. Sugestão inicial, ajuste com o usuário: `T12:00:00Z`, que é 09:00 em Brasília e mantém o mesmo dia. Data no passado devolve `400`. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.cycled_at` | Dia civil (`2026-11-20`) | `subscription.backdate_start_date` | Instante ISO 8601 no passado (`2026-11-20T12:00:00Z`) | Use `expires_at` menos um intervalo do plano. Compare com `cycled_at` e registre as diferenças (P-08). | I: reference/listar-assinaturas. C: POST /v1/subscriptions |
| (sem campo na Iugu) | Não se aplica | `subscription.proration_behavior` | `none` na importação | Envie sempre `none`. Confirma que o período atual não é cobrado de novo. | C: payments/import-subscriptions |
| `subscription.created_at` | Instante com fuso (`2024-04-29T12:03:57-03:00`) | `subscription.metadata` | Texto | Grave na chave `source_created_at`. `subscription.start_date` recebe o valor de `backdate_start_date`, não a data original. | I: reference/listar-assinaturas. C: POST /v1/subscriptions |
| `subscription.payable_with` | Lista com `credit_card`, `bank_slip`, `pix`, ou `all` | `subscription.collection_method` | `charge_automatically` ou `send_invoice` | Na importação sem cartão, não envie o campo: a assinatura fica em `send_invoice`. Com `pm_*` em `default_payment_method`, fica `charge_automatically`. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| (sem campo na Iugu) | Não se aplica | `subscription.days_until_due` | Inteiro. Padrão `0`: vence na emissão. Só com `send_invoice`. | Na importação, defina depois de criar, com `POST /v1/subscriptions/{id}`. Sugestão inicial, ajuste com o usuário: o prazo que o boleto ou o Pix já tem hoje para o cliente final. | C: POST /v1/subscriptions/{id} |
| `subscription.subitems[]` (`recurrent: true`) | Lista de `{ "description", "quantity", "price_cents", "recurrent" }` | `subscription.items[]` | Item com `price` ou `price_data`, mais `quantity` | Cada subitem recorrente vira um item extra. Com `price_data`, só `recurring.interval` é obrigatório. O intervalo tem de ser o do plano. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.subitems[]` (`recurrent: false`) | Mesmo formato, cobrado uma vez | `subscription.add_invoice_items[]` | Item com `price` ou `price_data` avulso | Subitem já cobrado na Iugu: não migre. Subitem ainda não cobrado: emita uma fatura avulsa (`POST /v1/invoices`) em vez de usar o campo, porque a importação não gera primeira fatura (P-10). | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.subitems[]` (`price_cents` negativo) | Inteiro negativo em centavos | `subscription.discount` | ID de um `discount` | Crie o desconto com `POST /v1/discounts` (`name`, `type`, `amount_off`, `duration`) e envie o ID. Confira o valor da primeira fatura no sandbox. | I: reference/criar-assinatura. C: POST /v1/discounts |
| `subscription.custom_variables[]` | Lista de `{ "name", "value" }` | `subscription.metadata` | Objeto de texto | Mesma regra do cliente. | I: reference/criar-assinatura. C: api-reference/metadata |
| `subscription.max_cycles` | Inteiro. `0` é sem fim. | `subscription.cancel_at` | Instante ISO 8601 no futuro | Para `max_cycles` maior que zero: liste as assinaturas e confirme a data final de cada uma com o usuário antes de importar (P-09). | I: reference/listar-assinaturas. C: POST /v1/subscriptions |
| `subscription.cycles_count` | Inteiro | `subscription.metadata` | Texto | Grave na chave `source_cycles_count` para conferência. | I: reference/listar-assinaturas. C: api-reference/metadata |
| `subscription.in_trial` | Booleano ou nulo | `subscription.trial_end` | Instante ISO 8601 no futuro | A Iugu não publica um campo com o fim do trial. Use `expires_at` (primeira cobrança) como fim do trial e confirme por amostra com o usuário (P-08). Não envie `billing_cycle_anchor` junto. | I: reference/listar-assinaturas. C: payments/import-subscriptions |
| `subscription.suspended` | Booleano | `subscription.pause_collection` | Objeto `{ "behavior", "resumes_at" }`, com `behavior` em `void`, `keep_as_draft` ou `mark_uncollectible` | Decisão de negócio por assinatura. Veja 7.3. | I: reference/suspender-assinatura. C: POST /v1/subscriptions/{id} |
| `subscription.splits[]` | Lista de regras com `recipient_account_id`, `cents`, `percent` | `subscription.affiliates[]` | Lista de `{ "affiliation", "affiliate_fee_rate" }`, até 8 itens | Só percentual. `percent` vezes 100 vira `affiliate_fee_rate`. Regra em centavos não tem destino: seção 15. | I: reference/split-por-assinatura. C: POST /v1/subscriptions |
| `subscription.only_on_charge_success` | Booleano | `subscription.payment_behavior` | `allow_incomplete`, `default_incomplete` ou `error_if_incomplete` | Só para assinatura nova: `true` vira `error_if_incomplete`. Na importação não há primeira cobrança. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.suspend_on_invoice_expired` | Booleano | sem equivalente | Não se aplica | A falha de renovação segue a recuperação de receita da organização: a assinatura vai para `past_due` e há novas tentativas. Ajuste a regra de acesso do cliente para ler `status`. | I: reference/criar-assinatura. C: payments/revenue-recovery |
| `subscription.two_step` | Booleano | sem equivalente | Não se aplica | Assinatura não tem captura manual. Se a análise prévia for obrigatória, faça antes de criar a assinatura. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.automatic_pix` | Booleano | sem equivalente | Não se aplica | Renovação por Pix vira fatura a pagar (`send_invoice`). Avise os clientes dessa coorte. | I: docs/pix-automático. C: payments/import-subscriptions |
| `subscription.credits_based` | Booleano | sem equivalente | Não se aplica | Redesenho. Veja 7.4. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.credits_cycle` | Inteiro | sem equivalente | Não se aplica | Idem. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.credits_min` | Inteiro | sem equivalente | Não se aplica | Idem. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| `subscription.ignore_due_email` | Booleano | sem equivalente | Não se aplica | Os e-mails da assinatura seguem a configuração da organização no Dashboard. Revise essa configuração antes da primeira coorte. | I: reference/criar-assinatura. C: POST /v1/subscriptions |

### 7.2 Ações

| Ação na Iugu | Ação na Chargefy | Diferença que quebra código | Fonte |
| --- | --- | --- | --- |
| `PUT /v1/subscriptions/{id}` | `POST /v1/subscriptions/{id}` | Atualiza por mescla. `metadata` é trocado por inteiro. | I: reference/alterar-assinatura. C: POST /v1/subscriptions/{id} |
| Alterar `expires_at` | sem equivalente | No update, `billing_cycle_anchor` só aceita `unchanged` ou `now`. Data específica só na criação. Para mudar a data: cancele e crie de novo. | I: reference/alterar-assinatura. C: POST /v1/subscriptions/{id} |
| `POST /v1/subscriptions/{id}/suspend` | `POST /v1/subscriptions/{id}` com `pause_collection` | O status segue `active`. O ciclo continua e a fatura de cada ciclo nasce com o destino do `behavior`. | I: reference/suspender-assinatura. C: POST /v1/subscriptions/{id} |
| `POST /v1/subscriptions/{id}/activate` | `POST /v1/subscriptions/{id}` com `pause_collection: null` | `POST /v1/subscriptions/{id}/resume` só age em `status: "paused"`. Em outro status devolve `200` sem mudar nada. | I: reference/ativar-assinatura. C: POST /v1/subscriptions/{id}/resume |
| `POST /v1/subscriptions/{id}/change_plan/{plan_identifier}` | `POST /v1/subscriptions/{id}` com `items` e `proration_behavior` | Troca de intervalo devolve `subscription_interval_change_not_supported`. | I: reference/alterar-o-plano. C: api-reference/errors |
| `GET /v1/subscriptions/{id}/change_plan_simulation/{plan_identifier}` | `POST /v1/invoice-previews` | Simula o valor antes de aplicar. | I: reference/simular-alteração-de-plano. C: POST /v1/invoice-previews |
| `DELETE /v1/subscriptions/{id}` | `DELETE /v1/subscriptions/{id}` | Na Iugu remove o registro. Na Chargefy o registro fica com `status: "canceled"`. | I: reference/remover-assinatura. C: DELETE /v1/subscriptions/{id} |
| `PUT /v1/subscriptions/{id}/add_credits` e `/remove_credits` | sem equivalente | Veja 7.4. | I: reference/adicionar-créditos. C: openapi.json |

### 7.3 Estados

A Iugu não tem um campo `status` na assinatura. Ela usa os booleanos `active`, `suspended` e `in_trial`, e o filtro `status_filter` (`active`, `suspended`, `due`). A Chargefy usa `subscription.status`, com oito valores: `incomplete`, `incomplete_expired`, `trialing`, `active`, `past_due`, `unpaid`, `paused`, `canceled`.

| Estado na Iugu | Como reconhecer | `subscription.status` na Chargefy | Ação de migração | Fonte |
| --- | --- | --- | --- | --- |
| Ativa | `active: true`, `suspended: false`, `expires_at` no futuro | `active` | Importe com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. | I: reference/listar-assinaturas. C: payments/import-subscriptions |
| Em trial | `in_trial: true` | `trialing` | Importe com `backdate_start_date`, `trial_end` e `proration_behavior: "none"`. Sem cartão, ao fim do trial a assinatura passa para `past_due` até a fatura ser paga. | I: reference/listar-assinaturas. C: payments/import-subscriptions |
| Suspensa | `suspended: true` | `canceled` | Padrão: importe como histórico, com `canceled_at` no passado. Não gera cobrança, renovação nem webhook. Se o usuário quer reativar depois, crie assinatura nova na reativação. | I: reference/suspender-assinatura. C: payments/import-subscriptions |
| Suspensa, com volta agendada | `suspended: true` e decisão do usuário de manter | `active` | Importe como ativa e, em seguida, envie `pause_collection` com `behavior: "void"`. Confirme com o usuário antes. | I: reference/suspender-assinatura. C: POST /v1/subscriptions/{id} |
| Vencida | Aparece em `status_filter=due`: `expires_at` no passado | `past_due` | Não importe ainda. Resolva a fatura na Iugu (paga, cancelada ou expirada). A importação exige próxima cobrança no futuro. | I: reference/listar-assinaturas. C: payments/import-subscriptions |
| Expirada | Gatilho `subscription.expired`: não haverá mais cobrança | `canceled` | Importe como histórico com `canceled_at`, ou não importe. Decisão do usuário. | I: docs/gatilhos-assinatura. C: payments/import-subscriptions |
| Removida | `GET /v1/subscriptions/{id}` devolve `404` | `canceled` | Não há o que exportar. Se o banco do cliente ainda tem o registro, marque como encerrado sem importar. | I: reference/remover-assinatura. C: payments/import-subscriptions |
| `active: false` sem suspensão | `active: false`, `suspended: false` | `incomplete` | Não importe. Separe a lista e pergunte ao usuário o que significam no negócio dele (P-08). | I: reference/listar-assinaturas. C: POST /v1/subscriptions |

Status da Chargefy que só aparecem depois da virada e que o código novo precisa tratar: `incomplete` (primeira fatura ainda não paga), `incomplete_expired` (a primeira fatura não foi paga no prazo), `unpaid` (as tentativas automáticas acabaram) e `paused` (trial terminou sem cartão, com `trial_settings.end_behavior.missing_payment_method: "pause"`).

### 7.4 Assinatura por créditos

Na Iugu: `credits_based: true`, com `price_cents` (valor da recarga), `credits_cycle` (créditos somados por ciclo) e `credits_min` (saldo que dispara a cobrança). O saldo muda por `add_credits` e `remove_credits`.

O contrato da Chargefy não tem objeto de crédito pré-pago. O recurso mais próximo é o item medido: `usage_type: "metered"` no item da assinatura e registros em `POST /v1/subscription-item-usage-records`. O modelo é o inverso: na Iugu o cliente paga antes e consome; no item medido ele consome e paga no fim do período. Trate como redesenho de produto, com decisão do usuário. Não importe assinatura por créditos como assinatura comum.

## 8. Fatura

Faturas não são importadas. Esta seção serve para reescrever o código que cria e lê faturas novas, e para decidir o que fazer com as faturas em aberto.

### 8.1 Campos

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `invoice.id` | Texto de 32 caracteres (`ACD03D71D16249BAB49FC89EB6F8516F`) | `invoice.id` | Texto com prefixo `inv_` (`inv_x3f1EGp1cAaJbvb4`) | Gerado. | I: reference/listar-faturas. C: POST /v1/invoices |
| `invoice.email` | Texto, obrigatório | `invoice.customer` | `cus_*`, obrigatório | A fatura da Chargefy exige cliente cadastrado. Localize por `GET /v1/customers?email=` ou crie antes. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.customer_id` | Texto de 32 caracteres | `invoice.customer` | `cus_*` | Troque pelo de-para. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.items[].description` | Texto | `invoice.line_items[].description` | Texto | Copie. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.items[].quantity` | Inteiro | `invoice.line_items[].quantity` | Inteiro maior ou igual a 1 | Copie. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.items[].price_cents` | Inteiro em centavos | `invoice.line_items[].price_data.unit_amount` | Inteiro em centavos | Copie. Com item de catálogo, use `line_items[].price`. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.due_date` | Dia civil (`2026-12-20`) | `invoice.days_until_due` | Inteiro de dias a partir da criação | Calcule a diferença em dias. O vencimento é ancorado ao meio-dia UTC. Alternativa: `due_date` como instante (`2026-12-20T12:00:00Z`). Os dois juntos devolvem erro. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.payable_with` | `all`, `credit_card`, `bank_slip`, `pix`, ou lista | `invoice.payment_method_types` | Lista com `pix`, `boleto`, `credit_card` | `bank_slip` vira `boleto`. `all` vira omitir o campo: valem os meios habilitados na organização. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.fines` | Booleano | `invoice.late_fee` | Objeto `{ "type", "value" }` | `true` com `late_payment_fine` vira `type: "percentage"`. Só em fatura avulsa. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.late_payment_fine` | Percentual (`2` é 2%) | `invoice.late_fee.value` | Número. Com `type: "percentage"`, `2` é 2%. | Copie. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.late_payment_fine_cents` | Inteiro em centavos | `invoice.late_fee.value` | Número. Com `type: "fixed"`, centavos. | Copie e envie `type: "fixed"`. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.per_day_interest` | Booleano: 1% ao mês pro rata | `invoice.interest.percent_per_month` | Número (`1` é 1% ao mês, acumula por dia) | `true` sem valor próprio vira `1`. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.per_day_interest_value` | Percentual informado | `invoice.interest.percent_per_month` | Número | Não converta no automático. Confirme com o financeiro do usuário a taxa mensal e grave essa taxa (P-11). | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.per_day_interest_cents` | Inteiro em centavos por dia | sem equivalente | Não se aplica | Juros em valor fixo por dia não têm campo. Converta para percentual ao mês com o financeiro do usuário, ou abra mão. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.discount_cents` | Inteiro em centavos | `invoice.line_items[].amount_discount` | Inteiro em centavos, só com `price_data` | Aplique no item. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.early_payment_discounts[]` | Lista de `{ "days", "percent" }` ou `{ "days", "value_cents" }` | sem equivalente | Não se aplica | Seção 15, item 1. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.expires_in` | Texto com o número de dias após o vencimento, de `0` a `120` | `invoice.allow_late_payment` | Booleano | `0` vira `false`. Qualquer número maior vira `true`. Não há número de dias por fatura. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.bank_slip_extra_due` | Texto com o número de dias, de `1` a `120` | `invoice.allow_late_payment` | Booleano | Mesmo tratamento. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.custom_variables[]` | Lista de `{ "name", "value" }` | `invoice.metadata` | Objeto de texto | Mesma regra do cliente. | I: reference/criar-fatura. C: api-reference/metadata |
| `invoice.order_id` | Texto | `invoice.metadata` | Texto | Grave na chave `order_id`. | I: reference/criar-fatura. C: api-reference/metadata |
| `invoice.external_reference` | Texto de até 60 caracteres | `invoice.metadata` | Texto | Grave na chave `external_reference`. Não há busca por esse valor: guarde o `inv_*` no banco do cliente. | I: reference/criar-fatura. C: api-reference/metadata |
| `invoice.subscription_id` | Texto de 32 caracteres | `invoice.subscription` | `sub_*` | Troque pelo de-para. Obrigatório quando `collection_method` é `charge_automatically`. | I: reference/listar-faturas. C: POST /v1/invoices |
| `invoice.return_url` | URL | `checkout_session.success_url` | URL | A fatura não tem URL de retorno. Se o retorno é obrigatório, use checkout hospedado. | I: reference/criar-fatura. C: POST /v1/checkout-sessions |
| `invoice.expired_url` | URL | `checkout_session.cancel_url` | URL | Idem. | I: reference/criar-fatura. C: POST /v1/checkout-sessions |
| `invoice.notification_url` | URL | sem equivalente | Não se aplica | Os eventos saem pelos endpoints de webhook da organização. Cadastre um endpoint e roteie pelo `metadata`. | I: reference/criar-fatura. C: POST /v1/webhook-endpoints |
| `invoice.splits[]` | Lista de regras | `invoice.affiliates[]` | Lista de `{ "affiliation", "affiliate_fee_rate" }` | Só percentual. | I: reference/split-por-fatura. C: POST /v1/invoices |
| `invoice.max_installments_value` | Inteiro | `invoice.payment_settings` | Objeto com o plano fixo de parcelas | Só parcelamento fixo. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.ignore_due_email` | Booleano | `invoice.delivery` | `chargefy` (padrão) ou `manual` | `true` vira `manual`: o sistema do cliente entrega o link. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.ignore_canceled_email` | Booleano | sem equivalente | Não se aplica | Sem campo por fatura. Revise os e-mails da organização no Dashboard. | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.cc_emails` | Texto | sem equivalente | Não se aplica | Envie a cópia pelo sistema do cliente (P-12). | I: reference/criar-fatura. C: POST /v1/invoices |
| `invoice.soft_descriptor_light` | Texto de até 12 caracteres | `invoice.statement_descriptor` | Texto | Copie. | I: reference/erros. C: POST /v1/invoices |
| `invoice.secure_url` | URL (`https://checkout.iugu.com/invoices/...`) | `invoice.hosted_invoice_url` | URL | Troque o campo lido. Links antigos já enviados continuam apontando para a Iugu. | I: reference/listar-faturas. C: POST /v1/invoices |
| `invoice.total_cents` | Inteiro em centavos | `invoice.amount_total` | Inteiro em centavos | Campo de leitura. | I: reference/listar-faturas. C: POST /v1/invoices |
| `invoice.paid_at` | Instante | `invoice.paid_at` | Instante ISO 8601 | Campo de leitura. | I: reference/listar-faturas. C: POST /v1/invoices |
| `invoice.ensure_workday_due_date` | Booleano | sem equivalente | Não se aplica | Calcule o dia útil no sistema do cliente antes de enviar `due_date`. | I: reference/criar-fatura. C: POST /v1/invoices |

### 8.2 Ações

| Ação na Iugu | Ação na Chargefy | Fonte |
| --- | --- | --- |
| `PUT /v1/invoices/{id}/cancel` | `POST /v1/invoices/{id}/void` | I: reference/cancelar. C: POST /v1/invoices/{id}/void |
| `POST /v1/invoices/{id}/refund` | `POST /v1/refunds` com `payment_intent` ou `charge` | I: reference/reembolsar-fatura. C: POST /v1/refunds |
| `PUT /v1/invoices/{id}/externally_pay` | `POST /v1/invoices/{id}/pay` com `paid_out_of_band: true` | I: reference/considerar-fatura-paga-externamente. C: POST /v1/invoices/{id}/pay |
| `POST /v1/invoices/{id}/duplicate` (segunda via) | `POST /v1/payment-intents/{id}/regenerate_boleto`, ou nova fatura | I: reference/gerar-segunda-via. C: POST /v1/payment-intents/{id}/regenerate_boleto |
| `PUT /v1/invoices/{id}/change_due_date` | `POST /v1/invoices/{id}` com `due_date` ou `days_until_due` | I: reference/alterar-vencimento-da-fatura. C: POST /v1/invoices/{id} |
| `POST /v1/invoices/{id}/capture` | `POST /v1/payment-intents/{id}/capture` | I: reference/capturar-fatura. C: POST /v1/payment-intents/{id}/capture |
| Enviar por e-mail | `POST /v1/invoices/{id}/send` | I: reference/criar-fatura. C: POST /v1/invoices/{id}/send |
| Emitir boleto da fatura | `POST /v1/invoices/{id}/issue_boleto` | C: POST /v1/invoices/{id}/issue_boleto |
| Marcar como incobrável | `POST /v1/invoices/{id}/mark_uncollectible` | C: POST /v1/invoices/{id}/mark_uncollectible |

### 8.3 Status

A Iugu documenta 13 valores em `invoice.status`: 11 na página de status e mais 2 que aparecem nos gatilhos (`authorized` e `partially_refunded`). A Chargefy tem 5 em `invoice.status`: `draft`, `open`, `paid`, `uncollectible`, `void`.

| `invoice.status` na Iugu | Significado na Iugu | Equivalente na Chargefy | Ação de migração | Fonte |
| --- | --- | --- | --- | --- |
| `draft` | Fatura ainda não gerada | `invoice.status` = `draft` | Não migre. Recrie na Chargefy se ainda fizer sentido. | I: reference/status. C: POST /v1/invoices |
| `pending` | Ainda não paga | `invoice.status` = `open` | Deixe vencer ou receber na Iugu. Não recrie na Chargefy: o cliente final já tem o link, o boleto ou o Pix. | I: reference/status. C: POST /v1/invoices |
| `paid` | Pix feito, boleto compensado ou cartão capturado | `invoice.status` = `paid` | Não migra. Histórico fica na Iugu e no banco do cliente. | I: reference/status. C: migrate |
| `externally_paid` | Paga por fora da Iugu | `invoice.status` = `paid` | Não migra. No código novo, o equivalente é `POST /v1/invoices/{id}/pay` com `paid_out_of_band: true`. | I: reference/status. C: POST /v1/invoices/{id}/pay |
| `partially_paid` | Só parte do boleto foi paga | sem equivalente | Resolva na Iugu antes de virar a assinatura. O contrato não tem pagamento parcial de fatura. | I: reference/status. C: POST /v1/invoices |
| `canceled` | Cancelada | `invoice.status` = `void` | Não migra. Atenção: na Iugu, `canceled` ainda pode virar `paid`. Mantenha o receptor de gatilhos. | I: reference/status. C: POST /v1/invoices/{id}/void |
| `expired` | Passou do limite depois do vencimento | `invoice.status` = `void` | Não migra. Atenção: na Iugu, `expired` ainda pode virar `paid`. Se o cliente final ainda deve, emita cobrança nova na Chargefy só depois de decidir com o usuário. | I: reference/status. C: POST /v1/invoices/{id}/void |
| `in_analysis` | Primeira etapa da cobrança em duas etapas | `payment_intent.status` = `requires_capture` | Capture ou cancele na Iugu antes de virar. | I: reference/status. C: POST /v1/payment-intents/{id}/capture |
| `authorized` | Cartão autorizado, ainda não capturado | `payment_intent.status` = `requires_capture` | Idem. | I: docs/gatilhos-fatura. C: POST /v1/payment-intents/{id}/capture |
| `refunded` | Pagador teve o valor devolvido | `refund.status` = `succeeded` | Não migra. Na Chargefy a fatura segue `paid` e o reembolso é um objeto `re_*`. | I: reference/status. C: POST /v1/refunds |
| `partially_refunded` | Parte do valor devolvida | `refund.status` = `succeeded` | Idem. O valor fica em `refund.amount`. | I: docs/gatilhos-fatura. C: POST /v1/refunds |
| `in_protest` | Compra não reconhecida, só cartão | `dispute.status` = `needs_response` | Não migra. A contestação corre na Iugu até o fim. | I: reference/status. C: openapi.json |
| `chargeback` | Contestação perdida, sem recurso | `dispute.status` = `lost` | Não migra. | I: reference/status. C: openapi.json |

Transições da Iugu que pegam de surpresa: `canceled` para `paid`, `expired` para `paid`, `partially_paid` para `paid`, `in_protest` para `paid`. Por isso o receptor de gatilhos da Iugu fica no ar até o fim do período em paralelo.

## 9. Cobrança direta vira payment intent

`POST /v1/charge` na Iugu cobra cartão ou emite boleto, e cria uma fatura por trás. Na Chargefy, a venda avulsa por API é `POST /v1/payment-intents`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `charge.token` | Token de uso único do iugu.js | `payment_intent.payment_method` | `pm_*` de cartão salvo | Cartão novo: crie o payment intent no servidor e confirme no navegador com Chargefy.js. O número do cartão não passa pelo servidor do cliente. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.customer_payment_method_id` | Texto de 32 caracteres | `payment_intent.payment_method` | `pm_*`. Exige `customer`. | Use o `pm_*` novo do cliente. O ID antigo não vale. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.customer_id` | Texto de 32 caracteres | `payment_intent.customer` | `cus_*` | Troque pelo de-para. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.items[]` | Lista de `{ "description", "quantity", "price_cents" }` | `payment_intent.amount` | Inteiro positivo em centavos | Some `quantity` vezes `price_cents`. O payment intent não tem itens. Se os itens são obrigatórios, use fatura ou checkout hospedado. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| (sem campo na Iugu) | Não se aplica | `payment_intent.currency` | `brl` | Envie `brl`. | C: POST /v1/payment-intents |
| (sem campo na Iugu) | Não se aplica | `payment_intent.confirm` | Booleano, padrão `false` | Envie `true` para criar e cobrar na mesma chamada. | C: POST /v1/payment-intents |
| `charge.method` | `bank_slip` para boleto | `payment_intent.payment_method_types` | Lista com `credit_card` ou `pix` | Boleto não nasce de payment intent direto. Use fatura (`POST /v1/invoices/{id}/issue_boleto`) ou checkout hospedado. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.months` | Inteiro de 2 a 12 (parcelas). À vista, o campo não é enviado. | `payment_intent.payment_method_options.credit_card.installments.count` | Inteiro de 1 a 21, limitado ao máximo da venda. Sem o campo, 1 parcela. | Copie. Veja a seção 11 para o valor mínimo da parcela. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.email` | Texto | `payment_intent.customer` | `cus_*` | Crie ou localize o cliente antes. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.order_id` | Texto | `payment_intent.metadata` | Texto | Grave na chave `order_id`. Use o mesmo valor para montar o `Idempotency-Key`. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| Cobrança em duas etapas (configuração da conta, sem campo no corpo) | Ligada no painel. A fatura fica autorizada até `POST /v1/invoices/{id}/capture`. Sem ação em 7 dias corridos, a Iugu cancela. | `payment_intent.capture_method` | `automatic` (padrão) ou `manual` | Envie `manual` por pagamento. Ele fica em `requires_capture` até `POST /v1/payment-intents/{id}/capture`. | I: docs/cobrança-em-duas-etapas. C: POST /v1/payment-intents |
| `charge.invoice_id` | Texto de 32 caracteres: paga uma fatura que já existe | `invoice.default_payment_method` | `pm_*` | Para pagar uma fatura aberta com cartão salvo: `POST /v1/invoices/{id}/pay` com `payment_method`. | I: reference/cobranca-direta. C: POST /v1/invoices/{id}/pay |
| `charge.discount_cents` | Inteiro em centavos | `payment_intent.amount` | Inteiro em centavos | Subtraia o desconto antes de enviar `amount`. O payment intent não tem campo de desconto. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.payer` | Objeto com `cpf_cnpj`, `name` e `address` | `payment_intent.customer` | `cus_*` | Os dados do pagador ficam no cliente (`document`, `billing_address`). | I: reference/cobranca-direta. C: POST /v1/customers |
| `charge.soft_descriptor_light` | Texto de até 12 caracteres | sem equivalente | Não se aplica | `POST /v1/payment-intents` não tem campo de descritor. O nome na fatura do cartão é o da organização: Dashboard, Configurações → Organização → Nome na fatura, de 5 a 22 caracteres, gravado em maiúsculas e sem acento. Troca do nome por cobrança: P-14. | I: reference/cobranca-direta. C: payments/cards |
| `charge.keep_dunning` | Booleano: mantém a fatura depois de uma falha | sem equivalente | Não se aplica | O payment intent que falha continua existindo e aceita nova confirmação. Não há o que configurar. | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| `charge.bank_slip_extra_days` | Inteiro de dias | `invoice.days_until_due` | Inteiro de dias | Boleto nasce de fatura: o prazo vai no vencimento da fatura. | I: reference/cobranca-direta. C: POST /v1/invoices |

`payment_intent.status` tem sete valores: `requires_payment_method`, `requires_confirmation`, `requires_action`, `processing`, `requires_capture`, `succeeded`, `canceled`. O equivalente a "fatura paga" numa venda avulsa é `succeeded`.

`POST /v1/charge_two_credit_cards` (pagamento com dois cartões) não tem destino: seção 15, item 9.

## 10. Pix, boleto, multa, juros e desconto

| Tema | Iugu | Chargefy | Fonte |
| --- | --- | --- | --- |
| Onde o Pix nasce | Na fatura, com `payable_with: "pix"` | No payment intent (`payment_method_types: ["pix"]`), na fatura ou no checkout hospedado | I: docs/realizar-cobrança-com-pix-por-api. C: POST /v1/payment-intents |
| Código do Pix | `pix.qrcode` (imagem) e `pix.qrcode_text` (copia e cola) | `next_action.pix_display_qr_code` com `qr_code`, `qr_code_url` e `expires_at` | I: reference/criar-fatura. C: payments/pix |
| Validade do Pix | `pix_qr_code_expires_at`, um instante escolhido por fatura | 15 minutos. O vencimento de cada código vem em `next_action.pix_display_qr_code.expires_at`. Gere outro com `POST /v1/payment-intents/{id}/regenerate_pix`. | I: reference/criar-fatura. C: payments/pix |
| Pix recorrente | Pix Automático (`automatic_pix`) | Renovação por fatura a pagar | I: docs/pix-automático. C: payments/import-subscriptions |
| Onde o boleto nasce | `POST /v1/invoices` ou `POST /v1/charge` com `method: "bank_slip"` | Fatura ou checkout hospedado | I: docs/realizar-uma-cobrança-simples-via-boleto-por-api. C: POST /v1/payment-intents |
| Dados do boleto | `bank_slip.digitable_line`, `bank_slip.barcode`, `bank_slip.bank_slip_pdf_url` | `next_action.boleto_display_details` com `number`, `barcode`, `pdf`, `hosted_voucher_url`, `expires_at` | I: docs/campos-de-boleto-bancario. C: payments/boleto |
| Pagador do boleto | `payer` com `cpf_cnpj`, `name` e `address` | Cliente com `document` e `billing_address` completos | I: reference/erros. C: payments/boleto |
| Segunda via | `POST /v1/invoices/{id}/duplicate` | `POST /v1/payment-intents/{id}/regenerate_boleto` | I: reference/gerar-segunda-via. C: openapi.json |
| Multa | `fines: true` com `late_payment_fine` ou `late_payment_fine_cents` | `late_fee` com `type` e `value`, aplicada uma vez depois do vencimento | I: reference/criar-fatura. C: POST /v1/invoices |
| Juros | `per_day_interest`, `per_day_interest_value`, `per_day_interest_cents` | `interest.percent_per_month`, que acumula por dia | I: reference/criar-fatura. C: POST /v1/invoices |
| Onde valem multa e juros | Fatura avulsa e fatura de assinatura | Só fatura avulsa (`POST /v1/invoices`). `POST /v1/subscriptions` não tem esses campos. | I: reference/criar-assinatura. C: POST /v1/subscriptions |
| Desconto por antecedência | `early_payment_discounts[]` | sem equivalente | I: reference/criar-fatura. C: POST /v1/invoices |

Um fluxo que mostra um Pix com dias de validade precisa mudar: na Chargefy o código tem validade curta, informada em `expires_at`, e é gerado de novo quando o cliente volta à tela.

## 11. Cartão e parcelamento

| Tema | Iugu | Chargefy | Fonte |
| --- | --- | --- | --- |
| Parcelas | `months` em `POST /v1/charge`, de 2 a 12 | `installments.count`, de 1 a 21, limitado ao máximo da venda | I: reference/cobranca-direta. C: POST /v1/payment-intents |
| Parcela mínima | R$ 5,00 | R$ 7,00 por parcela, sobre o principal, a partir de 2 parcelas. À vista: R$ 1,00. | I: reference/cobranca-direta. C: api-reference/errors |
| Quem paga os juros | Configuração da conta | `installments.interest_payer`: `customer` ou `organization`, por pagamento | I: reference/configurar-conta. C: POST /v1/payment-intents |
| Simulação | Sem rota publicada | `POST /v1/payment-previews` | C: POST /v1/payment-previews |
| Texto na fatura do cartão | `soft_descriptor_light`, por cobrança, com até 12 caracteres | Nome na fatura da organização, de 5 a 22 caracteres. A `invoice` aceita `statement_descriptor`. O payment intent não tem campo de descritor (P-14). | I: reference/erros. C: payments/cards, POST /v1/invoices |

Exemplo: uma venda de R$ 30,00 (`3000`) em 6 vezes passa na regra da Iugu (R$ 5,00 por parcela) e não passa na da Chargefy (R$ 7,00 por parcela pede no mínimo `4200`). A API devolve `400 amount_too_small` com `minimum_amount`. Revise a tabela de parcelas do checkout antes da virada.

## 12. Reembolso

| Tema | Iugu | Chargefy | Fonte |
| --- | --- | --- | --- |
| Rota | `POST /v1/invoices/{id}/refund` | `POST /v1/refunds` com `payment_intent` ou `charge`, nunca os dois | I: reference/reembolsar-fatura. C: POST /v1/refunds |
| Parcial | `partial_value_refund_cents`, só cartão | `amount` em centavos. Sem `amount`, devolve todo o saldo disponível. | I: reference/reembolso-cartao-de-credito. C: POST /v1/refunds |
| Motivo | Sem campo | `reason`: `duplicate`, `fraudulent` ou `requested_by_customer` | C: POST /v1/refunds |
| Cartão | Pedido em até 180 dias depois do pagamento | O prazo não está no contrato (P-13) | I: reference/reembolso-cartao-de-credito. C: POST /v1/refunds |
| Pix | Integral, em até 90 dias | Até 90 dias. Depois disso: `409 refund_period_expired`. | I: reference/reembolso-pix. C: payments/refunds |
| Boleto | Não há | Não há | I: reference/reembolso-boleto-bancario. C: payments/refunds |
| Estado | A fatura vira `refunded` ou `partially_refunded` | Objeto `re_*` com `refund.status` em `pending`, `requires_action`, `succeeded`, `failed` ou `canceled` | I: docs/gatilhos-fatura. C: openapi.json |
| Conflito | Sem saldo disponível, o reembolso não acontece | `409 refund_in_progress`, `409 charge_disputed` | I: docs/estorno. C: api-reference/errors |

Pagamento feito na Iugu é reembolsado na Iugu, mesmo depois da virada. Mantenha esse caminho de código até o fim do prazo de reembolso que o usuário pratica.

## 13. Contestação (chargeback)

Contestações não migram. A tabela serve para o código novo, que passa a ler `dispute.status`. A Iugu documenta 11 status. A Chargefy tem 7: `warning_needs_response`, `warning_under_review`, `warning_closed`, `needs_response`, `under_review`, `won`, `lost`.

| Status na Iugu (`GET /v1/chargebacks`) | Significado na Iugu | `dispute.status` mais próximo | Ação de migração | Fonte |
| --- | --- | --- | --- | --- |
| `pending` | Pendente. Aceita defesa dentro do prazo (`expires_at`). | `needs_response` | Responda na Iugu (`PUT /v1/chargebacks/{id}/contest`). | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `processing_file` | Processando arquivo | `under_review` | Aguarde na Iugu. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `contested_by_client` | Contestada pelo cliente (defesa enviada) | `under_review` | Aguarde na Iugu. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `waiting_resolution` | Aguardando resolução | `under_review` | Aguarde na Iugu. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `accepted_automatically` | Acatado automaticamente | `lost` | Nada a fazer. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `accepted_by_client` | Acatada pelo cliente | `lost` | Nada a fazer. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `accepted` | Acatado | `lost` | Nada a fazer. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `lost` | Contestação perdida | `lost` | Nada a fazer. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `won` | Contestação vencida | `won` | Nada a fazer. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `reverted` | Revertido | `won` | Confirme o saldo no extrato da Iugu. | I: reference/status-de-retorno-de-contestação. C: openapi.json |
| `error` | Erro ao processar a contestação | sem equivalente | Abra chamado no suporte da Iugu. | I: reference/status-de-retorno-de-contestação. C: openapi.json |

Diferenças que mudam o código:

- Defesa na Iugu: 1 a 5 arquivos em base64 (PDF, PNG ou JPEG), no máximo 10 páginas e 8 MB no total. Na Chargefy a janela de defesa é de 6 dias corridos.
- Aviso na Iugu: `invoice.status_changed` com `in_protest` e depois `chargeback`. Na Chargefy: eventos `charge.dispute.*`.
- A disputa na Chargefy é um objeto à parte (`dp_*`), ligado à cobrança. A fatura não muda de status.

Uma contestação de pagamento feito na Iugu pode chegar muito depois do pagamento. Mantenha o acesso ao painel da Iugu e o receptor de gatilhos até o fim da janela que o financeiro do usuário definir.

## 14. Subconta, split, saque e antecipação

Resumo para quem não é plataforma. Para plataforma, o `SKILL.md` aponta o arquivo próprio do perfil (d).

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `account.account_id` | Texto de 32 caracteres | `organization.id` | Texto com prefixo `org_` | Gerado por `POST /v1/organizations`. Grave no de-para com `objeto=organization`. | I: reference/criar-subconta. C: POST /v1/organizations |
| `account.name` | Texto | `organization.name` | Texto, obrigatório | Copie. | I: reference/criar-subconta. C: POST /v1/organizations |
| `account.cnpj` ou `account.cpf` | Texto, enviado na verificação | `organization.document` | Só dígitos: 11 ou 14. Chave de idempotência dentro da plataforma e do ambiente. | Remova a máscara. Repetir o documento devolve a organização que já existe. | I: reference/enviar-verificação-de-subconta. C: POST /v1/organizations |
| `account.is_verified?` | Booleano | `organization.activation_status` | `not_submitted`, `in_review`, `action_required`, `active`, `rejected`, `disabled` | Não migra. Cada recebedor passa pela ativação da Chargefy. | I: reference/informacoes-da-conta. C: openapi.json |
| `split.recipient_account_id` | Texto de 32 caracteres | `subscription.affiliates[].affiliation` | ID de parceria `aff_*` ativa | Exige parceria ativa entre as duas organizações. | I: reference/criar-split-1. C: POST /v1/affiliations |
| `split.percent` | Percentual (`30` é 30%) | `subscription.affiliates[].affiliate_fee_rate` | Inteiro de 1 a 10000 em pontos-base (`3000` é 30%) | Multiplique por 100. | I: reference/criar-split-1. C: POST /v1/subscriptions |
| `split.cents` | Inteiro em centavos | sem equivalente | Não se aplica | Seção 15, item 2. | I: reference/criar-split-1. C: POST /v1/subscriptions |

Saque, saldo e antecipação:

| Tema | Iugu | Chargefy | Fonte |
| --- | --- | --- | --- |
| Saque | Pedido por API (`POST /v1/accounts/{id}/request_withdraw`) ou saque automático configurado (`auto_withdraw`) | Repasse automático do saldo liquidado para a conta cadastrada, sem pedido. O contrato não tem rota de saque. | I: reference/pedido-de-saque. C: payments/payouts |
| Conta bancária | `POST /v1/bank_verification` | `POST /v1/payout-accounts` (`bank_code`, `routing_number`, `account_number`, `type`) | I: reference/adicionar-domicilio-bancario. C: POST /v1/payout-accounts |
| Histórico de repasses | `GET /v1/withdraw_conciliations` | `GET /v1/payouts`, com `payout.status` em `pending`, `in_transit`, `paid`, `failed`, `canceled` | I: reference/conciliacao-de-saques. C: openapi.json |
| Extrato | `GET /v1/accounts/financial` | `GET /v1/transactions` | I: reference/extrato-financeiro. C: openapi.json |
| Transferência entre contas | `POST /v1/transfers` | sem equivalente | I: reference/transferir-valor. C: openapi.json |
| Antecipação | Rotas próprias: recebíveis em `GET /v1/financial_transaction_requests`, simulação e pedido em `advancement_request` | Existe e é opcional. O contrato OpenAPI não tem rota de antecipação (P-06). | I: reference/listar-recebiveis. C: openapi.json |

Prazo de recebimento e taxas mudam em relação à Iugu. A condição que vale é a contratada pela conta, visível no Dashboard da Chargefy em Configurações, Pagamentos, Taxas e juros. A página pública é `https://docs.chargefy.io/business-model/fees`. O usuário confirma a condição dele com o time em `https://chargefy.io/conversar` antes da virada, porque isso afeta o fluxo de caixa no mês da migração. Não escreva taxa nem prazo em código, texto ou plano.

O saldo e os recebíveis que estiverem na Iugu no dia da virada liquidam na Iugu.

## 15. O que não tem equivalente

Registre no plano cada item que aparecer no inventário, com dono e decisão.

| N | Recurso da Iugu | Ação concreta |
| --- | --- | --- |
| 1 | `early_payment_discounts` (desconto por pagamento antecipado) | Três saídas, todas com decisão do usuário: abrir mão do desconto; cobrar já com desconto e aplicar multa a quem atrasa; ou calcular o valor do dia no sistema do cliente e emitir a fatura com esse valor. |
| 2 | Split em centavos (`cents`), por meio de pagamento (`pix_percent`, `bank_slip_cents`) e por número de parcelas (`credit_card_3x_percent`) | Converter em percentual único muda o valor repassado quando o preço muda. Refaça a conta com o financeiro do usuário e leve o caso ao time da Chargefy (P-04). |
| 3 | `POST /v1/transfers` (transferência entre contas) | Modele o repasse como percentual na venda (`affiliates[]`) ou faça o repasse fora da Chargefy. |
| 4 | `request_withdraw` (saque sob pedido) | Remova o botão de sacar do produto. Mostre os repasses de `GET /v1/payouts`. |
| 5 | `credits_based` (assinatura por créditos) | Redesenho com item medido (`usage_type: "metered"`) ou venda avulsa de pacotes. Decisão do usuário (P-05). |
| 6 | `automatic_pix` (Pix Automático) | Renovação por fatura a pagar. As autorizações dos clientes ficam na Iugu e não migram. |
| 7 | Carnê (`payment_booklet`) | Emita uma fatura por parcela, com `days_until_due` crescente, a partir do sistema do cliente. |
| 8 | `notification_url` por fatura | Um endpoint de webhook por organização. Roteie pelo `metadata` do objeto. |
| 9 | `charge_two_credit_cards` (dois cartões) | Sem destino. Venda com um cartão, ou divida em duas vendas com confirmação do comprador. |
| 10 | `proxy_payments_from_customer_id` (cartão compartilhado entre subcontas) | Cada organização coleta o cartão do próprio cliente. |
| 11 | Multa e juros em fatura de renovação de assinatura | Sem campo em `POST /v1/subscriptions`. Cobre o encargo por fatura avulsa, ou abra mão. |
| 12 | `interval` acima do teto (`weeks` acima de 208, `months` acima de 48) | Sem destino. Converta para `year` quando o número de meses for múltiplo de 12 e não passar de 48. Fora disso, renove pelo sistema do cliente com faturas avulsas. |
| 13 | Rotas de antecipação de recebíveis | Trate com o time da Chargefy. Não escreva taxa (P-06). |
| 14 | `partially_paid` (boleto pago em parte) | Sem destino. O código novo não precisa tratar esse status. |
| 15 | `cc_emails` (cópia de e-mail) | Envie a cópia pelo sistema do cliente (P-12). |
| 16 | `per_day_interest_cents` (juros em centavos por dia) | Converta para `interest.percent_per_month` com o financeiro do usuário (P-11). |
| 17 | Alterar a data da próxima cobrança depois de criada (`expires_at`) | Cancele a assinatura e crie outra com o `billing_cycle_anchor` certo. Atualize o de-para. |

## 16. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-04: split em valor fixo, por meio de pagamento e por parcela. Há alternativa a `affiliate_fee_rate`?
- P-05: existe modelo de crédito pré-pago na Chargefy?
- P-06: como pedir e acompanhar antecipação sem rota no contrato?
- P-07: qual é o limite de requisições da Iugu em produção?
- P-08: na Iugu, o que `cycled_at`, `in_trial` e `active: false` significam exatamente, e qual campo traz o fim do trial?
- P-09: `cycles_count` conta o ciclo em andamento?
- P-10: `add_invoice_items` tem efeito numa assinatura importada?
- P-11: como converter `per_day_interest_value` e `per_day_interest_cents` para `percent_per_month`?
- P-12: há campo de cópia de e-mail na Chargefy?
- P-13: qual é o prazo para reembolso de cartão na Chargefy?
- P-14: numa venda por payment intent, dá para trocar o nome na fatura do cartão por cobrança, como o `soft_descriptor_light` fazia? A documentação pública só descreve o nome da organização.
