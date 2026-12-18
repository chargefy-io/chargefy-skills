# Mapeamento de objetos: Mercado Pago para Chargefy

## Para que serve

Dizer, campo por campo, para onde vai cada dado do Mercado Pago na Chargefy, em que formato e com qual transformação. Traz também a lista completa de status dos dois lados e a lista do que não tem equivalente.

## Quando ler

Na Fase 2 (mapeamento), ao preencher o mapeamento no plano. Volte aqui na Fase 5, ao montar o corpo de cada criação, e sempre que um campo novo aparecer no inventário.

## Resumo

- Valor é a diferença que mais gera erro: o Mercado Pago usa decimal em reais (`149.90`, ou o texto `"149.90"` na API de Orders) e a Chargefy usa inteiro em centavos (`14990`).
- Importam por API: cliente, produto, preço e assinatura. Pagamento, cobrança de assinatura, reembolso e contestação são histórico e não são importados.
- Cartão salvo não é importado por API. A assinatura entra sem cartão, fica com `collection_method: "send_invoice"`, e o cartão é recadastrado pelo cliente final.
- `preapproval_plan` vira dois objetos: um `product` e um `price` com `type: "recurring"`.
- Datas do Mercado Pago chegam com offset (`-04:00` ou `-03:00`). A Chargefy trabalha com instante em UTC. Converta antes de enviar e antes de comparar.
- `application_fee` e `marketplace_fee` (valor fixo por venda) não têm campo equivalente. Na Chargefy a comissão da plataforma vem do `fee_plan` de cada `organization`.

## Sumário

1. Como ler as tabelas
2. Qual produto do Mercado Pago o projeto usa
3. Credenciais e ambientes
4. Cliente
5. Cartão salvo
6. Cobrança avulsa pela API de Pagamentos
7. Cobrança avulsa pela API de Orders
8. Pix e boleto
9. Checkout Pro e link de pagamento
10. Plano de assinatura
11. Assinatura
12. Cobrança da assinatura
13. Reembolso, cancelamento e contestação
14. Marketplace e split
15. Recebimento e conciliação
16. Status: lista completa
17. Sem equivalente: lista e ação
18. Pendências deste arquivo

## 1. Como ler as tabelas

As tabelas de campos têm seis colunas fixas. Na coluna da Chargefy, o campo aparece como `objeto.campo`, com o nome do objeto igual ao do contrato OpenAPI. Quando não há destino, a coluna traz `sem equivalente` e a coluna Transformação diz o que fazer.

Convenções de exemplo usadas neste arquivo: R$ 149,90 é `149.90` no Mercado Pago e `14990` na Chargefy. IDs do Mercado Pago: pagamento `87654321098`, cliente `470183340-Yk3mQp7RtZ2a9B`, assinatura `2c9380848f1a2b3c018f1a2b3c4d5e6f`. IDs da Chargefy: prefixo, `_` e 16 caracteres, como `cus_Q4mT8vK2pLx9RzWn`.

Legenda da coluna Fonte. As URLs do Mercado Pago partem de `https://www.mercadopago.com.br/developers/pt`. Todas foram lidas em 2026-12-14.

| Código | Fonte |
| --- | --- |
| MP-PAG | `/reference/online-payments/checkout-api-payments/create-payment/post` e `/get-payment/get` |
| MP-ORD | `/reference/online-payments/checkout-api/create-order/post` e `/docs/checkout-api-orders/payment-management/status/order-status` |
| MP-TRA | `/docs/checkout-api-orders/payment-management/status/transaction-status` |
| MP-MIG | `/docs/checkout-api-orders/resources/migrate-payments-to-orders` |
| MP-CLI | `/reference/online-payments/checkout-api-payments/customers/create-customer/post` |
| MP-CAR | `/reference/online-payments/checkout-api-payments/cards/get-customer-cards/get` |
| MP-PRE | `/reference/online-payments/checkout-pro-preferences/create-preference/post` |
| MP-PLA | `/reference/online-payments/subscriptions/create-preapproval-plan/post` |
| MP-ASS | `/reference/online-payments/subscriptions/create-preapproval/post` e `/get-preapproval/get` |
| MP-COB | `/reference/online-payments/subscriptions/get-authorized-payment/get` |
| MP-REE | `/reference/online-payments/checkout-api-payments/create-refund/post` e `/get-refund/get` |
| MP-CBK | `/reference/online-payments/checkout-api-payments/chargebacks/get-chargeback/get` e `/docs/checkout-api-payments/payment-management/chargebacks/management` |
| MP-SPL | `/docs/split-payments/split-1-1/integration-configuration/integrate-marketplace` |
| MP-CRE | `/docs/your-integrations/credentials` e `/docs/checkout-api-orders/resources/credentials` |
| MP-PIX | `/docs/checkout-api-payments/integration-configuration/integrate-pix` |
| MP-BOL | `/docs/checkout-api-payments/integration-configuration/other-payment-methods` |
| MP-OAU | `/docs/security/oauth/creation` e `/docs/security/oauth/renewal` |
| CF-OAS | Contrato OpenAPI `https://docs.chargefy.io/openapi.json`, versão `527a572d8571d190` |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| CF-DAT | `https://docs.chargefy.io/api-reference/dates-timezones-currencies` |
| CF-MET | `https://docs.chargefy.io/api-reference/metadata` |
| CF-PIX | `https://docs.chargefy.io/payments/pix` |
| CF-BOL | `https://docs.chargefy.io/payments/boleto` |
| CF-CAR | `https://docs.chargefy.io/payments/cards` |
| CF-PAR | `https://docs.chargefy.io/payments/installments` |
| CF-REE | `https://docs.chargefy.io/payments/refund-payment` |
| CF-FAT | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| CF-PLT | `https://docs.chargefy.io/platforms/overview` e `https://docs.chargefy.io/platforms/fee-plans` |
| CF-AUT | `https://docs.chargefy.io/api-reference/authentication` |

## 2. Qual produto do Mercado Pago o projeto usa

Identifique o produto antes de mapear. O sinal no código vem do inventário (a seção Inventário da ficha `origens/mercadopago.md`).

| Sinal no código | Produto do Mercado Pago | Caminho na Chargefy |
| --- | --- | --- |
| `POST /checkout/preferences`, `init_point`, `back_urls`, `auto_return` | Checkout Pro | Checkout Session hospedada: `POST /v1/checkout-sessions` e redirecionamento para `url` |
| `mp.bricks()`, `initMercadoPago`, `@mercadopago/sdk-react` | Checkout Bricks | Checkout Session com `ui_mode: "embedded"` e Chargefy.js, ou checkout próprio com Payment Intent |
| `POST /v1/payments`, `mp.cardForm()`, `createCardToken` | Checkout Transparente pela API de Pagamentos (legada, sem novos recursos) | Payment Intent: `POST /v1/payment-intents` e `chargefy.confirmPayment` no navegador |
| `POST /v1/orders`, IDs `ORD...` e `PAY...` | Checkout Transparente pela API de Orders | Payment Intent: `POST /v1/payment-intents` |
| Nenhum código; link criado no painel | Link de pagamento | Payment Link: `POST /v1/payment-links` ou criação no Dashboard |
| `POST /preapproval_plan`, `POST /preapproval`, `/authorized_payments` | Assinaturas | `product`, `price` recorrente e `subscription` |
| `marketplace_fee`, `application_fee`, `POST /oauth/token` | Marketplace (Split 1:1) | Chargefy for Platforms: `organization` filha com `fee_plan` |
| Pasta de plugin com `mercadopago` no nome (categoria Plugins e pastas do script) | Plugin de loja | A confirmar: a Chargefy não documenta plugin de loja (pendência P-15) |

## 3. Credenciais e ambientes

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| Access Token | Texto com prefixo `APP_USR-` (produção e teste nas APIs novas) ou `TEST-` (teste nas APIs legadas) | sem equivalente | Chave secreta `ch_test_...` ou `ch_live_...` no header `Authorization: Bearer` | Não converte. Crie a chave no Dashboard e leia de `CHARGEFY_API_KEY`. O ambiente vem do prefixo da chave. | MP-CRE; CF-AUT |
| Public Key | Texto com prefixo `APP_USR-` ou `TEST-`, usado no navegador | sem equivalente | Chave publicável `pk_test_...` ou `pk_live_...` | Não converte. Use a chave publicável no Chargefy.js. | MP-CRE; CF-AUT |
| Client ID e Client Secret | Dois textos usados no OAuth | sem equivalente | não se aplica | A Chargefy não usa OAuth por vendedor. Em plataforma, a chave de plataforma atua na organização filha com o header `Organization: org_...`. | MP-OAU; CF-PLT |
| Assinatura secreta do webhook | Texto gerado em Suas integrações | `webhook_endpoint.secret` | Texto com prefixo `whsec_` | Não converte. O segredo nasce ao criar o endpoint; leia de `CHARGEFY_WEBHOOK_SECRET`. | MP-CRE; CF-OAS |
| Usuários de teste | Até 15 contas de teste (vendedor, comprador, integrador) | sem equivalente | Sandbox com chave `ch_test_...` | Não converte. O cenário de teste na Chargefy é escolhido pelo número do cartão e pelo e-mail do cliente. | MP-CRE; CF-AUT |

Atenção: no Mercado Pago o prefixo `APP_USR-` não diz o ambiente. Credenciais de teste do Checkout Pro e da API de Orders também começam com `APP_USR-`. Na Chargefy o prefixo `ch_test_` ou `ch_live_` sempre diz o ambiente.

## 4. Cliente

Importa por API. Objeto de origem: `customer` (`POST /v1/customers` no Mercado Pago). Destino: `customer`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `customer.id` | Texto, `<user_id>-<14 caracteres>`, ex. `470183340-Yk3mQp7RtZ2a9B` | `customer.metadata` | Objeto texto para texto | Gravar em `metadata.source_id`. O `customer.id` da Chargefy é novo, ex. `cus_Q4mT8vK2pLx9RzWn`. | MP-CLI; CF-OAS |
| `customer.email` | Texto | `customer.email` | Texto, gravado em minúsculas, não é único | Copiar. É o único campo obrigatório na criação. | MP-CLI; CF-OAS |
| `customer.first_name` | Texto | `customer.name` | Texto | Concatenar `first_name`, um espaço e `last_name`. | MP-CLI; CF-OAS |
| `customer.last_name` | Texto | `customer.name` | Texto | Parte final da concatenação acima. | MP-CLI; CF-OAS |
| `customer.phone.area_code` | Texto, ex. `11` | `customer.phone` | Texto no formato `+5511987654321` | Remover o que não é dígito e montar `+55`, DDD e número. | MP-CLI; CF-OAS |
| `customer.phone.number` | Texto, ex. `98765-4321` | `customer.phone` | Texto no formato `+5511987654321` | Parte final da montagem acima. | MP-CLI; CF-OAS |
| `customer.identification.type` | `CPF` ou `CNPJ` | `customer.document_type` | `cpf` ou `cnpj` | Converter para minúsculas, ou omitir: a Chargefy infere pelo número de dígitos. | MP-CLI; CF-OAS |
| `customer.identification.number` | Texto só com dígitos | `customer.document` | Texto; máscara é aceita e normalizada; único por organização | Copiar. Se voltar `409` com `customer_document_exists`, o cliente já existe: localize com `GET /v1/customers?document=` e reutilize o ID. | MP-CLI; CF-OAS |
| `customer.address.zip_code` | Texto, ex. `06233-903` | `customer.billing_address` | Objeto com `postal_code` | Gravar em `billing_address.postal_code`, com `billing_address.country` igual a `BR`. | MP-CLI; CF-OAS |
| `customer.address.street_name` | Texto | `customer.billing_address` | Objeto com `line1` | Gravar em `billing_address.line1` como rua, vírgula e número. | MP-CLI; CF-OAS |
| `customer.address.street_number` | Número | `customer.billing_address` | Objeto com `line1` | Parte final de `line1`. | MP-CLI; CF-OAS |
| `customer.address.city.name` | Texto | `customer.billing_address` | Objeto com `city` | Gravar em `billing_address.city`. A UF (`billing_address.state`) não existe no `customer` da origem: preencha a partir do banco do projeto. | MP-CLI; CF-OAS |
| `customer.date_registered` | Data ISO 8601 com offset | sem equivalente | não se aplica | `customer.created_at` é a data da criação na Chargefy. Se o projeto usa a data original, grave em `metadata.source_created_at`. | MP-CLI; CF-OAS |
| `customer.description` | Texto | sem equivalente | não se aplica | Se o projeto usa, grave em `metadata.description` (valor de até 500 caracteres). | MP-CLI; CF-MET |
| `customer.default_card` | ID de cartão | sem equivalente | não se aplica | Não migra. O cartão padrão nasce quando o cliente recadastra o cartão. | MP-CLI; CF-OAS |
| `customer.default_address` | Texto | sem equivalente | não se aplica | Ignorar. | MP-CLI; CF-OAS |

## 5. Cartão salvo

Não importa por API. A tabela serve para conferir, depois do recadastro, que o cartão novo corresponde ao antigo.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `card.id` | Texto numérico, ex. `9040213347` | `payment_method.id` | Texto, `pm_` e 16 caracteres | Não converte. O `pm_...` nasce quando o cliente recadastra o cartão. | MP-CAR; CF-OAS |
| `card.customer_id` | ID do cliente na origem | `payment_method.customer` | ID `cus_...` | Converter pelo de-para de clientes. | MP-CAR; CF-OAS |
| `card.first_six_digits` | Texto de 6 dígitos | `payment_method.card.bin` | Texto | Só para conferência. | MP-CAR; CF-OAS |
| `card.last_four_digits` | Texto de 4 dígitos | `payment_method.card.last4` | Texto | Só para conferência. | MP-CAR; CF-OAS |
| `card.expiration_month` | Número | `payment_method.card.exp_month` | Número | Só para conferência. | MP-CAR; CF-OAS |
| `card.expiration_year` | Número de 4 dígitos | `payment_method.card.exp_year` | Número | Só para conferência. | MP-CAR; CF-OAS |
| `card.payment_method.id` | Texto com a bandeira, ex. `visa`, `master` | `payment_method.card.brand` | Texto, ex. `visa`, `mastercard` | Só para conferência. Os nomes diferem: `master` na origem, `mastercard` na Chargefy. | MP-CAR; CF-OAS |
| `card.cardholder.name` | Texto | `payment_method.billing_details` | Objeto com `name` | Só para conferência, em `billing_details.name`. | MP-CAR; CF-OAS |
| `card.security_code` | Objeto com `length` e `card_location` | sem equivalente | não se aplica | O CVV não é guardado por nenhum dos dois lados. | MP-CAR; CF-OAS |
| `card.issuer.id` | Número | sem equivalente | não se aplica | Ignorar. | MP-CAR; CF-OAS |

## 6. Cobrança avulsa pela API de Pagamentos

Histórico não importa. A tabela serve para reescrever o código que cria e lê cobranças. Objeto de origem: `payment`. Destino: `payment_intent`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `payment.id` | Inteiro, ex. `87654321098` | `payment_intent.id` | Texto, `pi_` e 16 caracteres | Não converte. Colunas do banco que guardam o ID como inteiro passam a guardar texto. | MP-PAG; CF-OAS |
| `payment.transaction_amount` | Número decimal em reais, ex. `149.90` | `payment_intent.amount` | Inteiro em centavos, ex. `14990`, até `999999999` | Multiplicar por 100 e arredondar uma única vez. | MP-PAG; CF-DAT |
| `payment.currency_id` | Texto `BRL` | `payment_intent.currency` | Texto `brl` | Minúsculas. A Chargefy aceita só `brl`. | MP-PAG; CF-DAT |
| `payment.payment_method_id` | Texto: `pix`, `bolbradesco` ou a bandeira (`visa`, `master`) | `payment_intent.payment_method_types` | Lista com `credit_card` ou `pix` | Bandeira vira `["credit_card"]`; `pix` vira `["pix"]`; `bolbradesco` segue a seção 8. | MP-PAG; CF-OAS |
| `payment.installments` | Inteiro (obrigatório) | `payment_intent.payment_method_options` | Objeto; `credit_card.installments.count` de `1` a `21` | Copiar para `payment_method_options.credit_card.installments.count`. O máximo depende do plano e da configuração da organização. | MP-PAG; CF-PAR |
| `payment.token` | Texto de uso único gerado no navegador pelo MercadoPago.js | `payment_intent.client_secret` | Texto devolvido na criação do Payment Intent | Não há conversão de token. O servidor devolve o `client_secret` e o navegador confirma com `chargefy.confirmPayment`. | MP-PAG; CF-OAS |
| `payment.issuer_id` | Texto | sem equivalente | não se aplica | Remover do formulário e do corpo. | MP-PAG; CF-OAS |
| `payment.payer.email` | Texto (obrigatório) | `customer.email` | Texto | Criar ou localizar o `customer` e enviar o ID em `payment_intent.customer`. | MP-PAG; CF-OAS |
| `payment.payer.id` | ID do `customer` da origem | `payment_intent.customer` | ID `cus_...` | Converter pelo de-para de clientes. | MP-PAG; CF-OAS |
| `payment.payer.identification.type` | `CPF` ou `CNPJ` | `customer.document_type` | `cpf` ou `cnpj` | Minúsculas. | MP-PAG; CF-OAS |
| `payment.payer.identification.number` | Texto só com dígitos | `customer.document` | Texto | Copiar. | MP-PAG; CF-OAS |
| `payment.payer.first_name` | Texto | `customer.name` | Texto | Concatenar com `payer.last_name`. | MP-PAG; CF-OAS |
| `payment.external_reference` | Texto de até 64 caracteres (letras, números, `-` e `_`) | `payment_intent.metadata` | Objeto com até 50 chaves; valor de até 500 caracteres | Gravar em `metadata.external_reference`. | MP-PAG; CF-MET |
| `payment.description` | Texto | sem equivalente | não se aplica | `POST /v1/payment-intents` não tem `description`. Grave em `metadata.description` ou venda por Checkout Session com `line_items`. | MP-PAG; CF-OAS |
| `payment.statement_descriptor` | Texto | sem equivalente | não se aplica | Não existe em `payment_intent`. O que aparece na fatura do cartão está em pendência (P-13). | MP-PAG; CF-OAS |
| `payment.notification_url` | URL de até 248 caracteres | `webhook_endpoint.url` | URL `https` pública | Não há URL por pagamento. Cadastre um endpoint por ambiente. | MP-PAG; CF-OAS |
| `payment.metadata` | Objeto chave e valor | `payment_intent.metadata` | Objeto texto para texto; até 50 chaves; chave de 1 a 40 caracteres (letras sem acento, números, `_`, `-`, `.`); valor de até 500 caracteres; um nível | Converter cada valor para texto e achatar objetos aninhados. | MP-PAG; CF-MET |
| `payment.capture` | Booleano; `false` só autoriza | `payment_intent.capture_method` | `automatic` ou `manual` | `capture: false` vira `capture_method: "manual"`. A captura é `POST /v1/payment-intents/{id}/capture`. | MP-PAG; CF-OAS |
| `payment.binary_mode` | Booleano | sem equivalente | não se aplica | Remover. O resultado assíncrono chega por webhook. | MP-PAG; CF-OAS |
| `payment.three_d_secure_mode` | Texto, ex. `optional` ou `not_supported` | sem equivalente | não se aplica | Remover. A Chargefy não tem desafio 3DS. | MP-MIG; CF-CAR |
| `payment.application_fee` | Número decimal em reais | `organization.fee_plan` | ID `plan_...` por organização | Não há valor por venda. Ver seção 14. | MP-PAG; CF-PLT |
| `payment.status` | Enum com 9 valores | `payment_intent.status` | Enum com 7 valores | Tabela da seção 16. | MP-PAG; CF-OAS |
| `payment.status_detail` | Enum com 53 valores | `payment_intent.last_payment_error` | Objeto com `category` e `advice_code` | Tabela da seção 16. | MP-PAG; CF-OAS |
| `payment.date_created` | Data ISO 8601 com offset `-04:00` | `payment_intent.created_at` | Instante em UTC | Não converte (histórico). Em comparações, converta os dois lados para UTC. | MP-PAG; CF-DAT |
| `payment.transaction_amount_refunded` | Número decimal em reais | `charge.amount_refunded` | Inteiro em centavos | Não converte (histórico). | MP-PAG; CF-OAS |
| `payment.transaction_details.net_received_amount` | Número decimal em reais | `transaction.net_amount` | Inteiro em centavos | Não converte. Leia o líquido na `transaction` da venda. | MP-PAG; CF-OAS |
| `payment.fee_details` | Lista de objetos com `amount` decimal | `transaction.fee_details` | Lista de objetos com `amount` em centavos e `type` | Não converte. O total das taxas está em `transaction.fee_amount`. | MP-PAG; CF-OAS |
| `payment.money_release_date` | Data ISO 8601 | `transaction.available_at` | Instante em UTC | Não converte. Ver seção 15. | MP-PAG; CF-OAS |

## 7. Cobrança avulsa pela API de Orders

Mesmo destino da seção 6. A tabela lista só o que muda em relação à API de Pagamentos.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `order.id` | Texto, `ORD` e 26 caracteres, ex. `ORD01KD2Q7M4N8P5R6S9T0V1W2X3Y` | `payment_intent.id` | Texto, `pi_` e 16 caracteres | Não converte. | MP-ORD; CF-OAS |
| `order.total_amount` | Texto decimal, ex. `"149.90"` | `payment_intent.amount` | Inteiro em centavos, ex. `14990` | Converter o texto em número, multiplicar por 100 e arredondar uma vez. Não aplique `parseInt` direto no texto: `parseInt("149.90")` devolve `149`. | MP-ORD; CF-DAT |
| `order.transactions.payments.amount` | Texto decimal, ex. `"149.90"` | `payment_intent.amount` | Inteiro em centavos | A Chargefy tem um valor por Payment Intent. Order com mais de um pagamento vira mais de um Payment Intent. | MP-ORD; CF-OAS |
| `order.transactions.payments.payment_method.type` | Texto: `credit_card`, `debit_card`, `bank_transfer`, `ticket` | `payment_intent.payment_method_types` | Lista com `credit_card` ou `pix` | `credit_card` vira `credit_card`; `bank_transfer` com `id` igual a `pix` vira `pix`; `ticket` segue a seção 8; `debit_card` está em pendência (P-10). | MP-ORD; CF-OAS |
| `order.transactions.payments.payment_method.token` | Texto de uso único | `payment_intent.client_secret` | Texto | Mesma regra de `payment.token`. | MP-ORD; CF-OAS |
| `order.transactions.payments.payment_method.installments` | Inteiro | `payment_intent.payment_method_options` | Objeto; `credit_card.installments.count` | Copiar para `payment_method_options.credit_card.installments.count`. | MP-ORD; CF-PAR |
| `order.transactions.payments.expiration_time` | Duração ISO 8601, ex. `P1D` | sem equivalente | não se aplica | A validade do Pix e o vencimento do boleto não são enviados no Payment Intent. Ver seção 8. | MP-ORD; CF-PIX |
| `order.capture_mode` | `automatic`, `manual` ou `automatic_async` | `payment_intent.capture_method` | `automatic` ou `manual` | `manual` vira `manual`; os outros dois viram `automatic`. | MP-ORD; CF-OAS |
| `order.processing_mode` | `automatic` (processa na criação) ou `manual` (processa depois, com `POST /v1/orders/{order_id}/process`) | `payment_intent.status` | Enum | `automatic` equivale a enviar `confirm: true`. `manual` equivale a criar sem `confirm` e chamar `POST /v1/payment-intents/{id}/confirm`. | MP-ORD; CF-OAS |
| `order.external_reference` | Texto de até 64 caracteres | `payment_intent.metadata` | Objeto | Gravar em `metadata.external_reference`. | MP-ORD; CF-MET |
| `order.type` | Texto `online` | sem equivalente | não se aplica | Remover. | MP-ORD; CF-OAS |
| `order.payer.email` | Texto | `customer.email` | Texto | Criar ou localizar o `customer`. | MP-ORD; CF-OAS |
| `order.status` | Enum com 8 valores | `payment_intent.status` | Enum com 7 valores | Tabela da seção 16. | MP-ORD; CF-OAS |

## 8. Pix e boleto

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `payment.point_of_interaction.transaction_data.qr_code` | Texto do Pix copia e cola | `payment_intent.next_action` | Objeto; `pix_display_qr_code.qr_code` é o texto copia e cola | Trocar o caminho do campo na tela de pagamento. | MP-PIX; CF-PIX |
| `payment.point_of_interaction.transaction_data.qr_code_base64` | Imagem em base64 | `payment_intent.next_action` | Objeto; `pix_display_qr_code.qr_code_url` é a URL da imagem e aceita `null` | Trocar `data:image/png;base64,...` pela URL. Se vier `null`, gere a imagem a partir de `qr_code`. | MP-PIX; CF-PIX |
| `payment.point_of_interaction.transaction_data.ticket_url` | URL de página do Mercado Pago | sem equivalente | não se aplica | Mostre o código na sua tela ou use a Checkout Session hospedada. | MP-PIX; CF-PIX |
| `payment.date_of_expiration` (Pix) | Data ISO 8601 com offset; padrão de 24 horas | `payment_intent.next_action` | Objeto; `pix_display_qr_code.expires_at`, somente leitura | Não é enviado. O código vale 15 minutos. Código vencido: gere outro com `POST /v1/payment-intents/{id}/regenerate_pix`. Pendência P-12. | MP-PIX; CF-PIX |
| `payment.payment_method_id` igual a `bolbradesco` | Texto | `checkout_session.payment_method_types` | Lista com `boleto` | `POST /v1/payment-intents` aceita só `credit_card` e `pix`. Boleto sai por Checkout Session hospedada ou por fatura, com `POST /v1/invoices/{id}/issue_boleto`. | MP-BOL; CF-BOL |
| `payment.transaction_details.external_resource_url` | URL do boleto | `payment_intent.next_action` | Objeto; `boleto_display_details` com `hosted_voucher_url`, `pdf`, `number` e `barcode` | Trocar o caminho do campo. `number` é a linha digitável e `barcode` é o código de barras. | MP-BOL; CF-BOL |
| `payment.date_of_expiration` (boleto) | Data; padrão de 3 dias, aceita de 1 a 30 dias | `payment_intent.next_action` | Objeto; `boleto_display_details.expires_at`, somente leitura | No checkout hospedado o boleto vence em 3 dias. Em fatura, segue o vencimento da fatura. | MP-BOL; CF-BOL |
| `payment.payer.address` (boleto) | Objeto com `zip_code`, `street_name`, `street_number`, `neighborhood`, `city`, `federal_unit` | `customer.billing_address` | Objeto com `line1`, `line2`, `city`, `state`, `postal_code`, `country` | Gravar no `customer`. Na Checkout Session, a coleta de endereço é controlada por `billing_address_collection`. | MP-BOL; CF-OAS |

## 9. Checkout Pro e link de pagamento

Objeto de origem: `preference`. Destino: `checkout_session`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `preference.id` | Texto | `checkout_session.id` | Texto, `cs_` e 16 caracteres | Não converte. | MP-PRE; CF-OAS |
| `preference.init_point` | URL do Mercado Pago | `checkout_session.url` | URL em `https://pay.chargefy.io/session/cs_...` | Redirecionar o comprador para `url`. | MP-PRE; CF-OAS |
| `preference.sandbox_init_point` | URL de teste | `checkout_session.url` | A mesma propriedade; o ambiente vem da chave | Remover o desvio de sandbox do código. | MP-PRE; CF-OAS |
| `preference.items.title` | Texto | `checkout_session.line_items` | Lista; cada item tem `price_id` ou `price_data` | Use `price_id` de um preço do catálogo, ou `price_data.product_data.name`. | MP-PRE; CF-OAS |
| `preference.items.unit_price` | Número decimal em reais | `checkout_session.line_items` | Lista; `price_data.unit_amount` em centavos | Multiplicar por 100 e arredondar uma vez, ou usar um preço do catálogo. | MP-PRE; CF-OAS |
| `preference.items.quantity` | Inteiro | `checkout_session.line_items` | Lista; `quantity` inteiro maior ou igual a 1 | Copiar. | MP-PRE; CF-OAS |
| `preference.items.currency_id` | Texto `BRL` | `checkout_session.currency` | Texto `brl` | Minúsculas, em `price_data.currency`. | MP-PRE; CF-OAS |
| `preference.payer.email` | Texto | `checkout_session.customer_email` | Texto | Copiar. Com cliente já criado, envie o ID `cus_...` no campo `customer_id` da criação. | MP-PRE; CF-OAS |
| `preference.back_urls.success` | URL | `checkout_session.success_url` | URL; aceita o marcador `{CHECKOUT_SESSION_ID}` | Copiar e acrescentar o marcador para consultar a sessão na volta. | MP-PRE; CF-OAS |
| `preference.back_urls.failure` | URL | `checkout_session.cancel_url` | URL do botão Voltar | Copiar. Recusa de cartão não redireciona: o comprador tenta de novo na página. | MP-PRE; CF-OAS |
| `preference.back_urls.pending` | URL | sem equivalente | não se aplica | Pix e boleto pendentes chegam por `checkout.session.async.payment.succeeded` e `checkout.session.async.payment.failed`. | MP-PRE; CF-OAS |
| `preference.auto_return` | `approved` ou `all` | sem equivalente | não se aplica | Remover. O retorno usa `success_url`. | MP-PRE; CF-OAS |
| `preference.external_reference` | Texto | `checkout_session.client_reference_id` | Texto de até 200 caracteres imprimíveis | Copiar. | MP-PRE; CF-OAS |
| `preference.notification_url` | URL | `webhook_endpoint.url` | URL `https` pública | Não há URL por sessão. | MP-PRE; CF-OAS |
| `preference.payment_methods.excluded_payment_types` | Lista de tipos a excluir | `checkout_session.payment_method_types` | Lista dos métodos aceitos: `credit_card`, `pix`, `boleto` | Inverter a lógica: liste o que aceita, na ordem em que o comprador vê. | MP-PRE; CF-OAS |
| `preference.payment_methods.installments` | Inteiro com o máximo de parcelas | `checkout_session.payment_method_options` | Objeto; `credit_card.installments.max_count` de `1` a `21` | Copiar para `payment_method_options.credit_card.installments.max_count`. O plano da organização limita o valor. | MP-PRE; CF-PAR |
| `preference.expiration_date_to` | Data ISO 8601 | `checkout_session.expires_at` | Instante em UTC, somente leitura; a sessão vale 24 horas | Não é enviado. Para encerrar antes, use `POST /v1/checkout-sessions/{id}/expire`. | MP-PRE; CF-OAS |
| `preference.marketplace_fee` | Número decimal em reais | `organization.fee_plan` | ID `plan_...` | Ver seção 14. | MP-PRE; CF-PLT |
| `preference.metadata` | Objeto | `checkout_session.metadata` | Objeto texto para texto | Mesma regra de `payment.metadata`. | MP-PRE; CF-MET |
| `collection_status` e `status` na URL de retorno | Parâmetros de consulta na URL | `checkout_session.payment_status` | Texto, lido pela API | Não confie na URL. Consulte `GET /v1/checkout-sessions/{id}` no servidor. | MP-PRE; CF-OAS |
| `merchant_order_id` na URL de retorno | Parâmetro de consulta | sem equivalente | não se aplica | Remover a consulta a `GET /merchant_orders/{id}`. | MP-PRE; CF-OAS |

Link de pagamento criado no painel do Mercado Pago não tem objeto de API documentado para exportar (pendência P-17). Recrie cada link ativo como `payment_link` (`POST /v1/payment-links`) ou no Dashboard e troque o endereço divulgado.

## 10. Plano de assinatura

Importa por API. Objeto de origem: `preapproval_plan`. Destino: um `product` e um `price`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `preapproval_plan.id` | Texto de 32 caracteres hexadecimais | `product.metadata` | Objeto texto para texto | Gravar em `metadata.source_id` do `product` e do `price`. | MP-PLA; CF-OAS |
| `preapproval_plan.reason` | Texto | `product.name` | Texto (obrigatório) | Copiar. | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.transaction_amount` | Número decimal em reais, ex. `49.90` | `price.unit_amount` | Inteiro em centavos, ex. `4990` | Multiplicar por 100 e arredondar uma vez. | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.currency_id` | Texto `BRL` | `price.currency` | Texto `brl` | Minúsculas. | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.frequency_type` | `days` ou `months` | `price.recurring.interval` | `day`, `week`, `month` ou `year` | `months` vira `month`; `days` vira `day`. | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.frequency` | Inteiro | `price.recurring.interval_count` | Inteiro; máximo de `1460` em `day` e de `48` em `month` | Copiar. Exemplo: `frequency: 12` com `months` vira `interval: "month"` e `interval_count: 12`. | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.free_trial.frequency` | Inteiro, na unidade de `free_trial.frequency_type` | `price.recurring.trial_period_days` | Inteiro em dias | Em `days`, copiar. Em `months`, converter para dias com a regra combinada com o usuário (o contrato pede dias). | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.repetitions` | Inteiro de 1 a 99 | `subscription.cancel_at` | Instante em UTC, no futuro | Não há contagem de ciclos no preço. Calcule a data do último ciclo e envie em `cancel_at` de cada assinatura. Pendência P-18. | MP-PLA; CF-OAS |
| `preapproval_plan.auto_recurring.billing_day` | Inteiro de 1 a 28 | `subscription.billing_cycle_anchor` | Instante em UTC | Não é campo do preço. O dia de cobrança de cada assinatura vem de `billing_cycle_anchor`. | MP-PLA; CF-IMP |
| `preapproval_plan.auto_recurring.billing_day_proportional` | Booleano | `subscription.proration_behavior` | Texto; na importação é sempre `none` | Não migra a regra. O período em curso já foi cobrado na origem. | MP-PLA; CF-IMP |
| `preapproval_plan.payment_methods_allowed` | Objeto com `payment_types` e `payment_methods` | sem equivalente | não se aplica | Remover. A assinatura cobra no cartão padrão ou por fatura. | MP-PLA; CF-OAS |
| `preapproval_plan.back_url` | URL | `checkout_session.success_url` | URL | Só para vendas novas por Checkout Session. | MP-PLA; CF-OAS |
| `preapproval_plan.external_reference` | Texto | `price.metadata` | Objeto texto para texto | Gravar em `metadata.external_reference`. | MP-PLA; CF-MET |
| `preapproval_plan.init_point` | URL de adesão no Mercado Pago | `payment_link.url` | URL | Não converte. Para vender o plano por link, crie um `payment_link` com o `price` recorrente. | MP-PLA; CF-OAS |
| `preapproval_plan.status` | `active` ou `cancelled` | `price.is_active` | Booleano | `active` vira `true`. Plano `cancelled` sem assinatura ativa não é importado. | MP-PLA; CF-OAS |

Os campos financeiros de um `price` são imutáveis. Valor errado se corrige criando outro `price`, não editando.

## 11. Assinatura

Importa por API, com `POST /v1/subscriptions` em modo de importação. Objeto de origem: `preapproval`. Destino: `subscription`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `preapproval.id` | Texto de 32 caracteres hexadecimais | `subscription.metadata` | Objeto texto para texto | Gravar em `metadata.source_id` e usar na chave de idempotência `mig-mercadopago-subscription-<id>`. | MP-ASS; CF-IMP |
| `preapproval.payer_id` | Inteiro | `subscription.customer` | ID `cus_...` | Converter pelo de-para de clientes. `payer_id` é o usuário pagador no Mercado Pago, não o `customer.id`: cruze os dois pelo banco do projeto. Sem `customer` na origem para o pagador, crie o cliente com o e-mail guardado no banco do projeto. | MP-ASS; CF-OAS |
| `preapproval.payer_email` | Texto; campo de criação e filtro de busca, ausente na resposta de leitura | `customer.email` | Texto | Não vem na leitura da assinatura. Use o e-mail que o projeto guardou ao criar a assinatura para localizar ou criar o `customer`. | MP-ASS; CF-OAS |
| `preapproval.preapproval_plan_id` | Texto de 32 caracteres | `subscription.items` | Lista; cada item tem `price` | Converter pelo de-para de preços e enviar em `items[0].price`. | MP-ASS; CF-OAS |
| `preapproval.auto_recurring.transaction_amount` | Número decimal em reais | `price.unit_amount` | Inteiro em centavos | Em assinatura sem plano, ou com valor diferente do plano, crie um `price` próprio para esse valor. | MP-ASS; CF-OAS |
| `preapproval.auto_recurring.frequency` | Inteiro | `price.recurring.interval_count` | Inteiro | Mesma regra do plano. | MP-ASS; CF-OAS |
| `preapproval.auto_recurring.frequency_type` | `days` ou `months` | `price.recurring.interval` | `day` ou `month` | Mesma regra do plano. | MP-ASS; CF-OAS |
| `preapproval.next_payment_date` | Data ISO 8601 com offset, ex. `2027-01-10T10:00:00.000-04:00` | `subscription.billing_cycle_anchor` | Instante em UTC, no futuro, ex. `2027-01-10T14:00:00Z` | Converter para UTC. Vira `current_period_end` e `next_billing_at`. | MP-ASS; CF-IMP |
| `preapproval.date_created` | Data ISO 8601 com offset | `subscription.backdate_start_date` | Instante em UTC, no passado | Regra desta skill: use `next_payment_date` menos um ciclo; se o resultado for anterior a `date_created`, use `date_created`. Vira `current_period_start` e `start_date`. | MP-ASS; CF-IMP |
| `preapproval.auto_recurring.free_trial` | Objeto com `frequency` e `frequency_type` | `subscription.trial_end` | Instante em UTC, no futuro | Só quando o teste ainda não terminou (`summarized.charged_quantity` igual a `0`): envie `next_payment_date` em `trial_end`, sem `billing_cycle_anchor`. | MP-ASS; CF-IMP |
| `preapproval.auto_recurring.end_date` | Data ISO 8601 | `subscription.cancel_at` | Instante em UTC, no futuro | Converter para UTC e enviar depois da criação, em `POST /v1/subscriptions/{id}`. | MP-ASS; CF-OAS |
| `preapproval.card_id` | Inteiro | `subscription.default_payment_method` | ID `pm_...` ou `null` | Não converte. Importe sem cartão; o campo é preenchido quando o cliente recadastra. | MP-ASS; CF-IMP |
| `preapproval.payment_method_id` | Texto, ex. `visa`, `account_money` | `subscription.collection_method` | `charge_automatically` ou `send_invoice` | Sem `pm_...` na Chargefy, não envie o campo na importação: a assinatura fica em `send_invoice`. `account_money` (saldo em conta) não tem equivalente: a assinatura segue por fatura. | MP-ASS; CF-IMP |
| `preapproval.reason` | Texto de até 60 caracteres | `subscription.metadata` | Objeto texto para texto | O nome exibido vem do `product`. Se o projeto usa o texto, grave em `metadata.reason`. | MP-ASS; CF-OAS |
| `preapproval.external_reference` | Texto de até 255 caracteres | `subscription.metadata` | Objeto; valor de até 500 caracteres | Gravar em `metadata.external_reference`. | MP-ASS; CF-MET |
| `preapproval.status` | `pending`, `authorized`, `paused`, `cancelled` | `subscription.status` | Enum com 8 valores | Tabela da seção 16. | MP-ASS; CF-OAS |
| `preapproval.last_modified` | Data ISO 8601 | `subscription.canceled_at` | Instante em UTC | Só em assinatura `cancelled` importada como histórico. A origem não tem campo próprio de data de cancelamento (pendência P-09). O envio de `canceled_at` na criação está em pendência (P-03). | MP-ASS; CF-IMP |
| `preapproval.summarized.charged_quantity` | Inteiro | sem equivalente | não se aplica | Não migra. Use para decidir entre ativa e em teste, e compare com `summarized.quotas` para saber se a assinatura já terminou. | MP-ASS; CF-OAS |
| `preapproval.summarized.quotas` | Inteiro: total de cobranças previstas | `subscription.cancel_at` | Instante em UTC, no futuro | Não há contagem de ciclos. Quando houver total previsto, calcule a data do último ciclo e envie em `cancel_at`. Pendência P-18. | MP-ASS; CF-OAS |
| `preapproval.summarized.semaphore` | `green`, `yellow`, `red` ou vazio | sem equivalente | não se aplica | Não migra. Assinatura `yellow` ou `red` tem cobrança em atraso na origem: resolva antes de importar. | MP-ASS; CF-OAS |
| `preapproval.init_point` | URL | sem equivalente | não se aplica | Remover. | MP-ASS; CF-OAS |
| `preapproval.back_url` | URL | sem equivalente | não se aplica | Remover. | MP-ASS; CF-OAS |

Campos fixos em toda assinatura importada, sem origem no Mercado Pago: `subscription.proration_behavior` igual a `none` e `subscription.metadata` com `migrated_from`, `source_id`, `source_object` e `migration_batch`.

## 12. Cobrança da assinatura

Não importa: é histórico. Objeto de origem: `authorized_payment`. Destino conceitual: `invoice`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `authorized_payment.id` | Inteiro | `invoice.id` | Texto, `inv_` e 16 caracteres | Não converte. | MP-COB; CF-OAS |
| `authorized_payment.preapproval_id` | Texto de 32 caracteres | `invoice.subscription` | ID `sub_...` | Não converte. | MP-COB; CF-OAS |
| `authorized_payment.transaction_amount` | Número decimal em reais | `invoice.amount_due` | Inteiro em centavos | Não converte. | MP-COB; CF-OAS |
| `authorized_payment.debit_date` | Data ISO 8601 | `invoice.due_date` | Instante em UTC | Não converte. | MP-COB; CF-OAS |
| `authorized_payment.retry_attempt` | Inteiro | `invoice.attempt_count` | Inteiro | Não converte. | MP-COB; CF-OAS |
| `authorized_payment.payment.id` | Inteiro | `invoice.payment_intent` | ID `pi_...` | Não converte. | MP-COB; CF-OAS |
| `authorized_payment.status` | `scheduled`, `processed`, `recycling`, `cancelled` | `invoice.status` | `draft`, `open`, `paid`, `uncollectible`, `void` | Tabela da seção 16. | MP-COB; CF-OAS |

## 13. Reembolso, cancelamento e contestação

Não importa: é histórico. A tabela serve para reescrever o código.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `refund.payment_id` | Inteiro; o ID vai no caminho `POST /v1/payments/{id}/refunds` | `refund.payment_intent` | ID `pi_...`, enviado no corpo de `POST /v1/refunds` | O ID sai do caminho e vai para o corpo. Envie um só entre `payment_intent` e `charge`. | MP-REE; CF-OAS |
| `refund.amount` | Número decimal em reais; ausente é reembolso total | `refund.amount` | Inteiro em centavos; ausente é reembolso total | Multiplicar por 100 e arredondar uma vez. | MP-REE; CF-OAS |
| `refund.id` | Inteiro | `refund.id` | Texto, `re_` e 16 caracteres | Não converte. | MP-REE; CF-OAS |
| `refund.status` | `approved`, `in_process`, `rejected`, `cancelled`, `authorized` | `refund.status` | `pending`, `succeeded`, `failed`, `canceled`, `requires_action` | Tabela da seção 16. | MP-REE; CF-OAS |
| `refund.reason` | Texto | `refund.reason` | `duplicate`, `fraudulent` ou `requested_by_customer` | Escolha um dos três valores ou omita. | MP-REE; CF-OAS |
| `refund.source.type` | `Admin`, `Collector`, `BPP` ou `Marketplace` | sem equivalente | não se aplica | Ignorar. | MP-REE; CF-OAS |
| `payment.status` igual a `cancelled`, enviado em `PUT /v1/payments/{id}` | Texto no corpo | `payment_intent.status` | `canceled`, pelo endpoint próprio | Trocar por `POST /v1/payment-intents/{id}/cancel`. A grafia muda: `cancelled` na origem, `canceled` na Chargefy. | MP-PAG; CF-OAS |
| `chargeback.id` | Texto numérico | `dispute.id` | Texto, `dp_` e 16 caracteres | Não converte. | MP-CBK; CF-OAS |
| `chargeback.payments` | Lista de IDs de pagamento | `dispute.payment_intent` | ID `pi_...` | Não converte. Na Chargefy a disputa aponta para um pagamento. | MP-CBK; CF-OAS |
| `chargeback.amount` | Número decimal | `dispute.amount` | Inteiro em centavos | Não converte. | MP-CBK; CF-OAS |
| `chargeback.reason` | Texto livre da bandeira | `dispute.reason` | Enum com 8 valores | Não converte. | MP-CBK; CF-OAS |
| `chargeback.documentation_status` | `pending`, `review_pending`, `valid`, `invalid`, `not_supplied`, `not_applicable` | `dispute.status` | Enum com 7 valores | Tabela da seção 16. | MP-CBK; CF-OAS |
| `chargeback.date_documentation_deadline` | Data ISO 8601 ou `null` | `dispute.evidence_details` | Objeto; `due_by` é o prazo da defesa | Não converte. Leia o prazo em `evidence_details.due_by`. | MP-CBK; CF-OAS |
| `chargeback.coverage_applied` | Booleano | sem equivalente | não se aplica | Ignorar. | MP-CBK; CF-OAS |

Diferenças que mudam o código:

- No Mercado Pago o reembolso é aceito até 180 dias depois da aprovação e exige saldo na conta. Na Chargefy, Pix aceita reembolso até 90 dias depois do pagamento e boleto pago não tem reembolso pela API (a criação responde `422`).
- No Mercado Pago a idempotência usa o header `X-Idempotency-Key`. Na Chargefy o header é `Idempotency-Key`.

## 14. Marketplace e split

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| Vendedor conectado por OAuth (`user_id`) | Inteiro | `organization.id` | Texto, `org_` e 16 caracteres | Criar uma `organization` filha por vendedor com `POST /v1/organizations` (`name` e `document` obrigatórios). Guardar o par no de-para. | MP-SPL; CF-PLT |
| Token de acesso do vendedor, devolvido por `POST /oauth/token` | Texto com validade de 180 dias | sem equivalente | Header `Organization: org_...` com a chave da plataforma | Remover o armazenamento de tokens por vendedor. | MP-OAU; CF-PLT |
| `refresh_token` do vendedor | Texto | sem equivalente | não se aplica | Remover a rotina de renovação. | MP-OAU; CF-PLT |
| `payment.application_fee` | Número decimal em reais, por venda | `organization.fee_plan` | ID `plan_...`, por organização | Não há valor por venda. Monte planos de taxas e atribua um a cada organização. Pendência P-05. | MP-SPL; CF-PLT |
| `preference.marketplace_fee` | Número decimal em reais, por venda | `organization.fee_plan` | ID `plan_...`, por organização | Mesma regra de `application_fee`. | MP-SPL; CF-PLT |
| Cadastro do vendedor (feito na conta do Mercado Pago) | Feito pelo vendedor | `organization.activation_status` | `not_submitted`, `in_review`, `action_required`, `active`, `rejected`, `disabled` | O vendedor passa pela ativação da Chargefy, hospedada ou por API. Não há transferência de cadastro. | MP-SPL; CF-PLT |
| Notificação `mp-connect` | Tópico de webhook | `organization.activation_status` | Enum, avisado por `organization.updated` | Trocar o tratamento de vínculo e desvínculo pelo evento da organização. | MP-SPL; CF-PLT |

Regras que mudam o desenho:

- Cada organização filha é dona do próprio catálogo, dos próprios clientes e dos próprios pagamentos. Não há compartilhamento entre organizações. Cliente e plano de um vendedor são importados dentro da organização dele, com o header `Organization`.
- `fee_plan` só é aceito com chave `ch_live_...`. Com chave de teste, omita o campo: enviar retorna `400` com `livemode_mismatch`.
- No Mercado Pago o split 1:1 existe no Checkout Pro, no Checkout Transparente pela API de Pagamentos e no Checkout Bricks. A API de Orders não documenta equivalente a `application_fee`.

## 15. Recebimento e conciliação

O prazo de recebimento e as taxas mudam em relação à origem. A condição que vale é a contratada pela conta, visível no Dashboard em Configurações → Pagamentos → Taxas e juros. A página pública é `https://docs.chargefy.io/business-model/fees`. O usuário confirma a condição dele com o time em `https://chargefy.io/conversar` antes da virada, porque isso afeta o fluxo de caixa no mês da migração. A antecipação existe e é opcional.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `payment.money_release_date` | Data ISO 8601 em que o saldo da venda é liberado | `transaction.available_at` | Instante em UTC | Não converte. Trocar a leitura do campo na conciliação. | MP-PAG; CF-OAS |
| `payment.money_release_schema` | Texto | sem equivalente | não se aplica | Remover. | MP-PAG; CF-OAS |
| `payment.transaction_details.net_received_amount` | Número decimal em reais | `transaction.net_amount` | Inteiro em centavos | Não converte. | MP-PAG; CF-OAS |
| `payment.transaction_details.installment_amount` | Número decimal em reais | `transaction.installment` | Inteiro: número da parcela, com o total em `installment_count` | Não converte. Na Chargefy cada parcela a receber é uma `transaction`. | MP-PAG; CF-OAS |
| Linha `release` do Relatório de Liberações | Linha de CSV com `SOURCE_ID`, `NET_CREDIT_AMOUNT`, `GROSS_AMOUNT` | `transaction.settled_at` | Instante em UTC | Não converte. Trocar a leitura do CSV por `GET /v1/transactions`. | MP-PAG; CF-OAS |
| Retirada de saldo | Linha do Relatório de Dinheiro em conta | `payout.id` | Texto, `po_` e 16 caracteres | Não converte. Depósitos ficam em `GET /v1/payouts`. | MP-PAG; CF-OAS |

## 16. Status: lista completa

### 16.1 Pagamento (`payment.status`, 9 valores)

| Status na origem | Significado na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- | --- |
| `pending` | O comprador ainda não concluiu o pagamento (boleto ou Pix gerado) | `payment_intent.status` igual a `requires_action` | Não importa. Deixe concluir ou vencer na origem. No código novo, trate `requires_action` como aguardando pagamento. |
| `approved` | Aprovado e creditado | `payment_intent.status` igual a `succeeded` | Não importa. No código novo, libere o pedido em `payment.intent.succeeded`. |
| `authorized` | Autorizado, ainda não capturado | `payment_intent.status` igual a `requires_capture` | Capture ou cancele na origem antes da virada. |
| `in_process` | Em análise | `payment_intent.status` igual a `processing` | Aguarde o resultado na origem. |
| `in_mediation` | O comprador abriu uma disputa | `charge.disputed` igual a `true`, com `dispute.status` igual a `needs_response` ou `under_review` | Resolva na origem. Mantenha o webhook da origem ativo até o fim. |
| `rejected` | Recusado; o comprador tem direito a nova tentativa | `payment_intent.status` igual a `requires_payment_method`, com `last_payment_error` | Não importa. |
| `cancelled` | Cancelado por uma das partes ou vencido | `payment_intent.status` igual a `canceled` | Não importa. Na Chargefy um Pix vencido volta para `requires_payment_method`; `canceled` só acontece por decisão. |
| `refunded` | Reembolsado | `charge.refunded` igual a `true`, com `refund.status` igual a `succeeded` | Não importa. O `payment_intent.status` continua `succeeded`. |
| `charged_back` | Chargeback aplicado | `charge.disputed` igual a `true`, com `dispute.status` igual a `lost` ou `won` | Resolva na origem. |

### 16.2 Detalhe do pagamento (`payment.status_detail`, 53 valores)

A Chargefy não tem um campo com a mesma granularidade. O motivo de uma recusa fica em `payment_intent.last_payment_error.category` (`issuer_declined`, `invalid`, `blocked`, `processing_error`, `expired`) e a orientação em `advice_code` (`confirm_card_data`, `do_not_try_again`, `try_again_later`). A coluna Ação diz o que o código novo faz.

| `status_detail` na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `accredited` | `payment_intent.status` igual a `succeeded` | Liberar o pedido. |
| `partially_refunded` | `charge.amount_refunded` maior que zero e `charge.refunded` igual a `false` | Ler o valor em `charge.amount_refunded`. |
| `partially_bpp_refunded` | sem equivalente | Remover do código: é resultado de mediação do Mercado Pago. |
| `partially_bpp_covered` | sem equivalente | Remover do código. |
| `bpp_refunded` | sem equivalente | Remover do código. |
| `bpp_covered` | sem equivalente | Remover do código. |
| `refunded` | `refund.status` igual a `succeeded` | Tratar em `charge.refunded`. |
| `pending_capture` | `payment_intent.status` igual a `requires_capture` | Capturar com `POST /v1/payment-intents/{id}/capture`. |
| `by_collector` | `payment_intent.status` igual a `canceled` | Ler o motivo em `payment_intent.cancellation_reason`. Não há valor que diga quem cancelou. |
| `by_payer` | `payment_intent.status` igual a `canceled` | Ler o motivo em `payment_intent.cancellation_reason`. |
| `by_admin` | `payment_intent.status` igual a `canceled` | Ler o motivo em `payment_intent.cancellation_reason`. |
| `expired` | `payment_intent.cancellation_reason` igual a `expired`, ou retorno a `requires_payment_method` | Oferecer novo código Pix ou novo boleto. |
| `offline_process` | `payment_intent.status` igual a `processing` | Aguardar o webhook. |
| `pending_contingency` | `payment_intent.status` igual a `processing` | Aguardar o webhook. |
| `pending_review_manual` | `payment_intent.status` igual a `processing` | Aguardar o webhook. |
| `deferred_retry` | `payment_intent.status` igual a `processing` | Aguardar o webhook. |
| `pending_provider_response` | `payment_intent.status` igual a `processing` | Aguardar o webhook. |
| `pending_waiting_transfer` | `payment_intent.status` igual a `requires_action` | Mostrar o código Pix. |
| `pending_waiting_payment` | `payment_intent.status` igual a `requires_action` | Mostrar o boleto. |
| `pending_waiting_for_remedy` | `payment_intent.status` igual a `requires_action` | Mostrar a instrução de pagamento. |
| `pending_challenge` | sem equivalente | Remover: a Chargefy não tem desafio 3DS. |
| `pending` | `dispute.status` igual a `under_review` | Acompanhar a disputa. |
| `in_process` | `dispute.status` igual a `needs_response` ou `under_review` | Enviar a defesa até `evidence_details.due_by`. |
| `settled` | `dispute.status` igual a `lost` | Registrar a perda. |
| `reimbursed` | `dispute.status` igual a `won` | Registrar o ganho. |
| `bank_rejected` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro meio de pagamento. |
| `bank_error` | `last_payment_error.category` igual a `processing_error` | Seguir `advice_code`. |
| `cc_rejected_3ds_challenge` | sem equivalente | Remover. |
| `cc_rejected_3ds_mandatory` | sem equivalente | Remover. |
| `cc_rejected_bad_filled_card_number` | `last_payment_error.category` igual a `invalid` | Pedir a correção dos dados (`advice_code` igual a `confirm_card_data`). |
| `cc_rejected_bad_filled_date` | `last_payment_error.category` igual a `invalid` | Pedir a correção dos dados. |
| `cc_rejected_bad_filled_other` | `last_payment_error.category` igual a `invalid` | Pedir a correção dos dados. |
| `cc_rejected_bad_filled_security_code` | `last_payment_error.category` igual a `invalid` | Pedir a correção dos dados. |
| `cc_rejected_blacklist` | `last_payment_error.category` igual a `blocked` | Não repetir (`advice_code` igual a `do_not_try_again`). |
| `cc_rejected_call_for_authorize` | `last_payment_error.category` igual a `issuer_declined` | Orientar o comprador a falar com o emissor. |
| `cc_rejected_card_disabled` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro cartão. |
| `cc_rejected_card_type_not_allowed` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro cartão. |
| `cc_rejected_duplicated_payment` | `last_payment_error.category` igual a `processing_error` | Conferir se a venda já foi paga antes de repetir. |
| `cc_rejected_high_risk` | `last_payment_error.category` igual a `blocked` | Não repetir. |
| `cc_rejected_insufficient_amount` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro cartão ou outro meio. |
| `cc_rejected_invalid_installments` | Erro `400` com `installment_count_exceeds_maximum` | Corrigir o número de parcelas antes de confirmar. |
| `cc_rejected_max_attempts` | `last_payment_error.category` igual a `issuer_declined` | Tentar mais tarde (`advice_code` igual a `try_again_later`). |
| `cc_rejected_other_reason` | `last_payment_error.category` igual a `issuer_declined` | Seguir `advice_code`. |
| `cc_rejected_time_out` | `last_payment_error.category` igual a `processing_error` | Seguir `advice_code`. |
| `cc_amount_rate_limit_exceeded` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro meio de pagamento. |
| `rejected_high_risk` | `last_payment_error.category` igual a `blocked` | Não repetir. |
| `rejected_insufficient_data` | Erro `400` com `parameter_missing` | Enviar o campo indicado em `error.param`. |
| `rejected_by_bank` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro meio de pagamento. |
| `rejected_by_regulations` | `last_payment_error.category` igual a `blocked` | Não repetir. |
| `rejected_by_biz_rule` | `last_payment_error.category` igual a `blocked` | Não repetir. |
| `rejected_other_reason` | `last_payment_error.category` igual a `issuer_declined` | Seguir `advice_code`. |
| `payer_unavailable` | `last_payment_error.category` igual a `blocked` | Não repetir. |
| `insufficient_amount` | `last_payment_error.category` igual a `issuer_declined` | Pedir outro meio de pagamento. |

A correspondência de recusas acima é a regra desta skill para o código novo, por significado. Os dois provedores não publicam uma tabela comum. Trate a `category` e o `advice_code` recebidos como a verdade e não derive um do outro.

### 16.3 Order (`order.status` e `status_detail`, 16 combinações)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `created` com `created` | `payment_intent.status` igual a `requires_payment_method` ou `requires_confirmation` | Não importa. |
| `processed` com `accredited` | `payment_intent.status` igual a `succeeded` | Não importa. |
| `processed` com `partially_refunded` | `charge.amount_refunded` maior que zero | Não importa. |
| `processing` com `in_process` | `payment_intent.status` igual a `processing` | Aguarde o resultado na origem. |
| `action_required` com `waiting_payment` | `payment_intent.status` igual a `requires_action` | Deixe concluir ou vencer na origem. |
| `action_required` com `waiting_capture` | `payment_intent.status` igual a `requires_capture` | Capture ou cancele na origem antes da virada. |
| `action_required` com `waiting_transfer` | `payment_intent.status` igual a `requires_action` | Deixe concluir ou vencer na origem. |
| `action_required` com `waiting_retry` | `payment_intent.status` igual a `processing` | Aguarde o resultado na origem. |
| `canceled` com `canceled` | `payment_intent.status` igual a `canceled` | Não importa. |
| `canceled` com `expired` | `payment_intent.cancellation_reason` igual a `expired` | Não importa. |
| `charged_back` com `in_process` | `dispute.status` igual a `needs_response` ou `under_review` | Resolva na origem. |
| `charged_back` com `settled` | `dispute.status` igual a `lost` | Não importa. |
| `charged_back` com `reimbursed` | `dispute.status` igual a `won` | Não importa. |
| `failed` com `expired` | `payment_intent.status` igual a `requires_payment_method` | Não importa. |
| `failed` com `failed` | `payment_intent.status` igual a `requires_payment_method`, com `last_payment_error` | Não importa. |
| `refunded` com `refunded` | `charge.refunded` igual a `true` | Não importa. |

A página de status de transação da API de Orders lista ainda estes `status_detail` de transação: `pending_review_manual`, `pending_challenge`, `in_review`, `bad_filled_card_data`, `invalid_card_token`, `high_risk`, `rejected_by_issuer`, `required_call_for_authorize`, `max_attempts_exceeded`, `card_disabled`, `insufficient_amount`, `amount_limit_exceeded`, `processing_error`, `invalid_installments`, `3ds_challenge_expired`, `card_insufficient_amount`. Todos seguem a regra de recusas da seção 16.2: dado inválido vira `invalid`, risco vira `blocked`, recusa do emissor vira `issuer_declined`, erro de processamento vira `processing_error`.

### 16.4 Assinatura (`preapproval.status`, 4 valores)

| Status na origem | Significado na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- | --- |
| `authorized` | Assinatura com meio de pagamento válido | `subscription.status` igual a `active` (ou `trialing`, se o teste grátis ainda corre) | Importar com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. |
| `pending` | Assinatura sem meio de pagamento; aguarda o comprador no `init_point` | `subscription.status` igual a `incomplete` | Não importar: nunca houve cobrança. Se o cliente ainda interessa, venda de novo por Checkout Session. |
| `paused` | Cobrança suspensa; depois de 90 dias pausada é cancelada pelo Mercado Pago | `subscription.status` igual a `paused` | A decidir com o usuário: reativar na origem e importar como ativa, ou não importar. A importação direta como pausada está em pendência (P-08). |
| `cancelled` | Encerrada; não volta | `subscription.status` igual a `canceled` | Não importar por padrão. A importação como histórico depende da pendência P-03. |

Os outros valores do enum da Chargefy (`past_due`, `unpaid`, `incomplete_expired`) não têm origem no Mercado Pago: nascem depois da virada, quando uma fatura vence sem pagamento.

### 16.5 Cobrança da assinatura (`authorized_payment.status`, 4 valores)

| Status na origem | Significado na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- | --- |
| `scheduled` | Cobrança agendada | `invoice.status` igual a `draft` | Não importa. A Chargefy gera a fatura do próximo ciclo sozinha. |
| `processed` | Cobrança paga | `invoice.status` igual a `paid` | Não importa. |
| `recycling` | Cobrança em nova tentativa depois de falha | `invoice.status` igual a `open`, com `subscription.status` igual a `past_due` | Não importe a assinatura enquanto houver cobrança em `recycling`: espere o desfecho na origem. |
| `cancelled` | Cobrança cancelada | `invoice.status` igual a `void` | Não importa. |

### 16.6 Plano (`preapproval_plan.status`, 2 valores)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `active` | `price.is_active` igual a `true` | Importar. |
| `cancelled` | `price.is_active` igual a `false` | Importar só se houver assinatura ativa nesse plano. Depois de importar, desative o preço para novas vendas. |

### 16.7 Reembolso (`refund.status`, 5 valores)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `approved` | `refund.status` igual a `succeeded` | Não importa. |
| `in_process` | `refund.status` igual a `pending` | Aguarde o desfecho na origem. |
| `rejected` | `refund.status` igual a `failed` | Não importa. |
| `cancelled` | `refund.status` igual a `canceled` | Não importa. |
| `authorized` | `refund.status` igual a `pending` | Aguarde o desfecho na origem. |

### 16.8 Documentação do chargeback (`chargeback.documentation_status`, 6 valores)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `pending` | `dispute.status` igual a `needs_response` | Envie a documentação na origem. |
| `review_pending` | `dispute.status` igual a `under_review` | Aguarde na origem. |
| `valid` | `dispute.status` igual a `won` | Não importa. |
| `invalid` | `dispute.status` igual a `lost` | Não importa. |
| `not_supplied` | `dispute.status` igual a `lost` | Não importa. |
| `not_applicable` | sem equivalente | Não importa. |

## 17. Sem equivalente: lista e ação

| Recurso do Mercado Pago | Situação na Chargefy | Ação concreta |
| --- | --- | --- |
| Cartão salvo (`card_id`) e token de cartão | Não há importação de cartão por API | Recadastro pelo cliente final ou pedido de portabilidade. Pendências P-01 e P-02. |
| Histórico de pagamentos, cobranças, reembolsos e chargebacks | Não é importado | Exportar para arquivo e guardar no sistema do cliente. |
| `application_fee` e `marketplace_fee` por venda | Só `fee_plan` por organização | Redesenhar a comissão em planos de taxas. Pendência P-05. |
| OAuth por vendedor (token de acesso e `refresh_token`) | Chave de plataforma com header `Organization` | Remover tokens por vendedor. |
| Pagamento com saldo em conta (`account_money`) e carteira digital | Sem método equivalente | Oferecer cartão, Pix ou boleto. |
| Cartão de débito online | As páginas públicas divergem | Pendência P-10. |
| Desafio 3DS (`three_d_secure_mode`) | A Chargefy não tem desafio 3DS | Remover do código. |
| `statement_descriptor` por pagamento | Não existe em `payment_intent` | Pendência P-13. |
| `notification_url` por pagamento ou por preferência | Endpoint cadastrado por ambiente | Cadastrar `webhook_endpoint`. |
| Validade do Pix definida por cobrança (`date_of_expiration`) | O código vale 15 minutos | Regenerar o código. Pendência P-12. |
| Boleto criado direto na API de pagamentos | Boleto só por Checkout Session ou fatura | Trocar o fluxo. |
| `binary_mode` | Sem equivalente | Remover e tratar o resultado por webhook. |
| `back_urls.pending` e `auto_return` | Sem equivalente | Usar `success_url` e os eventos assíncronos da sessão. |
| Limite por número de cobranças (`repetitions`) | Sem contador de ciclos | Calcular `cancel_at`. Pendência P-18. |
| Assinatura pausada (`paused`) na importação | Caminho não descrito na página de importação | Pendência P-08. |
| Mediação e cobertura do Mercado Pago (`bpp_*`, `coverage_applied`) | Sem equivalente | Remover do código. |
| Card Updater (`card.updated`) | Sem equivalente documentado | Remover o tratamento. |
| Plugin de loja (Shopify, WooCommerce, Nuvemshop, VTEX, Wix, Adobe Commerce) | Sem plugin documentado | Pendência P-15. |
| Link de pagamento criado no painel | Sem exportação documentada na origem | Recriar como `payment_link`. Pendência P-17. |

## Pendências deste arquivo

- P-03: `canceled_at` na criação de assinatura (a página de importação usa; o contrato OpenAPI não lista o campo no corpo).
- P-05: comissão da plataforma por venda, equivalente a `application_fee` e `marketplace_fee`.
- P-08: importação de assinatura pausada.
- P-09: data de cancelamento de um `preapproval`.
- P-10: cartão de débito online na Chargefy.
- P-12: validade do código Pix configurável.
- P-13: texto na fatura do cartão do cliente final.
- P-15: plugins de loja na Chargefy.
- P-17: exportação dos links de pagamento criados no painel do Mercado Pago.
- P-18: limite por número de ciclos em assinatura.
