# Mapeamento de webhooks: Vindi para Chargefy

**Para que serve:** traduzir cada evento de webhook da Vindi para o evento da Chargefy, mostrar o que muda no transporte e dizer como rodar os dois handlers ao mesmo tempo.

**Quando ler:** na fase 2, para dar destino a cada evento tratado, e na fase 6, para pôr o handler da Chargefy em produção ao lado do handler da Vindi.

**Resumo:**

- A Vindi tem 17 eventos habilitáveis no painel, mais o evento `test`. A Chargefy tem 72 no contrato. Dez dos eventos da Vindi têm equivalente direto e oito não têm.
- O nome muda de sublinhado para pontos: `bill_paid` vira `invoice.paid`.
- A Vindi não assina o corpo. A Chargefy assina com HMAC-SHA-256 no padrão Standard Webhooks, e o handler precisa do corpo bruto.
- O envelope muda: `event.data.<objeto>` na Vindi, `data.object` na Chargefy. O ID do evento só existe na Chargefy.
- Durante a convivência, cada cliente tem uma plataforma dona. O handler da outra ignora os eventos dele.
- Um job diário de reconciliação cobre o evento que não chegou.

## Sumário

1. Fontes citadas
2. Tabela de eventos
3. Comparação do transporte
4. O envelope, lado a lado
5. Verificar a assinatura da Chargefy
6. Regras para decidir acesso
7. Dois handlers em paralelo
8. Job diário de reconciliação
9. Cadastro do endpoint na Chargefy
10. Pendências deste arquivo

## 1. Fontes citadas

Lidas em 2026-12-14.

| Rótulo | Endereço |
| --- | --- |
| Webhooks Vindi | `https://developers.vindi.com.br/reference/payload-dos-webhooks`. O artigo `https://atendimento.vindi.com.br/hc/pt-br/articles/203305800`, lido em 2026-12-14, saiu do ar em 2026-12-15 |
| Boas práticas Vindi | `https://atendimento.vindi.com.br/hc/pt-br/articles/9223778888859` |
| SDK PHP Vindi | `https://github.com/vindi/vindi-php` (arquivo README) |
| Contrato Chargefy | `https://docs.chargefy.io/openapi.json`, seção de webhooks |
| Entrega Chargefy | `https://docs.chargefy.io/integrate/webhooks/delivery` |
| Endpoints Chargefy | `https://docs.chargefy.io/api/manage-webhook-endpoints` |

## 2. Tabela de eventos

A coluna "Objeto em `data`" é a chave dentro de `event.data` na Vindi. Todo objeto traz `customer.id`, o que permite aplicar a regra de dono em qualquer evento.

| Evento na Vindi | Objeto em `data` | Quando a Vindi envia | Evento na Chargefy | O que fazer no handler novo |
| --- | --- | --- | --- | --- |
| `subscription_created` | `subscription` | Assinatura efetuada | `subscription.created` | Criar o vínculo local. Assinatura importada: não dispare boas-vindas quando `data.object.metadata.migrated_from` for `vindi` (pendência P-21) |
| `subscription_canceled` | `subscription` | Assinatura cancelada | `subscription.canceled` | Encerrar o acesso conforme a regra do produto. Cancelamento agendado chega antes, como `subscription.updated` com `cancel_at_period_end` verdadeiro |
| `subscription_reactivated` | `subscription` | Assinatura reativada | sem equivalente | A Chargefy não reativa assinatura `canceled`. Cancelamento agendado desfeito chega como `subscription.updated`. Retomada de pausa chega como `subscription.resumed`. Reativar de verdade é criar outra assinatura, que emite `subscription.created` |
| `charge_created` | `charge` | Cobrança emitida | `payment.intent.created` | Registrar o pagamento em aberto. Em assinatura, prefira `invoice.finalized`, que traz o link da fatura |
| `charge_rejected` | `charge` | Cobrança rejeitada | `charge.failed` | Registrar a tentativa recusada. Em assinatura, trate `invoice.payment.failed` para avisar o cliente. Não cancele na primeira falha |
| `charge_refunded` | `charge` | Cobrança estornada | `charge.refunded` | Registrar o reembolso. O andamento chega em `refund.created`, `refund.updated` e `refund.failed` |
| `charge_canceled` | `charge` | Cobrança cancelada | `payment.intent.canceled` | Marcar o pagamento como cancelado |
| `bill_created` | `bill` | Fatura emitida | `invoice.finalized` | Registrar a fatura aberta e o link `hosted_invoice_url`. `invoice.created` chega antes, com a fatura ainda em `draft` |
| `bill_paid` | `bill` | Fatura paga | `invoice.paid` | Liberar ou renovar o acesso. Em venda avulsa sem fatura, o evento é `payment.intent.succeeded` |
| `bill_canceled` | `bill` | Fatura cancelada | `invoice.voided` | Marcar a fatura como cancelada |
| `bill_seen` | `bill` | Fatura visualizada pelo cliente | sem equivalente | Remover o ramo do handler. Se o negócio usa esse dado, registre a visita no próprio sistema |
| `period_created` | `period` | Período criado (novo ciclo) | sem equivalente | A virada de ciclo chega como `subscription.updated`, com `current_period_start` em `data.previous_attributes`, e como `invoice.created` da renovação |
| `issue_created` | `issue` | Pendência gerada: pagamento a menor (`charge_underpay`) ou a maior (`charge_overpay`) | sem equivalente | Remover o ramo. Divergência de valor passa a ser tratada pela conciliação do financeiro |
| `payment_profile_created` | `payment_profile` | Perfil de pagamento criado | `payment.method.attached` | Registrar o `pm_*` do cliente. O cadastro bem-sucedido do cartão também emite `setup.intent.succeeded` |
| `payment_profile_renewed` | `payment_profile` | Perfil de pagamento renovado pela atualização automática de cartões | sem equivalente | Remover o ramo. Atualização automática de cartão na Chargefy: pendência P-09 |
| `message_seen` | `message` | Mensagem da régua visualizada | sem equivalente | Remover o ramo |
| `invoice_issued` | `invoice` (nota fiscal) | Nota fiscal emitida | sem equivalente | A Chargefy não emite nota fiscal. O emissor do cliente passa a ser acionado em `invoice.paid` e devolve o resultado direto ao sistema |
| `test` | nenhum | Teste de URL feito pelo painel | sem equivalente | Remover o ramo. Na Chargefy, o teste é um evento real gerado em modo de teste |

Total: 18 linhas, 17 eventos habilitáveis e o `test`. O evento `test` aparece no README do SDK PHP da Vindi, não no artigo de webhooks. A página atual de payloads não lista `payment_profile_renewed`: confira no painel da Vindi quais eventos a conta tem habilitados.

Eventos da Chargefy sem origem na Vindi que o handler novo precisa conhecer:

| Evento na Chargefy | Por que assinar |
| --- | --- |
| `subscription.updated` | Mudança de status (`past_due`, `unpaid`, `paused`), troca de plano, cancelamento agendado |
| `subscription.trial.will.end` | Lembrete de fim de trial. A Vindi não tem trial |
| `invoice.payment.failed` | Falha de cobrança de fatura de assinatura. Chega também sem tentativa, quando a renovação começa sem cartão salvo |
| `subscription.paused` e `subscription.resumed` | Pausa e retomada de cobrança |
| `charge.dispute.created` e `charge.dispute.closed` | Disputa aberta e encerrada. A lista de eventos da Vindi não tem evento de disputa |
| `payment.method.detached` | Cartão desvinculado do cliente |
| `customer.updated` | Dados do cliente alterados, inclusive pelo portal do cliente |

A Chargefy não aceita curinga (`charge.*`). Cadastre cada tipo exato.

## 3. Comparação do transporte

| Item | Vindi | Chargefy |
| --- | --- | --- |
| Método e formato | `POST` com JSON | `POST` com JSON |
| Cabeçalhos | `Content-Type: application/json; charset=UTF-8` e `User-Agent: Vindi-Hookshot/1.0` | `webhook-id`, `webhook-timestamp`, `webhook-signature`, `content-type: application/json` e `user-agent: chargefy.io webhooks` |
| Envelope | `event.type`, `event.created_at`, `event.data.<objeto>` | `id`, `object`, `type`, `created_at`, `livemode`, `organization`, `request.id`, `data.object`, `data.previous_attributes` |
| ID do evento | Não há no formato documentado (pendência P-17) | `id` no formato `evt_*`, igual ao cabeçalho `webhook-id` |
| Assinatura do corpo | Não há | HMAC-SHA-256 no padrão Standard Webhooks. Chave: os bytes do segredo `whsec_*` depois de decodificar o base64. Mensagem: `webhook-id`, ponto, `webhook-timestamp`, ponto, corpo bruto |
| Autenticidade | Usuário e senha na URL (HTTP Basic) ou parâmetro secreto na URL. Certificado cliente (TLS mútuo) opcional. Lista de IPs de envio publicada | A assinatura acima |
| Tolerância de tempo | Não há | 5 minutos para mais ou para menos em `webhook-timestamp` (300 segundos) |
| Prazo de resposta | 20 segundos | 20 segundos |
| Resposta de sucesso | 2XX. Redirecionamento 3XX conta como falha | 2xx. 3xx, 4xx, 5xx e timeout contam como falha |
| Tentativas | Até 8, em intervalos crescentes, por cerca de 48 horas, segundo o artigo de webhooks. De 1 a 10 envios, segundo o artigo de boas práticas (pendência P-17) | Produção: 9 no total em cerca de 3 dias, com esperas de 1 minuto, 5 minutos, 30 minutos, 2 horas, 6 horas, 12 horas, 24 horas e 24 horas, cada uma com variação de 10%. Teste: 4 no total em cerca de 7 horas, com esperas de 5 minutos, 1 hora e 6 horas |
| Depois das tentativas | O evento é descartado. O reenvio é manual | Falha permanente, com reenvio manual pelo Dashboard e recuperação por `GET /v1/events` com `delivery_success=false` |
| Retenção do evento | Sem reenvio depois de uma resposta 2XX | O evento e o corpo ficam guardados sem prazo de expiração |
| Ordem | Não garantida | Não garantida entre eventos diferentes |
| Repetição | Sim, em reenvio | Sim: entrega ao menos uma vez |
| Chave para deduplicar | `event.type`, mais o ID do objeto, mais `event.created_at` | `id` do evento |
| Limite no corpo | `bill_paid` e `bill_canceled` trazem até 10 cobranças | `data.object` é o objeto público completo no instante do evento |
| Endpoint com falha | Webhook com 100% de falha nos últimos 30 dias é inativado | "Falhando" depois de 6 horas sem entrega bem-sucedida. Desligado depois de 68 horas |
| Cadastro do endpoint | Painel, em Configurações, Webhooks. A Vindi faz uma requisição de teste e só salva se a URL responder 2XX | Dashboard, em Developers, Webhooks, ou `POST /v1/webhook-endpoints` |
| Portas e protocolo | HTTP ou HTTPS, só portas 80 e 443 | Só HTTPS, URL pública, sem redirecionamento |
| Ambientes | Um cadastro por conta. O sandbox é uma conta separada | Um endpoint por ambiente. Endpoint de teste só recebe evento de teste |

## 4. O envelope, lado a lado

Vindi, evento `bill_paid` (reduzido). O valor vem em reais, como texto, e as datas no fuso da conta.

```json
{
  "event": {
    "type": "bill_paid",
    "created_at": "2026-12-20T09:14:03.120-03:00",
    "data": {
      "bill": {
        "id": 9120045,
        "amount": "149.9",
        "status": "paid",
        "customer": { "id": 1042873, "name": "Cliente Exemplo", "email": "cliente@example.com" },
        "subscription": { "id": 553117 }
      }
    }
  }
}
```

Chargefy, evento `invoice.paid` (reduzido). O valor vem em centavos e as datas em UTC.

```json
{
  "id": "evt_ye8uF8iDV9Gz1Qt9",
  "object": "event",
  "type": "invoice.paid",
  "created_at": "2026-12-20T12:14:03Z",
  "livemode": false,
  "organization": "org_2iR31EzUBygEbMbD",
  "data": {
    "object": {
      "id": "inv_9aQauDS1jKeg22Hx",
      "object": "invoice",
      "amount_paid": 14990,
      "status": "paid",
      "customer": "cus_ESYjFSb97WsTEvsC",
      "subscription": "sub_ai6C2jrVwuXADkpJ"
    }
  }
}
```

O que muda no código que lê o evento:

| Leitura | Vindi | Chargefy |
| --- | --- | --- |
| Tipo | `body.event.type` | `body.type` |
| Objeto | `body.event.data.bill` | `body.data.object` |
| Cliente | `body.event.data.bill.customer.id` (inteiro) | `body.data.object.customer` (texto `cus_*`) |
| Assinatura | `body.event.data.bill.subscription.id` | `body.data.object.subscription` (texto `sub_*`) |
| Valor | `"149.9"`, reais em texto | `14990`, centavos em inteiro |
| Ambiente | Pela conta que enviou | `body.livemode` |
| O que mudou | Não informado | `body.data.previous_attributes`, quando presente |

## 5. Verificar a assinatura da Chargefy

Verifique antes de ler o corpo como JSON. Use o corpo bruto: qualquer nova serialização invalida a assinatura. Qualquer biblioteca compatível com Standard Webhooks faz esta verificação. A versão abaixo usa só o módulo `node:crypto`.

```typescript
import { createHmac, timingSafeEqual } from "node:crypto";

const TOLERANCIA_SEGUNDOS = 300;

export function assinaturaValida(
  corpoBruto: string,
  cabecalhos: { id?: string; timestamp?: string; assinatura?: string },
  segredo: string, // valor de CHARGEFY_WEBHOOK_SECRET, no formato whsec_*
): boolean {
  const { id, timestamp, assinatura } = cabecalhos;
  if (!id || !timestamp || !assinatura) return false;

  const agora = Math.floor(Date.now() / 1000);
  if (Math.abs(agora - Number(timestamp)) > TOLERANCIA_SEGUNDOS) return false;

  const chave = Buffer.from(segredo.replace(/^whsec_/, ""), "base64");
  const esperado = createHmac("sha256", chave)
    .update(`${id}.${timestamp}.${corpoBruto}`)
    .digest();

  // O cabeçalho pode trazer várias assinaturas separadas por espaço.
  return assinatura.split(" ").some((parte) => {
    const recebido = Buffer.from(parte.replace(/^v1,/, ""), "base64");
    return recebido.length === esperado.length && timingSafeEqual(recebido, esperado);
  });
}
```

Rota mínima, com deduplicação e resposta rápida:

```typescript
// Exemplo com Express. A rota precisa receber o corpo bruto.
app.post("/webhooks/chargefy", express.raw({ type: "application/json" }), async (req, res) => {
  const corpoBruto = req.body.toString("utf8");
  const ok = assinaturaValida(
    corpoBruto,
    {
      id: req.header("webhook-id"),
      timestamp: req.header("webhook-timestamp"),
      assinatura: req.header("webhook-signature"),
    },
    process.env.CHARGEFY_WEBHOOK_SECRET ?? "",
  );
  if (!ok) return res.status(401).end();

  const evento = JSON.parse(corpoBruto);
  // Grava evento.id com restrição de unicidade. Se já existe, responde 200 e para.
  const novo = await registrarEvento(evento.id, evento.type, corpoBruto);
  if (novo) await fila.publicar(evento);
  return res.status(200).end();
});
```

`registrarEvento` e `fila.publicar` são funções do projeto do cliente. A primeira grava em uma tabela com chave única em `evento.id`. A segunda entrega o evento para processamento fora da requisição.

Teste que a fase 4 exige: envie a mesma requisição com um caractere trocado no corpo. A rota precisa responder `401`.

## 6. Regras para decidir acesso

O handler da Vindi decide acesso por fatura e por assinatura. Mantenha a mesma função de negócio nos dois handlers e troque só a leitura do evento.

| Decisão | Na Vindi | Na Chargefy |
| --- | --- | --- |
| Liberar ou renovar | `bill_paid` | `invoice.paid`. Leia a assinatura e libere até `current_period_end` |
| Avisar falha de cobrança | `charge_rejected` | `invoice.payment.failed` |
| Aplicar carência | `subscription.overdue_since` preenchido, lido pela API | `subscription.updated` com `status` igual a `past_due` |
| Suspender | Regra do sistema sobre o atraso | `subscription.updated` com `status` igual a `unpaid`, quando a ação final da recuperação é marcar a assinatura como não paga. Se a ação final for cancelar, chega `subscription.canceled` |
| Encerrar | `subscription_canceled` | `subscription.canceled` |
| Reembolso | `charge_refunded` | `charge.refunded` |

Três regras que evitam erro de estado:

- Evento é retrato de um instante e chega fora de ordem. Antes de uma transição final (encerrar, suspender), busque o recurso pelo ID e use o estado atual.
- Não deixe um evento de falha rebaixar um pagamento que já está `succeeded` nem uma fatura que já está `paid`.
- Assinatura importada sem cartão nasce com `collection_method` igual a `send_invoice`. No primeiro ciclo chegam `invoice.created` e `invoice.finalized` antes da data da âncora, e `invoice.paid` só quando o cliente pagar. Enquanto a fatura está aberta e no prazo, a assinatura segue `active`. Vencida, passa a `past_due`.

## 7. Dois handlers em paralelo

1. **Rotas separadas.** Uma rota por plataforma. Não misture a leitura dos dois envelopes na mesma função.
2. **Autenticação de cada uma.** A rota da Vindi mantém o usuário e senha ou o parâmetro secreto que já usa. A rota da Chargefy verifica a assinatura.
3. **Regra de dono.** Cada cliente tem uma plataforma dona, lida do de-para. O handler da Vindi ignora e registra o evento de cliente cuja linha `customer` está com `status` igual a `virado`. O handler da Chargefy ignora e registra o evento de cliente que ainda não virou.
4. **Marque antes de cancelar.** Cancelar a assinatura na Vindi durante a virada dispara `subscription_canceled`. Com `cancel_bills` verdadeiro, dispara também `bill_canceled`. Grave `virado` no de-para antes do cancelamento, senão o handler antigo corta o acesso do cliente.
5. **Mesma função de negócio.** Os dois handlers chamam as mesmas funções (`liberarAcesso`, `encerrarAcesso`), com o cliente interno como argumento.
6. **Deduplicação.** Na Chargefy, por `id` do evento. Na Vindi, por `event.type`, ID do objeto e `event.created_at`.
7. **Resposta rápida.** Responda 2xx em menos de 20 segundos nas duas rotas. Grave o evento e processe fora da requisição.

Exemplo de regra de dono no handler da Vindi:

```typescript
type DonoDoCliente = "vindi" | "chargefy";

async function donoDoCliente(idClienteVindi: number): Promise<DonoDoCliente> {
  const linha = await dePara.buscar("customer", String(idClienteVindi));
  return linha?.status === "virado" ? "chargefy" : "vindi";
}

async function tratarEventoVindi(corpo: any): Promise<void> {
  const tipo: string = corpo.event.type;
  const objeto = Object.values(corpo.event.data)[0] as any;
  const idCliente: number | undefined = objeto?.customer?.id;

  if (idCliente && (await donoDoCliente(idCliente)) === "chargefy") {
    await registrarIgnorado("vindi", tipo, idCliente); // só registra, não age
    return;
  }
  await despacharVindi(tipo, objeto);
}
```

## 8. Job diário de reconciliação

O webhook pode falhar dos dois lados. Um job por dia compara o estado das plataformas com o estado local e corrige a diferença. Rode enquanto as duas plataformas conviverem e por 30 dias depois da última coorte (Sugestão inicial, ajuste com o usuário).

Lado da Chargefy, para clientes virados:

1. Liste os eventos que nenhum endpoint recebeu: `GET /v1/events` com `delivery_success=false` e `created_at[gte]` igual ao instante da última execução. Processe cada um pela mesma função do handler. A deduplicação por `id` evita efeito repetido.
2. Liste as assinaturas em atraso: `GET /v1/subscriptions` com `status=past_due`. Compare com o acesso local.
3. Liste as faturas pagas desde a última execução: `GET /v1/invoices` com `status=paid` e `created_at[gte]`. Toda fatura paga precisa ter o acesso liberado.

Lado da Vindi, para clientes que ainda não viraram:

1. Liste as faturas alteradas desde a última execução, com `query` igual a `updated_at>=<data>`, ordenadas por `id`. Compare `status` com o estado local.
2. Liste as assinaturas canceladas desde a última execução, com `query` igual a `status=canceled updated_at>=<data>`.

Cruzamento entre as duas, a verificação que mais importa:

- Nenhum cliente pode ter assinatura `active` na Vindi e assinatura `active` ou `trialing` na Chargefy para o mesmo produto, depois da virada da coorte dele. Se houver, pare a próxima coorte e trate como incidente de cobrança dupla.

Saída do job: uma linha por divergência, com o ID da Vindi, o ID da Chargefy e a ação tomada. Divergência que o job não resolve sozinho vai para a pessoa responsável definida no plano.

## 9. Cadastro do endpoint na Chargefy

Pelo Dashboard: Developers, Webhooks, Novo endpoint. Informe a URL, o nome e os eventos. O segredo aparece na página do endpoint.

Pela API, `POST /v1/webhook-endpoints` com `url` e `events` (os dois obrigatórios):

```bash
curl -sS -X POST "https://api.chargefy.io/v1/webhook-endpoints" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-vindi-webhook-endpoint-producao" \
  -d '{
    "url": "https://app.example.com/webhooks/chargefy",
    "name": "Migracao Vindi",
    "events": [
      "subscription.created",
      "subscription.updated",
      "subscription.canceled",
      "invoice.finalized",
      "invoice.paid",
      "invoice.payment.failed",
      "invoice.voided",
      "charge.failed",
      "charge.refunded",
      "payment.intent.succeeded",
      "payment.method.attached"
    ]
  }'
```

A resposta traz o `secret` do endpoint. Guarde em `CHARGEFY_WEBHOOK_SECRET` e não imprima. Ajuste a lista de eventos ao que o inventário mostrou: assine só o que o handler trata.

Em plataforma, com Chargefy for Platforms, um endpoint com `events_from` igual a `platform` recebe os eventos das organizações filhas. O campo `organization` na raiz do evento diz de qual organização ele veio.

## 10. Pendências deste arquivo

- P-09: atualização automática de cartão na Chargefy, que substituiria `payment_profile_renewed`.
- P-17: quantas tentativas de webhook a Vindi faz (8 ou 10) e se existe identificador único por entrega.
- P-21: se a importação de assinatura ativa ou em trial emite `subscription.created`.
