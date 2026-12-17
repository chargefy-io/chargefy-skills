# Mapeamento de webhooks: Pagar.me para Chargefy

## Para que serve

Converter os handlers de notificação: comparar os dois modelos em números, trocar a verificação de origem e dizer, evento a evento, o que escutar na Chargefy.

## Quando ler

- Na fase 2 (mapeamento), para dar destino a cada evento tratado pelo sistema.
- Na fase 6 (webhooks em paralelo), para escrever o endpoint novo e operar os dois lados.
- Sempre que um handler copiado da origem rejeitar eventos da Chargefy.

## Resumo

- O envelope muda: o recurso sai de `data` e vai para `data.object`; o ID do evento passa a ser `evt_*`.
- A verificação muda de modelo. A Chargefy usa Standard Webhooks, com HMAC-SHA-256 sobre `id.timestamp.corpo` e tolerância de 5 minutos.
- A Chargefy tenta entregar 9 vezes em cerca de 3 dias em produção. O Pagar.me informa até 3 retentativas na v5 e até 31 no legado.
- Dos 73 nomes de evento documentados na Core v5, 58 têm evento na Chargefy e 15 ficam `sem equivalente`, cada um com a alternativa.
- Assinatura importada como cancelada não gera webhook. A importação da base gera `customer.created`, `product.created`, `price.created` e `subscription.created`.
- Os dois endpoints convivem até o desligamento, com rotas, segredos e deduplicação separados.

## Sumário

1. Comparação lado a lado, com números
2. Envelope do evento
3. Verificação de origem
4. Eventos da Core v5: lista completa
5. Postbacks do legado v1 a v4: lista completa
6. Eventos que só existem na Chargefy
7. Operação em paralelo
8. Roteiro de conversão de um handler
9. Pendências deste arquivo

## 1. Comparação lado a lado, com números

| Item | Pagar.me Core v5 | Pagar.me legado v1 a v4 | Chargefy |
| - | - | - | - |
| Formato do corpo | JSON | `application/x-www-form-urlencoded` | JSON |
| Método e transporte | `POST`; portas 80 e 443 | `POST` | `POST` em URL `https` pública; redirecionamento não é seguido |
| Identificador | `id` no formato `hook_` mais 16 caracteres | `id` do objeto e `fingerprint` | `id` no formato `evt_*`, igual ao cabeçalho `webhook-id` |
| Tipo do evento | Campo `type`, como `order.paid` | Campo `event`, como `transaction_status_changed` | Campo `type`, como `payment.intent.succeeded` |
| Onde vem o recurso | `data` | `object`, em campos com colchetes | `data.object`; valor anterior em `data.previous_attributes` |
| Cabeçalhos de assinatura | `A confirmar` (P-02) | `X-Hub-Signature` | `webhook-id`, `webhook-timestamp`, `webhook-signature` |
| Algoritmo | HMAC-SHA256, segundo a central de ajuda; detalhes `A confirmar` (P-02) | HMAC-SHA1 do corpo, com a API key da conta | HMAC-SHA-256 sobre `id.timestamp.corpo`; a chave é o secret sem o prefixo `whsec_`, decodificado de base64 |
| Tolerância de tempo | Não documentada (P-09) | Não documentada | 5 minutos para mais ou para menos |
| Prazo de resposta | `A confirmar` (P-09) | Não lido | Resposta `2xx` em até 20 segundos |
| Tentativas automáticas | Até 3 retentativas, em intervalos crescentes; quantidade configurável no cadastro | Até 31 | Produção: 9 tentativas (1 original e 8 novas) em cerca de 3 dias, aos 1 min, 5 min, 30 min, 2 h, 6 h, 12 h, 24 h e 24 h. Teste: 4 tentativas em cerca de 7 horas, aos 5 min, 1 h e 6 h |
| Reenvio manual | Por API e pela Dashboard, por 30 dias; rota `A confirmar` (P-09) | Não lido | Pela Dashboard, no Console do desenvolvedor, aba Eventos, botão Reenviar; exige a função Administrador ou Desenvolvedor e não é feito com chave de API; o evento não expira |
| Endpoint com falhas seguidas | `A confirmar` (P-09) | Não lido | Aparece como "Falhando" depois de 6 horas sem entrega bem-sucedida e é desligado depois de 68 horas de falhas. Retomada por "Retomar entregas" na Dashboard, ou por `POST /v1/webhook-endpoints/{id}` com `disabled` falso, que não reenvia o período |
| Ordem de chegada | `A confirmar` (P-09) | Não lido | Não garantida |
| Duplicação | `A confirmar` (P-09) | Não lido | Entrega ao menos uma vez; deduplique por `event.id` |
| Cadastro do endpoint | Dashboard, em Conta, Configurações, Webhooks: URL e lista de eventos; autenticação opcional | `postback_url` enviada em cada transação ou assinatura; não muda depois | Dashboard ou `POST /v1/webhook-endpoints` com `url`, `events`, `events_from` e `name` |
| Curinga de eventos | Seleção evento a evento | Não se aplica | Não há curinga: cadastre cada tipo exato |
| Ambientes | Chave de teste e chave de produção | Chave de teste e chave de produção | Endpoints e secrets separados por ambiente; o evento traz `livemode` |
| Consulta de entregas | `GET /hooks` e `GET /hooks/{hook_id}`; a lista fica 30 dias | Objeto `postback` com `status` | `GET /v1/events`, com o filtro `delivery_success=false` |

Fontes desta tabela, lidas em 2026-12-14: `https://docs.pagar.me/reference/visão-geral-sobre-webhooks`, `https://docs.pagar.me/reference/exemplo-de-webhook-1`, `https://docs.pagar.me/reference/listar-webhooks`, `https://pagarme.helpjuice.com/pt_BR/sobre-o-pagarme/passo-a-passo-de-migracao-de-api`, `https://docs.pagar.me/v4/reference/postbacks`, `https://docs.pagar.me/v3/reference/validando-um-postback`, `https://docs.chargefy.io/integrate/webhooks/delivery` e o contrato OpenAPI da Chargefy (`POST /v1/webhook-endpoints`, `GET /v1/events`).

## 2. Envelope do evento

Pagar.me, no formato do exemplo oficial de `order.paid`, com dados fictícios:

```json
{
  "id": "hook_Tn4Wq8ZrKp2LmX6v",
  "account": { "id": "acc_Bz7Yd3HsNf9QwE1k", "name": "Loja Exemplo" },
  "type": "order.paid",
  "created_at": "2026-12-14T12:00:00",
  "data": { "id": "or_Rk5Vt9MbXc3JpL7s", "status": "paid", "charges": [] }
}
```

Chargefy, com dados fictícios:

```json
{
  "id": "evt_Jm2Xp7QvTs4NcR8b",
  "object": "event",
  "type": "payment.intent.succeeded",
  "organization": "org_Wd6Lf1ZkHy9GtB3q",
  "created_at": "2026-12-14T12:00:00Z",
  "livemode": false,
  "data": { "object": { "id": "pi_Cv8Nr3YsKe5MaP2u", "status": "succeeded", "amount": 18990 } }
}
```

Diferenças que quebram handler copiado:

- O recurso sai de `data` e vai para `data.object`.
- `account` (objeto) vira `organization` (texto `org_*`).
- `livemode` diz se o evento é de teste. Recuse evento de teste no endpoint de produção.
- No exemplo do Pagar.me, `created_at` vem sem sufixo de fuso. Na Chargefy vem em UTC, com `Z`.
- `order.paid` traz o pedido com as cobranças dentro. Na Chargefy cada evento traz um objeto; busque os relacionados pelos IDs em `latest_charge`, `invoice` e `subscription`.
- `metadata` de um objeto não aparece no evento de outro. O evento de cobrança traz a cópia feita na tentativa.

## 3. Verificação de origem

### No Pagar.me

- Legado v1 a v4: o cabeçalho `X-Hub-Signature` traz o HMAC-SHA1 do corpo, calculado com a API key da conta. Os SDKs legados têm funções prontas: `pagarme.postback.verifySignature` em JavaScript, `PagarMe::Postback.valid_request_signature?` em Ruby, `postbacks()->validate` em PHP e `pagarme.postback.validate` em Python.
- Core v5: a central de ajuda afirma que os webhooks usam HMAC-SHA256 e cabeçalhos adicionais para garantir a origem. As páginas de referência lidas (visão geral, eventos, exemplo e objeto do webhook) não trazem o nome do cabeçalho, a chave usada nem o formato. A tela de cadastro tem uma configuração de autenticação opcional.

`A confirmar` (P-02): qual cabeçalho leva a assinatura na v5, qual segredo é a chave do HMAC e o que a autenticação opcional do cadastro envia. Enquanto isso não for respondido, descubra o que o handler atual do projeto valida e mantenha esse comportamento no endpoint do Pagar.me até o desligamento.

Não reaproveite a validação do Pagar.me no endpoint novo. O endpoint da Chargefy tem verificação própria.

### Na Chargefy

Cada entrega traz três cabeçalhos:

| Cabeçalho | Conteúdo | Exemplo fictício |
| - | - | - |
| `webhook-id` | ID do evento | `evt_Jm2Xp7QvTs4NcR8b` |
| `webhook-timestamp` | Unix em segundos | `1797249600` |
| `webhook-signature` | `v1,` seguido da assinatura em base64; pode trazer mais de uma, separadas por espaço | `v1,<ASSINATURA_BASE64>` |

Passos da verificação:

1. Rejeite se `webhook-timestamp` estiver a mais de 5 minutos do horário atual.
2. Monte o texto `webhook-id`, ponto, `webhook-timestamp`, ponto, corpo bruto. O corpo entra exatamente como chegou.
3. A chave é o resultado de decodificar em base64 o secret sem o prefixo `whsec_`.
4. Calcule HMAC-SHA-256, converta para base64 e compare em tempo constante com cada assinatura do cabeçalho, sem o prefixo `v1,`.
5. Assinatura inválida: responda `401` e não processe.

O erro mais comum é verificar depois de o framework transformar o corpo em JSON. Leia o corpo bruto primeiro: `express.raw({ type: "application/json" })` no Express, `await req.text()` no Next.js, `request.get_data()` no Flask.

A documentação da Chargefy recomenda uma biblioteca compatível com Standard Webhooks e usa o pacote `svix` nos exemplos. Antes de acrescentar a dependência, pergunte ao usuário; a verificação manual dos cinco passos funciona sem pacote novo.

Cada endpoint tem o próprio secret, guardado em `CHARGEFY_WEBHOOK_SECRET` ou no nome de variável que o projeto já usa. Para trocar o secret sem perder eventos, crie um endpoint temporário com a mesma URL, aceite os dois secrets por um período e remova o antigo.

## 4. Eventos da Core v5: lista completa

Um evento por linha. A coluna da Chargefy traz o evento exato do contrato ou `sem equivalente`. Os 66 primeiros nomes vêm da referência e do guia; os 7 últimos são grafias alternativas que só aparecem no guia. Fontes: `https://docs.pagar.me/reference/eventos-de-webhook-1`, `https://docs.pagar.me/docs/webhooks` e a lista de eventos do contrato OpenAPI da Chargefy, lidos em 2026-12-14.

| Evento no Pagar.me | Quando dispara na origem | Evento na Chargefy | Condição, diferença ou alternativa |
| - | - | - | - |
| `customer.created` | Comprador criado | `customer.created` | A importação da base também dispara este evento |
| `customer.updated` | Comprador atualizado | `customer.updated` | Valor anterior em `data.previous_attributes` |
| `card.created` | Cartão criado | `payment.method.attached` | O cartão salvo é ligado ao cliente. `payment.method.created` chega antes |
| `card.updated` | Cartão atualizado | `payment.method.updated` | Só `metadata` é editável no cartão salvo |
| `card.deleted` | Cartão excluído | `payment.method.detached` | Não há exclusão: o cartão é desligado do cliente |
| `card.expired` | Cartão passou da validade | sem equivalente | Compare `card.exp_month` e `card.exp_year` do `payment_method` em uma rotina sua, ou deixe ligado o e-mail de cartão perto de vencer, enviado quando o link público do portal está ativo |
| `address.created` | Endereço criado | `customer.updated` | O endereço é campo do cliente |
| `address.updated` | Endereço atualizado | `customer.updated` | Mesmo caso |
| `address.deleted` | Endereço excluído | `customer.updated` | Mesmo caso |
| `plan.created` | Plano criado | `product.created` | O plano vira produto |
| `plan.updated` | Plano atualizado | `product.updated` | Mesmo caso |
| `plan.deleted` | Plano excluído | `product.updated` | O contrato não tem evento de exclusão de produto. Excluir um produto já usado o arquiva, com `is_active` falso |
| `plan_item.created` | Item de plano criado | `price.created` | O item vira preço |
| `plan_item.updated` | Item de plano atualizado | `price.updated` | Valor e ciclo de um preço não mudam; o que muda é nome, `metadata` e `is_active` |
| `plan_item.deleted` | Item de plano excluído | `price.updated` | O contrato não tem evento de exclusão de preço. Excluir um preço já usado o arquiva, com `is_active` falso |
| `subscription.created` | Assinatura criada | `subscription.created` | Pode nascer `active`, `trialing` ou `incomplete` |
| `subscription.updated` | Assinatura atualizada (evento citado no guia) | `subscription.updated` | Só chega quando algum campo mudou |
| `subscription.canceled` | Assinatura cancelada | `subscription.canceled` | Corte o acesso conforme a regra do produto |
| `subscription_item.created` | Item de assinatura criado | `subscription.updated` | A mudança aparece nos itens da assinatura |
| `subscription_item.updated` | Item de assinatura atualizado | `subscription.updated` | Mesmo caso |
| `subscription_item.deleted` | Item de assinatura excluído | `subscription.updated` | Mesmo caso |
| `discount.created` | Desconto criado | `subscription.updated` | Quando o desconto é aplicado à assinatura, o campo `discount` muda |
| `discount.deleted` | Desconto excluído | `subscription.updated` | Mesmo caso |
| `increment.created` | Incremento criado | sem equivalente | Não há objeto de acréscimo (P-17). Se o acréscimo virar preço novo, escute `subscription.updated` |
| `increment.deleted` | Incremento excluído | sem equivalente | Mesma alternativa |
| `order.paid` | Pedido pago | `payment.intent.succeeded` | Libere o pedido aqui. Em checkout hospedado: `checkout.session.completed` com `payment_status` `paid`, ou `checkout.session.async.payment.succeeded` para Pix e boleto |
| `order.payment_failed` | Pagamento do pedido falhou | `charge.failed` | O `payment_intent` continua confirmável: uma falha não encerra o pedido |
| `order.created` | Pedido criado | `payment.intent.created` | Em checkout hospedado: `checkout.session.created` |
| `order.canceled` | Pedido cancelado | `payment.intent.canceled` | Pix vencido não gera este evento |
| `order.closed` | Pedido fechado | sem equivalente | Não há pedido aberto ou fechado. Remova a lógica |
| `order.updated` | Pedido atualizado | `payment.intent.updated` | Valor anterior em `data.previous_attributes` |
| `order_item.created` | Item do pedido criado | sem equivalente | O `payment_intent` não tem itens. Guarde o carrinho no seu sistema |
| `order_item.updated` | Item do pedido atualizado | sem equivalente | Mesma alternativa |
| `order_item.deleted` | Item do pedido excluído | sem equivalente | Mesma alternativa |
| `invoice.created` | Fatura criada | `invoice.created` | Nenhuma |
| `invoice.updated` | Fatura atualizada | `invoice.finalized` | Aproximação: cobre só a passagem de rascunho para aberta. Outras mudanças não têm evento próprio |
| `invoice.paid` | Fatura paga | `invoice.paid` | Estenda o acesso até `current_period_end` da assinatura |
| `invoice.payment_failed` | Pagamento da fatura falhou | `invoice.payment.failed` | A Chargefy agenda novas tentativas e a assinatura vai a `past_due`. Não cancele na primeira falha |
| `invoice.canceled` | Fatura cancelada | `invoice.voided` | Nenhuma |
| `charge.created` | Cobrança criada | `payment.intent.created` | Não há evento de criação de cobrança |
| `charge.updated` | Cobrança atualizada | `charge.updated` | Nenhuma |
| `charge.paid` | Cobrança paga | `charge.succeeded` | Para liberar pedido use um só evento, de preferência `payment.intent.succeeded`, para não liberar em dobro. Em assinatura, o evento que renova o acesso é `invoice.paid` |
| `charge.payment_failed` | Pagamento da cobrança falhou | `charge.failed` | Motivo em `payment_error` |
| `charge.refunded` | Cobrança estornada | `charge.refunded` | A conclusão está no `refund`: escute também `refund.updated` |
| `charge.pending` | Cobrança pendente | `payment.intent.updated` | Com `status` igual a `requires_action`: Pix ou boleto emitido |
| `charge.processing` | Cobrança em processamento | `payment.intent.updated` | Com `status` igual a `processing` |
| `charge.underpaid` | Cobrança paga a menos | sem equivalente | `A confirmar` (P-22). Até a resposta, concilie o valor recebido em `payment_intent.amount_received` |
| `charge.overpaid` | Cobrança paga a mais | sem equivalente | Mesma alternativa |
| `charge.partial_canceled` | Cobrança parcialmente cancelada | `refund.created` | Reembolso com `amount` menor que o total |
| `charge.chargedback` | Cobrança sofreu chargeback; o Pagar.me informa a troca por `chargeback.received` até 30/09/2026 | `charge.dispute.created` | Depois: `charge.dispute.updated`, `charge.dispute.closed`, `charge.dispute.funds.withdrawn`, `charge.dispute.funds.reinstated` |
| `chargeback.received` | Chargeback criado | `charge.dispute.created` | Mesma sequência |
| `charge.antifraud_approved` | Pedido aprovado no antifraude | sem equivalente | `A confirmar` (P-21). Remova a lógica que espera análise antes de liberar |
| `charge.antifraud_reproved` | Pedido reprovado no antifraude | sem equivalente | Mesma alternativa. Recusa chega como `charge.failed` |
| `charge.antifraud_manual` | Pedido em análise manual | sem equivalente | Mesma alternativa |
| `charge.antifraud_pending` | Pedido aguardando envio ao antifraude | sem equivalente | Mesma alternativa |
| `usage.created` | Uso de item criado | sem equivalente | O registro de uso é criado pelo seu sistema em `POST /v1/subscription-item-usage-records`; não há evento |
| `usage.deleted` | Uso de item excluído | sem equivalente | Mesma alternativa |
| `recipient.created` | Recebedor criado | `organization.created` | Só para Chargefy for Platforms, em endpoint com `events_from` `platform` |
| `recipient.updated` | Recebedor atualizado | `organization.updated` | Mudança de `activation_status` chega aqui |
| `recipient.deleted` | Recebedor excluído | `organization.deleted` | Nenhuma |
| `bank_account.created` | Conta bancária criada | `payout.account.created` | Nenhuma |
| `bank_account.updated` | Conta bancária atualizada | `payout.account.updated` | Nenhuma |
| `bank_account.deleted` | Conta bancária excluída | `payout.account.detached` | A conta é desligada, não excluída |
| `checkout.created` | Checkout criado | `checkout.session.created` | Nenhuma |
| `checkout.canceled` | Checkout cancelado; no guia, link de pagamento expirado | `checkout.session.expired` | A sessão expira em 24 horas |
| `checkout.closed` | Checkout fechado; no guia, em processamento ou pago | `checkout.session.completed` | Sessão concluída não prova pagamento: leia `payment_status` |
| `planitem.created` | Grafia do guia para `plan_item.created` | `price.created` | Procure as duas grafias no código |
| `planitem.updated` | Grafia do guia para `plan_item.updated` | `price.updated` | Mesma observação |
| `planitem.deleted` | Grafia do guia para `plan_item.deleted` | `price.updated` | Mesma observação |
| `subscriptionitem.created` | Grafia do guia para `subscription_item.created` | `subscription.updated` | Mesma observação |
| `subscriptionitem.updated` | Grafia do guia para `subscription_item.updated` | `subscription.updated` | Mesma observação |
| `subscriptionitem.deleted` | Grafia do guia para `subscription_item.deleted` | `subscription.updated` | Mesma observação |
| `order.create` | Grafia do guia para `order.created` | `payment.intent.created` | Mesma observação |

A importação da base dispara `customer.created`, `product.created`, `price.created` e `subscription.created`. Se o handler novo reage a esses eventos, por exemplo com e-mail de boas-vindas, ignore objetos cujo `metadata.migrated_from` é `pagarme`.

## 5. Postbacks do legado v1 a v4: lista completa

O legado tem quatro eventos. A conversão depende do `current_status` do corpo. Fontes: `https://docs.pagar.me/v4/reference/formato-do-postback`, `https://docs.pagar.me/v4/reference/postbacks` e `https://docs.pagar.me/v4/reference/status-das-transacoes`, lidas em 2026-12-14.

| Evento no legado | `current_status` | Evento na Chargefy | Condição, diferença ou alternativa |
| - | - | - | - |
| `transaction_created` | Qualquer | `payment.intent.created` | Nenhuma |
| `transaction_status_changed` | `processing` | `payment.intent.updated` | Com `status` igual a `processing` |
| `transaction_status_changed` | `authorized` | `payment.intent.updated` | Com `status` igual a `requires_capture` |
| `transaction_status_changed` | `paid` | `payment.intent.succeeded` | Libere o pedido aqui |
| `transaction_status_changed` | `refunded` | `charge.refunded` | Conclusão em `refund.updated` |
| `transaction_status_changed` | `waiting_payment` | `payment.intent.updated` | Com `status` igual a `requires_action` |
| `transaction_status_changed` | `pending_refund` | `refund.created` | O reembolso nasce `pending` |
| `transaction_status_changed` | `refused` | `charge.failed` | Nenhuma |
| `transaction_status_changed` | `chargedback` | `charge.dispute.created` | Nenhuma |
| `transaction_status_changed` | `analyzing` | sem equivalente | `A confirmar` (P-21). Remova a espera por análise |
| `transaction_status_changed` | `pending_review` | sem equivalente | Mesma alternativa |
| `subscription_status_changed` | `trialing` | `subscription.created` | Com `status` igual a `trialing`. Antes do fim do trial chega `subscription.trial.will.end` |
| `subscription_status_changed` | `paid` | `invoice.paid` | A assinatura segue `active` |
| `subscription_status_changed` | `pending_payment` | `invoice.payment.failed` | A assinatura vai a `past_due`, com `subscription.updated` |
| `subscription_status_changed` | `unpaid` | `subscription.updated` | Com `status` igual a `unpaid` |
| `subscription_status_changed` | `canceled` | `subscription.canceled` | Nenhuma |
| `subscription_status_changed` | `ended` | `subscription.canceled` | Fim de prazo também encerra por cancelamento |
| `recipient_status_changed` | Qualquer | `organization.updated` | Só para Chargefy for Platforms |

O handler legado lê `old_status` e `current_status`. Na Chargefy, o valor anterior está em `data.previous_attributes.status`, quando o status mudou.

## 6. Eventos que só existem na Chargefy

Sem origem no Pagar.me. Cadastre os que o produto usa.

| Evento na Chargefy | Para que serve |
| - | - |
| `subscription.trial.will.end` | Avisar o cliente antes do fim do trial |
| `subscription.paused` | Assinatura pausada |
| `subscription.resumed` | Assinatura retomada |
| `subscription.pending.update.applied` | Troca de plano condicionada a pagamento foi aplicada |
| `subscription.pending.update.expired` | Troca de plano condicionada a pagamento expirou |
| `invoice.finalized` | Fatura saiu de rascunho e pode ser paga |
| `setup.intent.succeeded` | Cartão salvo sem cobrança: use para marcar o cliente como recoletado |
| `setup.intent.failed` | Tentativa de salvar cartão falhou |
| `payout.created` | Repasse criado: conciliação bancária |
| `payout.paid` | Repasse pago |
| `payout.failed` | Repasse falhou |
| `transaction.created` | Movimento financeiro criado: conciliação |
| `transaction.paid` | Movimento financeiro liquidado |
| `organization.review.required` | Cadastro de organização conectada pede correção |

## 7. Operação em paralelo

Durante a migração os dois provedores enviam eventos.

- Dois endpoints separados, com rotas, segredos e verificações distintas. Não escreva um endpoint que aceite os dois formatos.
- O handler de cada provedor só altera registros do próprio provedor. Use o campo de provedor do pedido, do cliente e da assinatura para decidir.
- A chave de deduplicação inclui o provedor: `pagarme:hook_Tn4Wq8ZrKp2LmX6v` e `chargefy:evt_Jm2Xp7QvTs4NcR8b`.
- Prefixo igual não identifica a origem: `ch_`, `cus_` e `sub_` existem nos dois lados. Um handler que procura o registro só pelo ID pode casar com o provedor errado.
- Cancelar uma assinatura na origem durante a virada dispara `subscription.canceled` do Pagar.me. O handler antigo precisa ignorar o cancelamento de assinatura que já consta no de-para; senão ele corta o acesso de um cliente que continua pagante.
- Mantenha o endpoint do Pagar.me ativo depois da última coorte. Reembolsos, chargebacks e boletos de vendas antigas continuam chegando por ele.
- Compare todos os dias, no período combinado no plano: eventos recebidos por tipo em cada lado, eventos com falha e pedidos sem evento de conclusão.

Para recuperar o que a Chargefy não conseguiu entregar durante uma queda:

```bash
curl -sS -G "https://api.chargefy.io/v1/events" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  --data-urlencode "delivery_success=false" \
  --data-urlencode "created_at[gte]=2026-12-14T00:00:00Z" \
  --data-urlencode "limit=100"
```

## 8. Roteiro de conversão de um handler

1. Liste os eventos que o handler atual trata e o efeito de cada um: liberar pedido, estender acesso, enviar e-mail, registrar no financeiro.
2. Para cada efeito, escolha o evento da Chargefy na seção 4 ou 5 e o campo de `data.object` que substitui o campo lido hoje.
3. Escreva a verificação de assinatura com o corpo bruto.
4. Grave `event.id` em uma tabela com restrição de unicidade antes de responder. Se o ID já existe, responda `200` e não processe de novo.
5. Antes de aplicar uma transição final, consulte o recurso pelo ID: um evento de falha atrasado não pode rebaixar um pagamento que já está `succeeded`.
6. Cadastre o endpoint com a lista exata de eventos, primeiro com a chave de teste.
7. Em sandbox, provoque cada evento: pagamento aprovado, recusado, Pix, reembolso, assinatura criada e falha de renovação.
8. Envie uma requisição com assinatura inválida e confirme a resposta `401`, sem processamento.
9. Registre no plano os eventos do Pagar.me que ficaram `sem equivalente` e a decisão para cada um.

## 9. Pendências deste arquivo

Cada item está marcado `A confirmar`. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-02 (suporte do Pagar.me): na Core v5, qual cabeçalho leva a assinatura do webhook, qual segredo é a chave do HMAC-SHA256 e o que a autenticação opcional do cadastro envia?
- P-09 (suporte do Pagar.me): qual é o prazo de resposta esperado, a ordem de entrega e a política de duplicação dos webhooks da v5? Qual é a rota de reenvio por API? O endpoint é desativado depois de falhas seguidas?
- P-17 (produto da Chargefy): há objeto equivalente a incremento em assinatura?
- P-21 (produto da Chargefy): há eventos ou estados de análise antifraude?
- P-22 (produto da Chargefy): o que acontece com boleto pago com valor diferente do emitido, e qual evento informa?
