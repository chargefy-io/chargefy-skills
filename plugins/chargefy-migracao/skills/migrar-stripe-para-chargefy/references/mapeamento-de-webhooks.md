# Mapeamento de webhooks: Stripe para Chargefy

**Para que serve.** Reescrever o recebimento de webhooks: o que muda na assinatura, na entrega e no envelope, e para qual evento da Chargefy vai cada um dos 246 eventos que a referência da Stripe documenta.

**Quando ler.** Na fase 2, ao mapear os handlers achados no inventário. De novo na fase 6 (webhooks em paralelo), ao escrever o handler da Chargefy e deixá-lo em paralelo com o da Stripe.

**Resumo.**

- A Chargefy segue a especificação Standard Webhooks. A Stripe usa um esquema próprio. As duas assinam com HMAC-SHA-256, mas mudam os headers, o texto assinado, a codificação e o tratamento do segredo. Um handler da Stripe não valida um evento da Chargefy sem ser reescrito.
- Dos 246 eventos da Stripe, 73 têm evento equivalente na Chargefy e 173 não têm. A seção 4 traz todos, um por linha, com a ação.
- O nome muda: a Chargefy usa só ponto. `payment_intent.succeeded` vira `payment.intent.succeeded`, e `customer.subscription.deleted` vira `subscription.canceled`.
- A Chargefy não aceita wildcard. Cada tipo é listado no campo `events` do endpoint.
- Os dois segredos começam com `whsec_` e os dois eventos começam com `evt_`. Só o nome da variável e a rota distinguem a origem.
- Durante a migração os dois handlers ficam ativos, em rotas separadas, chamando a mesma função de negócio.

## Sumário

1. Comparação lado a lado
2. Envelope do evento
3. Regra de nomes
4. Tabela completa de eventos
5. Eventos que só existem na Chargefy
6. Connect e plataformas
7. Cadastro do endpoint
8. Verificação da assinatura
9. Handlers em paralelo durante a migração
10. Pendências deste arquivo

Fontes desta página, lidas em 2026-12-14. Stripe: `https://docs.stripe.com/webhooks`, `https://docs.stripe.com/api/events/types`, `https://docs.stripe.com/api/events/object`. Chargefy: `https://docs.chargefy.io/integrate/webhooks/delivery`, `https://docs.chargefy.io/api-reference/events/types` e a seção `webhooks` do contrato `https://docs.chargefy.io/openapi.json`.

## 1. Comparação lado a lado

| Tema | Stripe | Chargefy |
| - | - | - |
| Formato do payload | JSON. Evento snapshot com o objeto na versão de API do endpoint, ou evento thin só com a referência do objeto | JSON, `Content-Type: application/json`. Sempre o objeto público completo no estado do evento |
| Headers de assinatura | 1 header: `Stripe-Signature`, no formato `t=<unix>,v1=<hex>` | 3 headers: `webhook-id`, `webhook-timestamp`, `webhook-signature` |
| Algoritmo | HMAC-SHA-256 | HMAC-SHA-256 |
| Texto assinado | `<t>.<corpo bruto>` | `<webhook-id>.<webhook-timestamp>.<corpo bruto>` |
| Chave do HMAC | O segredo do endpoint (`whsec_...`) usado como texto | Os bytes obtidos ao remover `whsec_` e decodificar o restante em base64 |
| Codificação da assinatura | Hexadecimal, no campo `v1` | Base64, no formato `v1,<base64>`. Pode vir mais de uma, separadas por espaço |
| Tolerância de tempo | 5 minutos por padrão nas bibliotecas oficiais, ajustável | 5 minutos para mais ou para menos (300 segundos) |
| Resposta de sucesso | Qualquer `2xx`. Redirecionamento `3xx` conta como falha | Qualquer `2xx`. `3xx`, `4xx`, `5xx` e timeout contam como falha |
| Tempo de resposta | A página lida não traz número. Orienta responder `2xx` antes de lógica demorada | 20 segundos por tentativa |
| Reenvio em produção | Por até 3 dias, com atraso exponencial. A página lida não traz o número de tentativas | 9 tentativas em cerca de 3 dias: a original e mais 8, com esperas de 1 min, 5 min, 30 min, 2 h, 6 h, 12 h, 24 h e 24 h, cada uma com variação de 10% para mais ou para menos |
| Reenvio em teste | 3 vezes em poucas horas | 4 tentativas em cerca de 7 horas: a original e mais 3, com esperas de 5 min, 1 h e 6 h |
| Ordem de entrega | Não garantida | Não garantida entre eventos diferentes |
| Entrega duplicada | Possível. Deduplicar pelo `id` do evento (`evt_...`) | Possível, ao menos uma vez. Deduplicar pelo `webhook-id`, igual ao `id` do evento (`evt_...`) |
| Endpoint com falha contínua | A página lida não informa prazo de desativação automática | Marcado como falhando depois de 6 horas seguidas sem entrega e desligado depois de 68 horas |
| Reenvio manual | Dashboard, até 15 dias depois do evento. CLI, até 30 dias | Dashboard, sem prazo de expiração do evento |
| Consulta de eventos | `GET https://api.stripe.com/v1/events`, até 30 dias para trás | `GET /v1/events`, com `type`, `object_type`, `related_object`, `delivery_success` e `created_at[gte]`. Sem expiração |
| Rotação do segredo | O segredo antigo pode ficar ativo por até 7 dias | Imediata: o anterior deixa de valer na hora |
| Registro do endpoint | Workbench, aba Webhooks, ou API. Até 16 destinos de eventos por conta. URL HTTPS pública | Dashboard, em Developers e Webhooks, ou `POST /v1/webhook-endpoints` com `url` e `events`. URL HTTPS pública, sem redirecionamento |
| Tipos assinados | Lista em `enabled_events` | Lista em `events`, um tipo exato por item. Sem wildcard |
| Onde fica o segredo | Revelado no painel do endpoint | Campo `secret` na resposta da criação e em toda consulta do endpoint |

Nos dois casos a verificação usa o corpo bruto da requisição. Se o framework interpretar o JSON antes, a assinatura não confere.

## 2. Envelope do evento

| Campo | Stripe | Chargefy |
| - | - | - |
| Identificador | `id`, com prefixo `evt_` | `id`, com prefixo `evt_` |
| Tipo | `type` | `type` |
| Objeto afetado | `data.object` | `data.object` |
| Campos alterados | `data.previous_attributes` | `data.previous_attributes`, só com os valores anteriores dos campos que mudaram |
| Data | `created`, inteiro Unix em segundos | `created_at`, texto ISO 8601 |
| Ambiente | `livemode` | `livemode` |
| Conta de origem | `account`, só em eventos de contas conectadas | `organization`, na raiz, texto ou nulo |
| Versão do payload | `api_version` | sem equivalente. Não há versão por endpoint |
| Requisição de origem | `request` | `request`, com `id` texto ou nulo |
| Entregas pendentes | `pending_webhooks` | `pending_webhooks` e `webhook_deliveries`, só na consulta por `GET /v1/events` |

Exemplo de evento da Chargefy, com valores fictícios:

```json
{
  "id": "evt_ye8uF8iDV9Gz1Qt9",
  "object": "event",
  "created_at": "2026-12-14T15:30:00Z",
  "data": {
    "object": {
      "id": "pi_3NfK2mLx8QzT1vRa",
      "object": "payment_intent",
      "amount": 14990,
      "currency": "brl",
      "status": "succeeded"
    }
  },
  "livemode": false,
  "organization": "org_2iR31EzUBygEbMbD",
  "request": { "id": "req_kGkDjMA1eBrQVGAE" },
  "type": "payment.intent.succeeded"
}
```

O exemplo corta `data.object` em cinco campos. O evento real traz o objeto inteiro.

## 3. Regra de nomes

Na Stripe o nome usa ponto entre os níveis e underscore dentro do nível: `payment_intent.succeeded`, `customer.subscription.updated`, `checkout.session.async_payment_succeeded`.

Na Chargefy o nome usa só ponto: `payment.intent.succeeded`, `subscription.updated`, `checkout.session.async.payment.succeeded`.

Trocar underscore por ponto não basta. Cinco casos fogem da regra:

| Evento na Stripe | Evento na Chargefy | Por que foge da regra |
| - | - | - |
| `customer.subscription.updated` | `subscription.updated` | O prefixo `customer` sai em toda a família de assinaturas |
| `customer.subscription.deleted` | `subscription.canceled` | `deleted` vira `canceled` |
| `payment_intent.payment_failed` | `charge.failed` | A falha é avisada no nível da tentativa de cobrança |
| `setup_intent.setup_failed` | `setup.intent.failed` | `setup_failed` vira `failed` |
| `invoice.payment_succeeded` | `invoice.paid` | A Chargefy tem um evento só para fatura paga |

## 4. Tabela completa de eventos

A tabela tem 246 linhas: todos os tipos de evento snapshot listados em `https://docs.stripe.com/api/events/types` em 2026-12-14, na ordem da referência. A coluna da Chargefy só traz nomes que existem no contrato OpenAPI. Onde não há evento, a coluna diz `sem equivalente` e a ação diz o que fazer com o handler.

| Evento na Stripe | Evento na Chargefy | Ação de migração |
| - | - | - |
| `account.application.authorized` | sem equivalente | Evento do OAuth do Connect. Na Chargefy a plataforma cria a organização com `POST /v1/organizations`. Remova o handler |
| `account.application.deauthorized` | sem equivalente | Não há desconexão por OAuth. Para saber que uma organização saiu, assine `organization.deleted` e leia `activation_status` em `organization.updated` |
| `account.external_account.created` | `payout.account.created` | Renomear. A conta de repasse é cadastrada na ativação da organização |
| `account.external_account.deleted` | `payout.account.detached` | Renomear. O objeto passa a ser `payout_account` |
| `account.external_account.updated` | `payout.account.updated` | Renomear. Leia `status` e `is_verified` |
| `account.updated` | `organization.updated` | Renomear. Leia `activation_status`, `charges_enabled`, `payouts_enabled` e `requirements`. O endpoint precisa de `events_from: "platform"` |
| `application_fee.created` | sem equivalente | A taxa da plataforma aparece como lançamento. Assine `transaction.created` e filtre `type: "platform_fee"` |
| `application_fee.refund.updated` | sem equivalente | Sem evento próprio de devolução de taxa. Concilie pelo extrato em `GET /v1/transactions` quando chegar `refund.updated` |
| `application_fee.refunded` | sem equivalente | Sem evento próprio de devolução de taxa. Concilie pelo extrato em `GET /v1/transactions` quando chegar `refund.created` |
| `apps.install.created` | sem equivalente | Fora do escopo: Stripe Apps. Remova o handler |
| `apps.install.deleted` | sem equivalente | Fora do escopo: Stripe Apps. Remova o handler |
| `apps.install.updated` | sem equivalente | Fora do escopo: Stripe Apps. Remova o handler |
| `balance.available` | sem equivalente | A Chargefy avisa por lançamento, não por saldo. Assine `transaction.paid` |
| `balance_settings.updated` | sem equivalente | Configuração de saldo da Stripe. Remova o handler |
| `billing.alert.triggered` | sem equivalente | Alerta de uso da Stripe. Calcule o alerta no seu sistema a partir do uso que você lança |
| `billing.credit_balance_transaction.created` | sem equivalente | Créditos de cobrança da Stripe. Controle o crédito no seu sistema |
| `billing.credit_grant.created` | sem equivalente | Créditos de cobrança da Stripe. Controle o crédito no seu sistema |
| `billing.credit_grant.updated` | sem equivalente | Créditos de cobrança da Stripe. Controle o crédito no seu sistema |
| `billing.meter.created` | sem equivalente | Meters não existem na Chargefy. O uso é lançado por item de assinatura. Remova o handler |
| `billing.meter.deactivated` | sem equivalente | Meters não existem na Chargefy. Remova o handler |
| `billing.meter.reactivated` | sem equivalente | Meters não existem na Chargefy. Remova o handler |
| `billing.meter.updated` | sem equivalente | Meters não existem na Chargefy. Remova o handler |
| `billing_portal.configuration.created` | sem equivalente | O portal da Chargefy tem ações fixas, sem objeto de configuração. Remova o handler |
| `billing_portal.configuration.updated` | sem equivalente | O portal da Chargefy tem ações fixas, sem objeto de configuração. Remova o handler |
| `billing_portal.session.created` | sem equivalente | Sem evento de sessão do portal. Registre a criação quando o seu servidor chamar `POST /v1/customer-portal-sessions` |
| `capability.updated` | sem equivalente | Não há capabilities por método. Acompanhe `charges_enabled` e `payouts_enabled` em `organization.updated` |
| `cash_balance.funds_available` | sem equivalente | Saldo em dinheiro do cliente por transferência bancária, método sem destino na Chargefy. Remova o handler |
| `charge.captured` | sem equivalente | A captura leva o pagamento de `requires_capture` para `succeeded`. Assine `payment.intent.succeeded` |
| `charge.dispute.closed` | `charge.dispute.closed` | Mesmo nome. Leia `status`: `won`, `lost` ou `warning_closed` |
| `charge.dispute.created` | `charge.dispute.created` | Mesmo nome. O prazo de defesa na Chargefy é de 6 dias corridos |
| `charge.dispute.funds_reinstated` | `charge.dispute.funds.reinstated` | Renomear: underscore vira ponto |
| `charge.dispute.funds_withdrawn` | `charge.dispute.funds.withdrawn` | Renomear: underscore vira ponto |
| `charge.dispute.updated` | `charge.dispute.updated` | Mesmo nome |
| `charge.expired` | sem equivalente | Sem evento de autorização vencida no catálogo. Capture ou cancele a autorização pelo seu sistema e assine `payment.intent.canceled` |
| `charge.failed` | `charge.failed` | Mesmo nome. O motivo vem em `payment_error`, não em `failure_code` |
| `charge.pending` | sem equivalente | Para saber que um Pix ou boleto aguarda pagamento, assine `payment.intent.updated` e leia `status: "requires_action"` |
| `charge.refund.updated` | `refund.updated` | Renomear. O objeto do evento é o `refund` |
| `charge.refunded` | `charge.refunded` | Mesmo nome |
| `charge.succeeded` | `charge.succeeded` | Mesmo nome |
| `charge.updated` | `charge.updated` | Mesmo nome. Na Chargefy cobre a passagem para `processing` e o cancelamento de boleto |
| `checkout.session.async_payment_failed` | `checkout.session.async.payment.failed` | Renomear: underscore vira ponto |
| `checkout.session.async_payment_succeeded` | `checkout.session.async.payment.succeeded` | Renomear: underscore vira ponto. É o evento que libera pedido pago por Pix ou boleto |
| `checkout.session.completed` | `checkout.session.completed` | Mesmo nome. Com Pix e boleto chega antes do dinheiro: confira `payment_status` |
| `checkout.session.expired` | `checkout.session.expired` | Mesmo nome |
| `climate.order.canceled` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `climate.order.created` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `climate.order.delayed` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `climate.order.delivered` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `climate.order.product_substituted` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `climate.product.created` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `climate.product.pricing_updated` | sem equivalente | Fora do escopo: Stripe Climate. Remova o handler |
| `coupon.created` | sem equivalente | Sem evento de desconto no catálogo. Grave o espelho na resposta de `POST /v1/discounts` |
| `coupon.deleted` | sem equivalente | Sem evento de desconto no catálogo. Grave o espelho na resposta de `DELETE /v1/discounts/{id}` |
| `coupon.updated` | sem equivalente | Sem evento de desconto no catálogo. Grave o espelho na resposta de `POST /v1/discounts/{id}` |
| `credit_note.created` | sem equivalente | Notas de crédito não existem no contrato da Chargefy. Trate devolução por `refund.created` |
| `credit_note.updated` | sem equivalente | Notas de crédito não existem no contrato da Chargefy. Remova o handler |
| `credit_note.voided` | sem equivalente | Notas de crédito não existem no contrato da Chargefy. Remova o handler |
| `customer.created` | `customer.created` | Mesmo nome |
| `customer.deleted` | `customer.deleted` | Mesmo nome |
| `customer.discount.created` | sem equivalente | O desconto fica na assinatura. Leia `discount` em `subscription.updated` |
| `customer.discount.deleted` | sem equivalente | O desconto fica na assinatura. Leia `discount` em `subscription.updated` |
| `customer.discount.updated` | sem equivalente | O desconto fica na assinatura. Leia `discount` em `subscription.updated` |
| `customer.source.created` | sem equivalente | Fontes legadas da Stripe. Cartão salvo na Chargefy gera `payment.method.created` e `payment.method.attached` |
| `customer.source.deleted` | sem equivalente | Fontes legadas da Stripe. Na Chargefy, assine `payment.method.detached` |
| `customer.source.expiring` | sem equivalente | Sem aviso de cartão a vencer no catálogo. Calcule no seu sistema a partir de `card.exp_month` e `card.exp_year` do `payment_method` |
| `customer.source.updated` | sem equivalente | Fontes legadas da Stripe. Na Chargefy, assine `payment.method.updated` |
| `customer.subscription.created` | `subscription.created` | Renomear: sai o prefixo `customer` |
| `customer.subscription.deleted` | `subscription.canceled` | Renomear: `deleted` vira `canceled`. Assinatura importada como histórico cancelado não dispara este evento |
| `customer.subscription.paused` | `subscription.paused` | Renomear. Nas duas plataformas só vale para `status: "paused"`, não para `pause_collection` |
| `customer.subscription.pending_update_applied` | `subscription.pending.update.applied` | Renomear |
| `customer.subscription.pending_update_expired` | `subscription.pending.update.expired` | Renomear |
| `customer.subscription.resumed` | `subscription.resumed` | Renomear |
| `customer.subscription.trial_will_end` | `subscription.trial.will.end` | Renomear. Três dias antes de `trial_end` por padrão nas duas plataformas |
| `customer.subscription.updated` | `subscription.updated` | Renomear. Renovação, troca de plano e mudança de status chegam aqui |
| `customer.tax_id.created` | `customer.updated` | O documento é campo do cliente. Leia `document` e `document_type` |
| `customer.tax_id.deleted` | `customer.updated` | O documento é campo do cliente. Leia `document` e `document_type` |
| `customer.tax_id.updated` | `customer.updated` | O documento é campo do cliente. Leia `document` e `document_type` |
| `customer.updated` | `customer.updated` | Mesmo nome |
| `customer_cash_balance_transaction.created` | sem equivalente | Saldo em dinheiro do cliente, método sem destino na Chargefy. Remova o handler |
| `entitlements.active_entitlement_summary.updated` | sem equivalente | Entitlements não existem na Chargefy. Libere acesso a partir de `subscription.updated` e `invoice.paid` |
| `file.created` | sem equivalente | Sem evento de arquivo. A resposta de `POST /v1/files` já devolve o arquivo |
| `financial_connections.account.account_numbers_updated` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.created` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.deactivated` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.disconnected` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.expected_deactivation_date_updated` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.reactivated` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.refreshed_balance` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.refreshed_ownership` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.refreshed_transactions` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.supported_payment_method_types_updated` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.upcoming_account_number_expiry` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.account.upcoming_deactivation` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.authorization.expected_deactivation_date_updated` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `financial_connections.authorization.upcoming_deactivation` | sem equivalente | Fora do escopo: Financial Connections. Remova o handler |
| `identity.verification_session.canceled` | sem equivalente | Fora do escopo: Stripe Identity. Remova o handler |
| `identity.verification_session.created` | sem equivalente | Fora do escopo: Stripe Identity. Remova o handler |
| `identity.verification_session.processing` | sem equivalente | Fora do escopo: Stripe Identity. Remova o handler |
| `identity.verification_session.redacted` | sem equivalente | Fora do escopo: Stripe Identity. Remova o handler |
| `identity.verification_session.requires_input` | sem equivalente | Fora do escopo: Stripe Identity. Remova o handler |
| `identity.verification_session.verified` | sem equivalente | Fora do escopo: Stripe Identity. Remova o handler |
| `invoice.created` | `invoice.created` | Mesmo nome |
| `invoice.deleted` | `invoice.deleted` | Mesmo nome. Só para rascunho avulso excluído |
| `invoice.finalization_failed` | sem equivalente | Sem evento. Trate o erro na resposta de `POST /v1/invoices/{id}/finalize` |
| `invoice.finalized` | `invoice.finalized` | Mesmo nome |
| `invoice.marked_uncollectible` | sem equivalente | Sem evento. A mudança parte do seu servidor em `POST /v1/invoices/{id}/mark_uncollectible`: grave na resposta |
| `invoice.overdue` | sem equivalente | Sem evento de fatura vencida. Agende no seu sistema a partir de `due_date` da fatura |
| `invoice.overpaid` | sem equivalente | Sem evento no catálogo. Remova o handler |
| `invoice.paid` | `invoice.paid` | Mesmo nome. É o evento que libera acesso de assinatura |
| `invoice.payment_action_required` | sem equivalente | Assine `invoice.payment.failed` e leia o `status` do `payment_intent` da fatura |
| `invoice.payment_attempt_required` | sem equivalente | Sem evento. Fatura cobrada por `send_invoice` chega aberta em `invoice.finalized` |
| `invoice.payment_failed` | `invoice.payment.failed` | Renomear: underscore vira ponto. Também dispara quando a renovação automática não tem cartão |
| `invoice.payment_succeeded` | `invoice.paid` | Um evento só na Chargefy. Junte os dois handlers |
| `invoice.sent` | sem equivalente | Sem evento de envio. O envio parte de `POST /v1/invoices/{id}/send` ou da renovação |
| `invoice.upcoming` | sem equivalente | Agende o aviso no seu sistema a partir de `next_billing_at` da assinatura |
| `invoice.updated` | sem equivalente | Sem evento genérico de atualização. Use `invoice.finalized`, `invoice.paid` e `invoice.voided`, e consulte `GET /v1/invoices/{id}` |
| `invoice.voided` | `invoice.voided` | Mesmo nome |
| `invoice.will_be_due` | sem equivalente | Sem evento. Agende no seu sistema a partir de `due_date` da fatura |
| `invoice_payment.paid` | `invoice.paid` | Um evento só na Chargefy. Junte os handlers |
| `invoiceitem.created` | sem equivalente | Itens avulsos de fatura não têm endpoint próprio. Na Chargefy os itens entram em `add_invoice_items` da assinatura ou na criação da fatura |
| `invoiceitem.deleted` | sem equivalente | Itens avulsos de fatura não têm endpoint próprio. Remova o handler |
| `issuing_authorization.created` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_authorization.request` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_authorization.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_card.created` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_card.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_cardholder.created` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_cardholder.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_dispute.closed` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_dispute.created` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_dispute.funds_reinstated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_dispute.funds_rescinded` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_dispute.submitted` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_dispute.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_personalization_design.activated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_personalization_design.deactivated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_personalization_design.rejected` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_personalization_design.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_token.created` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_token.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_transaction.created` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_transaction.purchase_details_receipt_updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `issuing_transaction.updated` | sem equivalente | Fora do escopo: Stripe Issuing. Remova o handler |
| `mandate.updated` | sem equivalente | Mandatos de Pix Automático e de débito não migram. Pendência P-04 |
| `payment_intent.amount_capturable_updated` | `payment.intent.updated` | Leia `status: "requires_capture"` e `amount_capturable` |
| `payment_intent.canceled` | `payment.intent.canceled` | Renomear: underscore vira ponto |
| `payment_intent.created` | `payment.intent.created` | Renomear: underscore vira ponto |
| `payment_intent.partially_funded` | sem equivalente | Pagamento parcial por saldo do cliente, sem destino na Chargefy. Remova o handler |
| `payment_intent.payment_failed` | `charge.failed` | Não há evento de falha no nível do pagamento. O pagamento volta para `requires_payment_method` e chega também `payment.intent.updated` |
| `payment_intent.processing` | `payment.intent.updated` | Leia `status: "processing"` |
| `payment_intent.requires_action` | `payment.intent.updated` | Leia `status: "requires_action"` e `next_action` |
| `payment_intent.succeeded` | `payment.intent.succeeded` | Renomear: underscore vira ponto. É o evento principal de pagamento concluído |
| `payment_link.created` | `payment.link.created` | Renomear: underscore vira ponto |
| `payment_link.updated` | `payment.link.updated` | Renomear. Também dispara quando o link é desativado por `DELETE /v1/payment-links/{id}` |
| `payment_method.attached` | `payment.method.attached` | Renomear. Na Chargefy dispara quando o cartão vira o padrão do cliente |
| `payment_method.automatically_updated` | sem equivalente | Atualização automática de cartão pela bandeira. Pendência P-14 |
| `payment_method.detached` | `payment.method.detached` | Renomear. Na Chargefy dispara quando o cartão deixa de ser o padrão. A credencial não é apagada |
| `payment_method.updated` | `payment.method.updated` | Renomear: underscore vira ponto |
| `payout.canceled` | `payout.canceled` | Mesmo nome. Na Chargefy o evento existe em produção |
| `payout.created` | `payout.created` | Mesmo nome. Na Chargefy o evento existe em produção |
| `payout.failed` | `payout.failed` | Mesmo nome. Leia `failure_code`, com valores próprios da Chargefy |
| `payout.paid` | `payout.paid` | Mesmo nome. Leia `paid_at` no lugar de `arrival_date` |
| `payout.reconciliation_completed` | sem equivalente | Sem evento. Concilie o repasse depois de `payout.paid` |
| `payout.updated` | `payout.updated` | Mesmo nome |
| `person.created` | sem equivalente | Pessoas do cadastro da conta conectada. Na Chargefy os dados entram na ativação da organização. Assine `organization.updated` |
| `person.deleted` | sem equivalente | Pessoas do cadastro da conta conectada. Assine `organization.updated` |
| `person.updated` | sem equivalente | Pessoas do cadastro da conta conectada. Assine `organization.updated` |
| `plan.created` | `price.created` | Plans são a API legada de preços da Stripe. Renomear |
| `plan.deleted` | `price.updated` | Não existe exclusão. `DELETE /v1/prices/{id}` desativa e dispara `price.updated` com `is_active: false` |
| `plan.updated` | `price.updated` | Plans são a API legada de preços da Stripe. Renomear |
| `price.created` | `price.created` | Mesmo nome |
| `price.deleted` | `price.updated` | Não existe exclusão. `DELETE /v1/prices/{id}` desativa e dispara `price.updated` com `is_active: false` |
| `price.updated` | `price.updated` | Mesmo nome |
| `product.created` | `product.created` | Mesmo nome |
| `product.deleted` | `product.updated` | Não existe exclusão. `DELETE /v1/products/{id}` desativa e dispara `product.updated` com `is_active: false` |
| `product.updated` | `product.updated` | Mesmo nome |
| `promotion_code.created` | sem equivalente | Sem evento de código de desconto. Grave o espelho na resposta de `POST /v1/discount-codes` |
| `promotion_code.updated` | sem equivalente | Sem evento de código de desconto. Grave o espelho na resposta de `POST /v1/discount-codes/{id}` |
| `quote.accepted` | sem equivalente | Quotes não existem na Chargefy. Mantenha orçamentos no seu sistema e remova o handler |
| `quote.canceled` | sem equivalente | Quotes não existem na Chargefy. Mantenha orçamentos no seu sistema e remova o handler |
| `quote.created` | sem equivalente | Quotes não existem na Chargefy. Mantenha orçamentos no seu sistema e remova o handler |
| `quote.finalized` | sem equivalente | Quotes não existem na Chargefy. Mantenha orçamentos no seu sistema e remova o handler |
| `quote.will_expire` | sem equivalente | Quotes não existem na Chargefy. Mantenha orçamentos no seu sistema e remova o handler |
| `radar.early_fraud_warning.created` | sem equivalente | Sem alerta antecipado de fraude no catálogo. O alerta prévio de disputa chega em `charge.dispute.created` com `status` iniciado por `warning_` |
| `radar.early_fraud_warning.updated` | sem equivalente | Sem alerta antecipado de fraude no catálogo. Acompanhe `charge.dispute.updated` |
| `refund.created` | `refund.created` | Mesmo nome |
| `refund.failed` | `refund.failed` | Mesmo nome |
| `refund.updated` | `refund.updated` | Mesmo nome |
| `reporting.report_run.failed` | sem equivalente | Fora do escopo: relatórios agendados da Stripe. Remova o handler |
| `reporting.report_run.succeeded` | sem equivalente | Fora do escopo: relatórios agendados da Stripe. Remova o handler |
| `reporting.report_type.updated` | sem equivalente | Fora do escopo: relatórios agendados da Stripe. Remova o handler |
| `reserve.hold.created` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `reserve.hold.updated` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `reserve.plan.created` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `reserve.plan.disabled` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `reserve.plan.expired` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `reserve.plan.updated` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `reserve.release.created` | sem equivalente | Reservas de saldo da Stripe. Remova o handler |
| `review.closed` | sem equivalente | Revisões do Radar. Remova o handler |
| `review.opened` | sem equivalente | Revisões do Radar. Remova o handler |
| `setup_intent.canceled` | `setup.intent.canceled` | Renomear: underscore vira ponto |
| `setup_intent.created` | `setup.intent.created` | Renomear: underscore vira ponto |
| `setup_intent.requires_action` | sem equivalente | A doc da Chargefy diz que o cadastro de cartão não produz `requires_action` no processador atual. Remova o handler |
| `setup_intent.setup_failed` | `setup.intent.failed` | Renomear: `setup_failed` vira `failed`. O erro vem em `last_setup_error` |
| `setup_intent.succeeded` | `setup.intent.succeeded` | Renomear: underscore vira ponto |
| `sigma.scheduled_query_run.created` | sem equivalente | Fora do escopo: consultas agendadas do Sigma. Remova o handler |
| `source.canceled` | sem equivalente | API legada de Sources. Remova o handler |
| `source.chargeable` | sem equivalente | API legada de Sources. Remova o handler |
| `source.failed` | sem equivalente | API legada de Sources. Remova o handler |
| `source.mandate_notification` | sem equivalente | API legada de Sources. Remova o handler |
| `source.refund_attributes_required` | sem equivalente | API legada de Sources. Remova o handler |
| `source.transaction.created` | sem equivalente | API legada de Sources. Remova o handler |
| `source.transaction.updated` | sem equivalente | API legada de Sources. Remova o handler |
| `subscription_schedule.aborted` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `subscription_schedule.canceled` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `subscription_schedule.completed` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `subscription_schedule.created` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `subscription_schedule.expiring` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `subscription_schedule.released` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `subscription_schedule.updated` | sem equivalente | Sem evento de agendamento. Assine `subscription.updated` e consulte `GET /v1/subscription-schedules/{id}` |
| `tax.settings.updated` | sem equivalente | A Chargefy não calcula imposto. Remova o handler |
| `tax_rate.created` | sem equivalente | A Chargefy não calcula imposto. Remova o handler |
| `tax_rate.updated` | sem equivalente | A Chargefy não calcula imposto. Remova o handler |
| `terminal.reader.action_failed` | sem equivalente | Fora do escopo: Stripe Terminal. Remova o handler |
| `terminal.reader.action_succeeded` | sem equivalente | Fora do escopo: Stripe Terminal. Remova o handler |
| `terminal.reader.action_updated` | sem equivalente | Fora do escopo: Stripe Terminal. Remova o handler |
| `test_helpers.test_clock.advancing` | sem equivalente | Relógio de teste não existe na Chargefy. Remova o handler de teste |
| `test_helpers.test_clock.created` | sem equivalente | Relógio de teste não existe na Chargefy. Remova o handler de teste |
| `test_helpers.test_clock.deleted` | sem equivalente | Relógio de teste não existe na Chargefy. Remova o handler de teste |
| `test_helpers.test_clock.internal_failure` | sem equivalente | Relógio de teste não existe na Chargefy. Remova o handler de teste |
| `test_helpers.test_clock.ready` | sem equivalente | Relógio de teste não existe na Chargefy. Remova o handler de teste |
| `three_d_secure.authentication.canceled` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `three_d_secure.authentication.challenge_started` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `three_d_secure.authentication.errored` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `three_d_secure.authentication.failed` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `three_d_secure.authentication.requires_challenge` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `three_d_secure.authentication.requires_submission` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `three_d_secure.authentication.succeeded` | sem equivalente | Sem evento de autenticação 3DS no catálogo. Acompanhe o pagamento por `payment.intent.updated` |
| `topup.canceled` | sem equivalente | Recargas de saldo da Stripe. Remova o handler |
| `topup.created` | sem equivalente | Recargas de saldo da Stripe. Remova o handler |
| `topup.failed` | sem equivalente | Recargas de saldo da Stripe. Remova o handler |
| `topup.reversed` | sem equivalente | Recargas de saldo da Stripe. Remova o handler |
| `topup.succeeded` | sem equivalente | Recargas de saldo da Stripe. Remova o handler |
| `transfer.created` | sem equivalente | Não há transferência entre saldos. A parte de cada organização aparece em `transaction.created` |
| `transfer.reversed` | sem equivalente | Não há transferência entre saldos. Devolução aparece em `transaction.refunded` |
| `transfer.updated` | sem equivalente | Não há transferência entre saldos. Remova o handler |

Se um handler depende de um evento `sem equivalente` para uma regra de negócio, a regra precisa de outra fonte. Registre isso como lacuna no plano de migração.

## 5. Eventos que só existem na Chargefy

Estes 13 eventos do contrato não aparecem como destino na seção 4. Avalie cada um depois da migração:

| Evento na Chargefy | Quando dispara | Uso depois da migração |
| - | - | - |
| `checkout.session.created` | Uma sessão de checkout é criada | Registrar a tentativa de compra e guardar os dados de correlação |
| `payment.method.created` | A confirmação de um SetupIntent gera um cartão salvo novo | Criar o registro local do cartão. Chega perto de `payment.method.attached`: faça upsert pelo `pm_...` |
| `transaction.created` | Um lançamento nasce no extrato. Venda parcelada gera um evento por parcela | Conciliação financeira |
| `transaction.paid` | Um recebível pendente liquida | Conciliação financeira |
| `transaction.canceled` | Um lançamento pendente é cancelado | Conciliação financeira |
| `transaction.refunded` | Um lançamento de venda é marcado como estornado | Conciliação financeira |
| `affiliation.created` | Uma parceria de afiliação é criada | Só para quem usa divisão com afiliados |
| `affiliation.ended` | Uma parceria de afiliação termina | Só para quem usa divisão com afiliados |
| `custom_domain.updated` | O estado de um domínio próprio muda | Só para plataformas, em endpoint com `events_from: "platform"` |
| `organization.created` | A plataforma cria uma organização conectada | Só para plataformas |
| `organization.deleted` | Uma organização conectada é excluída | Só para plataformas |
| `organization.review.required` | Uma organização conectada precisa atualizar dados cadastrais | Só para plataformas |
| `organization.review.submitted` | A organização conectada envia o formulário de atualização cadastral | Só para plataformas |

## 6. Connect e plataformas

| Tema | Stripe Connect | Chargefy for Platforms |
| - | - | - |
| Endpoint que recebe eventos das contas | Destino de eventos registrado para contas conectadas | Endpoint criado com `events_from: "platform"`. O valor é imutável depois da criação |
| Quem originou o evento | Campo `account` no evento | Campo `organization` na raiz do evento |
| Mesmo evento em dois endpoints | Não apurado nesta versão | O evento que chega à plataforma tem o mesmo `id` do que chega ao endpoint da própria organização. Deduplique pelo `id` |
| Eventos de cadastro | `account.updated`, `capability.updated`, `person.updated` | `organization.updated`, `organization.review.required`, `organization.review.submitted` |
| Onde chegam os eventos de cadastro | No destino de contas conectadas | Só em endpoints com `events_from: "platform"`. Usar um tipo `organization.` com `events_from: "organization"` é recusado na criação |

## 7. Cadastro do endpoint

Crie o endpoint pela API, com a chave lida de variável de ambiente. Liste só os tipos que o handler trata:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/webhook-endpoints" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-stripe-webhook-endpoint-principal" \
  -d '{
    "url": "https://app.example.com/webhooks/chargefy",
    "name": "Principal",
    "events": [
      "payment.intent.succeeded",
      "charge.failed",
      "checkout.session.completed",
      "checkout.session.async.payment.succeeded",
      "invoice.paid",
      "invoice.payment.failed",
      "subscription.created",
      "subscription.updated",
      "subscription.canceled",
      "refund.created",
      "charge.dispute.created"
    ]
  }'
```

Resposta, cortada nos campos usados:

```json
{
  "id": "we_9wQpX3sT7mK2rV5L",
  "object": "webhook_endpoint",
  "events_from": "organization",
  "status": "enabled",
  "url": "https://app.example.com/webhooks/chargefy",
  "secret": "<SEGREDO_DO_ENDPOINT>"
}
```

O campo `secret` traz o segredo `whsec_...`. Grave em `CHARGEFY_WEBHOOK_SECRET` (ou no nome que o projeto já usa) sem imprimir em log nem em conversa. O segredo volta em toda consulta do endpoint: quem tem chave com escopo de leitura consegue ler.

Use uma rota separada para a Chargefy, como `/webhooks/chargefy`, e mantenha a rota da Stripe como está. Misturar as duas numa rota só obriga a adivinhar a origem pelo header, e um erro nessa escolha rejeita eventos válidos.

## 8. Verificação da assinatura

A doc da Chargefy recomenda uma biblioteca compatível com Standard Webhooks e usa o pacote `svix` nos exemplos. Sem biblioteca, o algoritmo cabe em uma função. Em TypeScript, com `node:crypto`:

```typescript
import { createHmac, timingSafeEqual } from "node:crypto";

export function verificarWebhookChargefy(
  corpoBruto: string,
  headers: Record<string, string | undefined>,
  segredo: string,
): boolean {
  const id = headers["webhook-id"];
  const ts = headers["webhook-timestamp"];
  const assinaturas = headers["webhook-signature"];
  if (!id || !ts || !assinaturas) return false;

  // Janela de 5 minutos para mais ou para menos.
  if (Math.abs(Date.now() / 1000 - Number(ts)) > 300) return false;

  // A chave do HMAC são os bytes do segredo, sem o prefixo e decodificados de base64.
  const chave = Buffer.from(segredo.replace(/^whsec_/, ""), "base64");
  const esperado = createHmac("sha256", chave)
    .update(`${id}.${ts}.${corpoBruto}`)
    .digest();

  // O header pode trazer mais de uma assinatura, separadas por espaço.
  return assinaturas.split(" ").some((parte) => {
    const recebido = Buffer.from(parte.replace(/^v1,/, ""), "base64");
    return recebido.length === esperado.length && timingSafeEqual(recebido, esperado);
  });
}
```

Três diferenças em relação ao handler da Stripe. Cada uma, copiada do handler antigo, produz assinatura inválida:

1. A chave não é o texto `whsec_...`. São os bytes decodificados de base64 depois do prefixo.
2. O texto assinado tem três partes, com o `webhook-id` na frente.
3. A assinatura vem em base64, não em hexadecimal.

Responda `2xx` em até 20 segundos. Grave o evento e processe depois, fora da requisição.

## 9. Handlers em paralelo durante a migração

Durante a migração os dois handlers ficam ativos. Regras para que não se atropelem:

1. Cada handler grava o evento recebido numa tabela com a origem (`stripe` ou `chargefy`) e o `id`. A chave única é o par origem e `id`, porque os dois usam o prefixo `evt_`.
2. Os dois handlers chamam a mesma função de negócio, com um objeto já normalizado. A tradução de nomes, de datas e de status fica na borda.
3. A função de negócio localiza o registro pelo de-para de IDs (`migracao/de-para-ids.csv` ou a tabela equivalente no banco), nunca pelo ID bruto: `cus_`, `sub_`, `pi_`, `ch_`, `re_` e `evt_` existem nas duas plataformas.
4. Um cliente migrado gera eventos nas duas plataformas enquanto a assinatura antiga não termina: a Stripe envia `customer.subscription.deleted` no fim do período e a Chargefy envia `subscription.updated` na renovação. Decida no plano qual origem manda em cada coorte e ignore a outra de forma explícita, com log.
5. O cancelamento da assinatura antiga na Stripe não pode tirar o acesso do cliente migrado. No handler da Stripe, antes de revogar acesso em `customer.subscription.deleted`, consulte o de-para: se a assinatura tem par na Chargefy com status `importado` ou `verificado`, só registre.
6. Não desligue o endpoint da Stripe na virada. Reembolsos, disputas e repasses das vendas antigas continuam gerando eventos lá.
7. Para recuperar entregas perdidas na Chargefy, consulte os eventos em vez de pedir reenvio um a um:

```bash
curl -sS -G "https://api.chargefy.io/v1/events" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -d delivery_success=false \
  -d "created_at[gte]=2026-12-14T15:00:00Z" \
  -d limit=100
```

Assinatura importada como histórico cancelado entra sem disparar webhook. Não espere `subscription.canceled` para essas linhas.

## 10. Pendências deste arquivo

- **P-04**: mandatos de Pix Automático (`mandate.updated`). A doc da API da Chargefy diz que Pix não tem cobrança automática.
- **P-14**: `A confirmar`. A Chargefy atualiza cartões salvos pela bandeira, como a Stripe avisa em `payment_method.automatically_updated`? Se sim, por qual evento?
- **P-19**: `A confirmar`. A Stripe desativa sozinha um endpoint que falha por muito tempo? A página `https://docs.stripe.com/webhooks` lida em 2026-12-14 não informa prazo.
