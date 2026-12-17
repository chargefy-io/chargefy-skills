# Cartões e tokens

## Para que serve

Explicar o que acontece com os cartões salvos no Mercado Pago quando a cobrança passa para a Chargefy: o que a documentação pública confirma, os dois caminhos possíveis, quem pede o quê a quem e como pedir ao cliente final que cadastre o cartão de novo.

## Quando ler

Na Fase 3 (plano), para decidir o caminho dos cartões antes de marcar as coortes. Na Fase 7 (virada por coortes), para enviar os links de recadastro e acompanhar quem já cadastrou.

## Resumo

- Esta skill nunca lê, copia, registra nem transporta número de cartão. Cartão novo só entra pelo navegador do cliente final, em página da Chargefy ou com Chargefy.js.
- A API do Mercado Pago não devolve o número completo do cartão, e o `card_id` e o `card_token` só valem dentro do Mercado Pago. Não existe conversão de `card_id` em `pm_...` por API.
- Há dois caminhos: portabilidade entre provedores, que depende de duas respostas ainda não confirmadas (pendências P-01 e P-02), e recadastro pelo cliente final, que usa só recursos documentados.
- A assinatura é importada sem cartão e fica em `send_invoice`: no próximo ciclo o cliente recebe uma fatura com link de pagamento. Quando ele cadastra um cartão, a assinatura passa para `charge_automatically`.
- Não prometa ao usuário que os cartões migram. Encaminhe a pergunta ao time da Chargefy em `https://chargefy.io/conversar`.

## Sumário

1. O que está confirmado
2. Os dois caminhos
3. Caminho A: portabilidade entre provedores
4. O que acontece com a assinatura enquanto o cartão não chega
5. Caminho B: recadastro pelo cliente final
6. Acompanhamento do recadastro
7. Modelo de e-mail ao cliente final
8. O que nunca fazer
9. Pendências deste arquivo

## 1. O que está confirmado

Fatos lidos em fonte oficial em 2026-12-14.

| Fato | Fonte |
| --- | --- |
| A leitura de cartões do Mercado Pago (`GET https://api.mercadopago.com/v1/customers/{customer_id}/cards`) devolve `first_six_digits`, `last_four_digits`, validade, bandeira e nome do titular. Não devolve o número completo. | `https://www.mercadopago.com.br/developers/pt/reference/online-payments/checkout-api-payments/cards/get-customer-cards/get` |
| O `card_token` do Mercado Pago vale 7 dias e só pode ser usado uma vez. | `https://www.mercadopago.com.br/developers/pt/docs/subscriptions/additional-content/cardtoken` |
| A página do produto Pagamentos Automáticos do Mercado Pago descreve a entrada de cartões migrados de outros provedores. Não foi encontrada página oficial que descreva a saída de cartões para outro provedor. | `https://www.mercadopago.com.br/developers/pt/docs/automatic-payments/overview` |
| O Mercado Pago pode trocar o `card_id` de um cliente e avisa pelo tópico `topic_card_id_wh`, ação `card.updated`, com `old_card_id` e `new_card_id`. | `https://www.mercadopago.com.br/developers/pt/docs/checkout-api-payments/additional-content/your-integrations/notifications/additional-info` |
| A Chargefy guarda do cartão só a bandeira, os quatro últimos dígitos e o mês e ano de validade. O número completo e o código de segurança não são armazenados nem devolvidos. | `https://docs.chargefy.io/payments/save-card-for-later` |
| Na Chargefy, cartão novo nunca entra pelo servidor: o número é coletado no navegador, com Chargefy.js e `confirmSetup`, ou em página hospedada. | Contrato OpenAPI, operação `POST /v1/setup-intents` |
| Uma assinatura pode ser importada sem cartão. O guia de migração da Chargefy manda coletar os cartões antes da próxima renovação, pelo portal do cliente ou pelo cadastro de cartão. | `https://docs.chargefy.io/migrate` |
| Quando o cliente salva um cartão para uma assinatura paga por fatura, os próximos ciclos passam a ser cobrados nesse cartão. | `https://docs.chargefy.io/payments/customer-portal` |

O que não está confirmado em documentação pública: se o Mercado Pago exporta cartões salvos para outro provedor certificado (pendência P-01) e se a Chargefy recebe cartões vindos de outro provedor (pendência P-02).

## 2. Os dois caminhos

| | Caminho A: portabilidade entre provedores | Caminho B: recadastro pelo cliente final |
| --- | --- | --- |
| O que é | Os dois provedores transferem os cartões entre si, em canal próprio deles. | Cada cliente cadastra o cartão de novo, em página da Chargefy. |
| Depende de | Resposta do suporte do Mercado Pago (P-01) e do time da Chargefy (P-02). | Só de recursos documentados da Chargefy. |
| Dado de cartão passa pelo projeto | Não | Não |
| Esforço do cliente final | Nenhum | Um cadastro de cartão |
| Quando decidir | Antes de marcar a primeira coorte | Pode começar assim que os clientes estiverem importados |

Comece pelo caminho B no plano. Trate o caminho A como possibilidade a confirmar: se as duas respostas forem positivas antes da primeira coorte, o plano muda; se não, o recadastro já está em curso.

## 3. Caminho A: portabilidade entre provedores

Quem pede o quê a quem:

| Passo | Quem pede | A quem | Canal | O que informar | O que pedir |
| --- | --- | --- | --- | --- | --- |
| 1 | O usuário, dono da conta | Time da Chargefy | `https://chargefy.io/conversar` | Origem (Mercado Pago), quantidade de assinaturas ativas, quantidade de clientes com cartão salvo, data da primeira cobrança que precisa de cartão | Se a Chargefy recebe cartões vindos de outro provedor, em que formato, e o que o provedor de origem precisa enviar (P-02) |
| 2 | O usuário, dono da conta | Suporte do Mercado Pago | Canal de atendimento da conta no Mercado Pago | `user_id` da conta, ID da aplicação, quantidade de cartões salvos, nome do provedor de destino | Se o Mercado Pago exporta os cartões salvos para outro provedor certificado, com que requisitos e por qual processo (P-01) |
| 3 | O usuário | Os dois times | Os canais que cada time indicar | A resposta de um time para o outro | Que a transferência aconteça entre os dois provedores |
| 4 | O time da Chargefy | O usuário | O canal combinado no passo 1 | Relação entre o identificador antigo do cartão e o `pm_...` novo, se a transferência acontecer | Nada |

Regras do caminho A:

- O agente não faz esses pedidos. Ele prepara os números (passos 1 e 2) e entrega o texto para o usuário enviar.
- Nenhum arquivo com número de cartão passa pelo repositório, pela conversa, por e-mail ou pelo agente. Se alguém oferecer um arquivo assim, recuse e avise o usuário.
- Se a transferência acontecer e a relação do passo 4 chegar, aponte cada assinatura para o cartão novo com `POST /v1/subscriptions/{id}`, enviando `default_payment_method` e `collection_method: "charge_automatically"` na mesma chamada.
- Enquanto as duas respostas não chegam, siga pelo caminho B. Não atrase a primeira coorte esperando o caminho A sem uma data combinada com o usuário.

## 4. O que acontece com a assinatura enquanto o cartão não chega

1. A assinatura é importada sem `default_payment_method` e fica em `send_invoice`. Nada é cobrado na importação.
2. Antes da data da próxima cobrança, a Chargefy emite a fatura do ciclo e envia ao e-mail do cliente, com link de pagamento. A antecedência é configurável de 0 a 30 dias em Configurações → Assinaturas e faturas → Assinaturas → Enviar fatura antes da renovação; o padrão é 3 dias.
3. O cliente paga a fatura na página hospedada, com Pix, boleto ou cartão. Ao pagar com cartão, ele pode marcar Usar este cartão nas próximas cobranças.
4. A fatura vence na virada do ciclo (`days_until_due` igual a `0` por padrão). Os lembretes saem 3 dias antes, no vencimento e um por dia até 7 dias depois. Não há multa nem juros.
5. Fatura vencida sem pagamento: a assinatura passa de `active` para `past_due` e chega `subscription.updated`. O sistema do cliente decide o acesso pelo `status`.
6. Quando o cliente define um cartão como padrão, pelo portal ou pelo link de atualização, a assinatura passa sozinha para `charge_automatically` e as próximas renovações são cobradas no cartão. A fatura que já estava aberta continua disponível até ser paga.

Consequência para o plano: uma assinatura importada sem cartão continua sendo cobrada, por fatura. O risco não é a assinatura parar; é o cliente não pagar a fatura no prazo. Por isso o aviso ao cliente sai antes da primeira fatura.

Assinatura importada em teste grátis e sem cartão passa a `past_due` no fim do teste, até a fatura ser paga.

## 5. Caminho B: recadastro pelo cliente final

Cinco formas, da que exige menos código para a que exige mais. Todas terminam com um `pm_...` salvo no cliente. Nenhuma passa dado de cartão pelo servidor do projeto.

### 5.1 Link de atualização copiado no Dashboard

Na página da assinatura, no menu de ações, Copiar link de atualização de pagamento. O link leva direto à troca de cartão, vale 30 dias ou até o cliente concluir, e pode ser enviado por mensagem. Serve para volumes que cabem em trabalho manual.

### 5.2 Link de atualização criado pela API

Crie uma sessão do portal com a tarefa de troca de cartão e a assinatura. O link vale 30 dias.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-customer_portal_session-2c9380848f1a2b3c018f1a2b3c4d5e6f" \
  -d '{
    "customer": "cus_Q4mT8vK2pLx9RzWn",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "subscription": "sub_L8pX3vN6qR2tW9Ym" }
    }
  }'
```

A resposta traz `url` e `expires_at`. Envie a `url` ao cliente pelo canal que o projeto já usa para falar com ele. Não grave a `url` em log: quem tem o link troca o cartão da assinatura.

Depois de 24 horas a chave de idempotência deixa de valer e uma nova chamada cria outro link. Isso não duplica nada na assinatura: só existe mais de um link válido.

### 5.3 Link público do portal

Cada organização tem um link permanente, no formato `https://billing.chargefy.io/portal/login/{public_token}`, em Configurações → Assinaturas e faturas → Portal do cliente. O cliente informa o e-mail da compra e recebe um link de acesso. O link de teste é diferente do de produção. Serve para deixar no rodapé do site e na área logada.

### 5.4 Página da fatura

A fatura do próximo ciclo já chega por e-mail. O cliente que paga com cartão e marca Usar este cartão nas próximas cobranças deixa o cartão salvo. Não exige nenhuma ação do projeto.

### 5.5 Tela própria com Setup Intent

Para quem tem checkout próprio e quer o recadastro dentro do produto.

1. O servidor cria o cadastro de cartão com `POST /v1/setup-intents`, enviando `customer`.
2. A resposta traz `client_secret`. Envie ao navegador do cliente logado. Não grave em log nem em analytics.
3. No navegador, Chargefy.js coleta o cartão e conclui com `confirmSetup`, usando a chave publicável (`pk_test_...` ou `pk_live_...`). Referência: `https://docs.chargefy.io/api/chargefy-js`.
4. Em sucesso, o `setup_intent` fica `succeeded`, um `payment_method` (`pm_...`) é salvo no cliente e chega o evento `setup.intent.succeeded`.
5. O servidor aponta a assinatura para o cartão novo com `POST /v1/subscriptions/{id}`, enviando `default_payment_method` e `collection_method: "charge_automatically"` na mesma chamada.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/setup-intents" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-setup_intent-470183340-Yk3mQp7RtZ2a9B" \
  -d '{ "customer": "cus_Q4mT8vK2pLx9RzWn" }'

curl -sS -X POST "https://api.chargefy.io/v1/subscriptions/sub_L8pX3vN6qR2tW9Ym" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-subscription-2c9380848f1a2b3c018f1a2b3c4d5e6f-cartao" \
  -d '{
    "collection_method": "charge_automatically",
    "default_payment_method": "pm_G3tY6bN9kW2xR5Mq"
  }'
```

Troque o método de cobrança só depois que o cartão estiver salvo. Assinatura em `charge_automatically` sem cartão falha na renovação seguinte.

Para a tela de cadastro em profundidade, use a skill oficial `chargefy-payments`.

## 6. Acompanhamento do recadastro

Meça por assinatura, não por e-mail enviado.

```bash
curl -sS -G "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  --data-urlencode "status=active" \
  --data-urlencode "limit=100"
```

Para cada item com `metadata.migrated_from` igual a `mercadopago`, leia `collection_method` e `default_payment_method`:

| `collection_method` | `default_payment_method` | Situação |
| --- | --- | --- |
| `charge_automatically` | `pm_...` | Cartão recadastrado. Nada a fazer. |
| `send_invoice` | `null` | Sem cartão. O cliente paga por fatura no próximo ciclo. |

Pagine com `starting_after` até `has_more` ser `false`. Faça esta leitura no máximo uma vez por dia: para saber de cada troca na hora, trate o evento `subscription.updated`.

Régua de avisos por assinatura, contada a partir de `next_billing_at`. Os três números são `Sugestão inicial, ajuste com o usuário`:

| Quando | Ação |
| --- | --- |
| 14 dias antes da próxima cobrança | Primeiro e-mail, com o link de recadastro. |
| 7 dias antes | Lembrete só para quem ainda está em `send_invoice`. |
| Depois da emissão da fatura | Nenhum aviso extra do projeto: a fatura e os lembretes dela saem da Chargefy. |

Registre no relatório de verificação, por coorte: assinaturas importadas, assinaturas com cartão recadastrado e faturas do primeiro ciclo pagas.

## 7. Modelo de e-mail ao cliente final

Adapte o tom à marca. Troque os campos entre chaves. Não acrescente prazo de aprovação, de estorno ou de liberação: o modelo não promete datas além da validade documentada do link.

```text
Assunto: Atualize o cartão da sua assinatura {{nome_do_plano}}

Olá, {{nome}}.

Mudamos a empresa que processa os pagamentos da {{nome_da_empresa}}. A partir da sua próxima renovação, a cobrança da sua assinatura {{nome_do_plano}} passa a ser feita pela Chargefy.

O que não muda: o plano, o valor e a data da sua renovação.

O que precisamos de você: por segurança, os dados do seu cartão não são transferidos de uma empresa de pagamentos para outra. Para continuar pagando no cartão, cadastre o cartão de novo neste link seguro:

{{link_de_atualizacao}}

O link vale por 30 dias e abre uma página da Chargefy com a nossa marca.

Se você preferir não cadastrar agora, nada é cancelado. Antes da próxima renovação você recebe por e-mail uma fatura com um link para pagar com Pix, boleto ou cartão.

Você também pode receber um e-mail do Mercado Pago avisando que a assinatura de lá foi pausada ou cancelada. É esperado: a sua assinatura com a {{nome_da_empresa}} continua ativa, agora cobrada pela Chargefy.

Um cuidado importante: nunca pedimos número de cartão, senha ou código de segurança por e-mail, telefone ou mensagem. O cadastro só acontece na página do link acima.

Dúvidas? Fale com a gente em {{canal_de_atendimento}}.

Equipe {{nome_da_empresa}}
```

Antes de enviar, confira com o usuário:

1. O remetente e o domínio do e-mail são os que o cliente já conhece.
2. O e-mail sai antes da pausa ou do cancelamento da assinatura no Mercado Pago, porque o Mercado Pago pode avisar o assinante por e-mail automático quando isso acontece (`A confirmar` na conta do usuário).
3. O link de teste foi aberto de ponta a ponta em sandbox.
4. O atendimento sabe responder o que mudou e tem o texto em mãos.
5. O texto sobre a fatura do cartão do cliente só entra depois da resposta da pendência P-13.

## 8. O que nunca fazer

- Pedir número de cartão, validade ou código de segurança por e-mail, chat, formulário próprio sem Chargefy.js ou telefone.
- Enviar dado de cartão do navegador para o servidor do projeto.
- Tentar usar `card_id` ou `card_token` do Mercado Pago em chamada da Chargefy. Os identificadores só existem na origem.
- Gravar `client_secret`, link de atualização ou resposta de sessão do portal em log, analytics ou repositório.
- Cancelar a assinatura na origem antes de a assinatura importada estar conferida na Chargefy.
- Prometer ao cliente final ou ao usuário que os cartões serão transferidos.

## Pendências deste arquivo

- P-01: exportação dos cartões salvos no Mercado Pago para outro provedor certificado.
- P-02: recebimento, pela Chargefy, de cartões vindos de outro provedor.
- P-13: texto que aparece na fatura do cartão do cliente final.
