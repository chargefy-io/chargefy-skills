# Cartões e tokens

**Para que serve:** decidir o que fazer com os cartões salvos na Iugu, dizer quem pede o quê a quem, e dar os fluxos de recadastro na Chargefy com as chamadas exatas.

**Quando ler:** na fase 3 (plano), para escolher o caminho dos cartões, e na fase 5 (exportação e importação da base), antes de importar a primeira assinatura que hoje é cobrada no cartão.

**Resumo:**

- Nenhuma chamada de API copia um cartão da Iugu para a Chargefy. O ID de cartão da Iugu não vira `pm_*`.
- A Chargefy não documenta publicamente o recebimento de uma base de cartões de outro provedor. Não prometa ao usuário que os cartões migram.
- Há dois caminhos: pedir a portabilidade à Iugu, com apoio do time da Chargefy, ou pedir a cada cliente que cadastre o cartão de novo. Os dois podem correr juntos.
- Enquanto o cartão não existe na Chargefy, a assinatura importada fica em `send_invoice`: o cliente recebe uma fatura por e-mail a cada ciclo e paga com Pix, boleto ou cartão.
- O link público do portal aceita 100 pedidos de acesso por hora. Para campanha de recadastro, gere um link direto por cliente.
- A skill nunca lê, recebe nem grava número de cartão. O arquivo de portabilidade não passa pelo repositório nem pela conversa.

## Sumário

1. O que está documentado e o que não está
2. Como escolher o caminho
3. Caminho A: pedido de portabilidade
4. Caminho B: recadastro pelo cliente
5. A assinatura enquanto o cartão não chega
6. Como medir o recadastro
7. Modelo de e-mail para o cliente final
8. Código da Iugu que sai
9. Pendências deste arquivo

## 1. O que está documentado e o que não está

| Afirmação | Situação | Fonte |
| --- | --- | --- |
| A Iugu exporta dados de cartão para outro provedor, a pedido | Documentado pela Iugu | `https://dev.iugu.com/docs/migração-de-dados-chave-gpg` |
| O pedido é feito ao suporte da Iugu, pelo Zendesk, com o PCI e a chave do provedor que vai receber | Documentado pela Iugu | Mesma página |
| O arquivo exportado é sempre CSV | Documentado pela Iugu | Mesma página |
| Depois da migração de cartões, as assinaturas são configuradas de novo no destino (cliente, plano e assinatura) | Documentado pela Iugu | Mesma página |
| Prazo, custo, colunas do CSV e quem pode assinar o pedido na Iugu | A confirmar (P-22) | Não está na página |
| A Chargefy recebe uma base de cartões exportada por outro provedor | A confirmar (P-01) | Não está em `https://docs.chargefy.io` |
| Uma assinatura entra na Chargefy sem cartão e o cartão é coletado depois | Documentado pela Chargefy | `https://docs.chargefy.io/migrate` |
| O cliente cadastra o cartão no portal ou num fluxo com setup intent | Documentado pela Chargefy | `https://docs.chargefy.io/payments/customer-portal`, `https://docs.chargefy.io/payments/save-card-for-later` |
| A Chargefy guarda do cartão só bandeira, quatro últimos dígitos e validade | Documentado pela Chargefy | `https://docs.chargefy.io/payments/save-card-for-later` |

## 2. Como escolher o caminho

Faça as contas com a exportação antes de conversar com o usuário:

- `C` = clientes com cartão salvo na Iugu e assinatura ativa cobrada no cartão.
- `D` = dias entre hoje e a renovação mais próxima desse grupo (`expires_at` mais cedo).
- `R` = receita mensal dessas assinaturas, em centavos.

| Situação | Caminho | Motivo |
| --- | --- | --- |
| `C` igual a zero | Nenhum | Não há cartão para tratar. Siga a importação. |
| O time da Chargefy confirmou que recebe a base (P-01 respondida) e `D` cobre o prazo informado pelas duas empresas | A, com B de reserva | O cliente final não precisa agir. |
| P-01 sem resposta, ou `D` menor que o prazo informado | B desde já | Esperar a portabilidade deixa a renovação cair em fatura sem aviso. |
| O usuário quer reduzir risco numa base em que `R` pesa no caixa | A e B juntos | O recadastro começa na hora. A portabilidade cobre quem não respondeu. |

Sugestão inicial, ajuste com o usuário: comece o caminho B pelo menos 21 dias antes da primeira renovação da coorte, para caberem três envios de e-mail com uma semana entre eles.

## 3. Caminho A: pedido de portabilidade

Quem pede o quê a quem:

| Passo | Quem age | A quem | Canal | O que pede ou envia |
| --- | --- | --- | --- | --- |
| 1 | O usuário, dono da conta Chargefy | Time da Chargefy | `https://chargefy.io/conversar` | Pergunta se a Chargefy recebe a base de cartões da Iugu. Informa `C`, `D` e o ID da organização. |
| 2 | Time da Chargefy | O usuário | Resposta ao contato | A confirmar (P-01): atestado PCI DSS (AoC), chave pública para criptografia, formato aceito, canal de recebimento do arquivo e prazo. |
| 3 | O titular da conta Iugu | Suporte da Iugu | Zendesk. O caminho de contato está em `https://support.iugu.com/hc/pt-br/articles/25897597655451-Como-entro-em-contato-com-a-iugu` | Pedido de exportação dos dados de cartão. Anexa o PCI e a chave do provedor de destino, como a página da Iugu pede. |
| 4 | Iugu | Provedor de destino | A confirmar (P-22) | Arquivo CSV criptografado com a chave recebida. |
| 5 | Time da Chargefy | O usuário | A confirmar (P-01) | Aviso de que os cartões foram vinculados e como achar o `pm_*` de cada cliente. |
| 6 | O script do usuário | API da Chargefy | `POST /v1/subscriptions/{id}` | `default_payment_method` com o `pm_*` e `collection_method: "charge_automatically"`. |

Informações que o usuário precisa ter em mãos no passo 1:

1. Número de clientes com cartão salvo (`C`) e data da renovação mais próxima (`D`).
2. O de-para de clientes (`migracao/de-para-ids.csv`), que liga o ID do cliente na Iugu ao `cus_*`. Como cada cartão recebido é ligado ao cliente faz parte da P-01: tenha o de-para pronto para essa conversa.
3. O ID da conta Iugu (`account_id`) e, numa plataforma, a lista de subcontas com cartões.
4. Nome e contato da pessoa responsável dos dois lados.

Regras:

- O arquivo com cartões vai do provedor de origem ao de destino. Ele não entra no repositório, na conversa, em e-mail comum nem em ferramenta de agente.
- Não peça ao usuário para colar a chave de criptografia nem o atestado PCI na conversa. Quem troca esses documentos são as duas empresas.
- Não escreva prazo no plano de migração sem a resposta das duas empresas. Enquanto P-01 e P-22 estão abertas, o plano registra o caminho A como `pendente`.
- A página da Iugu avisa que as assinaturas são configuradas de novo no destino. Isso já é o que a importação faz: cliente, preço e assinatura criados na Chargefy.

Texto para o usuário enviar ao suporte da Iugu, adaptado do modelo que a própria Iugu publica para o sentido inverso:

```text
Assunto: Pedido de exportação de dados de cartão para outro provedor PCI

Olá,

Sou o titular da conta [NOME DA CONTA], ID [ACCOUNT_ID].
Solicito a exportação da base de cartões de crédito desta conta para o provedor
[NOME DO PROVEDOR DE DESTINO], que possui certificação PCI DSS.
Em anexo seguem o atestado de conformidade (AoC) e a chave pública do provedor.

Peço que informem:
1. o prazo previsto para a exportação;
2. as colunas do arquivo CSV, em especial o identificador do cliente;
3. como o arquivo será entregue ao provedor de destino.

Obrigado.
```

## 4. Caminho B: recadastro pelo cliente

Três fluxos. Escolha pelo perfil do projeto.

| Fluxo | Quando usar | Chamada | Validade |
| --- | --- | --- | --- |
| B1. Link direto por cliente | Campanha por e-mail ou mensagem. É o padrão para migração. | `POST /v1/customer-portal-sessions` com `flow_data.type: "payment_method_update"` | 30 dias. Deixa de aceitar mudanças quando a tarefa é concluída. |
| B2. Botão na área logada | O produto tem login e uma tela de conta | `POST /v1/customer-portal-sessions` só com `customer` | 1 hora. Crie uma sessão a cada clique e redirecione na hora. |
| B3. Formulário próprio | Checkout próprio com Chargefy.js e identidade visual do produto | `POST /v1/setup-intents` e `confirmSetup` no navegador | Enquanto o setup intent não for cancelado |

O link público da organização (`https://billing.chargefy.io/portal/login/{public_token}`) serve para o rodapé do site e para a central de ajuda. Ele aceita 5 pedidos de acesso por e-mail e 100 no total por hora. Passado o limite, a página mostra a mesma resposta, mas o e-mail de acesso não sai. Uma campanha para 1.000 clientes com esse link trava no primeiro envio. Use B1.

### 4.1 B1: link direto por cliente

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: recadastro-2026-12-14-coorte-1-cus_QiCDEd21hLKBQKpM" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_QiCDEd21hLKBQKpM",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "subscription": "sub_SjGBCQXo6DDSQ97Z" }
    }
  }'
```

A resposta traz `url` e `expires_at`. Regras do link direto:

- Abre só a troca de cartão. O cliente não passa pela confirmação de e-mail.
- Quem tem o link conclui a tarefa. Envie só ao próprio cliente, pelo e-mail do cadastro.
- Com `subscription`, o cartão novo vale para aquela assinatura e vira o padrão do cliente.
- Com `invoice` de uma fatura aberta, a Chargefy tenta cobrar a fatura com o cartão novo. Use depois que a primeira fatura do ciclo já saiu.
- Cada sessão é uma escrita. Com chave de organização (120 escritas por minuto), gerar 6.900 links leva no mínimo 6.900 / 120 = 57,5 minutos. Gere os links antes do envio e guarde só a `url` e o `expires_at`, ao lado do cliente, fora do Git.
- Erros: `404` quando o cliente ou a assinatura é de outro ambiente. `409` quando a assinatura está `canceled` ou `incomplete_expired`, ou a fatura não está `open`.

### 4.2 B2: botão na área logada

```ts
// Rota do servidor do produto. O ID do cliente vem do usuário logado, nunca do formulário.
export async function abrirPortal(usuario: { chargefyCustomer: string }): Promise<string> {
  const res = await fetch("https://api.chargefy.io/v1/customer-portal-sessions", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${process.env.CHARGEFY_API_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ customer: usuario.chargefyCustomer }),
  });
  if (!res.ok) throw new Error(`portal: HTTP ${res.status}`);
  const sessao = await res.json();
  return sessao.url; // redirecione com 303. Não guarde a url.
}
```

Nesse fluxo o cliente informa o e-mail do cadastro e recebe um link para entrar, mesmo já logado no produto. Para pular essa etapa, envie `flow_data` como no B1.

### 4.3 B3: formulário próprio com setup intent

1. Servidor: `POST /v1/setup-intents` com `customer`. A resposta traz `client_secret` e `status: "requires_payment_method"`.
2. Navegador: carregue `https://api.chargefy.io/v1/chargefy.js`, inicie com a chave publicável (`pk_test_...` ou `pk_live_...`) e chame `confirmSetup` com o `client_secret` e os dados do cartão. O número do cartão não passa pelo servidor do produto.
3. Sucesso: o `status` vira `succeeded` e nasce um `pm_*` ligado ao cliente. Chega `setup.intent.succeeded`.
4. Falha: `402` com `single_use_card` ou `card_setup_failed`. Chega `setup.intent.failed`. Peça outro cartão.
5. Servidor: aponte a assinatura para o cartão novo.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/setup-intents" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: recadastro-setup-cus_QiCDEd21hLKBQKpM-1" \
  -H "Content-Type: application/json" \
  -d '{ "customer": "cus_QiCDEd21hLKBQKpM" }'

curl -sS -X POST "https://api.chargefy.io/v1/subscriptions/sub_SjGBCQXo6DDSQ97Z" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: recadastro-assinatura-sub_SjGBCQXo6DDSQ97Z-1" \
  -H "Content-Type: application/json" \
  -d '{ "default_payment_method": "pm_3FnF2oJH3xBjRqB4", "collection_method": "charge_automatically" }'
```

O `client_secret` autoriza concluir só aquele cadastro. Envie à página do cliente, mas não grave em log nem em ferramenta de análise. Um cadastro de cartão não cobra nada e não reserva limite.

## 5. A assinatura enquanto o cartão não chega

Importada sem `default_payment_method`, a assinatura fica em `send_invoice`. O que acontece a cada ciclo:

| Momento | O que a Chargefy faz | Onde ajustar |
| --- | --- | --- |
| Antes da renovação | Emite a fatura e envia por e-mail. Padrão: 3 dias antes. | Dashboard: Configurações → Assinaturas e faturas → Assinaturas → Enviar fatura antes da renovação (dias), de 0 a 30 |
| Vencimento | No dia da renovação (`days_until_due: 0`) | `days_until_due` da assinatura, por `POST /v1/subscriptions/{id}` |
| Lembretes | 3 dias antes, no vencimento e um por dia até 7 dias depois | Fixos na fatura de renovação |
| Pagamento | O cliente paga na página da fatura com Pix, boleto ou cartão | Métodos da organização |
| Fatura vencida sem pagamento | A assinatura passa de `active` para `past_due` e chega `subscription.updated`. Os ciclos seguintes continuam. | Dashboard: Configurações → Assinaturas e faturas → Assinaturas → Se a fatura vencer sem pagamento |
| Cliente cadastra um cartão como padrão | A assinatura passa sozinha para `charge_automatically` | Nada a fazer |

A fatura de renovação não tem multa nem juros e aceita pagamento depois do vencimento.

O desfecho do atraso é escolha da organização: manter em atraso (padrão), marcar como não paga (`unpaid`) ou cancelar, depois de 30, 60 (padrão) ou 90 dias. Confira essa opção com o usuário antes da primeira coorte. Se o sistema dele corta o acesso em `past_due`, um cliente que não viu o e-mail perde o acesso no dia do vencimento.

Liberação de acesso: mantenha a regra pelo `status` da assinatura e confirme pagamento por `invoice.paid`. Não cancele na primeira `invoice.payment.failed`.

Assinatura importada em trial e sem cartão: no fim do trial ela vai para `past_due` até a fatura ser paga. Colete o cartão antes de `trial_end`.

## 6. Como medir o recadastro

Um cartão salvo pelo portal não envia `payment.method.created` nem `payment.method.attached`. Meça assim:

| Medida | Como obter | Fonte |
| --- | --- | --- |
| Assinatura passou a cobrar no cartão | Webhook `subscription.updated` (veja o que mudou em `previous_attributes`), confirmado por `GET /v1/subscriptions/{id}` com `collection_method: "charge_automatically"` e `default_payment_method` preenchido | `https://docs.chargefy.io/payments/customer-portal-api` |
| Cliente tem cartão salvo | `GET /v1/payment-methods?customer=cus_QiCDEd21hLKBQKpM` | Contrato OpenAPI |
| Cadastro por formulário próprio concluído | Webhook `setup.intent.succeeded` | `https://docs.chargefy.io/payments/save-card-for-later` |
| Fatura paga depois da troca | Webhook `invoice.paid` | `https://docs.chargefy.io/payments/customer-portal-api` |

Taxa de recadastro da coorte = assinaturas da coorte em `charge_automatically` dividido por assinaturas da coorte que eram cobradas no cartão na Iugu. Calcule a partir do de-para: uma leitura por assinatura. Com 500 assinaturas e 120 leituras por minuto, a medição leva no mínimo 500 / 120 = 4,2 minutos. Não repita a mesma consulta mais de 12 vezes por minuto.

Grave a medida no relatório de verificação da coorte. O critério de avanço para a coorte seguinte usa esse número.

## 7. Modelo de e-mail para o cliente final

Troque os campos entre colchetes. O texto não promete prazo e não diz que o cartão foi migrado.

```text
Assunto: Atualize o cartão da sua assinatura [NOME DO PLANO]

Olá, [NOME],

Estamos mudando o sistema que processa os pagamentos da [NOME DA EMPRESA].
Sua assinatura continua a mesma: mesmo plano, mesmo valor e mesma data de
renovação ([DATA DA PRÓXIMA RENOVAÇÃO]).

Por segurança, os dados do seu cartão não são copiados de um sistema para o
outro. Para seguir pagando no cartão, cadastre-o de novo neste link:

[LINK DIRETO]

O link é pessoal e vale até [DATA DE VALIDADE DO LINK]. Não encaminhe a
outra pessoa.

Se você não cadastrar o cartão, nada é cancelado: antes da próxima renovação
você recebe por e-mail uma fatura para pagar com Pix, boleto ou cartão.

Você não será cobrado duas vezes pelo período que já pagou.

Dúvidas: responda a este e-mail ou escreva para [E-MAIL DE SUPORTE].

[NOME DA EMPRESA]
```

Antes de enviar:

1. Confirme com o usuário o remetente, o e-mail de suporte e o nome que o cliente conhece.
2. Envie primeiro para um endereço do próprio usuário e abra o link no ambiente de produção.
3. Não inclua o link público da organização no envio em massa. Motivo na seção 4.
4. Segundo e terceiro envios vão só para quem ainda está em `send_invoice`. Sugestão inicial, ajuste com o usuário: 7 e 14 dias depois do primeiro.

## 8. Código da Iugu que sai

| Trecho da integração com a Iugu | O que fazer |
| --- | --- |
| Script `https://js.iugu.com/v2` e chamadas `Iugu.setAccountID`, `Iugu.setTestMode`, `Iugu.createPaymentToken` | Remova da tela depois da virada. Na Chargefy, a coleta é o checkout hospedado, o portal ou `confirmSetup`. |
| `POST https://api.iugu.com/v1/payment_token` no servidor | Remova. O servidor do produto não recebe número de cartão. |
| `POST https://api.iugu.com/v1/customers/{customer_id}/payment_methods` | Troque pelo fluxo B2 ou B3. |
| Coluna do banco com o ID do cartão na Iugu | Mantenha até o fim do período em paralelo. Crie outra coluna para o `pm_*`. Não reaproveite a mesma. |
| `customer_payment_method_id` em `POST https://api.iugu.com/v1/charge` | Troque por `payment_method` em `POST /v1/payment-intents`, com `customer` e `confirm: true`. |
| Tela que mostra bandeira e final do cartão a partir de `data.brand` e `data.last_digits` | Leia `card.brand` e `card.last4` do `pm_*` em `GET /v1/payment-methods?customer=`. |

## 9. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-01: a Chargefy recebe uma base de cartões exportada pela Iugu? Por qual canal, com qual atestado PCI e qual chave, em que prazo, e como cada cartão é ligado ao `cus_*`?
- P-22: na Iugu, quem pode assinar o pedido de exportação, qual é o prazo, quais colunas o CSV traz e como o arquivo chega ao provedor de destino?
