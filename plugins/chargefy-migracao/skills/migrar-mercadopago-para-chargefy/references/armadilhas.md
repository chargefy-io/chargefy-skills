# Armadilhas da migração

## Para que serve

Listar os erros que mais aparecem ao trocar o Mercado Pago pela Chargefy, cada um com sintoma, causa, forma de detectar, correção e um exemplo com valores dos dois lados.

## Quando ler

Na Fase 2 (mapeamento), antes de reescrever código. Na Fase 4 (sandbox), como roteiro de testes. Na Fase 7 (virada por coortes), sempre que o relatório de verificação apontar divergência.

## Resumo

- A armadilha número um é o valor: o Mercado Pago trabalha com decimal em reais e a Chargefy com inteiro em centavos. R$ 149,90 é `149.90` na origem e `14990` na Chargefy.
- Erros de valor e de data não devolvem erro de API: o número errado é aceito e só aparece na cobrança. Por isso cada um tem um teste em sandbox.
- No webhook mudam três coisas ao mesmo tempo: o corpo (de ID para objeto completo), a assinatura (de `x-signature` para `webhook-signature`) e o que é assinado (o corpo bruto passa a entrar).
- Na importação, duplicata e cobrança em dobro vêm de três fontes: chave de idempotência com mais de 24 horas, e-mail que não é único na Chargefy e assinatura que continua ativa na origem.
- Cada armadilha tem um código (`A-01` a `A-30`) para citar no plano e no relatório de verificação.

## Sumário

1. Valores: A-01 a A-04
2. Identificadores e datas: A-05 a A-08
3. Status e pagamentos: A-09 a A-12
4. Webhooks: A-13 a A-17
5. Chamadas à API: A-18 a A-21
6. Importação: A-22 a A-27
7. Virada: A-28 a A-30
8. Pendências deste arquivo

## 1. Valores

### A-01: valor em reais enviado onde a Chargefy espera centavos

- **Sintoma:** a cobrança sai 100 vezes menor. Uma venda de R$ 100,00 aparece como R$ 1,00.
- **Causa:** o campo `transaction_amount` do Mercado Pago é decimal em reais. Os campos `amount` e `unit_amount` da Chargefy são inteiros em centavos. Um valor redondo passa pela validação porque já é inteiro.
- **Como detectar:** em sandbox, crie um pagamento de R$ 100,00 e leia `amount` na resposta: precisa ser `10000`. Procure no código toda atribuição a `amount` e a `unit_amount` que não passe pela função de conversão.
- **Correção:** converta em um único ponto do código, com uma função testada, e proíba a conversão espalhada.
- **Exemplo:** origem `"transaction_amount": 149.90` (R$ 149,90). Chargefy `"amount": 14990`. Enviar `"amount": 100` para uma venda de R$ 100,00 cobra R$ 1,00.

### A-02: truncar em vez de arredondar ao multiplicar por 100

- **Sintoma:** algumas cobranças saem com 1 centavo a menos. O relatório de verificação mostra divergência de valor em parte das assinaturas.
- **Causa:** números decimais em ponto flutuante não são exatos. `19.99 * 100` resulta em `1998.9999999999998`. Truncar (`parseInt`, `Math.trunc`, `int()`) dá `1998`.
- **Como detectar:** teste a função de conversão com `19.99`, `299.90`, `0.29` e `1.15`. Os resultados corretos são `1999`, `29990`, `29` e `115`.
- **Correção:** arredonde uma única vez: `Math.round(valor * 100)` em JavaScript, `round(valor * 100)` em Python, ou use tipo decimal. Depois disso, trabalhe só com o inteiro.
- **Exemplo:** origem `"transaction_amount": 19.99`. Com truncamento, a Chargefy recebe `1998` (R$ 19,98). Com arredondamento, recebe `1999` (R$ 19,99).

### A-03: valor em texto na API de Orders convertido com `parseInt`

- **Sintoma:** vendas vindas de código que usava a API de Orders saem sem os centavos e 100 vezes menores.
- **Causa:** a API de Orders do Mercado Pago devolve e recebe valor como texto decimal (`"149.90"`). `parseInt("149.90")` devolve `149`.
- **Como detectar:** procure no código `total_amount` e `transactions.payments.amount`. Teste a conversão com `"149.90"` e `"1250.00"`: os resultados corretos são `14990` e `125000`.
- **Correção:** use a mesma função de conversão dos outros valores, que aceita número ou texto e arredonda uma vez: `Math.round(Number("149.90") * 100)` devolve `14990`. Nunca aplique `parseInt` direto no texto.
- **Exemplo:** origem `"total_amount": "149.90"`. Chargefy `"amount": 14990`. Com `parseInt` direto, a Chargefy receberia `149` (R$ 1,49).

### A-04: assinatura com valor diferente do valor do plano

- **Sintoma:** depois da virada, parte dos clientes é cobrada por um valor diferente do que pagava.
- **Causa:** no Mercado Pago o valor de uma assinatura pode ser alterado em `auto_recurring.transaction_amount` sem mudar o plano. Importar todas as assinaturas de um plano com o mesmo `price` ignora esses ajustes.
- **Como detectar:** para cada assinatura exportada, compare `auto_recurring.transaction_amount` com o valor do `preapproval_plan` de `preapproval_plan_id`. Conte quantas diferem.
- **Correção:** crie um `price` para cada combinação de plano e valor em uso, com `metadata.source_id` igual a `<id do plano>-<valor em centavos>`, e aponte cada assinatura para o `price` do valor que ela paga hoje.
- **Exemplo:** plano `2c9380848e5d6c7b018e5d6c7b8a9f01` com `49.90`; uma assinatura dele foi ajustada para `39.90`. Na Chargefy são dois preços: `unit_amount: 4990` e `unit_amount: 3990`.

## 2. Identificadores e datas

### A-05: coluna numérica para guardar o ID do pagamento

- **Sintoma:** erro de tipo ao gravar o ID da Chargefy no banco, ou ID gravado como `0` ou `null`.
- **Causa:** `payment.id` do Mercado Pago é inteiro. Os IDs da Chargefy são texto com prefixo.
- **Como detectar:** liste as colunas que guardam IDs do Mercado Pago e o tipo de cada uma. O script de inventário aponta os arquivos de schema e de migração de banco.
- **Correção:** crie colunas de texto novas para os IDs da Chargefy e uma coluna com o provedor dono do registro. Mantenha as colunas antigas durante a convivência.
- **Exemplo:** origem `87654321098` (inteiro). Chargefy `pi_D5wK8mR2xT7nQ4Vb` (texto de 19 caracteres).

### A-06: comparar datas como texto

- **Sintoma:** o relatório de verificação acusa divergência em todas as assinaturas, ou a próxima cobrança cai um dia depois do esperado.
- **Causa:** o Mercado Pago devolve datas com offset (`-04:00`). A Chargefy devolve o mesmo instante em UTC, com `Z`. Os textos são diferentes e o dia do calendário pode mudar.
- **Como detectar:** converta os dois lados para instante e compare. Teste com um horário noturno, que muda de dia em UTC.
- **Correção:** converta para UTC antes de enviar e antes de comparar. Nunca compare o texto nem só a parte da data.
- **Exemplo:** origem `"next_payment_date": "2027-01-10T22:30:00.000-04:00"`. Chargefy `"current_period_end": "2027-01-11T02:30:00Z"`. É o mesmo instante, com dia 10 de um lado e dia 11 do outro.

### A-07: data sem fuso enviada à Chargefy

- **Sintoma:** a criação devolve `400`.
- **Causa:** a Chargefy exige instante completo, com `Z` ou offset numérico. Só a data (`2027-01-10`) ou data e hora sem fuso (`2027-01-10T14:00:00`) são recusadas.
- **Como detectar:** procure no código formatações de data que cortam a hora, como `toISOString().slice(0, 10)` ou `strftime("%Y-%m-%d")`.
- **Correção:** envie sempre o instante em UTC no formato `2027-01-10T14:00:00Z`.
- **Exemplo:** origem `"start_date": "2027-01-10T10:00:00.000-04:00"`. Chargefy aceita `"2027-01-10T14:00:00Z"` e recusa `"2027-01-10"`.

### A-08: `billing_cycle_anchor` no passado

- **Sintoma:** a importação de uma assinatura devolve `400` e nada é criado.
- **Causa:** a exportação foi feita dias antes. Entre a exportação e a importação, a assinatura renovou na origem e `next_payment_date` exportado já passou.
- **Como detectar:** antes de cada `POST /v1/subscriptions`, compare a data exportada com o horário atual. Conte quantas linhas da coorte têm data no passado.
- **Correção:** releia a assinatura na origem com `GET https://api.mercadopago.com/preapproval/{id}` imediatamente antes de importar e use o `next_payment_date` da releitura.
- **Exemplo:** exportado em 2026-12-14 com `next_payment_date` `2026-12-20T10:00:00.000-04:00`. Importado em 2026-12-22: `billing_cycle_anchor` `2026-12-20T14:00:00Z` está no passado. Depois da releitura, a data correta é `2027-01-20T14:00:00Z`.

## 3. Status e pagamentos

### A-09: comparar o status com o texto da origem

- **Sintoma:** pedidos pagos nunca são liberados, ou o cancelamento não é reconhecido.
- **Causa:** os valores mudam. `approved` vira `succeeded`. O cancelamento muda de grafia: `cancelled` no Mercado Pago, `canceled` na Chargefy.
- **Como detectar:** procure no código os textos `approved`, `in_process`, `rejected`, `cancelled`, `authorized`, `refunded`, `charged_back` e `in_mediation`.
- **Correção:** reescreva cada comparação com a tabela de status do mapeamento. Não crie uma função que traduz o status da Chargefy de volta para o da origem: ela esconde os casos sem equivalente.
- **Exemplo:** origem `"status": "approved", "status_detail": "accredited"`. Chargefy `"status": "succeeded"`. Origem `"status": "cancelled"`. Chargefy `"status": "canceled"`.

### A-10: esperar um evento de cancelamento quando o Pix vence

- **Sintoma:** pedidos ficam para sempre em aguardando pagamento.
- **Causa:** no Mercado Pago um Pix vencido leva o pagamento a `cancelled`, com `status_detail` igual a `expired`. Na Chargefy o pagamento não é cancelado: volta a `requires_payment_method`, com `next_action` igual a `null`, e o evento é `payment.intent.updated`.
- **Como detectar:** em sandbox, gere um Pix, deixe vencer e veja qual evento chega e qual é o `status` do objeto.
- **Correção:** trate `payment.intent.updated` com `status` igual a `requires_payment_method`. Gere outro código com `POST /v1/payment-intents/{id}/regenerate_pix` ou cancele o pagamento com `POST /v1/payment-intents/{id}/cancel`, pelo prazo comercial do projeto. Em checkout hospedado, trate `checkout.session.async.payment.failed`.
- **Exemplo:** origem, validade padrão de 24 horas, definida por `date_of_expiration`; no vencimento, `"status": "cancelled"`. Chargefy, o código vale 15 minutos, com o horário em `next_action.pix_display_qr_code.expires_at`; no vencimento, `"status": "requires_payment_method"`.

### A-11: criar boleto pelo endpoint de pagamento

- **Sintoma:** a criação do pagamento com boleto é recusada pela API.
- **Causa:** no Mercado Pago o boleto é um `payment` com `payment_method_id` igual a `bolbradesco`. Na Chargefy, `POST /v1/payment-intents` aceita `credit_card` e `pix` em `payment_method_types`. Boleto sai por Checkout Session hospedada ou por fatura.
- **Como detectar:** procure `bolbradesco` e `ticket` no código.
- **Correção:** para venda avulsa, use Checkout Session com `boleto` em `payment_method_types`. Para cobrança recorrente, use a fatura e `POST /v1/invoices/{id}/issue_boleto`.
- **Exemplo:** origem `"payment_method_id": "bolbradesco"` em `POST https://api.mercadopago.com/v1/payments`. Chargefy `"payment_method_types": ["boleto"]` em `POST /v1/checkout-sessions`.

### A-12: reembolsar na Chargefy uma venda feita no Mercado Pago

- **Sintoma:** o atendimento não encontra uma venda antiga no Dashboard da Chargefy, e não existe `pi_...` para enviar no reembolso.
- **Causa:** o histórico não é importado. O pagamento existe só no Mercado Pago, que aceita reembolso até 180 dias depois da aprovação.
- **Como detectar:** antes de reembolsar, leia o provedor dono do pedido no banco do projeto.
- **Correção:** mantenha a rotina de reembolso do Mercado Pago e as credenciais dele durante a convivência. Escolha a rotina pelo provedor dono do pedido.
- **Exemplo:** pagamento `87654321098`, aprovado em 2026-11-20: reembolso com `POST https://api.mercadopago.com/v1/payments/87654321098/refunds` até 2027-05-19. Pagamento `pi_D5wK8mR2xT7nQ4Vb`: reembolso com `POST /v1/refunds` e `"payment_intent": "pi_D5wK8mR2xT7nQ4Vb"`.

## 4. Webhooks

### A-13: manter a consulta à API dentro do handler

- **Sintoma:** respostas `429` com `rate_limit_exceeded` em horários de pico de eventos.
- **Causa:** a notificação do tópico `payment` do Mercado Pago traz só o ID, e o handler consulta `GET https://api.mercadopago.com/v1/payments/{id}`. O evento da Chargefy já traz o objeto completo em `data.object`. Manter a consulta gasta cota de leitura, que inclui um limite de 12 consultas idênticas por minuto.
- **Como detectar:** procure chamadas `GET` dentro do handler de webhook.
- **Correção:** leia `data.object` e `data.previous_attributes`. Consulte a API só quando a ordem dos eventos importa para a decisão.
- **Exemplo:** origem `{"action": "payment.updated", "data": {"id": "87654321098"}}`. Chargefy `{"type": "payment.intent.succeeded", "data": {"object": {"id": "pi_D5wK8mR2xT7nQ4Vb", "amount": 14990, "status": "succeeded"}}}`.

### A-14: validar a assinatura do webhook com a regra da origem

- **Sintoma:** toda entrega da Chargefy é recusada pelo handler com assinatura inválida.
- **Causa:** três diferenças. O header muda de `x-signature` (`ts=...,v1=<hexadecimal>`) para `webhook-signature` (`v1,<base64>`). O texto assinado muda de `id:<data.id>;request-id:<x-request-id>;ts:<ts>;` para `<webhook-id>.<webhook-timestamp>.<corpo bruto>`. A chave do HMAC passa a ser o resultado de decodificar em base64 o que vem depois de `whsec_`, e não o texto do segredo.
- **Como detectar:** gere uma entrega de teste assinada com a regra da seção 3 de `references/mapeamento-de-webhooks.md` e envie ao handler. A resposta precisa ser `2xx`. Altere um caractere do corpo e repita: a resposta precisa ser `400`.
- **Correção:** escreva um validador novo para a rota da Chargefy. Leia o corpo bruto antes de qualquer interpretação de JSON: reserializar o corpo muda os bytes e invalida a assinatura. Recuse `webhook-timestamp` com mais de 5 minutos de diferença.
- **Exemplo:** origem `x-signature: ts=1797271200,v1=<64 caracteres hexadecimais>`. Chargefy `webhook-signature: v1,<44 caracteres em base64>`, com `webhook-id: evt_K2mR5xT8nQ4vB7Wp` e `webhook-timestamp: 1797271200` (2026-12-14T18:00:00Z).

### A-15: processar o mesmo evento duas vezes

- **Sintoma:** o cliente recebe dois e-mails de confirmação, ou o acesso é renovado duas vezes.
- **Causa:** a entrega da Chargefy é de pelo menos uma vez. Resposta fora de `2xx` ou depois de 20 segundos gera nova tentativa, até 9 em produção.
- **Como detectar:** reenvie o mesmo evento pelo Dashboard e confira que o efeito acontece uma vez.
- **Correção:** grave `event.id` em uma tabela com chave única antes de processar. ID repetido responde `200` e para. Responda `2xx` antes do trabalho demorado e mova esse trabalho para uma fila.
- **Exemplo:** origem, deduplicação pelo `id` da notificação e resposta `200` ou `201` em até 22 segundos. Chargefy, deduplicação por `event.id` (`evt_K2mR5xT8nQ4vB7Wp`), igual ao header `webhook-id`, e resposta `2xx` em até 20 segundos.

### A-16: depender da ordem de chegada dos eventos

- **Sintoma:** uma assinatura cancelada volta a aparecer como ativa no sistema do cliente.
- **Causa:** a Chargefy não garante ordem entre eventos diferentes. Um `subscription.updated` antigo pode chegar depois de `subscription.canceled`. Na origem o handler lia o estado atual pela API a cada notificação, o que escondia o problema.
- **Como detectar:** em teste, entregue ao handler dois eventos do mesmo objeto fora de ordem e confira o estado final no banco.
- **Correção:** guarde o `created_at` do último evento aplicado a cada objeto e ignore evento mais antigo. Em decisão irreversível, consulte o objeto na API.
- **Exemplo:** evento `subscription.canceled` com `created_at` `2027-01-10T14:00:05Z` chega antes de `subscription.updated` com `created_at` `2027-01-10T14:00:01Z`. O segundo é ignorado.

### A-17: esperar `payment.method.attached` no recadastro pelo portal

- **Sintoma:** o painel de acompanhamento mostra que ninguém recadastrou o cartão, embora as assinaturas tenham passado a cobrar no cartão.
- **Causa:** cartão salvo pelo portal do cliente não envia `payment.method.created` nem `payment.method.attached`. O evento que chega é `subscription.updated`.
- **Como detectar:** em sandbox, recadastre um cartão pelo link do portal e liste os eventos recebidos.
- **Correção:** acompanhe `subscription.updated` e leia `collection_method` e `default_payment_method` no objeto. Para a contagem, liste as assinaturas pela API e filtre por `metadata.migrated_from`.
- **Exemplo:** antes do recadastro, `"collection_method": "send_invoice", "default_payment_method": null`. Depois, `"collection_method": "charge_automatically", "default_payment_method": "pm_G3tY6bN9kW2xR5Mq"`.

## 5. Chamadas à API

### A-18: paginar com `offset`

- **Sintoma:** a conferência do lote lê só 10 objetos, ou repete a primeira página sem fim.
- **Causa:** o Mercado Pago pagina com `offset` e `limit` e informa `paging.total`. A Chargefy pagina por cursor: `limit` de 1 a 100, com padrão de 10, `starting_after` com o ID do último item e `has_more` na resposta. Não há total nem número de página.
- **Como detectar:** procure `offset`, `paging.total` e `page` no código que lê listas da Chargefy.
- **Correção:** repita a chamada enquanto `has_more` for `true`, passando em `starting_after` o `id` do último item de `data`. Para contar, some os itens lidos.
- **Exemplo:** origem `GET https://api.mercadopago.com/preapproval/search?status=authorized&offset=20&limit=20`. Chargefy `GET /v1/subscriptions?status=active&limit=100&starting_after=sub_L8pX3vN6qR2tW9Ym`.

### A-19: reaproveitar o header de idempotência da origem

- **Sintoma:** uma nova tentativa depois de timeout cria o objeto duas vezes.
- **Causa:** o header do Mercado Pago é `X-Idempotency-Key`. O da Chargefy é `Idempotency-Key`. Com o nome antigo, a requisição não leva chave de idempotência.
- **Como detectar:** repita a mesma criação em sandbox. A segunda resposta precisa trazer o header `Idempotent-Replayed: true` e o mesmo `id`.
- **Correção:** troque o nome do header e use a convenção de chave desta skill na importação.
- **Exemplo:** origem `X-Idempotency-Key: 0d5020ed-1af6-469c-ae06-c3bec19954bb`. Chargefy `Idempotency-Key: mig-mercadopago-customer-470183340-Yk3mQp7RtZ2a9B`.

### A-20: atualizar com `PUT`

- **Sintoma:** as chamadas de atualização falham depois da troca de host.
- **Causa:** o Mercado Pago atualiza com `PUT` (`PUT /v1/payments/{id}`, `PUT /preapproval/{id}`). A Chargefy atualiza com `POST` no endereço do objeto e não tem `PUT` nem `PATCH`. Cancelamento e captura têm endpoint próprio.
- **Como detectar:** procure `PUT` e `PATCH` no cliente HTTP do projeto.
- **Correção:** troque por `POST /v1/<recurso>/{id}`. Para cancelar um pagamento, `POST /v1/payment-intents/{id}/cancel`. Para cancelar uma assinatura, `DELETE /v1/subscriptions/{id}`.
- **Exemplo:** origem `PUT https://api.mercadopago.com/preapproval/2c9380848f1a2b3c018f1a2b3c4d5e6f` com `{"status": "cancelled"}`. Chargefy `DELETE /v1/subscriptions/sub_L8pX3vN6qR2tW9Ym`.

### A-21: enviar `product` ao criar preço

- **Sintoma:** `POST /v1/prices` devolve `400` com `error.param` igual a `product_id`.
- **Causa:** o corpo da criação usa `product_id`. O objeto devolvido usa `product`. Montar a requisição a partir de um objeto de resposta leva ao nome errado.
- **Como detectar:** confira o corpo de cada criação com o contrato OpenAPI, não com um exemplo de resposta.
- **Correção:** envie `product_id`, `currency` e `unit_amount`.
- **Exemplo:** requisição `{"product_id": "prod_H7nB3xW5cY8dKf2M", "currency": "brl", "unit_amount": 4990}`. Resposta `{"id": "price_T2kR9mV4bN7xQ5Lp", "product": "prod_H7nB3xW5cY8dKf2M", "unit_amount": 4990}`.

## 6. Importação

### A-22: repetir a importação depois de 24 horas sem o arquivo de de-para

- **Sintoma:** clientes e assinaturas aparecem em dobro na Chargefy depois de uma retomada.
- **Causa:** a `Idempotency-Key` vale 24 horas. Depois disso, a mesma chave cria outro objeto. O que impede a duplicata é o de-para.
- **Como detectar:** liste os objetos pela API e agrupe por `metadata.source_id`. Mais de um objeto com o mesmo valor é duplicata.
- **Correção:** nunca apague `migracao/de-para-ids.csv` no meio da migração. Na retomada, linha com `id_chargefy` preenchido não é reenviada. Linha `pendente` é procurada na Chargefy por `metadata.source_id` antes de um novo `POST`.
- **Exemplo:** dia 2026-12-14, `POST /v1/customers` com a chave `mig-mercadopago-customer-470183340-Yk3mQp7RtZ2a9B` cria `cus_Q4mT8vK2pLx9RzWn`. Dia 2026-12-16, a mesma chamada sem consulta ao de-para cria um segundo cliente.

### A-23: contar com e-mail único

- **Sintoma:** dois clientes com o mesmo e-mail na Chargefy, cada um com parte das assinaturas.
- **Causa:** no Mercado Pago, criar um `customer` com e-mail repetido devolve o erro `101: the customer already exist`. Na Chargefy o e-mail não é único: a segunda criação é aceita.
- **Como detectar:** liste os clientes e agrupe por `email`.
- **Correção:** a unicidade é responsabilidade do de-para. Antes de criar, procure com `GET /v1/customers?email=` quando a linha não tiver `id_chargefy`.
- **Exemplo:** origem, segundo `POST https://api.mercadopago.com/v1/customers` com `cliente.teste@example.com` devolve `400`. Chargefy, segundo `POST /v1/customers` com o mesmo e-mail devolve `200` e um `cus_...` novo.

### A-24: documento repetido entre clientes da origem

- **Sintoma:** `POST /v1/customers` devolve `409` com `customer_document_exists`.
- **Causa:** na Chargefy o `document` é único por organização. Na origem, dois cadastros com e-mails diferentes podem ter o mesmo CPF.
- **Como detectar:** agrupe a exportação de clientes por `identification.number` antes de importar.
- **Correção:** localize o cliente existente com `GET /v1/customers?document=` e reutilize o ID. Grave as duas linhas no de-para apontando para o mesmo `cus_...`, com a observação `documento repetido`.
- **Exemplo:** origem, clientes `470183340-Yk3mQp7RtZ2a9B` e `470183340-Bn5tRq8WxZ3c7D` com o mesmo CPF de teste `52998224725`. Chargefy, os dois apontam para `cus_Q4mT8vK2pLx9RzWn`.

### A-25: esperar `payer_email` na leitura da assinatura

- **Sintoma:** a criação de clientes falha com `400 parameter_missing` e `error.param` igual a `email`.
- **Causa:** `payer_email` é campo de criação e filtro de busca do `preapproval`. A resposta de leitura traz `payer_id`, não o e-mail.
- **Como detectar:** conte, na exportação de assinaturas, quantas linhas têm e-mail.
- **Correção:** obtenha o e-mail no banco do projeto, cruzando por `external_reference`, por `payer_id` ou pelo `id` da assinatura.
- **Exemplo:** origem `{"id": "2c9380848f1a2b3c018f1a2b3c4d5e6f", "payer_id": 1054464758}`, sem e-mail. Chargefy exige `{"email": "cliente.teste@example.com"}` em `POST /v1/customers`.

### A-26: enviar `collection_method` ao importar assinatura em teste grátis

- **Sintoma:** a importação de assinaturas em teste grátis devolve `400`.
- **Causa:** `collection_method: "send_invoice"` não aceita trial. Na importação sem cartão a assinatura já fica em `send_invoice` sem que o campo seja enviado.
- **Como detectar:** procure `collection_method` no corpo montado pelo importador.
- **Correção:** não envie `collection_method` nem `default_payment_method` quando não há cartão salvo na Chargefy.
- **Exemplo:** corpo aceito `{"customer": "cus_Q4mT8vK2pLx9RzWn", "items": [{"price": "price_T2kR9mV4bN7xQ5Lp"}], "backdate_start_date": "2026-12-10T14:00:00Z", "trial_end": "2027-01-10T14:00:00Z", "proration_behavior": "none"}`. O mesmo corpo com `"collection_method": "send_invoice"` é recusado.

### A-27: atualizar `metadata` com uma chave só

- **Sintoma:** depois de uma atualização, a conferência do lote não encontra mais o objeto.
- **Causa:** na atualização, `metadata` substitui o objeto inteiro. Enviar só a chave nova apaga `migrated_from`, `source_id`, `source_object` e `migration_batch`.
- **Como detectar:** releia o objeto depois de qualquer atualização e confira as quatro chaves.
- **Correção:** leia a `metadata` atual, acrescente a chave nova e envie o conjunto completo.
- **Exemplo:** enviar `{"metadata": {"cartao_recadastrado": "true"}}` em `POST /v1/subscriptions/sub_L8pX3vN6qR2tW9Ym` deixa a assinatura só com essa chave. O corpo correto repete as quatro chaves de rastreio e acrescenta a nova.

## 7. Virada

### A-28: importar na Chargefy e deixar a assinatura ativa na origem

- **Sintoma:** o cliente é cobrado duas vezes no mesmo ciclo.
- **Causa:** a importação não desliga nada no Mercado Pago. Com a origem em `authorized` e a Chargefy em `active`, as duas cobram na data da renovação.
- **Como detectar:** antes de `next_payment_date`, liste as assinaturas da coorte que ainda estão `authorized` na origem. O número precisa ser `0`.
- **Correção:** pause na origem logo depois de conferir a importação, com `PUT https://api.mercadopago.com/preapproval/{id}` e `{"status": "paused"}`. Se a cobrança em dobro já ocorreu, reembolse no provedor que não era o dono e avise o cliente.
- **Exemplo:** assinatura de R$ 49,90 com renovação em 2027-01-10. Sem a pausa, o Mercado Pago cobra `49.90` e a Chargefy emite uma fatura de `4990` no mesmo dia.

### A-29: importar assinatura que já terminou na origem

- **Sintoma:** um cliente que já tinha encerrado o contrato volta a receber fatura.
- **Causa:** o Mercado Pago mantém `status` igual a `authorized` em assinatura que atingiu `auto_recurring.end_date` ou completou o número de cobranças definido em `repetitions`.
- **Como detectar:** na exportação, compare `auto_recurring.end_date` com a data atual e `summarized.charged_quantity` com `summarized.quotas`, que é o total de cobranças previstas.
- **Correção:** não importe. Grave a linha como `ignorado`, com a observação `encerrada na origem`.
- **Exemplo:** origem `"status": "authorized", "auto_recurring": {"end_date": "2026-11-30T14:00:00.000Z"}` e `"summarized": {"quotas": 12, "charged_quantity": 12}`. Não há assinatura a criar na Chargefy.

### A-30: deixar a assinatura pausada na origem por mais de 90 dias

- **Sintoma:** a reversão de uma coorte falha: a reativação na origem devolve `400`.
- **Causa:** o Mercado Pago cancela automaticamente a assinatura que fica `paused` por 90 dias, e assinatura cancelada não volta. Envio de e-mail automático do Mercado Pago ao assinante nessas mudanças: `A confirmar` na conta do usuário, com uma assinatura do piloto.
- **Como detectar:** liste as assinaturas `paused` da origem com a data da pausa registrada no plano.
- **Correção:** decida antes do dia 90: cancele na origem as que já tiveram o primeiro ciclo pago na Chargefy, ou reverta as demais. Envie o aviso do projeto ao cliente antes de pausar.
- **Exemplo:** pausada em 2026-12-16, a assinatura é cancelada pelo Mercado Pago em 2027-03-16. Depois dessa data, `PUT https://api.mercadopago.com/preapproval/{id}` com `{"status": "authorized"}` devolve `400`.

## Pendências deste arquivo

- P-12: se a validade do código Pix na Chargefy é configurável. Afeta a armadilha A-10.
