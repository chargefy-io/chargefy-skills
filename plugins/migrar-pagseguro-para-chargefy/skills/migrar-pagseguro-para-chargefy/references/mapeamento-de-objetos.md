# Mapeamento de objetos: PagSeguro / PagBank para Chargefy

## Para que serve

Diz, campo a campo, para onde vai cada dado da origem na Chargefy, em que formato, com qual transformação e de qual fonte o fato saiu. Traz também todos os status da origem com o valor correspondente na Chargefy e a ação de migração.

## Quando ler

- Na Fase 2, depois do inventário, para montar o mapeamento do projeto.
- Ao escrever o script de exportação ou de importação, para converter cada campo.
- Ao reescrever uma regra de negócio que depende de status.

## Resumo

- A origem tem várias gerações de API no ar. Classifique cada ocorrência do inventário antes de mapear.
- Entram na Chargefy: clientes, produtos, preços e assinaturas. Vendas e pagamentos já processados na origem não são importados.
- Cartão salvo e token da origem não viram `payment_method`. O cartão é recoletado.
- Valores: centavos inteiros na API atual da origem e na Chargefy. Texto decimal no legado.
- O status de uma assinatura importada não é enviado. Ele nasce do campo de data usado: `billing_cycle_anchor`, `trial_end` ou `canceled_at`.
- Split em valor fixo, cartão de débito online, 3DS e carteiras digitais não têm equivalente documentado.

## Sumário

1. Legenda das fontes
2. Como reconhecer a geração de API
3. Objetos lado a lado
4. Convenções que mudam em tudo
5. Cliente
6. Plano, produto e preço
7. Assinatura
8. Adesão legada (pre-approval)
9. Pedido e cobrança
10. Checkout PagBank e Link de Pagamento
11. Transação legada
12. Reembolso
13. Chargeback e disputa
14. Conta, Connect e split
15. Fatura e pagamento da recorrência
16. Status, um por linha
17. O que não tem equivalente
18. Exemplo com valores dos dois lados
19. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Fonte `PB-*` foi lida por resumo automático da página oficial: cada linha que a cita leva `Conferir no original`. Fonte `CF-*` foi lida no contrato OpenAPI ou em página lida por inteiro.

| Código | Fonte |
| --- | --- |
| CF-OAS | Contrato `https://docs.chargefy.io/openapi.json` |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| CF-META | `https://docs.chargefy.io/api-reference/metadata` |
| CF-PM | `https://docs.chargefy.io/payments/payment-methods` |
| CF-PIX | `https://docs.chargefy.io/payments/pix` |
| CF-CARD | `https://docs.chargefy.io/payments/cards` |
| CF-REF | `https://docs.chargefy.io/payments/refunds` |
| CF-DISP | `https://docs.chargefy.io/payments/disputes` |
| CF-REC | `https://docs.chargefy.io/payments/revenue-recovery` |
| CF-ORG | `https://docs.chargefy.io/platforms/connected-organizations` |
| CF-FP | `https://docs.chargefy.io/platforms/fee-plans` |
| PB-02 | `https://developer.pagbank.com.br/reference/objeto-order` e `/reference/criar-pedido` |
| PB-04 | `https://developer.pagbank.com.br/reference/criar-pedido-com-qr-code-pix-v2` |
| PB-05 | `https://developer.pagbank.com.br/reference/criar-pagar-pedido-com-boleto` |
| PB-06 | `https://developer.pagbank.com.br/reference/criar-pagar-pedido-com-cartao` e `/reference/validar-armanezar-cartao-pagbank` |
| PB-07 | `https://developer.pagbank.com.br/reference/criar-pagar-pedido-com-3ds-validacao-pagbank` |
| PB-08 | `https://developer.pagbank.com.br/reference/cancelar-pagamento` |
| PB-10 | `https://developer.pagbank.com.br/reference/divisao-de-pagamento` |
| PB-11 | `https://developer.pagbank.com.br/reference/webhooks` |
| PB-16 | `https://developer.pagbank.com.br/docs/connect` |
| PB-17 | `https://developer.pagbank.com.br/reference/objeto-checkout` |
| PB-18 | `https://developer.pagbank.com.br/reference/objeto-plano` |
| PB-19 | `https://developer.pagbank.com.br/reference/objeto-assinante` |
| PB-20 | `https://developer.pagbank.com.br/reference/objeto-assinatura` e `/reference/listar-assinaturas` |
| PB-21 | `https://developer.pagbank.com.br/reference/consultar-fatura` e `/reference/listar-pagamentos` |
| PB-23 | `https://developer.pagbank.com.br/docs/retentativas-assinaturas` |
| PB-26 | `https://developer.pagbank.com.br/reference/objeto-chargeback` |
| PB-27 | `https://developer.pagbank.com.br/reference/objeto-account` |
| PB-L1 | `https://developer.pagbank.com.br/v1.0/docs/api-notificacao-v1` |
| PB-L3 | `https://developer.pagbank.com.br/v1.0/reference/api-checkout-transparente-consulta-dos-detalhes-da-transacao` |
| PB-L4 | `https://developer.pagbank.com.br/v1.0/reference/consulta-por-intervalo-de-datas` e `/v1.0/reference/pagamento-recorrente-tabelas-de-status-e-erros` |
| PB-L5 | `https://developer.pagbank.com.br/v1.0/reference/transparente-biblioteca-javascript` |
| PB-L6 | `https://developer.pagbank.com.br/v1.0/reference/api-checkout-transparente-estornar-transacao` |

## 2. Como reconhecer a geração de API

| Geração | Sinais no código | Formato |
| --- | --- | --- |
| API de Pedidos (atual) | `api.pagseguro.com`, `sandbox.api.pagseguro.com`, `/orders`, `/charges/{id}/cancel`, `Authorization: Bearer`, IDs `ORDE_`, `CHAR_`, `QRCO_` | JSON, centavos inteiros |
| Checkout PagBank e Link de Pagamento | `/checkouts`, IDs `CHEC_`, link em `links[]` com `rel` `PAY` | JSON, centavos inteiros |
| API de Pagamento Recorrente (atual) | `api.assinaturas.pagseguro.com`, `/plans`, `/customers`, `/subscriptions`, IDs `PLAN_`, `CUST_`, `SUBS_`, `INVO_`, `PAYM_`, `COUP_` | JSON, centavos inteiros |
| Connect | `connect.pagseguro.uol.com.br/oauth2/authorize`, `client_id`, `client_secret`, `refresh_token`, scopes `payments.*` | OAuth 2 |
| Legado v2 e v3 | `ws.pagseguro.uol.com.br`, `email` e `token` na query string, `/v2/transactions`, `/v3/transactions`, `notificationCode`, `PagSeguroDirectPayment`, `senderHash` | Formulário ou XML em ISO-8859-1, texto decimal |
| Recorrência legada | `/pre-approvals`, `preApprovalCode`, header `Accept: application/vnd.pagseguro.com.br.v3+json;charset=ISO-8859-1` | JSON ou XML |
| Plugin de loja | pasta `pagbank-for-woocommerce`, pacote Composer `pagbank/payment-magento`, módulo `PagBank_PaymentMagento` | Depende do plugin |

Um projeto pode ter mais de uma geração ao mesmo tempo. Exemplo lido na origem: pedido criado na API atual com eventos pós-transacionais chegando no formato legado.

## 3. Objetos lado a lado

| Objeto na origem | Prefixo | Objeto na Chargefy | Prefixo | Entra na migração? |
| --- | --- | --- | --- | --- |
| Assinante, comprador | `CUST_` | `customer` | `cus_` | Sim |
| Plano | `PLAN_` | `product` e `price` | `prod_`, `price_` | Sim |
| Assinatura | `SUBS_` | `subscription` | `sub_` | Sim: ativa, em trial e cancelada |
| Adesão legada | sem prefixo: `preApprovalCode` | `subscription` | `sub_` | Sim, com datas derivadas |
| Cupom | `COUP_` | `discount` | `disc_` | Recriado à mão, antes das assinaturas que o usam |
| Conta de vendedor | `ACCO_` | `organization` | `org_` | Recriada. Cada vendedor refaz o cadastro financeiro |
| Pedido | `ORDE_` | não há objeto de pedido | | Não. O pedido fica no banco do cliente |
| Cobrança | `CHAR_` | `payment_intent` e `charge` | `pi_`, `ch_` | Não. Histórico fica na origem |
| QR Code Pix | `QRCO_` | `payment_intent.next_action` | | Não |
| Checkout | `CHEC_` | `checkout_session` | `cs_` | Não. Sessões novas nascem na Chargefy |
| Fatura da recorrência | `INVO_` | `invoice` | `inv_` | Não |
| Pagamento da recorrência | `PAYM_` | `payment_intent` | `pi_` | Não |
| Cartão salvo | `CARD_`, `TOKE_` | `payment_method` | `pm_` | Não. Recoleta |
| Chargeback | `CBKS_` | `dispute` | `dp_` | Não. Termina na origem |
| Preferência de notificação | `PREF_` | `webhook_endpoint` | `we_` | Recriado |

## 4. Convenções que mudam em tudo

| Assunto | PagBank | Chargefy | Fonte |
| --- | --- | --- | --- |
| Base | `https://api.pagseguro.com` e `https://sandbox.api.pagseguro.com` | `https://api.chargefy.io/v1` em teste e em produção. A chave define o ambiente | PB-02, Conferir no original; CF-OAS |
| Autenticação | `Authorization: Bearer <token>` na API atual. `email` e `token` na query string no legado. `appID` e `appKey` em aplicações legadas | `Authorization: Bearer` com chave `ch_test_*` ou `ch_live_*` | PB-02, PB-L1, Conferir no original; CF-OAS |
| Verbos | `GET`, `POST` e `PUT` | `GET`, `POST` e `DELETE`. Atualização é `POST` | PB-02, Conferir no original; CF-OAS |
| Valores | Centavos inteiros na API atual. Texto decimal com ponto no legado | Centavos inteiros. Campos `_rate` em basis points | PB-02, PB-L1, Conferir no original; CF-OAS |
| Moeda | `BRL` | `brl`. Outra moeda devolve `400 unsupported_currency` | PB-02, Conferir no original; CF-OAS |
| Datas | Data e hora com offset, exemplo `2023-08-14T19:09:10-03:00` | Instante ISO 8601 com `Z` ou offset numérico | PB-17, Conferir no original; CF-OAS |
| Idempotência | `x-idempotency-key` na recorrência: até 64 caracteres alfanuméricos, 48 horas | `Idempotency-Key` em `POST` e `DELETE`: até 255 caracteres, 24 horas | PB-20, Conferir no original; CF-OAS |
| Referência do sistema do cliente | `reference_id` (1 a 64) ou `reference` no legado (até 200) | Não existe `external_id`. Use `metadata` e, na sessão de checkout, `client_reference_id` | PB-02, PB-L1, Conferir no original; CF-OAS |
| Paginação | `offset` e `limit` na recorrência. `page` e `maxPageResults` no legado | `limit` de 1 a 100, `starting_after`, `ending_before` | PB-20, PB-L1, Conferir no original; CF-OAS |
| País no endereço | `BRA`, ISO de 3 letras | `BR`, ISO de 2 letras | PB-02, Conferir no original; CF-OAS |
| Telefone | Objeto com `country`, `area`, `number` | Texto `+5511999990000` | PB-02, Conferir no original; CF-OAS |
| Documento | `tax_id` | `document`, com `document_type` `cpf` ou `cnpj` inferido pelo tamanho | PB-02, Conferir no original; CF-OAS |
| Erro | `error_messages[]` com `code` ou `error`, `description`, `parameter_name` | `error` com `code`, `message`, `param`, `type`, `doc_url` | PB-02, Conferir no original; CF-OAS |

## 5. Cliente

A origem guarda o cliente em três lugares, conforme a geração: assinante da recorrência (`customer`), comprador embutido no pedido (`order.customer`) e comprador do legado (`sender`).

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `customer.id` | `CUST_` + UUID em maiúsculas | `customer.metadata` | Texto de até 500 caracteres por chave | Grave em `metadata.source_id`. O ID da Chargefy é novo (`cus_*`) | PB-19, Conferir no original; CF-META |
| `customer.reference_id` | Texto | `customer.metadata` | Texto de até 500 caracteres | Grave em `metadata.reference_id` se o sistema do cliente usa essa referência | PB-19, Conferir no original; CF-META |
| `customer.name` | Texto | `customer.name` | Texto ou `null` | Cópia | PB-19, Conferir no original; CF-OAS |
| `customer.email` | Texto | `customer.email` | Texto obrigatório, gravado em minúsculas, não é único | Cópia. Deduplique na exportação, porque e-mail repetido não devolve erro | PB-19, Conferir no original; CF-OAS |
| `customer.tax_id` | CPF com 11 dígitos ou CNPJ com 14 | `customer.document` | Só dígitos depois de normalizado. Único por organização | Cópia. Repetido devolve `409 customer_document_exists` | PB-19, Conferir no original; CF-OAS |
| `customer.tax_id` (tamanho) | 11 ou 14 dígitos | `customer.document_type` | `cpf` ou `cnpj` | Omitir. A Chargefy infere pelo número de dígitos | PB-19, Conferir no original; CF-OAS |
| `customer.phones[].country`, `.area`, `.number` | Três textos: `55`, `11`, `999990000` | `customer.phone` | Texto `+5511999990000` | Junte `+`, país, DDD e número do primeiro telefone da lista | PB-19, Conferir no original; CF-OAS |
| `customer.address.street`, `.number` | Dois textos | `customer.billing_address` | `line1`, texto | Junte rua e número em `line1` | PB-19, Conferir no original; CF-OAS |
| `customer.address.complement`, `.locality` | Dois textos | `customer.billing_address` | `line2`, texto | Junte complemento e bairro em `line2` | PB-19, Conferir no original; CF-OAS |
| `customer.address.city` | Texto | `customer.billing_address` | `city`, texto | Cópia | PB-19, Conferir no original; CF-OAS |
| `customer.address.region_code` | UF com 2 letras | `customer.billing_address` | `state`, UF com 2 letras | Cópia | PB-19, Conferir no original; CF-OAS |
| `customer.address.postal_code` | 8 dígitos | `customer.billing_address` | `postal_code`, com ou sem máscara. Precisa combinar com `country` | Cópia | PB-19, Conferir no original; CF-OAS |
| `customer.address.country` | `BRA` | `customer.billing_address` | `country`, `BR` | Troque `BRA` por `BR` | PB-19, Conferir no original; CF-OAS |
| `customer.billing_info[].card.token` | Token do cartão na origem | sem equivalente | | Não migra. Recolete o cartão pelo portal do cliente ou por setup intent | PB-19, PB-06, Conferir no original; CF-IMP |
| `order.customer.name` | Texto | `customer.name` | Texto ou `null` | Cópia. Leia do banco do cliente, porque a API de Pedidos não lista pedidos por período | PB-02, Conferir no original; CF-OAS |
| `order.customer.email` | Texto | `customer.email` | Texto obrigatório | Cópia | PB-02, Conferir no original; CF-OAS |
| `order.customer.tax_id` | CPF ou CNPJ | `customer.document` | Só dígitos | Cópia | PB-02, Conferir no original; CF-OAS |
| `order.customer.phones[]` | Objeto com `country`, `area`, `number` | `customer.phone` | Texto `+5511999990000` | Junte os três campos | PB-02, Conferir no original; CF-OAS |
| `sender/name` | Texto em ISO-8859-1 | `customer.name` | Texto em UTF-8 | Decodifique de ISO-8859-1 antes de enviar | PB-L3, Conferir no original; CF-OAS |
| `sender/email` | Texto | `customer.email` | Texto obrigatório | Cópia | PB-L3, Conferir no original; CF-OAS |
| `sender/phone/areaCode`, `sender/phone/number` | Dois textos: `11`, `56713293` | `customer.phone` | Texto `+551156713293` | Junte `+55`, DDD e número | PB-L3, Conferir no original; CF-OAS |
| documento do comprador legado | `A confirmar`: caminho do campo no XML | `customer.document` | Só dígitos | Leia do banco do cliente se o XML não trouxer | PB-L3, Conferir no original; CF-OAS |

## 6. Plano, produto e preço

Um plano da origem vira um `product` com um `price` recorrente. Planos do mesmo produto com ciclos diferentes viram um `product` com dois `price`. Confirme o agrupamento com o usuário antes de criar.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `plan.id` | `PLAN_` + UUID em maiúsculas | `product.metadata` | Texto de até 500 caracteres por chave | Grave em `metadata.source_id` do produto e do preço | PB-18, Conferir no original; CF-META |
| `plan.reference_id` | Texto de até 65 caracteres | `product.metadata` | Texto | Grave em `metadata.reference_id` | PB-18, Conferir no original; CF-META |
| `plan.name` | Texto | `product.name` | Texto obrigatório | Cópia | PB-18, Conferir no original; CF-OAS |
| `plan.description` | Texto | `product.description` | Texto | Cópia | PB-18, Conferir no original; CF-OAS |
| `plan.amount.value` | Inteiro em centavos, exemplo `14990` | `price.unit_amount` | Inteiro em centavos, exemplo `14990` | Cópia. Imutável depois de criado: valor novo pede preço novo | PB-18, Conferir no original; CF-OAS |
| `plan.amount.currency` | `BRL` | `price.currency` | `brl` | Minúsculas | PB-18, Conferir no original; CF-OAS |
| `plan.interval.unit` | Exemplo lido: `month`. Enum completo `A confirmar` | `price.recurring.interval` | `day`, `week`, `month`, `year` | Converta a unidade. Unidade sem par entra na lista de lacunas | PB-18, Conferir no original; CF-OAS |
| `plan.interval.length` | Inteiro | `price.recurring.interval_count` | Inteiro. Máximo: 1460 com `day`, 208 com `week`, 48 com `month`, 4 com `year` | Cópia | PB-18, Conferir no original; CF-OAS |
| `plan.trial.days` | Inteiro | `price.recurring.trial_period_days` | Inteiro maior ou igual a 0 | Cópia. Não vale para assinatura importada: nela o trial é `trial_end` | PB-18, Conferir no original; CF-OAS |
| `plan.setup_fee` | Inteiro em centavos | sem equivalente | | Na importação a adesão já foi paga: não envie. Em assinatura nova, use `add_invoice_items` com um preço `one_time` | PB-18, Conferir no original; CF-OAS |
| `plan.limit_subscriptions` | Inteiro | sem equivalente | | Mantenha o limite no código do cliente | PB-18, Conferir no original; CF-OAS |
| `plan.payment_method` | Lista com `CREDIT_CARD`, `BOLETO` | `subscription.collection_method` | `charge_automatically` ou `send_invoice` | Na Chargefy a forma de cobrança é da assinatura, não do plano | PB-18, Conferir no original; CF-OAS |
| estado do plano (ativo ou inativo) | Eventos `plan.activated` e `plan.inactivated` | `price.is_active` | Booleano | Plano inativo sem assinatura viva: não importe. Com assinatura viva: crie o preço e decida com o usuário se desativa depois | PB-18, Conferir no original; CF-OAS |

## 7. Assinatura

Tabela para a API de Pagamento Recorrente atual. A importação é um `POST /v1/subscriptions` com `backdate_start_date` e `proration_behavior: "none"`.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `subscription.id` | `SUBS_` + UUID em maiúsculas | `subscription.metadata` | Texto de até 500 caracteres por chave | Grave em `metadata.source_id`. Use também na chave `mig-pagseguro-subscription-<id>` | PB-20, Conferir no original; CF-META |
| `subscription.reference_id` | Texto | `subscription.metadata` | Texto | Grave em `metadata.reference_id` | PB-20, Conferir no original; CF-META |
| `subscription.customer.id` | `CUST_` + UUID | `subscription.customer` | `cus_*` | Troque pelo `id_chargefy` do de-para de clientes | PB-20, Conferir no original; CF-OAS |
| `subscription.plan.id` | `PLAN_` + UUID | `subscription_item.price` | `price_*` de um preço `recurring` ativo | Troque pelo `id_chargefy` do de-para de preços. Na requisição o campo é `items[].price` | PB-20, Conferir no original; CF-OAS |
| `subscription.amount.value` | Inteiro em centavos | `subscription_item.price_data` | Objeto com `unit_amount` e `recurring.interval` | Só quando o valor difere do plano: use `price_data` no item em vez de `price` | PB-20, Conferir no original; CF-OAS |
| `subscription.next_invoice_at` | Data da próxima fatura. Formato `A confirmar` | `subscription.billing_cycle_anchor` | Instante ISO 8601 com fuso, no futuro | Converta para instante com fuso. Vira `current_period_end` e `next_billing_at` | PB-20, Conferir no original; CF-IMP |
| início do período corrente | `A confirmar`: a origem não expõe o campo nas páginas lidas | `subscription.backdate_start_date` | Instante ISO 8601 com fuso, no passado | Derive: data da última fatura paga, ou `next_invoice_at` menos um intervalo do plano. Marque o registro como data derivada | PB-20, Conferir no original; CF-IMP |
| `subscription.status` | Enum com 8 valores | `subscription.status` | Enum com 8 valores | Não é enviado. Nasce do campo de data. Veja a seção 16 | PB-20, Conferir no original; CF-IMP |
| `subscription.payment_method[].type` | `CREDIT_CARD` ou `BOLETO` | `subscription.collection_method` | `charge_automatically` ou `send_invoice` | Não depende do meio usado na origem. Importada sem `default_payment_method`, a assinatura fica em `send_invoice`. Com um `pm_*`, fica em `charge_automatically` | PB-20, Conferir no original; CF-IMP |
| `subscription.payment_method[].card` | Cartão tokenizado na origem | `subscription.default_payment_method` | `pm_*` | Não migra. Preenchido depois da recoleta | PB-20, PB-06, Conferir no original; CF-IMP |
| `subscription.pro_rata` | Booleano | `subscription.proration_behavior` | Na importação, sempre `none` | Envie `none` fixo. Outro valor devolve `400` | PB-20, Conferir no original; CF-IMP |
| `subscription.best_invoice_date` | Dia preferido de cobrança | sem equivalente | | O dia de cobrança passa a ser o de `billing_cycle_anchor` | PB-20, Conferir no original; CF-OAS |
| `subscription.exp_at` | Data de expiração | `subscription.cancel_at` | Instante ISO 8601 no futuro | Cópia, só se estiver no futuro | PB-20, Conferir no original; CF-OAS |
| fim do trial | Assinatura em `TRIAL`: use `next_invoice_at` | `subscription.trial_end` | Instante ISO 8601 no futuro | Envie no lugar de `billing_cycle_anchor`. Nasce `trialing` | PB-20, Conferir no original; CF-IMP |
| data do cancelamento | Data da última mudança de status. Campo `A confirmar` | `subscription.canceled_at` | Instante ISO 8601 no passado | Envie no lugar de `billing_cycle_anchor`. Nasce `canceled`, sem cobrança nem webhook | PB-20, Conferir no original; CF-IMP |
| cupom da assinatura | `COUP_` + UUID | `subscription.discount` | `disc_*` | Recrie o desconto antes e envie o ID novo | PB-20, Conferir no original; CF-OAS |
| `subscription.split_enabled` e `splits` | Booleano e lista de recebedores | `subscription.affiliates` | Lista com `affiliation` e `affiliate_fee_rate` | Só percentual. Veja a seção 14 | PB-20, Conferir no original; CF-OAS |

## 8. Adesão legada (pre-approval)

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `preApproval.code` | Código da adesão | `subscription.metadata` | Texto | Grave em `metadata.source_id`, com `metadata.source_object` igual a `pre_approval` | PB-L4, Conferir no original; CF-META |
| `preApproval.name` | Texto em ISO-8859-1 | `product.name` | Texto em UTF-8 | Agrupe adesões pelo nome e pelo valor para descobrir os planos | PB-L4, Conferir no original; CF-OAS |
| `preApproval.reference` | Texto | `subscription.metadata` | Texto | Grave em `metadata.reference_id` | PB-L4, Conferir no original; CF-META |
| `preApproval.status` | Enum com 9 valores | `subscription.status` | Enum com 8 valores | Não é enviado. Veja a seção 16 | PB-L4, Conferir no original; CF-IMP |
| `preApproval.date` | Data com offset | `subscription.metadata` | Texto | Grave a data original em `metadata.source_created_at`. Não use em `backdate_start_date` | PB-L4, Conferir no original; CF-META |
| `preApproval.lastEventDate` | Data com offset | `subscription.canceled_at` | Instante ISO 8601 no passado | Só para adesão cancelada ou expirada | PB-L4, Conferir no original; CF-IMP |
| `preApproval.charge` | Exemplo lido: `AUTO` | sem equivalente | | Adesão de cobrança manual depende do código do cliente para cobrar. Na Chargefy o ciclo é cobrado sozinho: confirme com o usuário | PB-L4, Conferir no original; CF-OAS |
| `preApproval.tracker` | Texto | sem equivalente | | Não leve | PB-L4, Conferir no original; CF-OAS |
| ordem de pagamento com status 1 (Agendada) | Data agendada | `subscription.billing_cycle_anchor` | Instante ISO 8601 no futuro | Use a data da próxima ordem agendada | PB-L4, Conferir no original; CF-IMP |
| ordem de pagamento com status 5 (Paga) | Data da última ordem paga | `subscription.backdate_start_date` | Instante ISO 8601 no passado | Use a data da última ordem paga | PB-L4, Conferir no original; CF-IMP |

## 9. Pedido e cobrança

Vendas já processadas não são importadas. Esta tabela serve para reescrever o código que cria vendas novas.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `order.id` | `ORDE_` + UUID em maiúsculas | sem equivalente | | Não há objeto de pedido. O pedido continua no banco do cliente | PB-02, Conferir no original; CF-OAS |
| `order.reference_id` | Texto de 1 a 64 caracteres | `payment_intent.metadata` | Texto de até 500 caracteres | Grave o ID do pedido do cliente em `metadata.order_id`. Em sessão de checkout, use `client_reference_id` | PB-02, Conferir no original; CF-META |
| `order.items[].unit_amount` e `.quantity` | Inteiros. Valor em centavos | `payment_intent.amount` | Inteiro em centavos | Some valor vezes quantidade de todos os itens e o frete | PB-02, Conferir no original; CF-OAS |
| `order.charges[].amount.value` | Inteiro em centavos | `payment_intent.amount` | Inteiro em centavos | Cópia | PB-02, Conferir no original; CF-OAS |
| `order.charges[].amount.currency` | `BRL` | `payment_intent.currency` | `brl` | Minúsculas | PB-02, Conferir no original; CF-OAS |
| `order.charges[].payment_method.type` | `CREDIT_CARD`, `DEBIT_CARD`, `BOLETO`, `PIX` | `payment_intent.payment_method_types` | Lista com `credit_card` ou `pix` | Converta. Boleto não nasce em payment intent: use checkout hospedado ou `invoice` | PB-02, Conferir no original; CF-OAS |
| `order.charges[].payment_method.installments` | Inteiro | `payment_intent.payment_method_options` | `credit_card.installments.count`, de 1 a 21, limitado pelo plano da conta | Cópia. Liste as opções com `POST /v1/payment-previews` em vez de calcular juros | PB-06, Conferir no original; CF-OAS |
| `order.charges[].payment_method.capture` | Booleano | `payment_intent.capture_method` | `automatic` ou `manual` | `false` vira `manual`. Capture depois com `POST /v1/payment-intents/{id}/capture` | PB-06, Conferir no original; CF-OAS |
| `order.charges[].payment_method.card.encrypted` | Texto cifrado no navegador pela biblioteca da origem | `payment_intent.client_secret` | Texto devolvido na criação | O servidor cria o payment intent e o navegador confirma com Chargefy.js e o `client_secret`. O número do cartão não passa pelo servidor | PB-06, Conferir no original; CF-OAS |
| `order.charges[].payment_method.card.store` | Booleano | `payment_intent.setup_future_usage` | `on_session` ou `off_session` | `true` vira `off_session` quando o cartão será cobrado sem o comprador presente | PB-06, Conferir no original; CF-OAS |
| `order.charges[].payment_method.card.id` | `CARD_` + UUID | `payment_intent.payment_method` | `pm_*` | Não migra. O `pm_*` nasce na recoleta | PB-06, Conferir no original; CF-OAS |
| `order.charges[].payment_method.soft_descriptor` | Texto de até 17 caracteres | `organization.statement_descriptor` | 5 a 22 caracteres depois de normalizado | Passa a ser um só por organização, não por cobrança | PB-02, Conferir no original; CF-OAS |
| `order.charges[].payment_method.authentication_method` | Objeto do 3DS | sem equivalente | | Remova o fluxo de 3DS. Trate a recusa pelo status do pagamento | PB-07, Conferir no original; CF-CARD |
| `order.qr_codes[].amount.value` | Inteiro em centavos | `payment_intent.amount` | Inteiro em centavos | Cópia, com `payment_method_types: ["pix"]` e `confirm: true` | PB-04, Conferir no original; CF-OAS |
| `order.qr_codes[].expiration_date` | Data com offset. Sem o campo, vale até 23h59 do dia seguinte | sem equivalente | | O código Pix da Chargefy vale 15 minutos. Gere outro com `POST /v1/payment-intents/{id}/regenerate_pix` | PB-04, Conferir no original; CF-PIX |
| `order.qr_codes[].text` | Texto do Pix copia e cola | `payment_intent.next_action` | `pix_display_qr_code.qr_code` e `.qr_code_url` | Leia da resposta da Chargefy | PB-04, Conferir no original; CF-OAS |
| `order.charges[].payment_method.boleto.due_date` | Data `YYYY-MM-DD` | `invoice.due_date` | Instante RFC 3339 com fuso | Converta para instante, exemplo `2026-12-20T12:00:00-03:00`, ou use `days_until_due` | PB-05, Conferir no original; CF-OAS |
| multa do boleto | `A confirmar`: nome exato do campo | `invoice.late_fee` | `type` `percentage` ou `fixed`, e `value` | Recrie a regra na fatura | PB-05, Conferir no original; CF-OAS |
| juros do boleto | `A confirmar`: nome exato do campo | `invoice.interest` | `percent_per_month`, número maior ou igual a 0 | Recrie a regra na fatura | PB-05, Conferir no original; CF-OAS |
| `order.notification_urls[]` | Lista com uma URL por pedido | `webhook_endpoint.url` | URL `https` pública | Cadastre uma vez com `POST /v1/webhook-endpoints`. Não vai mais no corpo da cobrança | PB-11, Conferir no original; CF-OAS |
| `order.metadata` | Objeto | `payment_intent.metadata` | Até 50 chaves, valor em texto de até 500 caracteres | Cópia, respeitando os limites | PB-02, Conferir no original; CF-META |
| `order.shipping` | Objeto com endereço de entrega | sem equivalente | | Mantenha no banco do cliente. Cobre o frete dentro de `amount` | PB-02, Conferir no original; CF-OAS |
| `charge.id` | `CHAR_` + UUID em maiúsculas | sem equivalente | | Não é importado. Guarde no histórico do cliente | PB-02, Conferir no original; CF-IMP |
| `charge.status` | Enum com 6 valores | `payment_intent.status` | Enum com 7 valores | Veja a seção 16 | PB-02, Conferir no original; CF-OAS |
| `charge.amount.summary.refunded` | Inteiro em centavos | `charge.amount_refunded` | Inteiro em centavos | Equivalência de leitura | PB-08, Conferir no original; CF-OAS |

## 10. Checkout PagBank e Link de Pagamento

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `checkout.id` | `CHEC_` + UUID | `checkout_session.id` | `cs_*` | Não migra. A sessão nova tem ID novo | PB-17, Conferir no original; CF-OAS |
| `checkout.reference_id` | Texto de até 64 caracteres | `checkout_session.client_reference_id` | Texto de até 200 caracteres | Cópia | PB-17, Conferir no original; CF-OAS |
| `checkout.items[]` | `name`, `quantity`, `unit_amount` em centavos | `checkout_session.line_items` | Lista. Na requisição, cada item leva `price_id` ou `price_data`, e `quantity` | Preço de catálogo vira `price_id`. Valor avulso vira `price_data` com `unit_amount` | PB-17, Conferir no original; CF-OAS |
| `checkout.customer` | Objeto com `name`, `email`, `tax_id`, `phone` | `checkout_session.customer` | `cus_*`. Na requisição o campo é `customer_id` | Crie o cliente antes, ou envie só `customer_email` e `customer_document` | PB-17, Conferir no original; CF-OAS |
| `checkout.payment_methods[].type` | `CREDIT_CARD`, `DEBIT_CARD`, `BOLETO`, `PIX` | `checkout_session.payment_method_types` | Lista com `credit_card`, `pix`, `boleto` | Converta. `DEBIT_CARD` não tem par | PB-17, Conferir no original; CF-OAS |
| opção `INSTALLMENTS_LIMIT` | Número máximo de parcelas | `checkout_session.payment_method_options` | `credit_card.installments.max_count`, de 1 a 21 | Cópia | PB-17, Conferir no original; CF-OAS |
| opção `INTEREST_FREE_INSTALLMENTS` | Quantidade de parcelas com juros pagos pelo vendedor | `checkout_session.payment_method_options` | `credit_card.installments.interest_payer`: `customer` ou `organization` | Não há regra de N parcelas sem juros. O pagador do juro vale para a sessão inteira | PB-17, Conferir no original; CF-OAS |
| `checkout.redirect_url` | URL de até 255 caracteres | `checkout_session.success_url` | URL. Aceita `{CHECKOUT_SESSION_ID}` | Cópia | PB-17, Conferir no original; CF-OAS |
| `checkout.return_url` | URL de até 255 caracteres | `checkout_session.cancel_url` | URL | Cópia | PB-17, Conferir no original; CF-OAS |
| `checkout.expiration_date` | Data com offset, exemplo `2023-08-14T19:09:10-03:00` | `checkout_session.expires_at` | Instante calculado pela Chargefy | Não é enviado. A sessão expira em 24 horas. Encerre antes com `POST /v1/checkout-sessions/{id}/expire` | PB-17, Conferir no original; CF-OAS |
| `checkout.additional_amount` | Inteiro em centavos, de 0 a 999999900 | `checkout_session.line_items` | Item com `price_data` | Vira um item de linha a mais | PB-17, Conferir no original; CF-OAS |
| `checkout.discount_amount` | Inteiro em centavos, de 0 a 999999900 | `checkout_session.discount` | `disc_*`. Na requisição o campo é `discount_id` | Crie um desconto `fixed` com `amount_off` e envie o ID | PB-17, Conferir no original; CF-OAS |
| `checkout.shipping` | Objeto com tipo, valor e endereço | sem equivalente | | Cobre o frete como item de linha. O endereço de entrega fica no banco do cliente | PB-17, Conferir no original; CF-OAS |
| `checkout.soft_descriptor` | Texto de até 17 caracteres | `organization.statement_descriptor` | 5 a 22 caracteres depois de normalizado | Um só por organização | PB-17, Conferir no original; CF-OAS |
| `checkout.notification_urls[]` e `payment_notification_urls[]` | Listas de URL de 5 a 100 caracteres | `webhook_endpoint.events` | Lista explícita de eventos | Assine os eventos `checkout.session.*` no endpoint cadastrado | PB-17, Conferir no original; CF-OAS |
| `checkout.recurrence_plan` | Objeto do plano recorrente | `checkout_session.mode` | `subscription`, calculado | Use um preço `recurring` no item. Trial e prazo vão em `subscription_data` | PB-17, Conferir no original; CF-OAS |
| `checkout.customer_modifiable` | Booleano | sem equivalente | | Remova o campo | PB-17, Conferir no original; CF-OAS |
| `checkout.redirect_waiting_time` | Inteiro de 5 a 120 | sem equivalente | | Remova o campo | PB-17, Conferir no original; CF-OAS |
| `checkout.links[]` com `rel` `PAY` | URL da página de pagamento | `checkout_session.url` | URL | Leia da resposta e redirecione o comprador | PB-17, Conferir no original; CF-OAS |
| `checkout.status` | `ACTIVE`, `INACTIVE`, `EXPIRED` | `checkout_session.status` | Texto | Veja a seção 16 | PB-17, Conferir no original; CF-OAS |
| Link de Pagamento criado no painel | Página fixa de pagamento | `payment_link.url` | URL | Recrie com `POST /v1/payment-links` e `line_items` | PB-17, Conferir no original; CF-OAS |

## 11. Transação legada

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `transaction/code` | 36 caracteres com hifens, ou 32 sem | sem equivalente | | Não é importado. Guarde no histórico do cliente | PB-L3, Conferir no original; CF-IMP |
| `transaction/reference` | Texto de até 200 caracteres | `payment_intent.metadata` | Texto de até 500 caracteres | Em vendas novas, grave a referência em `metadata.order_id` | PB-L1, Conferir no original; CF-META |
| `transaction/grossAmount` | Texto decimal, exemplo `149.90` | `payment_intent.amount` | Inteiro em centavos, exemplo `14990` | Separe reais e centavos pelo ponto e monte o inteiro. Não use ponto flutuante | PB-L1, Conferir no original; CF-OAS |
| `transaction/netAmount` | Texto decimal | `transaction.net_amount` | Inteiro em centavos | Equivalência de leitura para relatórios | PB-L1, Conferir no original; CF-OAS |
| `transaction/feeAmount` | Texto decimal | `transaction.fee_amount` | Inteiro em centavos | Equivalência de leitura | PB-L1, Conferir no original; CF-OAS |
| `transaction/escrowEndDate` | Data `YYYY-MM-DDThh:mm:ss.sTZD` | `transaction.available_at` | Instante ISO 8601 | Equivalência de leitura. A data depende da condição de recebimento da conta | PB-L1, Conferir no original; CF-OAS |
| `transaction/installmentCount` | Inteiro | `payment_intent.installments` | Inteiro | Equivalência de leitura | PB-L3, Conferir no original; CF-OAS |
| `transaction/paymentMethod/type` | Código numérico | `payment_intent.payment_method_types` | `credit_card`, `pix` | Veja os códigos na seção 16 | PB-L1, Conferir no original; CF-OAS |
| `transaction/status` | Código de 1 a 9 | `payment_intent.status` | Enum com 7 valores | Veja a seção 16 | PB-L1, Conferir no original; CF-OAS |
| `transaction/date` | Data com offset | `payment_intent.created_at` | Instante ISO 8601 | Equivalência de leitura | PB-L3, Conferir no original; CF-OAS |
| `creditCardToken` | Token gerado por `createCardToken` | `payment_intent.client_secret` | Texto devolvido na criação | Troque a biblioteca legada por Chargefy.js | PB-L5, Conferir no original; CF-OAS |
| `senderHash` | Identificador gerado no navegador | sem equivalente | | Remova o campo | PB-L5, Conferir no original; CF-OAS |
| `notificationURL` | URL | `webhook_endpoint.url` | URL `https` pública | Cadastre o endpoint uma vez | PB-L1, Conferir no original; CF-OAS |

## 12. Reembolso

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `charge_id` em `POST /charges/{charge_id}/cancel` | `CHAR_` + UUID | `refund.payment_intent` | `pi_*` | Envie `payment_intent` ou `charge`, nunca os dois | PB-08, Conferir no original; CF-OAS |
| `amount.value` | Inteiro em centavos | `refund.amount` | Inteiro positivo em centavos | Cópia. Sem `amount`, a Chargefy devolve todo o saldo disponível | PB-08, Conferir no original; CF-OAS |
| motivo da devolução | A origem não tem o campo | `refund.reason` | `duplicate`, `fraudulent`, `requested_by_customer` | Opcional. Preencha se o sistema do cliente guarda o motivo | PB-08, Conferir no original; CF-OAS |
| `transactionCode` (legado) | 36 ou 32 caracteres | `refund.payment_intent` | `pi_*` | Só vale para venda feita na Chargefy | PB-L6, Conferir no original; CF-OAS |
| `refundValue` (legado) | Texto decimal, exemplo `149.90` | `refund.amount` | Inteiro em centavos, exemplo `14990` | Converta sem ponto flutuante | PB-L6, Conferir no original; CF-OAS |
| status depois da devolução total | A cobrança passa a `CANCELED` | `refund.status` | `pending`, `requires_action`, `succeeded`, `failed`, `canceled` | O payment intent continua `succeeded`. O estado da devolução fica no `refund` | PB-08, Conferir no original; CF-OAS |

Reembolso por meio na Chargefy: cartão aceita. Pix aceita até 90 dias depois do pagamento, depois devolve `409 refund_period_expired`. Boleto não aceita e devolve `422 refund_not_supported`. Fonte: CF-REF.

## 13. Chargeback e disputa

Disputa aberta na origem termina na origem. A tabela serve para reescrever telas e regras.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `chargeback.id` | `CBKS_` + UUID, 41 caracteres | `dispute.id` | `dp_*` | Não migra | PB-26, Conferir no original; CF-OAS |
| `chargeback.amount.value` | Inteiro em centavos | `dispute.amount` | Inteiro em centavos | Equivalência de leitura | PB-26, Conferir no original; CF-OAS |
| `chargeback.due_date` | Data limite para enviar evidência | `dispute.evidence_details` | `due_by`, instante ISO 8601 | Equivalência de leitura. Na Chargefy a defesa tem 6 dias corridos | PB-26, Conferir no original; CF-DISP |
| `chargeback.status` | Enum com 9 valores | `dispute.status` | Enum com 7 valores | Veja a seção 16 | PB-26, Conferir no original; CF-OAS |
| `chargeback.classification` | `NOT_RECOGNIZED`, `DISAGREEMENT`, `REPORT` | `dispute.reason` | Enum com 8 valores | Sem conversão direta. O motivo vem do emissor. Não converta dados antigos | PB-26, Conferir no original; CF-OAS |
| `chargeback.reason_code` | Código da bandeira | sem equivalente | | Mantenha no histórico do cliente | PB-26, Conferir no original; CF-OAS |
| `chargeback.transaction.reference_id` | Referência do pedido | `dispute.payment_intent` | `pi_*` | Localize o pedido pelo `metadata` do payment intent | PB-26, Conferir no original; CF-OAS |

## 14. Conta, Connect e split

Só vale para plataforma ou marketplace. Na Chargefy esse modelo é o Chargefy for Platforms.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `account.id` | `ACCO_` + UUID | `organization.metadata` | Texto de até 500 caracteres por chave | Grave em `metadata.source_id`. O ID novo é `org_*` | PB-27, Conferir no original; CF-OAS |
| `account.type` | `BUYER`, `SELLER`, `ENTERPRISE` | sem equivalente | | Decida com o usuário quais contas viram organização filha. Conta `BUYER` é comprador, não vendedor | PB-27, Conferir no original; CF-ORG |
| `account.email` | Texto | `organization.email` | Texto | Cópia | PB-27, Conferir no original; CF-OAS |
| documento em `account.person` ou `account.company` | CPF ou CNPJ | `organization.document` | CPF com 11 dígitos ou CNPJ com 14. Obrigatório | Cópia. Documento repetido devolve a mesma organização | PB-27, Conferir no original; CF-OAS |
| nome em `account.person` ou `account.company` | Texto | `organization.name` | Texto obrigatório | Cópia | PB-27, Conferir no original; CF-OAS |
| `account.token.access_token` e `refresh_token` | Tokens OAuth por vendedor | sem equivalente | | Não há token por vendedor. A plataforma usa a própria chave e o header `Organization: org_...` | PB-16, PB-27, Conferir no original; CF-ORG |
| `client_id` e `client_secret` do Connect | Credenciais da aplicação | sem equivalente | | Troque pela chave de plataforma da Chargefy, lida de variável de ambiente | PB-16, Conferir no original; CF-ORG |
| `scope` do Connect | Lista: `payments.read`, `payments.create`, `payments.refund`, `accounts.read`, `payments.split.read`, `checkout.create`, `checkout.view`, `checkout.update` | sem equivalente | | O acesso é definido pelo escopo da chave de API, não por vendedor | PB-16, Conferir no original; CF-ORG |
| cadastro do vendedor na origem | Feito na conta PagBank do vendedor | `organization.activation_status` | `not_submitted`, `in_review`, `action_required`, `active`, `rejected`, `disabled` | Cada vendedor refaz o cadastro financeiro por `POST /v1/activation-sessions` ou por API | PB-27, Conferir no original; CF-OAS |
| `splits.method` | `FIXED` ou `PERCENTAGE` | `payment_intent.affiliates` | Lista com `affiliation` e `affiliate_fee_rate` | `PERCENTAGE` vira comissão em basis points. `FIXED` não tem par | PB-10, Conferir no original; CF-OAS |
| `splits.receivers[].account.id` | `ACCO_` + UUID | `payment_intent.affiliates` | `affiliation`, `aff_*` | Crie o vínculo antes com `POST /v1/affiliations` e use o `aff_*` | PB-10, Conferir no original; CF-OAS |
| `splits.receivers[].amount.value` | Percentual ou centavos, conforme `method` | `payment_intent.affiliates` | `affiliate_fee_rate`, inteiro de 1 a 10000 | Multiplique o percentual por 100: 30% vira `3000`. A soma não passa de `10000` | PB-10, Conferir no original; CF-OAS |
| `splits.receivers[].configurations.custody.apply` | Booleano | sem equivalente | | Sem custódia por recebedor documentada. Trate no processo da plataforma | PB-10, Conferir no original; CF-OAS |
| `splits.receivers[].configurations.chargeback.charge_transfer.percentage` | Percentual | sem equivalente | | Sem repasse de chargeback por recebedor documentado. Trate em contrato | PB-10, Conferir no original; CF-OAS |
| taxa da plataforma sobre o vendedor | Regra do split | `organization.fee_plan` | `plan_*` | Só em produção. Com chave de teste devolve `400 livemode_mismatch` | PB-10, Conferir no original; CF-FP |

Limites da Chargefy para comissões: até 8 afiliados em venda direta ou 7 com plataforma. Os percentuais incidem sobre o valor líquido da venda. Fonte: CF-OAS.

## 15. Fatura e pagamento da recorrência

Histórico não é importado. A tabela serve para ler relatórios e conferir a última fatura paga.

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `invoice.id` | `INVO_` + UUID | `invoice.id` | `inv_*` | Não migra | PB-21, Conferir no original; CF-IMP |
| `invoice.amount.value` | Inteiro em centavos | `invoice.amount_total` | Inteiro em centavos | Equivalência de leitura | PB-21, Conferir no original; CF-OAS |
| `invoice.status` | Exemplos lidos: `PAID`, `UNPAID`, `WAITING`, `OVERDUE` | `invoice.status` | `draft`, `open`, `paid`, `uncollectible`, `void` | Veja a seção 16 | PB-21, Conferir no original; CF-OAS |
| `invoice.occurrence` | Inteiro com o número do ciclo | sem equivalente | | Conte as faturas da assinatura se o sistema precisa do número | PB-21, Conferir no original; CF-OAS |
| `invoice.items[].type` | `SUBSCRIPTION_AMOUNT`, `COUPON`, `SETUP_FEE` | `invoice.line_items` | Lista de itens | Equivalência de leitura | PB-21, Conferir no original; CF-OAS |
| `invoice.created_at` | Data com fuso | `invoice.created_at` | Instante ISO 8601 | Use a data da última fatura `PAID` para derivar `backdate_start_date` | PB-21, Conferir no original; CF-OAS |
| `payment.id` | `PAYM_` + UUID | `payment_intent.id` | `pi_*` | Não migra | PB-21, Conferir no original; CF-IMP |
| `payment.status` | `APPROVED`, `DENIED`, `IN_ANALYSIS`, `PENDING`, `REFUNDED`, `UNPAID` | `payment_intent.status` | Enum com 7 valores | Veja a seção 16 | PB-21, Conferir no original; CF-OAS |

## 16. Status, um por linha

Os valores da Chargefy saíram do contrato OpenAPI. A coluna Ação diz o que fazer com o registro na migração.

### 16.1 Cobrança da API de Pedidos (`charge.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `AUTHORIZED` | `payment_intent.status` `requires_capture` | Não importar. Capture ou cancele na origem antes da virada |
| `PAID` | `payment_intent.status` `succeeded` | Não importar. Guardar no histórico |
| `IN_ANALYSIS` | `payment_intent.status` `processing` | Não importar. Esperar o desfecho na origem |
| `WAITING` | `payment_intent.status` `requires_action` | Não importar. Boleto ou Pix emitido na origem é pago na origem |
| `DECLINED` | `payment_intent.status` `requires_payment_method` | Não importar. Sem ação |
| `CANCELED` sem pagamento | `payment_intent.status` `canceled` | Não importar. Sem ação |
| `CANCELED` depois de devolução total | `payment_intent.status` `succeeded` com `refund.status` `succeeded` | Não importar. Ajuste relatórios: na Chargefy a devolução não muda o status do pagamento |

### 16.2 Checkout PagBank (`checkout.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `ACTIVE` | `checkout_session.status` `open` | Não importar. Deixe expirar na origem ou inative antes da virada |
| `INACTIVE` | `checkout_session.status` `expired`, depois de `POST /v1/checkout-sessions/{id}/expire` | Não importar |
| `EXPIRED` | `checkout_session.status` `expired` | Não importar |

O contrato publica `checkout_session.status` como texto, sem enum. Os valores `open`, `complete` e `expired` saíram do texto da documentação. Uma sessão com Pix ou boleto emitido fica `complete` com `payment_status` `unpaid` até o pagamento.

### 16.3 Assinatura da recorrência atual (`subscription.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `ACTIVE` | `active` | Importar com `billing_cycle_anchor` no futuro |
| `TRIAL` | `trialing` | Importar com `trial_end` no futuro |
| `OVERDUE` | `past_due` | Não importar ainda. Regularize na origem, ou importe como ativa com âncora próxima depois de combinar com o usuário |
| `PENDING` | `incomplete` | Não importar. A primeira cobrança ainda não terminou na origem |
| `PENDING_ACTION` | `incomplete` | Não importar. Resolva a ação pendente na origem |
| `SUSPENDED` | `paused` | Decisão de negócio. Pergunte ao usuário: importar como ativa, deixar na origem ou encerrar |
| `CANCELED` | `canceled` | Importar como histórico com `canceled_at` no passado, se o usuário quiser o registro |
| `EXPIRED` | `canceled` | Importar como histórico com `canceled_at` no passado, se o usuário quiser o registro |

Os valores `unpaid` e `incomplete_expired` da Chargefy não têm status de origem na API de Pagamento Recorrente.

### 16.4 Fatura da recorrência atual (`invoice.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `PAID` | `invoice.status` `paid` | Não importar. Use a data da última para derivar `backdate_start_date` |
| `UNPAID` | `invoice.status` `open` | Não importar. Cobrar na origem |
| `WAITING` | `invoice.status` `open` | Não importar. Esperar o pagamento na origem |
| `OVERDUE` | `invoice.status` `open` com `subscription.status` `past_due` | Não importar. A assinatura fica fora da coorte até regularizar |

### 16.5 Pagamento da recorrência atual (`payment.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `APPROVED` | `payment_intent.status` `succeeded` | Não importar |
| `DENIED` | `payment_intent.status` `requires_payment_method` | Não importar |
| `IN_ANALYSIS` | `payment_intent.status` `processing` | Não importar. Esperar o desfecho |
| `PENDING` | `payment_intent.status` `requires_action` | Não importar |
| `REFUNDED` | `refund.status` `succeeded` | Não importar |
| `UNPAID` | `invoice.status` `open` | Não importar |

### 16.6 Transação legada (`transaction/status`)

| Código | Nome na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- | --- |
| 1 | Aguardando pagamento | `payment_intent.status` `requires_action` | Não importar. Termina na origem |
| 2 | Em análise | `payment_intent.status` `processing` | Não importar. Esperar o desfecho |
| 3 | Paga | `payment_intent.status` `succeeded` | Não importar |
| 4 | Disponível | `transaction.status` `paid` | Não importar. É saldo liberado, não status de pagamento |
| 5 | Em disputa | `dispute.status` `needs_response` | Não importar. Defender na origem |
| 6 | Devolvida | `refund.status` `succeeded` | Não importar |
| 7 | Cancelada | `payment_intent.status` `canceled` | Não importar |
| 8 | Debitado | `dispute.status` `lost` | Não importar |
| 9 | Retenção temporária | `dispute.status` `under_review` | Não importar. Acompanhar na origem |

### 16.7 Adesão legada (`preApproval.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `INITIATED` | `incomplete` | Não importar. O comprador não concluiu |
| `PENDING` | `incomplete` | Não importar. Esperar a aprovação na origem |
| `ACTIVE` | `active` | Importar com `billing_cycle_anchor` no futuro |
| `PAYMENT_METHOD_CHANGE` | `past_due` | Não importar ainda. O comprador precisa trocar o cartão: bom candidato à recoleta direto na Chargefy, com o usuário de acordo |
| `SUSPENDED` | `paused` | Decisão de negócio. Pergunte ao usuário |
| `CANCELLED` | `canceled` | Importar como histórico, se o usuário quiser |
| `CANCELLED_BY_RECEIVER` | `canceled` | Importar como histórico, se o usuário quiser |
| `CANCELLED_BY_SENDER` | `canceled` | Importar como histórico, se o usuário quiser |
| `EXPIRED` | `canceled` | Importar como histórico, se o usuário quiser |

### 16.8 Ordem de pagamento da adesão legada

| Código | Nome na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- | --- |
| 1 | Agendada | `invoice.status` `draft` | Use a data como `billing_cycle_anchor` |
| 2 | Processando | `payment_intent.status` `processing` | Espere terminar antes de exportar a adesão |
| 3 | Não Processada | `invoice.status` `open` | Não importar a adesão sem entender o motivo |
| 4 | Suspensa | `subscription.status` `paused` | Segue a decisão da adesão suspensa |
| 5 | Paga | `invoice.status` `paid` | Use a data da última como `backdate_start_date` |
| 6 | Não Paga | `invoice.status` `open` com `subscription.status` `past_due` | Adesão fica fora da coorte até regularizar |

### 16.9 Chargeback (`chargeback.status`)

| Status na origem | Valor na Chargefy | Ação na migração |
| --- | --- | --- |
| `AWAITING_EVIDENCE` | `dispute.status` `needs_response` | Não migra. Enviar evidência na origem dentro do prazo |
| `REVIEW_WITH_PAGBANK` | `dispute.status` `under_review` | Não migra. Acompanhar na origem |
| `SUBMITTED_ISSUER` | `dispute.status` `under_review` | Não migra. Acompanhar na origem |
| `APPROVED` | `dispute.status` `won` | Não migra. Histórico |
| `WON` | `dispute.status` `won` | Não migra. Histórico |
| `DENIED` | `dispute.status` `lost` | Não migra. Histórico |
| `EXPIRED` | `dispute.status` `lost` | Não migra. Histórico |
| `LOST` | `dispute.status` `lost` | Não migra. Histórico |
| `CLOSED` | `dispute.status` `lost` | Não migra. Confira o desfecho na origem, porque a página lida não diz se `CLOSED` é ganho ou perda |

Os valores `warning_needs_response`, `warning_under_review` e `warning_closed` da Chargefy não têm status de origem nas páginas lidas.

### 16.10 Meio de pagamento

| Valor na origem | Onde aparece | Valor na Chargefy | Ação na migração |
| --- | --- | --- | --- |
| `CREDIT_CARD` | API atual | `credit_card` | Converter |
| `PIX` | API atual | `pix` | Converter |
| `BOLETO` | API atual | `boleto` | Converter. Só em checkout hospedado, link ou fatura |
| `DEBIT_CARD` | API atual | sem equivalente | Remover a opção. Ofereça Pix |
| 2, Boleto | Legado, `paymentMethod/type` | `boleto` | Converter |
| 3, Cartão de crédito | Legado | `credit_card` | Converter |
| 4, Saldo PagBank | Legado | sem equivalente | Remover a opção |
| 5, Oi Paggo | Legado | sem equivalente | Remover a opção |
| 7, Depósito em conta | Legado | sem equivalente | Remover a opção |
| 8, Cartão de débito | Legado | sem equivalente | Remover a opção. Ofereça Pix |
| 11, PIX | Legado | `pix` | Converter |

## 17. O que não tem equivalente

| Recurso da origem | Situação na Chargefy | Ação concreta |
| --- | --- | --- |
| Cartão de débito online (`DEBIT_CARD`) | Fora do escopo de pagamentos online na página de meios de pagamento | Remova a opção e ofereça Pix. Há divergência entre páginas da Chargefy: veja as pendências |
| Autenticação 3DS (`authentication_method`) | O cartão de crédito não tem desafio 3DS | Remova o fluxo e trate a recusa pelo status do pagamento |
| Carteiras digitais (`token_data`, Apple Pay, Google Pay) | Não documentado | Remova a opção e leve a necessidade a `https://chargefy.io/conversar` |
| Pagar com PagBank (saldo) | Sem equivalente | Remova a opção |
| Split em valor fixo (`FIXED`) | Comissão só em percentual | Converta para percentual com o usuário, ou repasse por fora |
| Custódia e repasse de chargeback por recebedor | Sem equivalente documentado | Trate em contrato e no processo da plataforma |
| Boleto abaixo de R$ 3,00 ou acima de R$ 10.000,00 | Fora dos limites do boleto | Use Pix ou divida a cobrança |
| Reembolso de boleto | `422 refund_not_supported` | Devolva direto ao comprador e registre no sistema do cliente |
| Pedido com itens como objeto da API | Não há objeto de pedido | Mantenha o pedido no banco do cliente e ligue pelo `metadata` |
| URL de notificação por pedido | URL por endpoint cadastrado | Roteie pelo `metadata` do evento |
| `setup_fee` em assinatura importada | Não se aplica | Só para assinatura nova, com `add_invoice_items` |
| `limit_subscriptions` do plano | Sem equivalente | Controle no código do cliente |
| Histórico de vendas, faturas e pagamentos | Não é importado | Exporte e guarde em arquivo consultável, fora do Git |
| Cartão salvo e token | Não é importado | Portabilidade pedida à origem ou recoleta |
| Maquininha e pagamento presencial | Fora do escopo de pagamentos online | Continua na origem |

## 18. Exemplo com valores dos dois lados

Plano de R$ 149,90 por mês e a assinatura de um cliente. Dados fictícios.

Na origem (API de Pagamento Recorrente):

```json
{
  "id": "SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E",
  "status": "ACTIVE",
  "plan": { "id": "PLAN_5E6F7A8B-9C0D-4E1F-A2B3-C4D5E6F7A8B9" },
  "customer": { "id": "CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B" },
  "amount": { "value": 14990, "currency": "BRL" },
  "next_invoice_at": "2027-01-10"
}
```

Na Chargefy (corpo de `POST /v1/subscriptions`):

```json
{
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
}
```

A resposta volta com `status` `active`, `latest_invoice` `null` e, sem cartão, `collection_method` `send_invoice`. O formato de `next_invoice_at` no exemplo da origem é ilustrativo: veja a pendência P-04.

No legado, o mesmo valor chega como `<grossAmount>149.90</grossAmount>` e vira `14990`.

## 19. Pendências deste arquivo

- P-04. `A confirmar` com o suporte do PagBank: qual campo da assinatura ou da fatura marca o início do período corrente, e em que formato vem `next_invoice_at`? A página de consultar assinatura publica o schema vazio.
- P-05. `A confirmar` com o suporte do PagBank: qual é o nome do cabeçalho de idempotência em `POST /orders` e por quanto tempo a chave vale?
- P-12. `A confirmar` com o suporte do PagBank: qual é o limite de recebedores por cobrança no split da API de Pedidos? A página lida cita 15 só para a recorrência.
- P-13. `A confirmar` com o suporte do PagBank: qual é a validade de um checkout criado sem `expiration_date`? As páginas lidas divergem.
- P-16. `A confirmar` com o produto da Chargefy: qual é o valor mínimo de `price.unit_amount`? O contrato traz três textos diferentes.
- P-24. `A confirmar` com o suporte do PagBank: quais são todos os valores de `interval.unit` do plano e de `status` da fatura `INVO_`? Os nomes dos campos de multa e juros do boleto também não foram confirmados.
- P-25. `A confirmar` com o produto da Chargefy: cartão de débito e Bolepix aparecem na página pública de taxas e não aparecem na página de meios de pagamento. Qual vale?
- P-26. `A confirmar` com o suporte do PagBank: quais são os campos do objeto cupom (`COUP_`)? A página do objeto não foi lida.
