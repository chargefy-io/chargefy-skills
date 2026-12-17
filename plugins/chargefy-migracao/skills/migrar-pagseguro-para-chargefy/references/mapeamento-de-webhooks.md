# Mapeamento de webhooks: PagSeguro / PagBank para Chargefy

## Para que serve

Lista cada notificação que a origem envia, o evento correspondente na Chargefy e o que o handler novo faz com ele. Compara, com números, o contrato de entrega dos dois lados.

## Quando ler

- Na Fase 2, para mapear os handlers encontrados no inventário.
- Na Fase 4, ao escrever a rota de webhook da Chargefy.
- Na Fase 6, ao deixar as duas rotas em paralelo.
- Ao investigar evento que não chegou, chegou duplicado ou chegou fora de ordem.

## Resumo

- A origem tem seis formatos de notificação no ar. Um mesmo projeto pode receber mais de um.
- No legado e nos eventos pós-transacionais a origem manda só um código, e o handler consulta os dados depois. A Chargefy manda o objeto completo no evento.
- A verificação não é reaproveitável: a origem usa SHA-256 com o token da conta ou ECDSA com chave pública. A Chargefy usa HMAC-SHA-256 no padrão Standard Webhooks.
- Na Chargefy a URL é de um endpoint cadastrado, com lista explícita de eventos. Não vai no corpo da cobrança.
- A entrega da Chargefy é pelo menos uma vez e sem ordem garantida: deduplique por `event.id` e decida pelo estado do objeto.
- Mantenha os dois handlers ligados enquanto houver cobrança viva na origem.

## Sumário

1. Legenda das fontes
2. Formatos de notificação da origem
3. Comparação lado a lado
4. Campos do envelope
5. Eventos, um por linha
6. Eventos da Chargefy sem par na origem
7. Como reescrever o handler
8. Operação em paralelo
9. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Fonte `PB-*` foi lida por resumo automático: cada linha que a cita leva `Conferir no original`. Fonte `CF-*` foi lida no contrato OpenAPI ou em página lida por inteiro.

| Código | Fonte |
| --- | --- |
| CF-OAS | Contrato `https://docs.chargefy.io/openapi.json`, com os 72 eventos |
| CF-WH | `https://docs.chargefy.io/integrate/webhooks/delivery` |
| CF-WHC | `https://docs.chargefy.io/api-reference/webhook-endpoints/create` |
| PB-11 | `https://developer.pagbank.com.br/reference/webhooks` |
| PB-12 | `https://developer.pagbank.com.br/reference/confirmar-autenticidade-da-notificacao` e `/reference/validacao-de-autenticidade` |
| PB-13 | `https://developer.pagbank.com.br/reference/criar-preferencia` |
| PB-14 | `https://developer.pagbank.com.br/docs/chaves-publicas` |
| PB-17 | `https://developer.pagbank.com.br/reference/webhooks-checkout` |
| PB-22 | `https://developer.pagbank.com.br/reference/webhooks-assinaturas` e `/docs/preferencias-de-notificacao` |
| PB-L1 | `https://developer.pagbank.com.br/v1.0/docs/api-notificacao-v1` |
| PB-L4 | `https://developer.pagbank.com.br/v1.0/reference/pagamento-recorrente-tabelas-de-status-e-erros` |

## 2. Formatos de notificação da origem

| Formato | Como reconhecer | O que chega | Fonte |
| --- | --- | --- | --- |
| Pedido (API atual) | `notification_urls` no corpo de `POST /orders`. Uma URL por pedido | `POST` com o JSON do pedido, igual à resposta síncrona. Headers lidos: `x-product-origin` (`ORDER` ou `CHECKOUT`) e `x-product-id` | PB-11, Conferir no original |
| Checkout PagBank | `notification_urls` e `payment_notification_urls` em `POST /checkouts` | JSON do checkout na mudança de status, e JSON do pedido na mudança do pagamento | PB-17, Conferir no original |
| Pós-transacional | Chega na mesma URL do pedido, no formato legado | `notificationCode` e `notificationType`, sem os dados. Lido para Disponível, Devolvida, Cancelada e Retenção temporária | PB-11, Conferir no original |
| Legado v2 e v3 | `notificationURL` na transação ou no painel | `POST` em `application/x-www-form-urlencoded` com `notificationCode` de 39 caracteres e `notificationType=transaction` | PB-L1, Conferir no original |
| API de Notificação | `POST /notifications/preferences` com `events` e `target`. Resposta com `id` `PREF_` | Eventos `CHARGEBACK`, `ENROLLMENT`, `CANCELLATION`, `ORDER.CHARGE` | PB-13, Conferir no original |
| Recorrência atual | URL cadastrada em preferências de notificação | JSON com `env`, `event`, `resource` e `links` | PB-22, Conferir no original |

No formato legado e no pós-transacional, o handler busca os dados depois em `GET https://ws.pagseguro.uol.com.br/v3/transactions/notifications/{notificationCode}` com `email` e `token`, e recebe XML. Para adesões, o caminho lido é `/pre-approvals/notifications/{notificationCode}`.

## 3. Comparação lado a lado

| Assunto | PagBank | Chargefy | Fonte |
| --- | --- | --- | --- |
| Formato do corpo | JSON do pedido ou do checkout na API atual. Formulário com `notificationCode` no legado. JSON com `env`, `event`, `resource`, `links` na recorrência | JSON do evento: `id`, `object`, `type`, `created_at`, `livemode`, `organization`, `request`, `data.object`, `data.previous_attributes` | PB-11, PB-L1, PB-22, Conferir no original; CF-OAS |
| Headers de autenticidade | `x-authenticity-token` no modelo anterior. `x-payload-signature` na API de Notificação | `webhook-id`, `webhook-timestamp` em segundos, `webhook-signature` no formato `v1,<base64>` | PB-12, Conferir no original; CF-WH |
| Algoritmo | SHA-256 em hexadecimal de `{token}-{payload}`, ou ECDSA com SHA-256 sobre o corpo bruto | HMAC-SHA-256 sobre `{webhook-id}.{webhook-timestamp}.{corpo bruto}` | PB-12, Conferir no original; CF-WH |
| Segredo | Token da conta, ou chave pública lida em `GET /public-keys?type=webhook` | `whsec_` seguido de Base64. A chave do HMAC são os bytes decodificados depois do prefixo | PB-12, PB-14, Conferir no original; CF-WH |
| Rotação do segredo | Chave pública: troca só depois de 7 dias da criação. A chave antiga vale por mais 7 dias | Crie outro endpoint com a mesma URL e os mesmos eventos e use o `secret` novo | PB-14, Conferir no original; CF-WH |
| Tolerância de tempo | Não informada | 5 minutos para mais ou para menos em `webhook-timestamp` | PB-12, Conferir no original; CF-WH |
| Prazo para responder | Não informado | 20 segundos por tentativa. Só `2xx` conta como sucesso | PB-11, Conferir no original; CF-WH |
| Novas tentativas | Legado: a cada 2 horas, até 5 tentativas. API atual e recorrência: não informado | Produção: 9 tentativas em cerca de 3 dias, com esperas de 1 min, 5 min, 30 min, 2 h, 6 h, 12 h, 24 h e 24 h. Teste: 4 tentativas em cerca de 7 horas, com esperas de 5 min, 1 h e 6 h | PB-L1, Conferir no original; CF-WH |
| Ordem | Não informada | Não garantida entre eventos diferentes | PB-11, Conferir no original; CF-WH |
| Duplicação | Não informada | Entrega pelo menos uma vez. Deduplique por `event.id` | PB-11, Conferir no original; CF-WH |
| Identidade do evento | `notificationCode` no legado. Sem ID de evento no formato de pedido | `event.id` com prefixo `evt_` | PB-L1, PB-11, Conferir no original; CF-OAS |
| Onde a URL é cadastrada | No corpo do pedido, no corpo do checkout, em preferências ou no painel | `POST /v1/webhook-endpoints` com `url`, `events`, `events_from` e `name`. A URL precisa ser `https` e pública, também em teste | PB-11, PB-17, PB-13, Conferir no original; CF-WHC |
| Escolha de eventos | Por tipo na API de Notificação: 4 tipos | Lista explícita de eventos entre os 72 do catálogo. Não há curinga | PB-13, Conferir no original; CF-WH |
| Endpoint com falhas | Não informado | Desligado depois de 68 horas de falhas seguidas | PB-11, Conferir no original; CF-WH |
| Recuperar evento perdido | Consultar o pedido ou a transação | `GET /v1/events` com `delivery_success=false`, ou reentrega manual no Dashboard | PB-11, Conferir no original; CF-OAS |
| Plataformas | Uma autorização Connect por vendedor | Endpoint com `events_from` `platform` recebe os eventos das organizações filhas. O campo `organization` do evento diz de quem é | PB-13, Conferir no original; CF-WH |

Consequência: o código de verificação da origem não serve para a Chargefy. Mantenha os dois verificadores em rotas separadas enquanto as duas plataformas estiverem ligadas.

## 4. Campos do envelope

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `notificationCode` | Texto de 39 caracteres | `event.id` | `evt_*` | Não há conversão. Use `event.id` como chave de deduplicação | PB-L1, Conferir no original; CF-OAS |
| `notificationType` | `transaction` | `event.type` | Um dos 72 tipos do catálogo | Troque o desvio por tipo de notificação por um desvio por `event.type` | PB-L1, Conferir no original; CF-OAS |
| `event` (recorrência) | Texto, exemplo `subscription.recurrence` | `event.type` | Texto, exemplo `invoice.paid` | Converta pela tabela da seção 5 | PB-22, Conferir no original; CF-OAS |
| `resource` (recorrência) | Objeto do recurso | `event.data` | `data.object` com o objeto completo e `data.previous_attributes` com o que mudou | Leia o estado em `data.object`. Não é preciso consultar a API depois | PB-22, Conferir no original; CF-OAS |
| `env` (recorrência) | Ambiente da notificação | `event.livemode` | Booleano | `true` é produção. Recuse evento de teste na rota de produção | PB-22, Conferir no original; CF-OAS |
| `id` do pedido no corpo | `ORDE_` + UUID | `event.data` | `data.object.id` com o prefixo do objeto, exemplo `pi_*` | O pedido do cliente é achado pelo `metadata` do objeto, não pelo ID da origem | PB-11, Conferir no original; CF-OAS |
| `x-product-origin` | `ORDER` ou `CHECKOUT` | `event.type` | Prefixo do tipo: `payment.intent.` ou `checkout.session.` | Troque o desvio pelo header por um desvio pelo prefixo do tipo | PB-11, Conferir no original; CF-OAS |
| `x-authenticity-token` | SHA-256 em hexadecimal | sem equivalente | | O campo não existe no evento. A verificação usa os três headers `webhook-*` | PB-12, Conferir no original; CF-WH |
| não existe | | `event.created_at` | Instante ISO 8601 | Use para ordenar relatórios, nunca para decidir o estado | CF-OAS |
| não existe | | `event.organization` | `org_*` ou `null` | Em plataforma, identifica a organização filha de origem | CF-OAS |
| não existe | | `event.request` | `request.id` com o ID da requisição que gerou o evento, ou `null` | Guarde no log para suporte | CF-OAS |

## 5. Eventos, um por linha

Todos os eventos da coluna da Chargefy existem no contrato OpenAPI.

### 5.1 Pedido da API atual, pelo status da cobrança

| Status recebido da origem | Evento na Chargefy | O que o handler faz |
| --- | --- | --- |
| `PAID` | `payment.intent.succeeded` | Libera o pedido. É a fonte da verdade do pagamento |
| `AUTHORIZED` | `payment.intent.updated` | Com status `requires_capture`: reserva o pedido e agenda a captura |
| `WAITING` | `payment.intent.created` | Com status `requires_action`: mostra o Pix ao comprador. Não libera nada |
| `IN_ANALYSIS` | `payment.intent.updated` | Com status `processing`: mantém o pedido pendente |
| `DECLINED` | `charge.failed` | Mostra a recusa e oferece outro meio |
| `CANCELED` sem pagamento | `payment.intent.canceled` | Cancela o pedido |
| `CANCELED` depois de devolução | `charge.refunded` | Marca o pedido como devolvido. O payment intent continua `succeeded` |

### 5.2 Checkout PagBank

| Status recebido da origem | Evento na Chargefy | O que o handler faz |
| --- | --- | --- |
| `PAID` | `checkout.session.completed` | Com `payment_status` `paid`: libera o pedido. Em Pix e boleto, quem confirma é `checkout.session.async.payment.succeeded` |
| `WAITING` | `checkout.session.completed` | Com `payment_status` `unpaid`: Pix ou boleto emitido. Espera o pagamento |
| `IN_ANALYSIS` | `payment.intent.updated` | Mantém o pedido pendente |
| `DECLINED` | `charge.failed` | A sessão continua aberta. O comprador pode tentar de novo |
| `CANCELED` | `checkout.session.async.payment.failed` | Pix ou boleto venceu sem pagamento: cancela o pedido |
| `EXPIRED` | `checkout.session.expired` | Marca o carrinho como abandonado |
| `INACTIVE` | `checkout.session.expired` | O status aparece no exemplo de payload da origem. Trate como sessão encerrada |

### 5.3 Legado e pós-transacional, pelo status consultado

| Código e nome na origem | Evento na Chargefy | O que o handler faz |
| --- | --- | --- |
| 1, Aguardando pagamento | `payment.intent.created` | Registra o pedido como pendente |
| 2, Em análise | `payment.intent.updated` | Mantém pendente |
| 3, Paga | `payment.intent.succeeded` | Libera o pedido |
| 4, Disponível | `transaction.paid` | Marca o recebível como liquidado. Não mexe no pedido |
| 5, Em disputa | `charge.dispute.created` | Abre o caso de disputa e avisa o time |
| 6, Devolvida | `charge.refunded` | Marca o pedido como devolvido |
| 7, Cancelada | `payment.intent.canceled` | Cancela o pedido |
| 8, Debitado | `charge.dispute.funds.withdrawn` | Registra a perda do valor |
| 9, Retenção temporária | `charge.dispute.created` | Abre o caso de disputa. O valor fica retido |

### 5.4 Adesão legada, pelo status consultado

| Status na origem | Evento na Chargefy | O que o handler faz |
| --- | --- | --- |
| `INITIATED` | sem equivalente | Não trate. Na Chargefy a assinatura só existe depois de criada |
| `PENDING` | `subscription.created` | Com status `incomplete`: espera o primeiro pagamento |
| `ACTIVE` | `subscription.created` | Libera o acesso |
| `PAYMENT_METHOD_CHANGE` | `invoice.payment.failed` | Pede a troca do cartão. Não cancele na primeira falha |
| `SUSPENDED` | `subscription.paused` | Suspende o acesso conforme a regra do produto |
| `CANCELLED` | `subscription.canceled` | Encerra o acesso |
| `CANCELLED_BY_RECEIVER` | `subscription.canceled` | Encerra o acesso |
| `CANCELLED_BY_SENDER` | `subscription.canceled` | Encerra o acesso |
| `EXPIRED` | `subscription.canceled` | Encerra o acesso |

### 5.5 Recorrência atual

| Evento da origem | Evento na Chargefy | O que o handler faz |
| --- | --- | --- |
| `subscription.initial` | `subscription.created` | Cria o vínculo do assinante no sistema do cliente |
| `subscription.activated` | `subscription.resumed` | Libera o acesso de novo |
| `subscription.recurrence` | `invoice.paid` | Registra o ciclo pago e estende o acesso |
| `subscription.updated` | `subscription.updated` | Sincroniza plano, quantidade e datas |
| `subscription.suspended` | `subscription.paused` | Suspende o acesso |
| `subscription.canceled` | `subscription.canceled` | Encerra o acesso |
| `subscription.expired` | `subscription.canceled` | Encerra o acesso |
| `subscription.migrated` | sem equivalente | Remova o tratamento |
| `customer.created` | `customer.created` | Sincroniza o cadastro |
| `customer.updated` | `customer.updated` | Sincroniza o cadastro |
| `customer.billing_info.updated` | `payment.method.attached` | Registra que o cliente tem cartão salvo |
| `plan.created` | `price.created` | Sincroniza o catálogo, se o sistema do cliente espelha planos |
| `plan.updated` | `price.updated` | Sincroniza o catálogo |
| `plan.activated` | `price.updated` | Com `is_active` verdadeiro: reabre a venda do plano |
| `plan.inactivated` | `price.updated` | Com `is_active` falso: fecha a venda do plano |
| `coupon.created` | sem equivalente | O catálogo de eventos não tem evento de desconto. Remova o tratamento |
| `coupon.activated` | sem equivalente | Remova o tratamento |
| `coupon.inactivated` | sem equivalente | Remova o tratamento |
| `refund.created` | `refund.created` | Registra a devolução. O desfecho chega em `refund.updated` |

### 5.6 API de Notificação

| Evento da origem | Evento na Chargefy | O que o handler faz |
| --- | --- | --- |
| `ORDER.CHARGE` | `payment.intent.succeeded` | Use a tabela 5.1 para os outros status da cobrança |
| `CHARGEBACK` | `charge.dispute.created` | Abre o caso. Mudanças chegam em `charge.dispute.updated` e o fim em `charge.dispute.closed` |
| `CANCELLATION` | `payment.intent.canceled` | Cancela o pedido. Devolução chega em `charge.refunded` |
| `ENROLLMENT` | sem equivalente | `A confirmar` o que o evento significa na origem antes de remover o tratamento |

## 6. Eventos da Chargefy sem par na origem

Assine estes eventos quando o perfil do projeto usa o recurso. Eles cobrem estados que a origem não notifica ou notifica de outro jeito.

| Evento na Chargefy | Quando assinar | O que o handler faz |
| --- | --- | --- |
| `invoice.payment.failed` | Toda assinatura | Avisa o cliente e mantém o acesso conforme a régua. A Chargefy tenta de novo sozinha |
| `subscription.trial.will.end` | Assinatura com trial | Avisa o cliente antes do fim do trial |
| `invoice.created` | Assinatura paga por fatura | Registra a fatura aberta. O link de pagamento está em `hosted_invoice_url` |
| `setup.intent.succeeded` | Recoleta de cartão em interface própria | Marca o cliente como recoletado no de-para |
| `payment.method.attached` | Recoleta de cartão pelo portal | Marca o cliente como recoletado no de-para |
| `charge.dispute.updated` | Toda venda em cartão | Atualiza o caso de disputa |
| `charge.dispute.closed` | Toda venda em cartão | Fecha o caso com o resultado |
| `charge.dispute.funds.reinstated` | Toda venda em cartão | Registra a devolução do valor depois de disputa ganha |
| `refund.updated` | Todo reembolso | Registra o desfecho da devolução |
| `refund.failed` | Todo reembolso | Avisa o time: a devolução não aconteceu |
| `payout.paid` | Conciliação financeira | Registra o repasse recebido |
| `payout.failed` | Conciliação financeira | Avisa o time financeiro |
| `organization.updated` | Plataforma | Acompanha `activation_status` de cada organização filha |
| `organization.review.required` | Plataforma | Pede ao vendedor para completar o cadastro |

## 7. Como reescrever o handler

1. Crie uma rota nova só para a Chargefy. Os formatos, os headers e a verificação são diferentes: reaproveitar a rota da origem mistura os dois.
2. Leia o corpo bruto antes de qualquer parser. Reserializar o JSON muda os bytes e quebra a assinatura.
3. Verifique a assinatura e a janela de 5 minutos. Se falhar, responda `401` e não processe.
4. Deduplique por `event.id`. Guarde os IDs processados em tabela com chave única, porque a entrega é pelo menos uma vez.
5. Não dependa da ordem. Um `payment.intent.updated` pode chegar depois de `payment.intent.succeeded`. Decida pelo estado em `data.object`.
6. Grave o evento e responda `2xx` em até 20 segundos. Processe em fila o que for demorado.
7. Remova a consulta de retorno. No legado o handler busca a transação pelo `notificationCode`. Na Chargefy o objeto completo já vem no evento.
8. Roteie pelo `metadata`. A URL não é mais por pedido, então o ID do pedido do cliente precisa estar em `metadata` ou em `client_reference_id`.
9. Não cancele assinatura na primeira `invoice.payment.failed`. A recuperação automática ainda vai tentar.

Cadastre o endpoint com `POST /v1/webhook-endpoints`. A URL precisa ser `https` e pública, também em teste.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/webhook-endpoints" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "url": "https://app.example.com/webhooks/chargefy",
    "events": ["payment.intent.succeeded", "charge.failed", "invoice.paid", "invoice.payment.failed", "subscription.canceled"],
    "events_from": "organization",
    "name": "Migracao"
  }'
```

A resposta traz o segredo do endpoint, com prefixo `whsec_`. Guarde em gerenciador de segredos e leia de `CHARGEFY_WEBHOOK_SECRET`. Não imprima o valor.

Verificação da assinatura em TypeScript (Node):

```ts
import { createHmac, timingSafeEqual } from "node:crypto";

// rawBody é o corpo exatamente como chegou. Não use o JSON já interpretado.
export function assinaturaValida(rawBody: string, h: Record<string, string | undefined>) {
  const id = h["webhook-id"];
  const ts = h["webhook-timestamp"];
  const sig = h["webhook-signature"];
  if (!id || !ts || !sig) return false;
  if (Math.abs(Date.now() / 1000 - Number(ts)) > 300) return false; // 5 minutos
  const segredo = process.env.CHARGEFY_WEBHOOK_SECRET ?? "";
  const chave = Buffer.from(segredo.replace(/^whsec_/, ""), "base64");
  const esperado = createHmac("sha256", chave).update(`${id}.${ts}.${rawBody}`).digest();
  return sig.split(" ").some((parte) => {
    const recebido = Buffer.from(parte.replace(/^v1,/, ""), "base64");
    return recebido.length === esperado.length && timingSafeEqual(recebido, esperado);
  });
}
// Se devolver false, responda 401 e não processe.
```

Se a função devolver `false`, responda `401` e não processe. A documentação da Chargefy também mostra a verificação com a biblioteca `svix`, compatível com Standard Webhooks.

## 8. Operação em paralelo

- Os dois handlers ficam ligados enquanto houver cobrança viva na origem: assinaturas ainda não migradas, boletos em aberto, pedidos em análise, disputas e devoluções.
- Cada handler grava de qual plataforma veio o evento. A regra de negócio fica em uma função comum, chamada pelos dois, para não divergir.
- Cada cobrança pertence a uma plataforma só. O de-para de IDs decide qual handler é a fonte da verdade para aquele cliente: registro com `id_chargefy` preenchido e status `criado` é da Chargefy.
- Desligue o handler da origem só depois da janela de eventos tardios: prazo de chargeback, boletos emitidos antes da virada e reenvios pendentes. Sugestão inicial, ajuste com o usuário: 120 dias depois da última venda na origem.
- A Chargefy desliga o endpoint depois de 68 horas de falhas seguidas. Monitore as entregas no Dashboard, em Developers e depois Webhooks, durante todo o paralelo.

## 9. Pendências deste arquivo

- P-06. `A confirmar` com o suporte do PagBank: qual é a política de reenvio, o prazo de resposta e a lista de IPs de origem dos webhooks da API de Pedidos e do Checkout? As páginas lidas não informam.
- P-07. `A confirmar` com o suporte do PagBank: os eventos da API de Pagamento Recorrente vêm assinados com `x-authenticity-token`, com `x-payload-signature` ou sem assinatura?
- P-08. `A confirmar` com o suporte do PagBank: qual é o valor de `notificationType` nas notificações de adesão (pre-approval)? A página lida só confirma `transaction`.
- P-27. `A confirmar` com o suporte do PagBank: o que o evento `ENROLLMENT` da API de Notificação representa e quais status o evento pós-transacional cobre além de Disponível, Devolvida, Cancelada e Retenção temporária?
