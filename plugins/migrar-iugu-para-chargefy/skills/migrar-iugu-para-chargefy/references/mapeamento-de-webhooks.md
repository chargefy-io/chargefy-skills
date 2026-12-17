# Mapeamento de webhooks: gatilhos da Iugu para eventos da Chargefy

**Para que serve:** dizer o que cada gatilho da Iugu vira na Chargefy, o que muda no transporte e como manter os dois receptores no ar sem perder nem duplicar efeito.

**Quando ler:** na fase 2 (mapeamento) para preencher o de-para de eventos, e na fase 6 (webhooks em paralelo) para escrever o receptor novo.

**Resumo:**

- A Iugu envia formulário (`application/x-www-form-urlencoded`) sem assinatura. A Chargefy envia JSON assinado com HMAC-SHA-256 no padrão Standard Webhooks.
- A Iugu documenta 48 nomes de gatilho, mais o valor especial `all`. Com os 10 status de `invoice.status_changed`, a tabela da seção 5 tem 59 linhas.
- 28 linhas não têm evento equivalente na Chargefy. Cada uma traz a alternativa. As outras 31 apontam para um evento do contrato.
- A Iugu tenta de novo por cerca de 30 minutos. A Chargefy tenta por cerca de 3 dias em produção. O plano de reconciliação muda.
- Crie um receptor novo para a Chargefy. Não adapte o da Iugu para os dois formatos.
- Decida acesso e saldo pelo estado do objeto, nunca pelo nome do evento nem pela ordem de chegada.

## Sumário

1. Como ler as tabelas
2. Comparação lado a lado
3. Dois receptores, uma regra de negócio
4. Receptor da Iugu e receptor da Chargefy
5. De-para de eventos
6. Eventos da Chargefy sem gatilho equivalente
7. Conjunto mínimo de eventos por perfil
8. Período em paralelo
9. Teste antes de virar
10. Pendências deste arquivo

## 1. Como ler as tabelas

Na coluna `Fonte`, `I:` é um caminho em `https://dev.iugu.com/` e `C:` é um caminho em `https://docs.chargefy.io/` ou uma operação do contrato `https://docs.chargefy.io/openapi.json`. O catálogo de eventos da Chargefy tem 72 tipos e fica em `https://docs.chargefy.io/api-reference/events/types`.

## 2. Comparação lado a lado

| Tema | Iugu (gatilhos) | Chargefy (webhooks) | Fonte |
| --- | --- | --- | --- |
| Formato do corpo | `application/x-www-form-urlencoded`, com `event` e campos `data[...]` | `application/json` | I: docs/gatilhos. C: integrate/webhooks/delivery |
| Conteúdo | Poucos campos por evento. O recurso vem em `data[id]`. | Envelope com `id`, `object: "event"`, `type`, `organization`, `created_at`, `livemode` e `data.object` com o objeto inteiro. Em mudanças, `data.previous_attributes`. | I: docs/gatilhos-fatura. C: integrate/webhooks/events |
| Cabeçalhos de autenticação | Um valor fixo, cadastrado no campo `authorization` do gatilho. O formato exato do cabeçalho recebido não está publicado (P-16). | `webhook-id`, `webhook-timestamp` (segundos Unix) e `webhook-signature` (`v1,<base64>`) | I: reference/criar-gatilho. C: integrate/webhooks/delivery |
| Algoritmo de assinatura | Não há assinatura | HMAC-SHA-256 sobre `webhook-id` + `.` + `webhook-timestamp` + `.` + corpo cru. A chave é a parte depois de `whsec_`, decodificada de base64. | I: reference/criar-gatilho. C: integrate/webhooks/delivery |
| Tolerância de tempo | Não se aplica | 5 minutos para mais ou para menos | C: integrate/webhooks/delivery |
| Tempo de resposta | Há tempo limite, sem valor publicado | 20 segundos por tentativa | I: docs/gatilhos. C: integrate/webhooks/delivery |
| Critério de sucesso | Resposta de sucesso da URL | Status de `200` a `299`. `3xx`, `4xx`, `5xx` e tempo esgotado contam como falha. | I: docs/gatilhos. C: integrate/webhooks/delivery |
| Novas tentativas | Até 40, em cerca de 30 minutos: da 1ª à 5ª a cada 2 segundos, da 6ª à 25ª a cada 10 segundos, da 26ª à 40ª a cada 2 minutos | Produção: 9 no total, em cerca de 3 dias (esperas de 5 segundos, 1 minuto, 5 minutos, 30 minutos, 2 horas, 6 horas, 12 horas, 24 horas e 24 horas, com variação de 10%). Teste: 4 no total, em cerca de 7 horas. | I: docs/gatilhos. C: integrate/webhooks/delivery |
| Depois das tentativas | O gatilho fica nos registros de envio | Falha permanente, visível no Dashboard, com reenvio manual. Depois de 68 horas de falhas seguidas, o endpoint é desligado. | I: docs/gatilhos. C: integrate/webhooks/delivery |
| Ordem | Sem garantia publicada | Não garantida entre eventos diferentes | C: integrate/webhooks/delivery |
| Entrega | Sem garantia publicada | Ao menos uma vez: o mesmo evento chega mais de uma vez | C: integrate/webhooks/delivery |
| Chave de deduplicação | Não há ID de evento no corpo. Use `event` + `data[id]` + `data[status]`. | `id` do evento (`evt_*`), igual ao cabeçalho `webhook-id` | I: docs/gatilhos-fatura. C: integrate/webhooks/delivery |
| Cadastro do endpoint | `POST /v1/web_hooks` (`event`, `url`, `authorization`). Aceita `event: "all"`. Limite de 30 gatilhos por conta. | `POST /v1/webhook-endpoints` (`url`, `events`, `events_from`, `name`). Nomes exatos, sem curinga. A URL precisa ser `https` e pública. | I: reference/criar-gatilho. C: POST /v1/webhook-endpoints |
| Segredo | O valor de `authorization`, escolhido pelo cliente | `whsec_` + base64 de 32 bytes, devolvido na resposta da criação. Um por endpoint e por ambiente. | I: reference/criar-gatilho. C: POST /v1/webhook-endpoints |
| Destino por cobrança | `notification_url` na fatura | sem equivalente. Tudo sai pelos endpoints da organização. | I: reference/criar-fatura. C: POST /v1/webhook-endpoints |
| Reenvio | `GET /v1/web_hooks/resend` por período e `GET /v1/web_hook_logs/{id}/retry` por registro | `GET /v1/events?delivery_success=false` lista o que falhou. Reenvio manual pelo Dashboard. | I: reference/reenviar-gatilho-por-período. C: GET /v1/events |
| IP de origem | `98.82.243.132` (até 04/08/2025 era `54.207.210.151`) | Lista de IPs não publicada (P-17) | I: docs/gatilhos. C: integrate/webhooks/delivery |
| Ambiente | Gatilho do token de teste ou do token de produção | O endpoint nasce no ambiente da chave que o criou e só recebe eventos dele | I: reference/criar-gatilho. C: POST /v1/webhook-endpoints |
| Conta filha | Gatilhos cadastrados em cada subconta, com o token dela | `events_from: "platform"` recebe os eventos das organizações conectadas. Imutável depois de criado. | I: reference/criar-gatilho. C: POST /v1/webhook-endpoints |

## 3. Dois receptores, uma regra de negócio

Crie uma rota nova para a Chargefy e mantenha a da Iugu. As duas traduzem para eventos internos e chamam a mesma função de negócio.

```text
POST /webhooks/iugu      -> lê formulário -> eventoInterno -> aplicar()
POST /webhooks/chargefy  -> verifica assinatura, lê JSON -> eventoInterno -> aplicar()
```

Regras da camada comum:

1. Cada registro interno (cliente, assinatura, cobrança) guarda qual provedor é o dono dele hoje.
2. `aplicar()` é idempotente: receber o mesmo evento duas vezes não muda o resultado.
3. Um evento do provedor que não é o dono do registro não altera acesso. Ele é registrado e sinalizado. A exceção é o pagamento tardio de fatura antiga da Iugu, que precisa ser reconhecido como receita.
4. Decida o acesso pelo estado do objeto (status da assinatura ou da fatura). Antes de aplicar uma transição final, consulte o recurso pelo ID.
5. Grave o evento em armazenamento durável antes de responder `2xx`.

## 4. Receptor da Iugu e receptor da Chargefy

### 4.1 Iugu

O corpo é um formulário. Leia como formulário, não como JSON.

```ts
export async function receberIugu(req: Request): Promise<Response> {
  const esperado = process.env.IUGU_WEBHOOK_AUTH;
  const recebido = req.headers.get("authorization");
  if (!esperado || recebido !== esperado) {
    return new Response("unauthorized", { status: 401 });
  }

  const form = new URLSearchParams(await req.text());
  // Em invoice.split_installment_released o nome vem em data[event].
  const evento = form.get("event") ?? form.get("data[event]");
  const id = form.get("data[id]");
  if (!evento || !id) return new Response("bad request", { status: 400 });

  // O corpo traz poucos campos e não é assinado.
  // Busque o objeto na API da Iugu antes de mudar acesso ou saldo.
  await enfileirar({ origem: "iugu", evento, id, status: form.get("data[status]") });
  return new Response("ok");
}
```

- `IUGU_WEBHOOK_AUTH` guarda o valor completo do cabeçalho, do jeito que a Iugu envia. Ajuste depois de ver uma requisição real de teste (P-16).
- Sem ID de evento, a chave de deduplicação é `event` + `data[id]` + `data[status]`.
- Reforços: liberar só o IP de origem publicado e usar uma URL difícil de adivinhar. Nenhum dos dois substitui a consulta ao objeto.

### 4.2 Chargefy

Verifique a assinatura sobre o corpo cru, antes de qualquer `JSON.parse`. Um framework que interpreta e reescreve o corpo quebra a verificação.

```ts
import { createHmac, timingSafeEqual } from "node:crypto";

const TOLERANCIA_SEGUNDOS = 300;

export function assinaturaValida(corpo: string, headers: Headers, segredo: string): boolean {
  const id = headers.get("webhook-id");
  const timestamp = headers.get("webhook-timestamp");
  const assinaturas = headers.get("webhook-signature");
  if (!id || !timestamp || !assinaturas) return false;

  const idade = Math.abs(Date.now() / 1000 - Number(timestamp));
  if (!Number.isFinite(idade) || idade > TOLERANCIA_SEGUNDOS) return false;

  // A chave é o que vem depois de "whsec_", decodificado de base64.
  const chave = Buffer.from(segredo.replace(/^whsec_/, ""), "base64");
  const esperado = createHmac("sha256", chave).update(`${id}.${timestamp}.${corpo}`).digest();

  // O cabeçalho pode trazer mais de uma assinatura, separadas por espaço.
  return assinaturas.split(" ").some((parte) => {
    const [versao, valor] = parte.split(",");
    if (versao !== "v1" || !valor) return false;
    const recebido = Buffer.from(valor, "base64");
    return recebido.length === esperado.length && timingSafeEqual(recebido, esperado);
  });
}

export async function receberChargefy(req: Request): Promise<Response> {
  const corpo = await req.text();
  const segredo = process.env.CHARGEFY_WEBHOOK_SECRET;
  if (!segredo || !assinaturaValida(corpo, req.headers, segredo)) {
    return new Response("invalid signature", { status: 400 });
  }

  const evento = JSON.parse(corpo);
  if (await jaProcessado(evento.id)) return new Response("ok");

  await enfileirar({ origem: "chargefy", evento: evento.type, objeto: evento.data.object });
  await marcarProcessado(evento.id);
  return new Response("ok");
}
```

- O segredo (`whsec_...`) vem na resposta de `POST /v1/webhook-endpoints`. Guarde em `CHARGEFY_WEBHOOK_SECRET`, ou no nome que o projeto já usa.
- Os exemplos da documentação da Chargefy usam o pacote `svix`. O código acima faz a mesma conta sem dependência.
- Responda em até 20 segundos. Faça o trabalho pesado em fila.
- O campo `livemode` do envelope diz se o evento é de produção. Recuse evento de teste no receptor de produção.

## 5. De-para de eventos

Uma linha por gatilho documentado. `invoice.status_changed` aparece uma vez por status. A coluna da Chargefy traz o evento principal. Eventos complementares e alternativas ficam na coluna `O que fazer`.

### 5.1 Fatura e pagamento

| Gatilho da Iugu | Quando dispara | Evento da Chargefy | O que fazer | Fonte |
| --- | --- | --- | --- | --- |
| `invoice.created` | Fatura criada | `invoice.created` | Com fatura finalizada, chega também `invoice.finalized`, que já traz `hosted_invoice_url`. Em venda avulsa por payment intent, use `payment.intent.created`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.status_changed` com `paid` | Pix feito, boleto compensado ou cartão capturado | `invoice.paid` | Venda avulsa: `payment.intent.succeeded`. Checkout hospedado: `checkout.session.completed` e, para Pix e boleto, `checkout.session.async.payment.succeeded`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.status_changed` com `externally_paid` | Fatura marcada como paga por fora | `invoice.paid` | O objeto vem com `paid_out_of_band: true`. | I: docs/gatilhos-fatura. C: POST /v1/invoices/{id}/pay |
| `invoice.status_changed` com `canceled` | Fatura cancelada | `invoice.voided` | Venda avulsa: `payment.intent.canceled`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.status_changed` com `expired` | Fatura passou do limite depois do vencimento | sem equivalente | Assinatura: acompanhe `subscription.updated` com `status: "past_due"`. Fatura avulsa: rotina diária com `GET /v1/invoices?status=open` comparando `due_date`. Checkout: `checkout.session.expired`. | I: docs/gatilhos-fatura. C: GET /v1/invoices |
| `invoice.status_changed` com `partially_paid` | Só parte do boleto foi paga | sem equivalente | O contrato não tem pagamento parcial de fatura. Remova esse ramo do código novo. | I: docs/gatilhos-fatura. C: POST /v1/invoices |
| `invoice.status_changed` com `refunded` | Valor devolvido ao pagador | `charge.refunded` | Chegam também `refund.created` e `refund.updated`. A fatura segue `paid`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.status_changed` com `partially_refunded` | Parte do valor devolvida | `charge.refunded` | O valor desta devolução está em `refund.amount` (na Iugu, `data[current_refunded_cents]`). | I: docs/gatilhos-fatura. C: POST /v1/refunds |
| `invoice.status_changed` com `authorized` | Cartão autorizado, aguardando captura | `payment.intent.updated` | Só com `capture_method: "manual"`. O objeto vem com `status: "requires_capture"`. | I: docs/gatilhos-fatura. C: POST /v1/payment-intents |
| `invoice.status_changed` com `in_protest` | Compra não reconhecida | `charge.dispute.created` | Mudanças seguintes chegam em `charge.dispute.updated`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.status_changed` com `chargeback` | Contestação perdida | `charge.dispute.closed` | Leia `status: "lost"`. O débito chega em `charge.dispute.funds.withdrawn`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.refund` | Status da fatura mudou para `refunded` | `charge.refunded` | Mesmo tratamento da linha de `refunded`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.partially_refunded` | Listado em `GET /v1/web_hooks/supported_events`, sem página de campos | `charge.refunded` | Mesmo tratamento da linha de `partially_refunded` (P-15). | I: reference/listar-eventos-disponíveis. C: api-reference/events/types |
| `invoice.refund_reverted` | Listado em `GET /v1/web_hooks/supported_events`, sem página de campos | sem equivalente | Acompanhe `refund.failed` e `refund.updated`. Confirme com a Iugu o significado antes de mapear (P-15). | I: reference/listar-eventos-disponíveis. C: api-reference/events/types |
| `invoice.rejected` | Listado em `GET /v1/web_hooks/supported_events`, sem página de campos | sem equivalente | Acompanhe `charge.failed`. Confirme com a Iugu o significado antes de mapear (P-15). | I: reference/listar-eventos-disponíveis. C: api-reference/events/types |
| `invoice.payment_failed` | Falha no pagamento de uma fatura | `invoice.payment.failed` | Venda avulsa: `charge.failed`. Não cancele o acesso na primeira falha: a assinatura entra em `past_due` e há novas tentativas. | I: docs/gatilhos-fatura. C: api-reference/webhooks/invoice.payment.failed |
| `invoice.due` | A data de vencimento chegou | sem equivalente | A Chargefy envia os lembretes da fatura. Aviso próprio: agende a partir de `due_date` no sistema do cliente. | I: docs/gatilhos-fatura. C: POST /v1/invoices |
| `invoice.dunning_action` | Cobrança da régua de cobrança não deu certo | `invoice.payment.failed` | Cada tentativa que falha gera o evento. `attempt_count` e `next_payment_attempt` vêm na fatura. | I: docs/gatilhos-fatura. C: api-reference/webhooks/invoice.payment.failed |
| `invoice.bank_slip_status` | Boleto registrado (`processing`, `registered`, `canceled`, `none`, `error`) | `payment.intent.updated` | O boleto emitido aparece em `next_action.boleto_display_details`, com o pagamento em `requires_action`. | I: docs/gatilhos-fatura. C: payments/boleto |
| `bank_slip_payment.pending_compensation` | Pagamento do boleto identificado, aguardando compensação | sem equivalente | Espere `invoice.paid`. Não libere acesso antes. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `bank_slip_payment.paid` | Pagamento do boleto liquidado | `invoice.paid` | Venda por checkout: `checkout.session.async.payment.succeeded`. | I: docs/gatilhos-fatura. C: api-reference/events/types |
| `invoice.released` | Fatura totalmente paga e valor liberado. Só em produção. | `transaction.paid` | Dispara quando um recebível pendente liquida. `settled_at` não comprova depósito: para o crédito em conta, use `payout.paid`. | I: docs/gatilhos-fatura. C: api-reference/webhooks/transaction.paid |
| `invoice.installment_released` | Parcela da fatura paga. Só em produção. | `transaction.paid` | Na venda parcelada há um lançamento por parcela. | I: docs/gatilhos-fatura. C: api-reference/webhooks/transaction.created |
| `invoice.split_released` | Valor do split liberado | `transaction.paid` | Cada organização recebe os eventos do próprio extrato. O recebedor ouve no endpoint dele. | I: docs/gatilhos-fatura. C: api-reference/webhooks/transaction.paid |
| `invoice.split_installment_released` | Parcela do split liberada. O nome vem em `data[event]`. | `transaction.paid` | Idem. | I: docs/gatilhos-fatura. C: api-reference/webhooks/transaction.paid |
| `invoice.split_status_changed` | Status do split mudou | sem equivalente | Consulte `GET /v1/transactions` filtrando por `payment_intent`. | I: docs/gatilhos-fatura. C: GET /v1/transactions |

### 5.2 Assinatura

| Gatilho da Iugu | Quando dispara | Evento da Chargefy | O que fazer | Fonte |
| --- | --- | --- | --- | --- |
| `subscription.created` | Assinatura criada | `subscription.created` | Nasce `active`, `trialing` ou `incomplete`. Criar a assinatura não prova pagamento. Assinatura importada como histórico (`canceled`) não gera evento. | I: docs/gatilhos-assinatura. C: payments/import-subscriptions |
| `subscription.renewed` | Assinatura renovada | `invoice.paid` | Chega também `subscription.updated` com o novo `current_period_end`. | I: docs/gatilhos-assinatura. C: api-reference/events/types |
| `subscription.suspended` | Assinatura suspensa | `subscription.updated` | Com `pause_collection` preenchido. Se a suspensão foi mapeada como cancelamento: `subscription.canceled`. | I: docs/gatilhos-assinatura. C: POST /v1/subscriptions/{id} |
| `subscription.activated` | Status da assinatura mudou para `active` | `subscription.updated` | Com `pause_collection: null`. Depois de trial sem cartão em `paused`: `subscription.resumed`. | I: docs/gatilhos-assinatura. C: POST /v1/subscriptions/{id}/resume |
| `subscription.expired` | Assinatura expirou: não haverá mais cobrança | `subscription.canceled` | Vale para cancelamento imediato e para `cancel_at` que chegou. | I: docs/gatilhos-assinatura. C: api-reference/webhooks/subscription.canceled |
| `subscription.changed` | Assinatura alterada | `subscription.updated` | `data.previous_attributes` mostra o que mudou. Troca de plano condicionada a pagamento: `subscription.pending.update.applied` e `subscription.pending.update.expired`. | I: docs/gatilhos-assinatura. C: api-reference/events/types |

### 5.3 Forma de pagamento, saque e transferência

| Gatilho da Iugu | Quando dispara | Evento da Chargefy | O que fazer | Fonte |
| --- | --- | --- | --- | --- |
| `customer_payment_method.new` | Forma de pagamento criada para um cliente | `payment.method.attached` | O cadastro do cartão gera também `setup.intent.succeeded`. Falha: `setup.intent.failed`. | I: docs/gatilhos-metodo-pagamento. C: payments/save-card-for-later |
| `withdraw_request.created` | Pedido de saque criado | `payout.created` | Não há pedido de saque: o repasse é criado pela Chargefy. | I: reference/ref-lista-de-gatilhos-saque-mesmo-domicilio-bancario. C: payments/payouts |
| `withdraw_request.status_changed` | Status do saque mudou (`processing`, `rejected`, `accepted`) | `payout.updated` | Crédito confirmado: `payout.paid`. Devolução: `payout.failed`. | I: reference/ref-lista-de-gatilhos-saque-mesmo-domicilio-bancario. C: api-reference/webhooks/payout.paid |
| `transfer.debited` | Transferência entre contas Iugu debitada do remetente | sem equivalente | O contrato não tem transferência entre organizações. Remova o ramo. | I: reference/ref-lista-de-gatilhos-transferencia-entre-contas-iugu. C: openapi.json |
| `transfer.credited` | Transferência entre contas Iugu creditada no destinatário | sem equivalente | Idem. | I: reference/ref-lista-de-gatilhos-transferencia-entre-contas-iugu. C: openapi.json |
| `transfer_request.status_changed` | Listado em `supported_events`, sem página de campos | sem equivalente | Transferência bancária para terceiros não existe no contrato. Mantenha a rotina fora da Chargefy. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `transfer_request.pix_status_changed` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `transfer_request.ted_status_changed` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `transfer_request.rejected` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `transfer_request.done` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `transfer_request.refunded` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `transfer_request.partially_refunded` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `deposit.pix_status_changed` | Listado em `supported_events`, sem página de campos | sem equivalente | Depósito na conta de pagamento não existe no contrato. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `deposit.ted_status_changed` | Idem | sem equivalente | Idem. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `pix_key.status_changed` | Listado em `supported_events`, sem página de campos | sem equivalente | Chave Pix da conta não existe no contrato. | I: reference/listar-eventos-disponíveis. C: openapi.json |
| `payment_request.created` | Pedido de pagamento de boleto pela conta Iugu criado | sem equivalente | Pagamento de contas não existe no contrato. | I: docs/gatilhos-pagamento-boletos. C: openapi.json |
| `payment_request.status_changed` | Status do pedido de pagamento mudou | sem equivalente | Idem. | I: docs/gatilhos-pagamento-boletos. C: openapi.json |

### 5.4 Verificação de conta, antecipação e Pix Automático

| Gatilho da Iugu | Quando dispara | Evento da Chargefy | O que fazer | Fonte |
| --- | --- | --- | --- | --- |
| `referrals.verification` | Verificação de subconta enviada ou concluída | `organization.updated` | Leia `activation_status` e `requirements`. Só plataforma, com `events_from: "platform"`. | I: docs/gatilhos-kyc. C: POST /v1/webhook-endpoints |
| `referrals.bank_verification` | Verificação bancária da subconta | `payout.account.updated` | O primeiro crédito confirmado marca a conta como verificada. | I: docs/gatilhos-kyc. C: api-reference/webhooks/payout.account.updated |
| `referrals.document_status_change` | Status dos documentos da subconta mudou | `organization.review.required` | `data.object.url` leva o responsável ao fluxo de atualização cadastral. | I: docs/gatilhos-kyc. C: api-reference/webhooks/organization.review.required |
| `advancement_request.simulation_status` | Simulação de antecipação finalizada | sem equivalente | O contrato não tem rota nem evento de antecipação (P-06). | I: docs/gatilhos-antecipacao. C: openapi.json |
| `advancement_request.advancement_status` | Antecipação concluída | sem equivalente | Idem. | I: docs/gatilhos-antecipacao. C: openapi.json |
| `automatic_pix.authorization_changed` | Autorização de Pix Automático mudou | sem equivalente | Renovação por Pix vira fatura a pagar. Remova o ramo. | I: docs/cobrar-com-pix-automatico-por-api. C: payments/subscriptions-with-pix |
| `automatic_pix.payment_changed` | Pagamento de Pix Automático mudou | sem equivalente | Idem. | I: docs/cobrar-com-pix-automatico-por-api. C: payments/subscriptions-with-pix |
| `automatic_pix.authorization_cancellation_changed` | Cancelamento de autorização mudou | sem equivalente | Idem. | I: docs/cobrar-com-pix-automatico-por-api. C: payments/subscriptions-with-pix |
| `automatic_pix.payment_cancellation_changed` | Cancelamento de pagamento mudou | sem equivalente | Idem. | I: docs/cobrar-com-pix-automatico-por-api. C: payments/subscriptions-with-pix |
| `all` | Valor especial: inscreve o gatilho em todos os eventos | sem equivalente | A Chargefy não aceita curinga. Liste cada tipo em `events`. Tipo desconhecido devolve `400`. | I: reference/criar-gatilho. C: POST /v1/webhook-endpoints |

## 6. Eventos da Chargefy sem gatilho equivalente

O código novo ganha estes sinais. Decida com o usuário quais usar.

| Evento da Chargefy | Para que serve |
| --- | --- |
| `subscription.trial.will.end` | Aviso antes do fim do trial. Por padrão, 3 dias antes. |
| `invoice.finalized` | A fatura já tem `hosted_invoice_url`. Bom momento para enviar o link por canal próprio. |
| `charge.dispute.funds.reinstated` | Disputa ganha: o valor voltou. |
| `setup.intent.failed` | O cartão não pôde ser salvo. Peça outro cartão. |
| `payment.method.detached` | O cliente removeu um cartão pelo portal. |
| `checkout.session.expired` | Checkout aberto chegou a 24 horas sem pagamento. |
| `affiliation.created` e `affiliation.ended` | Parceria de afiliado criada ou encerrada. |
| `customer.updated` | O cliente mudou os dados pelo portal. |

## 7. Conjunto mínimo de eventos por perfil

| Perfil | Eventos para inscrever em `events` |
| --- | --- |
| Venda avulsa | `payment.intent.succeeded`, `payment.intent.canceled`, `charge.failed`, `charge.refunded`, `charge.dispute.created`, `charge.dispute.closed` |
| Checkout hospedado | `checkout.session.completed`, `checkout.session.async.payment.succeeded`, `checkout.session.async.payment.failed`, `checkout.session.expired` |
| Assinatura | `subscription.created`, `subscription.updated`, `subscription.canceled`, `subscription.paused`, `subscription.resumed`, `subscription.trial.will.end`, `invoice.created`, `invoice.finalized`, `invoice.paid`, `invoice.payment.failed`, `invoice.voided` |
| Cartão salvo | `setup.intent.succeeded`, `setup.intent.failed`, `payment.method.attached`, `payment.method.detached` |
| Plataforma | Os tipos acima num endpoint com `events_from: "platform"`, mais `organization.created`, `organization.updated`, `organization.review.required`, `payout.paid`, `payout.failed` |

Eventos `organization.*` num endpoint com `events_from: "organization"` devolvem `400`.

## 8. Período em paralelo

- Os dois receptores ficam no ar da fase 6 até o desligamento.
- Compare, por dia, quantos pagamentos cada provedor notificou com o que entrou no banco. Diferença é sinal de evento perdido.
- A Iugu tenta reenviar por cerca de 30 minutos. Uma indisponibilidade maior do receptor perde gatilhos. Rode de hora em hora uma rotina que consulta `GET https://api.iugu.com/v1/invoices?updated_since=<instante da última execução>` enquanto houver fatura viva na Iugu.
- Na Chargefy, consulte `GET /v1/events?delivery_success=false` depois de qualquer incidente.
- Só remova um gatilho da Iugu quando aquela coorte não tiver mais fatura em aberto, assinatura ativa nem prazo de reembolso ou de contestação correndo.

## 9. Teste antes de virar

1. Crie o endpoint no ambiente de teste e guarde o `whsec_...` em variável de ambiente.
2. Gere cada cenário no sandbox: pagamento aprovado, recusado, Pix pago, boleto pago, reembolso, renovação, falha de renovação, cancelamento.
3. Confira para cada um: assinatura válida, evento deduplicado, efeito igual ao do gatilho equivalente da Iugu.
4. Envie o mesmo evento duas vezes e fora de ordem. O estado final tem de ser o mesmo.
5. Envie um corpo alterado e um `webhook-timestamp` com mais de 5 minutos. O receptor tem de recusar os dois.

## 10. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-06: como pedir e acompanhar antecipação sem rota nem evento no contrato?
- P-15: o que significam os gatilhos `invoice.partially_refunded`, `invoice.refund_reverted` e `invoice.rejected`, que a Iugu lista sem página de campos?
- P-16: qual é o formato exato do cabeçalho que a Iugu envia quando `authorization` está preenchido no gatilho?
- P-17: a Chargefy publica os IPs de origem dos webhooks?
