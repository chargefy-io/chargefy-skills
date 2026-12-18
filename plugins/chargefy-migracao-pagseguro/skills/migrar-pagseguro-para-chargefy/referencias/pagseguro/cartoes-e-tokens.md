# Cartões salvos e tokens

## Para que serve

Explica o que acontece com os cartões salvos na origem, quais são os dois caminhos (pedido de portabilidade ou recoleta), quem pede o quê a quem, como a assinatura se comporta enquanto o cartão não chega e como montar a recoleta com as chamadas exatas da Chargefy.

## Quando ler

- Na Fase 3, antes de fechar o plano, sempre que houver assinatura ou recompra com cartão salvo.
- Na Fase 7, antes de avisar os clientes finais da primeira coorte.
- Quando o usuário perguntar se os cartões migram.

## Resumo

- A skill não promete que os cartões migram. Nenhuma documentação pública lida confirma a transferência de cartões salvos entre a origem e a Chargefy.
- O token de cartão da origem (`CARD_`) não serve na Chargefy. A página da origem diz que o token só é usado por quem o gera e que não há transferência de token. `Conferir no original`.
- Há dois caminhos: pedir a portabilidade ao provedor de origem, com apoio do time da Chargefy, ou recoletar o cartão com o cliente final. O plano sempre inclui a recoleta, porque é o único caminho confirmado.
- A assinatura importada sem cartão fica em `send_invoice`: o próximo ciclo gera uma fatura em aberto com link de pagamento. O cliente não fica sem cobrança.
- Recoleta sem código: link direto do portal do cliente, criado por `POST /v1/customer-portal-sessions` com `flow_data.type` igual a `payment_method_update`. O link vale 30 dias.
- A skill nunca manuseia número de cartão. O número só existe no navegador do cliente final, dentro do portal ou do Chargefy.js.

## Sumário

1. Legenda das fontes
2. O que está confirmado e o que não está
3. Os dois caminhos
4. Quem pede o quê a quem
5. A assinatura enquanto o cartão não chega
6. Fluxos de recoleta
7. Acompanhar a recoleta
8. Modelo de e-mail para o cliente final
9. O que a skill nunca faz
10. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Fonte `CF-*` foi lida no contrato OpenAPI ou em página lida por inteiro. Fonte `PB-*` foi lida por resumo automático e leva `Conferir no original`.

| Código | Fonte |
| --- | --- |
| CF-OAS | Contrato `https://docs.chargefy.io/openapi.json` |
| CF-MIG | `https://docs.chargefy.io/migrate` |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| CF-PORTAL | `https://docs.chargefy.io/payments/customer-portal` |
| CF-PAPI | `https://docs.chargefy.io/payments/customer-portal-api` |
| CF-DEEP | `https://docs.chargefy.io/payments/customer-portal-deep-links` |
| CF-SAVE | `https://docs.chargefy.io/payments/save-card-for-later` |
| CF-JS | `https://docs.chargefy.io/api/chargefy-js` |
| CF-SPIX | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| PB-06 | `https://developer.pagbank.com.br/reference/criar-pagar-pedido-com-token-pagbank` e `https://developer.pagbank.com.br/reference/validar-armanezar-cartao-pagbank` |
| PB-L5 | `https://developer.pagbank.com.br/v1.0/reference/transparente-biblioteca-javascript` |

## 2. O que está confirmado e o que não está

| Afirmação | Estado | Fonte |
| --- | --- | --- |
| A Chargefy guarda do cartão só a bandeira, os quatro últimos dígitos e a validade. O número completo e o código de segurança não são guardados nem devolvidos | Confirmado | CF-SAVE |
| Uma assinatura pode entrar sem cartão, e o cartão é coletado antes da primeira cobrança na Chargefy | Confirmado | CF-MIG |
| O cartão salvo na Chargefy é um `payment_method` com prefixo `pm_`, criado no navegador pelo portal ou pelo Chargefy.js | Confirmado | CF-SAVE, CF-PORTAL |
| Cartão novo nunca entra pelo servidor: o número só é coletado no navegador | Confirmado | CF-OAS |
| Na origem, o cartão salvo é um token com prefixo `CARD_`, criado com `card.store` verdadeiro na cobrança ou por `POST https://sandbox.api.pagseguro.com/tokens/cards`, o endereço de sandbox lido na página | Conferir no original | PB-06 |
| Na origem, "o token só pode ser utilizado por quem o gera" e "não é possível fazer a transferência de um token" | Conferir no original | PB-06 |
| No legado, o `creditCardToken` é gerado no navegador por `PagSeguroDirectPayment.createCardToken`. A página não diz se o token é reutilizável | Conferir no original | PB-L5 |
| A origem transfere os dados dos cartões salvos para outro provedor com certificação PCI a pedido do lojista | `A confirmar`, pendência P-14 | Nenhuma página oficial lida trata do assunto |
| A Chargefy recebe cartões transferidos de outro provedor | `A confirmar`, pendência P-15 | A documentação pública da Chargefy não descreve o processo |

Consequência prática: o ID `CARD_` gravado no banco do cliente não é enviado à Chargefy em nenhum campo. O campo `subscription.default_payment_method` só aceita um `pm_*` criado na Chargefy.

## 3. Os dois caminhos

| | Caminho 1: pedido de portabilidade | Caminho 2: recoleta |
| --- | --- | --- |
| O que é | O dono da conta pede ao provedor de origem a transferência dos dados dos cartões salvos, de cofre para cofre, com apoio do time da Chargefy | O cliente final cadastra o cartão de novo, em página da Chargefy |
| Está documentado? | Não. Depende de a origem aceitar e de a Chargefy receber. Veja P-14 e P-15 | Sim. É o roteiro do guia de migração da Chargefy |
| Quem executa | Os times das duas empresas. O código do cliente não participa | O cliente final, por link enviado pela empresa |
| O que o repositório precisa | Nada além do de-para de clientes | Envio do link e tratamento dos webhooks |
| Risco | Resposta negativa ou demorada, sem data conhecida | Parte dos clientes não cadastra o cartão. A assinatura continua cobrando por fatura |
| Prazo | `A confirmar` com os dois times. A skill não estima | Controlado pelo plano: começa quando a coorte é importada |

Regra da skill: o plano de migração sempre inclui o Caminho 2 completo. O Caminho 1 entra como frente paralela, aberta pelo usuário, e nunca como dependência da data de virada. Se a portabilidade for confirmada pelos dois lados depois, a recoleta daquela coorte é suspensa com o usuário.

## 4. Quem pede o quê a quem

| Quem | Pede a quem | O quê | Onde |
| --- | --- | --- | --- |
| Dono da conta na origem | Atendimento do PagBank | "Vocês transferem os dados dos cartões salvos da minha conta para outro provedor com certificação PCI? Qual é o procedimento, o que precisam receber de mim e do provedor de destino?" | Canal de atendimento da conta PagBank |
| Dono da conta na Chargefy | Time da Chargefy | "Tenho cartões salvos no PagBank. Vocês recebem a transferência desses cartões? O que precisam de mim e do provedor de origem?" | `https://chargefy.io/conversar` |
| Agente ou dev | Usuário | Quantos cartões salvos estão ligados a assinaturas ativas, e qual é a data da primeira renovação de cada coorte | Conversa. Os números saem do banco do cliente, nunca os cartões |

O que ter em mãos antes de perguntar, para a conversa ser objetiva:

1. Quantidade de assinaturas ativas com cartão, por mês de renovação.
2. A geração de API usada na origem: recorrência atual ou adesão legada.
3. O nome da conta na origem e o da organização na Chargefy. Nunca envie token, chave ou número de cartão por e-mail ou chat.
4. A data da primeira coorte no plano.

O que cada lado precisa para executar a portabilidade: `A confirmar` com cada time. A skill não lista requisito técnico de um processo que não está documentado.

## 5. A assinatura enquanto o cartão não chega

A importação não espera o cartão. O comportamento abaixo é o da Chargefy para assinatura sem `default_payment_method`.

| Momento | O que acontece | Fonte |
| --- | --- | --- |
| Importação | A assinatura nasce `active` ou `trialing`, com `collection_method` igual a `send_invoice` e `latest_invoice` igual a `null` | CF-IMP |
| Antes da próxima cobrança | A Chargefy emite a fatura da renovação e envia por e-mail. O padrão é 3 dias antes da virada do ciclo, ajustável de 0 a 30 dias no Dashboard, em Configurações → Assinaturas e faturas → Assinaturas → Enviar fatura antes da renovação (dias) | CF-SPIX |
| Vencimento | O padrão é a própria virada do ciclo. Controlado por `days_until_due` da assinatura | CF-SPIX |
| Lembretes | 3 dias antes do vencimento, no vencimento e um por dia até 7 dias depois | CF-SPIX |
| Pagamento | O cliente paga na página hospedada, em `hosted_invoice_url`, com Pix, boleto ou cartão | CF-SPIX |
| Fatura vence sem pagamento | A assinatura passa de `active` para `past_due` e chega `subscription.updated`. Os ciclos seguintes continuam | CF-SPIX |
| Depois do limite de atraso | A organização escolhe: manter em atraso (padrão), marcar como `unpaid` ou cancelar. O prazo da ação é de 30, 60 (padrão) ou 90 dias de atraso | CF-SPIX |
| Trial importado sem cartão | No fim do trial, a assinatura vai para `past_due` até a fatura ser paga | CF-IMP |
| Cliente cadastra um cartão | Os próximos ciclos passam a ser cobrados no cartão, com `collection_method` igual a `charge_automatically`. A fatura já aberta continua disponível até ser paga | CF-PORTAL, CF-SPIX |

Decisões que o usuário toma antes da primeira coorte:

- Quantos dias antes da renovação a fatura sai. Mais dias dão mais tempo para o cliente cadastrar o cartão.
- O que fazer com fatura vencida: manter em atraso, marcar como não paga ou cancelar.
- Quem paga hoje por boleto ou Pix não precisa de recoleta. A assinatura segue em `send_invoice` e o cliente paga a fatura como antes.

## 6. Fluxos de recoleta

Escolha um fluxo por coorte. Os três criam um `pm_*` ligado ao cliente.

### 6.1 Link direto do portal (sem tela nova)

Indicado quando o projeto não quer construir página de cartão.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_e2wcu85THLyw1Q53",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "subscription": "sub_ai6C2jrVwuXADkpJ" }
    }
  }'
```

- A resposta traz `url`. Envie essa URL ao próprio cliente, por um canal confiável. Quem tem o link consegue concluir a tarefa.
- O link direto vale 30 dias, abre só a troca de cartão e deixa de aceitar mudanças quando a tarefa é concluída. Enquanto pendente, abre mais de uma vez.
- O link direto não passa pela confirmação de e-mail.
- Com `invoice` em vez de `subscription`, ou junto dela, um cartão novo faz a Chargefy tentar cobrar a fatura aberta. A fatura precisa pertencer à assinatura.
- Erros: `404` quando o cliente ou a assinatura não existe para a chave, `409` quando a assinatura está `canceled` ou `incomplete_expired` ou a fatura não está `open`.
- Não grave a URL no repositório nem em log. Gere um link por cliente, na hora de enviar.
- Fonte: CF-DEEP, CF-PAPI.

Sem código: no Dashboard, na página da assinatura, o menu de ações tem "Copiar link de atualização de pagamento". O link copiado também vale 30 dias. Serve para bases pequenas. Fonte: CF-PORTAL.

### 6.2 Botão no site do cliente, com login

Indicado quando o cliente final já entra em uma área logada.

1. O servidor identifica o usuário logado e busca o `cus_*` no de-para. Nunca aceite o `cus_*` vindo do navegador.
2. O servidor chama `POST /v1/customer-portal-sessions` com `customer`, sem `flow_data`.
3. O servidor redireciona para a `url` da resposta. Essa URL vale 1 hora. Crie uma sessão nova a cada clique.
4. Ao abrir, o cliente confirma o e-mail cadastrado e recebe um link de acesso. Por isso o e-mail do cliente na Chargefy precisa estar certo.

Fonte: CF-PAPI, CF-PORTAL.

### 6.3 Página própria com Chargefy.js

Indicado para o perfil (a), com checkout próprio, quando a marca não pode sair do site.

1. O servidor cria o cadastro: `POST /v1/setup-intents` com `customer`. A resposta traz `client_secret` e `status` igual a `requires_payment_method`.
2. O navegador carrega o Chargefy.js com a chave pública `pk_test_*` ou `pk_live_*` e chama `chargefy.confirmSetup` com o `client_secret`. O código do navegador está em `https://docs.chargefy.io/api/chargefy-js`.
3. Em sucesso, o cadastro fica `succeeded` e devolve o `pm_*`. Chega o evento `setup.intent.succeeded`.
4. O servidor liga o cartão à assinatura: `POST /v1/subscriptions/{id}` com `default_payment_method` igual ao `pm_*` e `collection_method` igual a `charge_automatically`. Confira os dois campos na resposta.
5. Se o cliente desistir, encerre com `POST /v1/setup-intents/{id}/cancel`. Um cadastro avulso não expira sozinho.

- O cadastro não cobra nada e não reserva limite. Ele não garante aprovação futura.
- O cadastro aceita só `credit_card`.
- Erros que a tela trata: `single_use_card`, quando o cartão é de uso único, e `card_setup_failed`. O cadastro volta para `requires_payment_method`.
- Fonte: CF-SAVE, CF-JS, CF-OAS.

### 6.4 Qual fluxo para qual caso

| Caso | Fluxo |
| --- | --- |
| Base de até 200 assinantes com cartão, sem área logada | 6.1, com link direto por e-mail |
| SaaS com área logada | 6.2 dentro do produto, mais 6.1 por e-mail para quem não entra |
| Checkout próprio e marca que não sai do site | 6.3 |
| Loja com plugin | Nenhum. A loja cobra de novo a cada compra, sem cartão salvo a migrar |
| Cliente que paga por boleto ou Pix | Nenhum. Segue pagando a fatura |

O número 200 é `Sugestão inicial, ajuste com o usuário`.

## 7. Acompanhar a recoleta

Não confie no redirecionamento para saber se o cartão foi salvo. Use os eventos e a leitura da API.

| Sinal | O que indica |
| --- | --- |
| Evento `subscription.updated`, com `default_payment_method` em `data.previous_attributes` | O cartão da assinatura mudou |
| Evento `setup.intent.succeeded` | Um cadastro de cartão foi concluído |
| Evento `invoice.paid` | A fatura aberta foi paga, por exemplo depois de o cliente adicionar o cartão |
| Evento `invoice.payment.failed` | A cobrança da fatura falhou |

Cartão salvo pelo portal não envia `payment.method.created` nem `payment.method.attached`. Para a lista atual de cartões, consulte `GET /v1/payment-methods?customer=` com o `cus_*`. Fonte: CF-PAPI.

Medir a coorte:

1. Liste as assinaturas com `GET /v1/subscriptions?status=active&limit=100` e pagine com `starting_after`.
2. Filtre pelo `metadata.migration_batch` da coorte.
3. Conte quantas têm `default_payment_method` preenchido e `collection_method` igual a `charge_automatically`.
4. Taxa de recoleta da coorte: assinaturas com cartão dividido por assinaturas que tinham cartão na origem.

Exemplo: coorte com 400 assinaturas de cartão. Depois de 10 dias, 268 têm `default_payment_method`. Taxa de recoleta: 268 dividido por 400, igual a 67%. As outras 132 recebem a fatura do ciclo e pagam pelo link.

Régua de contato. `Sugestão inicial, ajuste com o usuário`:

| Quando | Ação |
| --- | --- |
| No dia da importação da coorte | Primeiro e-mail com o link de cadastro |
| 7 dias depois | Segundo e-mail só para quem ainda não tem cartão |
| 3 dias antes da renovação | Aviso dentro do produto. A fatura da Chargefy também sai por e-mail nesse momento, pelo padrão |
| Depois da renovação | Quem pagou a fatura por Pix ou boleto recebe de novo a opção de cadastrar o cartão |

## 8. Modelo de e-mail para o cliente final

Adapte o tom à marca. O texto não promete prazo e não pede cartão por e-mail.

```text
Assunto: Atualize o cartão da sua assinatura {{nome_do_plano}}

Olá, {{primeiro_nome}}.

Estamos mudando o sistema que processa os pagamentos da {{nome_da_empresa}}.
Sua assinatura {{nome_do_plano}} continua a mesma: o valor de {{valor}} e a
data da próxima cobrança, {{data_da_proxima_cobranca}}, não mudam.

Por segurança, os dados do seu cartão não são transferidos de um sistema para
o outro. Para a cobrança seguir automática, cadastre o cartão de novo neste
link seguro:

{{link_de_atualizacao}}

O cadastro não gera cobrança. Você só será cobrado na data da renovação.

Se preferir não cadastrar o cartão agora, você recebe por e-mail a fatura da
próxima renovação, com um link para pagar com Pix, boleto ou cartão.

Nunca pedimos número de cartão ou senha por e-mail, telefone ou mensagem.
Em caso de dúvida, responda a este e-mail ou fale com {{canal_de_suporte}}.

Equipe {{nome_da_empresa}}
```

Antes de enviar:

- Confira com o usuário se a frase sobre a transferência dos dados vale para a base inteira. Se a portabilidade for confirmada pelos dois times, o e-mail muda.
- `{{link_de_atualizacao}}` é a `url` do fluxo 6.1, gerada por cliente.
- `{{valor}}` é o valor em reais, como R$ 149,90, e não em centavos.
- O texto "o valor não muda" só vale se o preço importado for igual ao da origem. Confira no relatório de verificação.
- Envie pelo sistema de e-mail que o cliente já usa. A skill não envia e-mail.

## 9. O que a skill nunca faz

- Nunca lê, grava, copia ou transmite número de cartão, código de segurança ou cartão cifrado da origem.
- Nunca inclui a coluna do token `CARD_` em arquivo de exportação.
- Nunca pede ao cliente final que envie cartão por e-mail, chat ou formulário próprio fora do portal e do Chargefy.js.
- Nunca usa cartão real em teste. No sandbox, os cartões de teste estão em `https://docs.chargefy.io/test-payments-in-sandbox`.
- Nunca promete ao usuário que os cartões migram, nem dá prazo para a portabilidade.

## 10. Pendências deste arquivo

- P-14. `A confirmar` com o atendimento do PagBank: a origem transfere os dados dos cartões salvos de uma conta para outro provedor com certificação PCI? Qual é o procedimento e o que o lojista precisa enviar? Nenhuma página oficial lida trata do assunto. A única informação lida é a de que o token não é transferível.
- P-15. `A confirmar` com o time da Chargefy, em `https://chargefy.io/conversar`: a Chargefy recebe cartões transferidos de outro provedor? O que precisa do cliente e do provedor de origem? A palavra portabilidade não aparece na documentação pública lida.
- P-30. `A confirmar` com o time da Chargefy: um cartão salvo por `POST /v1/subscriptions/{id}` com `default_payment_method` muda `collection_method` sozinho, como acontece no portal? O passo 4 do fluxo 6.3 envia os dois campos para não depender disso.
