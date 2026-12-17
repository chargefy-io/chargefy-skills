# Mapeamento de webhooks: Mercado Pago para Chargefy

## Para que serve

Mostrar como as notificações do Mercado Pago (Webhooks e IPN) viram eventos da Chargefy: o que muda no corpo, na assinatura, nas novas tentativas e em cada tópico.

## Quando ler

Na Fase 2 (mapeamento), para listar os eventos que o projeto trata. Na Fase 6 (webhooks em paralelo), para reescrever o handler e cadastrar o endpoint.

## Resumo

- O Mercado Pago envia, no tópico `payment`, só o ID do recurso. O código consulta a API para saber o que mudou. A Chargefy envia o objeto completo dentro do evento.
- No Mercado Pago um tópico cobre vários acontecimentos e o significado vem do `status` lido depois. Na Chargefy cada acontecimento tem um evento próprio, como `payment.intent.succeeded`.
- A assinatura muda de formato: `x-signature` com `ts` e `v1` em hexadecimal na origem; `webhook-signature` em base64 no padrão Standard Webhooks na Chargefy, calculada sobre o corpo bruto.
- A Chargefy entrega pelo menos uma vez e sem ordem garantida. Deduplique por `event.id`.
- Não existe URL de notificação por pagamento na Chargefy. O endpoint é cadastrado uma vez por ambiente, com a lista exata de eventos.

## Sumário

1. Comparação lado a lado
2. Corpo da notificação nos dois lados
3. Assinatura nos dois lados
4. Eventos da origem: lista completa
5. Tópico `payment`: do status lido ao evento
6. Tópicos de assinatura: do status lido ao evento
7. Eventos da Chargefy sem origem no Mercado Pago
8. Como reescrever o handler
9. Operação em paralelo
10. Pendências deste arquivo

Legenda da coluna Fonte. As URLs do Mercado Pago partem de `https://www.mercadopago.com.br/developers/pt`. Todas foram lidas em 2026-12-14.

| Código | Fonte |
| --- | --- |
| MP-WH | `/docs/checkout-api-payments/additional-content/your-integrations/notifications/webhooks` |
| MP-INF | `/docs/checkout-api-payments/additional-content/your-integrations/notifications/additional-info` |
| MP-IPN | `/docs/checkout-api-payments/additional-content/your-integrations/notifications/ipn` |
| MP-ORN | `/docs/checkout-api-orders/notifications` |
| MP-OPT | `/docs/checkout-api-orders/optional-notifications` |
| MP-ASN | `/docs/subscriptions/subscription-notifications` |
| CF-ENT | `https://docs.chargefy.io/integrate/webhooks/delivery` |
| CF-EVT | `https://docs.chargefy.io/api-reference/events/types` |
| CF-OAS | Contrato OpenAPI `https://docs.chargefy.io/openapi.json`, versão `527a572d8571d190` (72 eventos) |

## 1. Comparação lado a lado

| Item | Mercado Pago | Chargefy |
| --- | --- | --- |
| Formato do corpo | JSON com `id`, `live_mode`, `type`, `date_created`, `user_id`, `api_version`, `action` e `data.id`. No tópico `payment` vem só o ID do recurso. No tópico `orders` vêm também `data.status`, `data.status_detail` e `data.transactions.payments`. | JSON com `id`, `object: "event"`, `type`, `organization`, `created_at`, `livemode` e `data`. O objeto completo vem em `data.object`; o que mudou vem em `data.previous_attributes`. |
| Headers de assinatura | `x-signature` (formato `ts=<valor>,v1=<hash>`) e `x-request-id` | `webhook-id`, `webhook-timestamp` (segundos) e `webhook-signature` (formato `v1,<base64>`; aceita mais de uma assinatura separada por espaço) |
| Algoritmo | HMAC-SHA256 em hexadecimal, com a assinatura secreta da aplicação | HMAC-SHA256 em base64. A chave são os bytes decodificados do base64 que vem depois de `whsec_` |
| Texto assinado | `id:<data.id>;request-id:<x-request-id>;ts:<ts>;` | `<webhook-id>.<webhook-timestamp>.<corpo bruto>` |
| O corpo entra na assinatura | Não | Sim. Reserializar o JSON invalida a assinatura |
| Tolerância de tempo | Não documentada | 5 minutos para mais ou para menos |
| Prazo de resposta | 22 segundos | 20 segundos por tentativa |
| Resposta de sucesso | `200` ou `201` | Qualquer `2xx`. `3xx`, `4xx`, `5xx` e timeout contam como falha |
| Novas tentativas | A cada 15 minutos. Depois da terceira tentativa o intervalo aumenta. O total de tentativas não é documentado. | Produção: 9 tentativas em cerca de 3 dias, com esperas de 1 min, 5 min, 30 min, 2 h, 6 h, 12 h, 24 h e 24 h. Teste: 4 tentativas em cerca de 7 horas, com esperas de 5 min, 1 h e 6 h. Cada espera oscila até 10%. |
| Ordem | Não documentada | Não garantida entre eventos diferentes |
| Entrega repetida | A mesma notificação pode chegar mais de uma vez | Pelo menos uma vez |
| Deduplicação | `id` da notificação | `event.id`, igual ao header `webhook-id` |
| Cadastro do endpoint | Painel Suas integrações, com uma URL de teste e uma de produção por aplicação. No tópico `payment`, também `notification_url` por pagamento ou por preferência. | `POST /v1/webhook-endpoints` com `url` e `events`, ou Dashboard em Developers → Webhooks. Um endpoint e um segredo por ambiente. A URL precisa ser `https` e pública, inclusive em teste. |
| Seleção do que receber | Por tópico | Lista de eventos exatos. Não aceita curinga. |
| Reenvio manual | Painel de notificações da aplicação | Reentrega manual no Dashboard, enquanto o payload existir |
| Verificação pronta | `WebhookSignatureValidator` nos SDKs oficiais | Bibliotecas do padrão Standard Webhooks (a documentação usa `svix`) |
| Notificação sem assinatura | Notificações de QR Code não são verificáveis pela assinatura secreta | Toda entrega é assinada |

Fonte: MP-WH, MP-ORN, MP-OPT, CF-ENT.

## 2. Corpo da notificação nos dois lados

Mercado Pago, tópico `payment` (o código ainda consulta `GET https://api.mercadopago.com/v1/payments/87654321098` para saber o status):

```json
{
  "id": 12345678901,
  "live_mode": true,
  "type": "payment",
  "date_created": "2026-12-14T10:04:58.396-04:00",
  "user_id": 470183340,
  "api_version": "v1",
  "action": "payment.updated",
  "data": { "id": "87654321098" }
}
```

Chargefy, evento `payment.intent.succeeded` (o objeto já vem no corpo; `amount` em centavos):

```json
{
  "id": "evt_K2mR5xT8nQ4vB7Wp",
  "object": "event",
  "type": "payment.intent.succeeded",
  "organization": "org_B4nW7kT2xQ9mR5Vc",
  "created_at": "2026-12-14T14:04:58Z",
  "livemode": true,
  "data": {
    "object": {
      "id": "pi_D5wK8mR2xT7nQ4Vb",
      "object": "payment_intent",
      "amount": 14990,
      "currency": "brl",
      "status": "succeeded",
      "metadata": { "external_reference": "pedido-10482" }
    },
    "previous_attributes": { "status": "processing" }
  }
}
```

O exemplo da Chargefy mostra só os campos usados aqui. O objeto real traz todos os campos do `payment_intent`.

## 3. Assinatura nos dois lados

Mercado Pago:

1. Leia `x-signature` e separe por vírgula: `ts=<valor>` e `v1=<hash>`.
2. Leia `x-request-id` e o parâmetro `data.id` da URL. Se `data.id` tiver letras maiúsculas, converta para minúsculas.
3. Monte o texto `id:<data.id>;request-id:<x-request-id>;ts:<ts>;`. Se um dos valores não veio, retire o trecho dele.
4. Calcule o HMAC-SHA256 em hexadecimal com a assinatura secreta e compare com `v1`.

A página do Mercado Pago descreve `ts` como timestamp em milissegundos; o exemplo da mesma página traz 10 dígitos (`ts=1704908010`). Não use `ts` para calcular tolerância de tempo sem conferir o valor recebido.

Chargefy:

1. Receba o corpo bruto, antes de qualquer parser de JSON.
2. Leia `webhook-id`, `webhook-timestamp` e `webhook-signature`.
3. Recuse se `webhook-timestamp` estiver a mais de 5 minutos do relógio do servidor.
4. Monte o texto `<webhook-id>.<webhook-timestamp>.<corpo bruto>`.
5. Decodifique o base64 que vem depois de `whsec_` no segredo. O resultado é a chave.
6. Calcule o HMAC-SHA256, codifique em base64 e compare, em tempo constante, com cada assinatura `v1,<base64>` do header.

O segredo vem da variável `CHARGEFY_WEBHOOK_SECRET`. Teste e produção têm segredos diferentes.

## 4. Eventos da origem: lista completa

Todos os tópicos de Webhooks e de IPN documentados pelo Mercado Pago, um por linha. Quando o tópico cobre vários acontecimentos, a coluna da Chargefy traz o evento principal e as seções 5 e 6 detalham por status.

| Tópico ou ação na origem | Quando dispara | Evento na Chargefy | Observação ou alternativa | Fonte |
| --- | --- | --- | --- | --- |
| Webhook `payment`, ação `payment.created` | Pagamento criado | `payment.intent.created` | O status do pagamento define o tratamento: ver seção 5. | MP-WH; CF-EVT |
| Webhook `payment`, ação `payment.updated` | Pagamento mudou de status | `payment.intent.updated` | Use o evento específico do desfecho: ver seção 5. | MP-WH; CF-EVT |
| Webhook `orders`, ação `order.processed` | Todas as transações da order foram processadas | `payment.intent.succeeded` | O corpo da origem já traz `data.status`. | MP-ORN; CF-EVT |
| Webhook `orders`, ação `order.charged_back` | A order recebeu um chargeback | `charge.dispute.created` | O desfecho chega em `charge.dispute.closed`. | MP-OPT; CF-EVT |
| Webhook `orders`, demais ações `order.*` | Criação e atualização de orders | `payment.intent.updated` | A lista de ações não está na documentação lida: pendência P-16. Trate pelo `data.status` recebido, com a tabela de status de order. | MP-ORN; CF-EVT |
| Webhook `subscription_preapproval` | Assinatura autorizada, pausada, reativada ou cancelada, e troca do meio de pagamento | `subscription.updated` | Há um evento por acontecimento: ver seção 6. | MP-ASN; CF-EVT |
| Webhook `subscription_authorized_payment` | Cobrança da assinatura criada, paga, e a cada tentativa pendente ou recusada | `invoice.paid` | Há um evento por acontecimento: ver seção 6. | MP-ASN; CF-EVT |
| Webhook `subscription_preapproval_plan` | Plano atualizado ou desativado | `price.updated` | Mudança no nome do plano chega em `product.updated`. | MP-ASN; CF-EVT |
| Webhook `mp-connect`, ação `application.authorized` | Um vendedor vinculou a conta por OAuth | `organization.updated` | Na Chargefy a plataforma cria a organização (`organization.created`) e acompanha a ativação por `organization.updated`. Não há vínculo por OAuth. | MP-OPT; CF-EVT |
| Webhook `mp-connect`, ação `application.deauthorized` | Um vendedor desvinculou a conta | sem equivalente | A organização filha não revoga um token. A plataforma desabilita a organização com `POST /v1/organizations/{id}/disable` e recebe `organization.updated`. | MP-OPT; CF-OAS |
| Webhook `wallet_connect` | Transação de Wallet Connect | sem equivalente | A Chargefy não tem carteira digital. Ofereça cartão, Pix ou boleto. | MP-WH; CF-OAS |
| Webhook `stop_delivery_op_wh`, ação `Created` | Alerta de fraude depois do processamento do pedido | sem equivalente | Não há evento de alerta de fraude. A contestação formal chega em `charge.dispute.created`. | MP-INF; CF-EVT |
| Webhook `topic_claims_integration_wh` | Reclamação aberta pelo comprador ou mudança de status dela | sem equivalente | Reclamação é um processo do Mercado Pago. Reembolso chega em `charge.refunded`; contestação em `charge.dispute.created`. | MP-OPT; CF-EVT |
| Webhook `topic_card_id_wh`, ação `card.updated` | O Card Updater trocou o `card_id` de um cliente | sem equivalente | Não há troca automática de ID de cartão a acompanhar. Quando o cliente troca o cartão da assinatura pelo portal chega `subscription.updated`, com o cartão anterior em `data.previous_attributes`. | MP-INF; CF-EVT |
| Webhook `topic_merchant_order_wh` | Pedido comercial criado, fechado ou vencido (Checkout Pro) | `checkout.session.completed` | Sessão vencida chega em `checkout.session.expired`. | MP-WH; CF-EVT |
| Webhook `topic_chargebacks_wh`, ação `changed_case_status` | Chargeback aberto, mudança de status e mudança na liberação do dinheiro | `charge.dispute.updated` | Abertura: `charge.dispute.created`. Desfecho: `charge.dispute.closed`. Dinheiro: `charge.dispute.funds.withdrawn` e `charge.dispute.funds.reinstated`. | MP-INF; CF-EVT |
| Webhook `point_integration_wh` | Tentativa de pagamento em maquininha Point | sem equivalente | Pagamento presencial está fora do escopo da Chargefy. Mantenha no Mercado Pago ou em outro provedor. | MP-INF; CF-OAS |
| IPN `topic=payment` | Pagamento criado ou atualizado | `payment.intent.updated` | Mesmo tratamento do Webhook `payment`. | MP-IPN; CF-EVT |
| IPN `topic=chargebacks` | Chargeback | `charge.dispute.created` | Mesmo tratamento do Webhook de chargebacks. | MP-IPN; CF-EVT |
| IPN `topic=merchant_order` | Pedido comercial | `checkout.session.completed` | Mesmo tratamento do Webhook de pedido comercial. | MP-IPN; CF-EVT |
| IPN `topic=point_integration_ipn` | Tentativa de pagamento em maquininha Point | sem equivalente | Fora do escopo da Chargefy. | MP-IPN; CF-OAS |
| IPN `topic=delivery_cancellation` | Alerta de fraude | sem equivalente | Mesmo tratamento do Webhook de alerta de fraude. | MP-IPN; CF-EVT |

Fatos da origem que mudam o inventário:

- Link de pagamento e plano de assinatura criados no painel do Mercado Pago não geram webhook para a aplicação do vendedor.
- O IPN é documentado como legado, com descontinuação anunciada. Código que lê `?topic=...&id=...` na URL é IPN.
- O alerta de fraude (`stop_delivery_op_wh`) não tem nova tentativa: se o endpoint não responder `200` ou `201`, a notificação é perdida.

## 5. Tópico `payment`: do status lido ao evento

No Mercado Pago o handler consulta `GET https://api.mercadopago.com/v1/payments/{id}` e decide pelo `status`. Na Chargefy o `type` do evento já diz o que aconteceu.

| `status` lido na origem | Evento na Chargefy | O que o handler novo faz |
| --- | --- | --- |
| `pending` | `payment.intent.updated` | Nada a liberar. O objeto traz `status` igual a `requires_action` e o código Pix ou o boleto em `next_action`. |
| `in_process` | `payment.intent.updated` | Nada a liberar. `status` igual a `processing`. |
| `authorized` | `payment.intent.updated` | `status` igual a `requires_capture`. Capture ou cancele. |
| `approved` | `payment.intent.succeeded` | Libere o pedido. Em Checkout Session, trate `checkout.session.completed` conferindo `payment_status`. |
| `rejected` | `charge.failed` | Mostre o motivo de `payment_error.category` e peça outro meio. O pagamento volta a `requires_payment_method` e aceita nova confirmação; a mesma recusa também chega em `payment.intent.updated`, com `last_payment_error` preenchido. |
| `cancelled` com `status_detail` igual a `by_collector`, `by_payer` ou `by_admin` | `payment.intent.canceled` | Encerre o pedido. |
| `cancelled` com `status_detail` igual a `expired` | `payment.intent.updated` | O Pix vencido não cancela o pagamento: `status` volta a `requires_payment_method` e `next_action` fica `null`. Gere outro código com `POST /v1/payment-intents/{id}/regenerate_pix` ou cancele o pagamento pelo seu prazo comercial. Em checkout hospedado chega `checkout.session.async.payment.failed`. |
| `refunded` | `charge.refunded` | Registre o reembolso. O detalhe de cada reembolso chega em `refund.created` e `refund.updated`. |
| `in_mediation` | `charge.dispute.created` | Abra o caso interno e monte a defesa. |
| `charged_back` | `charge.dispute.closed` | Registre o desfecho lendo `status` do objeto (`won` ou `lost`). |

## 6. Tópicos de assinatura: do status lido ao evento

| Tópico e `status` lido na origem | Evento na Chargefy | O que o handler novo faz |
| --- | --- | --- |
| `subscription_preapproval`, assinatura nova `authorized` | `subscription.created` | Libere o acesso quando `status` for `active` ou `trialing`. |
| `subscription_preapproval`, `paused` | `subscription.paused` | Suspenda o acesso conforme a regra do produto. |
| `subscription_preapproval`, de `paused` para `authorized` | `subscription.resumed` | Reative o acesso. |
| `subscription_preapproval`, `cancelled` | `subscription.canceled` | Retire o acesso. |
| `subscription_preapproval`, troca do meio de pagamento | `subscription.updated` | Leia o que mudou em `data.previous_attributes`. |
| `subscription_authorized_payment`, `scheduled` | `invoice.created` | Nada a liberar. |
| `subscription_authorized_payment`, `processed` | `invoice.paid` | Renove o acesso do ciclo. |
| `subscription_authorized_payment`, `recycling` | `invoice.payment.failed` | Avise o cliente. A assinatura passa a `past_due` e chega `subscription.updated`. |
| `subscription_authorized_payment`, `cancelled` | `invoice.voided` | Nada a liberar. |
| `subscription_preapproval_plan`, plano atualizado ou desativado | `price.updated` | Atualize o catálogo interno. |

## 7. Eventos da Chargefy sem origem no Mercado Pago

Assine estes eventos se o projeto usa o recurso. Eles não tinham notificação correspondente na origem.

| Evento na Chargefy | Para que serve na migração |
| --- | --- |
| `subscription.trial.will.end` | Avisar o cliente antes do fim do teste grátis. |
| `invoice.finalized` | Saber que a fatura do ciclo foi emitida. Em assinatura importada sem cartão, é a hora de enviar o link de pagamento. |
| `setup.intent.succeeded` | Confirmar o cartão salvo pelo fluxo de Setup Intent. Chega também quando a assinatura aguardava um cadastro de cartão e o cliente cadastrou pelo portal. |
| `payment.method.attached` | Saber que um cartão foi vinculado a um cliente pela API. Cartão salvo pelo portal do cliente não envia este evento nem `payment.method.created`: para o recadastro pelo portal, acompanhe `subscription.updated`. |
| `setup.intent.failed` | Tratar a falha ao salvar o cartão. |
| `checkout.session.async.payment.succeeded` | Liberar pedido pago por Pix ou boleto depois do retorno do checkout. |
| `checkout.session.async.payment.failed` | Encerrar pedido cujo Pix ou boleto venceu. |
| `checkout.session.expired` | Encerrar carrinho abandonado. |
| `payout.paid` | Conciliar o depósito na conta bancária. |
| `payout.failed` | Tratar depósito que falhou. |
| `transaction.paid` | Conciliar o valor líquido de cada venda. |
| `organization.updated` | Em plataforma, acompanhar o `activation_status` de cada organização filha. |

## 8. Como reescrever o handler

1. Crie uma rota nova para a Chargefy. Não reaproveite a rota do Mercado Pago: as duas ficam ativas ao mesmo tempo durante a virada.
2. Leia o corpo bruto e valide a assinatura como na seção 3, antes de qualquer outra coisa. Assinatura inválida responde `400` e não processa.
3. Grave `event.id` em uma tabela com chave única. Se o ID já existe, responda `200` e pare: é entrega repetida.
4. Responda `2xx` em até 20 segundos. Trabalho demorado vai para uma fila.
5. Decida pelo `type` do evento. Remova a consulta `GET` que o handler antigo fazia: o objeto já está em `data.object`.
6. Não dependa da ordem de chegada. Antes de gravar um status, compare com o estado atual do objeto no seu banco, ou consulte o objeto na API.
7. Converta valores: os campos `amount` e `unit_amount` chegam em centavos.
8. Em plataforma, cadastre o endpoint com `events_from: "platform"` e leia `organization` no nível superior do evento para saber de qual organização filha ele veio.

Cadastro do endpoint em sandbox:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/webhook-endpoints" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-webhook_endpoint-sandbox" \
  -d '{
    "url": "https://api.loja-exemplo.example.com/webhooks/chargefy",
    "name": "Migracao Mercado Pago",
    "events": [
      "payment.intent.succeeded",
      "payment.intent.canceled",
      "charge.failed",
      "charge.refunded",
      "charge.dispute.created",
      "charge.dispute.closed",
      "invoice.paid",
      "invoice.payment.failed",
      "subscription.updated",
      "subscription.canceled"
    ]
  }'
```

A resposta traz `secret` (`whsec_...`). Guarde no cofre de segredos do projeto e exponha como `CHARGEFY_WEBHOOK_SECRET`. Não imprima nem versione o valor.

## 9. Operação em paralelo

- Mantenha o endpoint do Mercado Pago ativo enquanto houver venda, reembolso ou contestação possível na origem. O prazo fica em `references/plano-de-virada.md`, seção 12.
- Cada pedido e cada assinatura pertencem a um provedor por vez. Guarde no banco qual provedor é o dono do registro e faça cada handler ignorar registros do outro.
- Antes de cada coorte, confira no relatório de verificação: 0 evento da Chargefy sem tratamento e 0 falha de assinatura no período observado.
- Depois da última coorte, o endpoint do Mercado Pago só é removido com confirmação do usuário.

## Pendências deste arquivo

- P-16: lista de valores de `action` do tópico `orders` (além de `order.processed` e `order.charged_back`) e dos tópicos de assinatura.
- P-19: total de tentativas e intervalos do webhook do Mercado Pago depois da terceira tentativa, e tolerância de tempo do `ts`.
