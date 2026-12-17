# Cartões e tokens

**Para que serve.** Explicar o que acontece com os cartões salvos na Stripe quando a base muda para a Chargefy, quem pede o quê a quem, e como o cliente final volta a ter um cartão na assinatura.

**Quando ler.** No plano (fase 3), antes de prometer qualquer coisa sobre cartões ao usuário. De novo na fase 7 (virada), ao montar a recoleta de cada coorte.

**Resumo.**

- Os identificadores de cartão da Stripe (`pm_...`, `card_...`, `src_...`, `tok_...`) só valem dentro da conta Stripe. Nenhuma chamada de API copia um cartão de uma plataforma para a outra.
- Há dois caminhos: pedir à Stripe a exportação dos cartões para um processador PCI DSS nível 1 (caminho A) ou pedir ao cliente final que cadastre o cartão de novo (caminho B).
- O caminho A depende de uma resposta do time da Chargefy que não está na documentação pública (pendência P-01). Não prometa ao usuário que os cartões migram.
- Enquanto não há cartão, a assinatura importada fica em `collection_method: "send_invoice"`: a cada renovação a Chargefy emite uma fatura em aberto, e o cliente paga pela página da fatura.
- A skill nunca lê, recebe nem encaminha número de cartão. Nenhum script deste pacote toca no arquivo de exportação de cartões.

Fontes: `https://docs.stripe.com/get-started/data-migrations/pan-export`, `https://docs.chargefy.io/payments/import-subscriptions`, `https://docs.chargefy.io/payments/save-card-for-later`, `https://docs.chargefy.io/payments/customer-portal-deep-links`, `https://docs.chargefy.io/payments/change-subscription-payment-method`, `https://docs.chargefy.io/payments/subscriptions-with-pix` e contrato OpenAPI da Chargefy. Lidas na íntegra em 2026-12-14.

## Sumário

1. O que não muda de lugar sozinho
2. Política da Stripe para exportar cartões
3. Caminho A: portabilidade pedida à Stripe
4. Caminho B: recoleta do cartão
5. A assinatura enquanto não há cartão
6. Fluxos de recoleta com as chamadas exatas
7. Acompanhar a recoleta
8. Modelo de e-mail para o cliente final
9. Como escolher o caminho
10. Pendências deste arquivo

## 1. O que não muda de lugar sozinho

| Na Stripe | O que é | Vale na Chargefy? |
| - | - | - |
| `pm_1MqLiJLkdIwHu7ixUEgbFdYF` | Payment Method: cartão salvo | Não. A Chargefy também usa o prefixo `pm_`, e o ID é outro |
| `card_...` | Cartão salvo pela API antiga de Sources e Tokens | Não |
| `src_...` | Source, da API antiga | Não |
| `tok_...` | Token de uso único gerado pelo Stripe.js | Não |
| `seti_...` | Setup Intent: o registro do cadastro do cartão | Não. A Chargefy também usa `seti_`, e o ID é outro |
| `card.fingerprint` | Identificador do número do cartão dentro da conta Stripe | Não. Não há campo equivalente no contrato da Chargefy |

O que as duas APIs devolvem de um cartão é só o dado seguro: bandeira, quatro últimos dígitos, mês e ano de validade. Com esses dados não se cria um cartão em lugar nenhum. Servem para duas coisas: contar quantos clientes têm cartão válido e personalizar a mensagem de recoleta ("o cartão final 4242").

A Chargefy guarda do cartão a bandeira, os quatro últimos dígitos e a validade. O número completo e o código de segurança não são armazenados nem devolvidos.

## 2. Política da Stripe para exportar cartões

Fato lido em `https://docs.stripe.com/get-started/data-migrations/pan-export` em 2026-12-14.

| Ponto | O que a página diz |
| - | - |
| Para quem a Stripe transfere | Só para outro processador de pagamentos em conformidade com PCI DSS nível 1 |
| Prova exigida do destino | O atestado de conformidade PCI vigente (AOC) do processador, ou a listagem dele no Visa Global Registry of Service Providers |
| Chave exigida do destino | Chave PGP pública do processador, com 4096 bits ou mais, hospedada em HTTPS num domínio do processador citado no AOC ou na listagem da Visa |
| Como começa | O dono da conta informa à Stripe o nome do novo processador |
| Canal | `https://support.stripe.com/contact/email?topic=migrations` |
| O que vai no arquivo | Um JSON criptografado com os clientes: `id`, `email`, `description`, `default_source`, `metadata` e a lista `cards`, cada cartão com `id`, `number`, `name`, `exp_month`, `exp_year` e endereço |
| Como o arquivo viaja | A Stripe combina a transferência segura direto com o novo processador. O arquivo não passa pelo dono da conta |
| O que fica de fora | Credenciais salvas pelo Link. A página diz que elas não podem ser transferidas entre processadores e são excluídas da exportação |
| O que a exportação não traz | Histórico de pagamentos, assinaturas e os demais objetos. A página manda buscar isso pela API ou pelo Dashboard |
| Acesso depois de sair | Os dados continuam acessíveis pelo Dashboard e pela API enquanto a conta não for fechada nem apagada |

O exemplo de arquivo da página não traz código de segurança do cartão.

A página trata de dados de cartão. Ela não declara prazo de atendimento nem cita outras credenciais salvas, como débito em conta. Essas perguntas vão ao suporte da Stripe no mesmo pedido (pendência P-16).

## 3. Caminho A: portabilidade pedida à Stripe

Este caminho só anda se o lado que recebe confirmar que recebe. A documentação pública da Chargefy lida em 2026-12-14 não descreve importação de cartões de outro processador. Trate o caminho A como `A confirmar` até a resposta da pendência P-01.

Quem pede o quê a quem:

| Passo | Quem | Pede o quê | A quem | Canal |
| - | - | - | - | - |
| 1 | Usuário, como dono da conta na Chargefy | A confirmação de que a Chargefy recebe a exportação de cartões da Stripe e os três dados que a Stripe exige do destino: nome do processador PCI DSS nível 1 que recebe o arquivo, AOC vigente ou listagem na Visa, e endereço HTTPS da chave PGP pública | Time da Chargefy | `https://chargefy.io/conversar` |
| 2 | Usuário, como dono da conta na Stripe | A exportação dos dados de cartão para o processador confirmado no passo 1 | Suporte da Stripe | `https://support.stripe.com/contact/email?topic=migrations` |
| 3 | Stripe | A validação dos requisitos do destino, a geração do arquivo criptografado e a transferência | Processador de destino | Direto entre as duas empresas |
| 4 | Usuário | A correspondência entre cada cartão exportado e o `pm_...` criado na Chargefy | Time da Chargefy | `A confirmar` (P-01) |
| 5 | Usuário ou agente | A troca da forma de cobrança de cada assinatura importada | API da Chargefy | `POST /v1/subscriptions/{id}`, seção 6.4 |

Informações para ter em mãos antes do passo 1:

- Quantos clientes têm cartão salvo na Stripe. Saem do arquivo `migracao/exportacao-stripe/payment_methods.jsonl`, agrupado por `customer`.
- Quantas assinaturas ativas cobram no cartão e a data da renovação mais próxima. Saem de `migracao/exportacao-stripe/subscriptions.jsonl`.
- Se a conta Stripe é uma só ou são várias, e se há cartões salvos em contas conectadas do Connect.

Informações para o passo 2:

- O nome do novo processador, que é o único dado que a página da Stripe pede para abrir o pedido.
- O que o time da Chargefy devolveu no passo 1.

O agente não abre esses pedidos. Os dois canais são formulários com login do dono da conta. O agente entrega ao usuário o texto pronto com os números do inventário e registra a data do pedido em `migracao/plano-de-migracao.md`.

Enquanto o caminho A não termina:

- As assinaturas são importadas sem cartão, como na seção 5. A importação não espera pelos cartões.
- A conta Stripe fica aberta. Fechar ou apagar a conta encerra o acesso aos dados.
- A recoleta do caminho B roda em paralelo para as coortes com renovação próxima. O usuário decide quais.

## 4. Caminho B: recoleta do cartão

O cliente final cadastra o cartão na Chargefy. É o caminho descrito no guia de migração da Chargefy: importar a assinatura sem cartão e coletar o cartão antes da próxima renovação.

Vale para toda a base quando o caminho A não se confirma. Vale sempre para:

- Credenciais salvas pelo Link, que a Stripe exclui da exportação.
- Cartões com validade vencida na data da virada. Ache-os em `payment_methods.jsonl` por `card.exp_year` e `card.exp_month`.
- Clientes cuja renovação chega antes do fim do caminho A.

Quatro formas de recoleta, da que pede menos código para a que pede mais:

| Forma | Quem age | Código novo |
| - | - | - |
| Página da fatura | O cliente paga a fatura da renovação com cartão e marca **Usar este cartão nas próximas cobranças** | Nenhum |
| Link copiado no Dashboard | O usuário copia **Copiar link de atualização de pagamento** na assinatura e envia ao cliente | Nenhum |
| Link gerado pela API | O script cria uma sessão do portal por assinatura e o sistema do usuário envia o link | Uma chamada por assinatura |
| Formulário próprio com Chargefy.js | O cliente digita o cartão numa página do usuário | Backend e frontend |

## 5. A assinatura enquanto não há cartão

Fatos lidos no guia de importação e na página de assinaturas pagas por fatura:

| Momento | O que acontece |
| - | - |
| Importação sem `default_payment_method` | A assinatura entra com `collection_method: "send_invoice"`. Nada é cobrado na importação |
| Antes da renovação | A Chargefy emite a fatura do novo ciclo, em aberto e cobrável. O padrão é 3 dias antes da virada, configurável de 0 a 30 dias em Configurações, Assinaturas e faturas, Assinaturas, campo **Enviar fatura antes da renovação (dias)** |
| Vencimento da fatura | Definido por `days_until_due` da assinatura. O padrão é `0`: a fatura vence na própria virada |
| Lembretes ao cliente | Fixos na fatura de renovação: 3 dias antes do vencimento, no vencimento e um por dia até 7 dias depois |
| Fatura vence sem pagamento | A assinatura importada como `active` passa para `past_due` e chega `subscription.updated`. A assinatura importada em teste passa para `past_due` quando o teste acaba e fica assim até a fatura ser paga |
| Depois do limite de atraso | Escolha da organização no campo **Se a fatura vencer sem pagamento**: manter em `past_due` (padrão), marcar como `unpaid` ou cancelar. Nas duas últimas, o prazo é de 30, 60 (padrão) ou 90 dias de atraso |
| Cliente define um cartão como padrão | A assinatura passa sozinha para `charge_automatically` e as renovações seguintes são cobradas no cartão |

Exemplo com a assinatura `sub_UsVYW1H9wWd7iaFt`, importada em 2026-12-14 com `billing_cycle_anchor` em `2026-12-19T09:41:27Z` e as configurações padrão: a fatura sai em 2026-12-16, vence em 2026-12-19 e os lembretes vão de 2026-12-16 a 2026-12-26. Se o cliente não pagar até o vencimento, a assinatura passa para `past_due`.

Consequências para o plano:

- O cliente final recebe e-mails da Chargefy sobre a fatura. Avise antes, com o modelo da seção 8, para que a primeira mensagem não seja uma cobrança de um remetente que ele não conhece. Se dá para suprimir ou personalizar esses e-mails nas assinaturas importadas é a pendência P-06.
- Importe com antecedência em relação à renovação. O guia da Chargefy recomenda evitar importar perto da próxima cobrança, para haver tempo de coletar o cartão. `Sugestão inicial, ajuste com o usuário`: só entra na coorte a assinatura cuja renovação está a 10 dias ou mais da data da importação.
- Decida com o usuário, antes da primeira coorte, o que o sistema dele faz com o acesso do cliente em `past_due`. A Chargefy muda o status e avisa por webhook. Liberar ou bloquear o acesso é regra do sistema do usuário.
- Confira com o usuário os três campos de configuração citados acima antes da primeira coorte. Eles valem para a organização inteira, não por assinatura.

## 6. Fluxos de recoleta com as chamadas exatas

### 6.1 Link direto do portal, por assinatura

Uma chamada por assinatura. O link leva o cliente direto ao cadastro do cartão, sem confirmação de e-mail.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-portal-sub_1MowQVLkdIwHu7ixeRlqHVzs" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_GHvNJie3UpSB8a68",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "subscription": "sub_UsVYW1H9wWd7iaFt" }
    }
  }'
```

Resposta, recortada:

```json
{
  "id": "cps_PCaNjJY7XoXvtoVyJN4qhBoh",
  "object": "customer_portal.session",
  "customer": "cus_GHvNJie3UpSB8a68",
  "status": "created",
  "expires_at": "2027-01-13T15:30:00Z",
  "url": "https://billing.chargefy.io/portal/session/cps_PCaNjJY7XoXvtoVyJN4qhBoh?..."
}
```

Regras do link, lidas na página de links diretos:

- Vale 30 dias, permite só a tarefa escolhida e deixa de aceitar mudanças quando a tarefa é concluída. Enquanto pendente, abre mais de uma vez.
- Quem tem o link conclui a tarefa. Envie só ao próprio cliente, por um canal em que o usuário confia. Não grave a `url` em log nem no arquivo de de-para.
- Com `subscription`, o cartão novo passa a valer naquela assinatura e vira o padrão do cliente. Sem `subscription` nem `invoice`, o cartão novo vira o padrão do cliente e passa a valer na assinatura mais recente que ainda aceita alteração.
- O campo `status` da sessão assume `created`, `opened`, `completed` ou `expired`.

A chave de idempotência protege por 24 horas. Para gerar um link novo depois que o primeiro expirou, use sufixo de rodada: `mig-stripe-portal-sub_1MowQVLkdIwHu7ixeRlqHVzs-2`.

Tempo: cada sessão é uma escrita. Com chave de organização o teto é de 120 escritas por minuto, então 12.000 assinaturas levam no mínimo 12.000 ÷ 120 = 100 minutos. Para 1.800 assinaturas de uma coorte, 15 minutos.

### 6.2 Link da fatura em aberto

Use quando a renovação já gerou fatura e o cliente ainda não pagou. Se o cliente adicionar um cartão novo por este link, a Chargefy tenta cobrar a fatura com ele, e as próximas cobranças da assinatura passam a usar o mesmo cartão.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_GHvNJie3UpSB8a68",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "invoice": "inv_9aQauDS1jKeg22Hx" }
    }
  }'
```

Ache a fatura em aberto da assinatura com `GET /v1/invoices`, filtros `subscription` e `status=open`. O resultado da cobrança chega por `invoice.paid` ou `invoice.payment.failed`.

### 6.3 Link copiado no Dashboard

Na assinatura, menu **Mais ações**, ação **Copiar link de atualização de pagamento**. O link vale 30 dias ou até o cliente concluir a troca. É da assinatura: o cartão novo passa a valer nela, sem cobrar na hora uma fatura em aberto. Serve para volume pequeno. `Sugestão inicial, ajuste com o usuário`: até 50 assinaturas.

### 6.4 Formulário próprio com Chargefy.js

Três passos. O número do cartão vai do navegador do cliente direto para a Chargefy.

Passo 1, no backend: iniciar o cadastro.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/setup-intents" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{ "customer": "cus_GHvNJie3UpSB8a68" }'
```

A resposta traz `id` (`seti_...`), `status: "requires_payment_method"` e `client_secret`. Envie o `client_secret` à página do cliente. Não o grave em log nem em ferramenta de análise.

Passo 2, no navegador: concluir com a chave publicável.

```html
<script src="https://api.chargefy.io/v1/chargefy.js"></script>
```

```javascript
const chargefy = Chargefy("pk_test_...");
const cadastro = await chargefy.confirmSetup({
  client_secret: clientSecretRecebidoDoBackend,
  payment_method_data: {
    type: "credit_card",
    card: { number: numeroDigitado, exp_month: mesDigitado, exp_year: anoDigitado, cvc: cvcDigitado },
    billing_details: { name: nomeDoTitular },
  },
});
// cadastro.status === "succeeded" e cadastro.payment_method === "pm_..."
```

Se o cartão não puder ser salvo, a resposta é `402` com o motivo em `error.code`. Exemplos da página: `single_use_card` e `card_setup_failed`. O cadastro volta para `requires_payment_method` e sai o evento `setup.intent.failed`. Se o cliente desistir, encerre com `POST /v1/setup-intents/{id}/cancel`.

Passo 3, no backend: ligar o cartão à assinatura.

```bash
curl -sS -X POST "https://api.chargefy.io/v1/subscriptions/sub_UsVYW1H9wWd7iaFt" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "collection_method": "charge_automatically",
    "default_payment_method": "pm_3FnF2oJH3xBjRqB4"
  }'
```

Dois cuidados nesta chamada:

- `metadata` na atualização substitui o conjunto inteiro. Não envie `metadata` aqui, ou reenvie as quatro chaves de rastreio junto.
- O cartão precisa ser do mesmo cliente da assinatura.

Para o cartão virar também o padrão do cliente, chame `POST /v1/payment-methods/{id}/attach` com `customer`.

O escopo PCI de um formulário próprio com Chargefy.js, comparado com o do Stripe Elements, não está documentado (pendência P-11). Se o projeto usava Elements para ficar fora do escopo de quem toca o número do cartão, prefira os links das seções 6.1 a 6.3 até a resposta.

### 6.5 Fatura em aberto e cartão já salvo

Quando o cliente já cadastrou o cartão e ainda há fatura em aberto, cobre a fatura:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/invoices/inv_9aQauDS1jKeg22Hx/pay" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Idempotency-Key: mig-stripe-pay-inv_9aQauDS1jKeg22Hx" \
  -H "Content-Type: application/json" \
  -d '{ "payment_method": "pm_3FnF2oJH3xBjRqB4" }'
```

A resposta traz a fatura ainda `open`. O resultado chega pelos eventos: aprovada, a fatura vira `paid`, a assinatura em atraso volta a `active` e saem `invoice.paid` e `subscription.updated`. Recusada, a fatura continua `open` e sai `invoice.payment.failed`.

Esta chamada cobra dinheiro de verdade em produção. Peça confirmação explícita do usuário antes de rodar em lote.

## 7. Acompanhar a recoleta

| Pergunta | Como responder |
| - | - |
| A assinatura já tem cartão? | `GET /v1/subscriptions/{id}`: `collection_method` é `charge_automatically` e `default_payment_method` não é nulo |
| Quais assinaturas da coorte ainda não têm? | Percorra as linhas `subscription` do lote em `migracao/de-para-ids.csv` e leia cada uma. 1.800 assinaturas a 120 leituras por minuto levam 15 minutos |
| Em tempo real | No handler de webhook, `subscription.updated` com `data.previous_attributes.collection_method` igual a `send_invoice`. Também chegam `setup.intent.succeeded` e `payment.method.attached` |
| O link foi aberto? | O campo `status` da sessão do portal: `opened` ou `completed` |

Registre no de-para, na coluna `observacao` da linha da assinatura, só o estado da recoleta: `sem cartao; link=cps_PCaNjJY7XoXvtoVyJN4qhBoh; enviado=2026-12-14`. Quando o cartão entrar, troque por `cartao em 2026-12-17`.

Meta da coorte, para decidir se a próxima coorte avança. `Sugestão inicial, ajuste com o usuário`: 70% das assinaturas da coorte com cartão cadastrado antes da própria renovação, e nenhuma reclamação de cobrança em dobro.

Régua de mensagens do sistema do usuário. `Sugestão inicial, ajuste com o usuário`: primeiro aviso 14 dias antes da renovação, segundo aviso 7 dias antes, e depois disso só os lembretes da própria fatura da Chargefy.

## 8. Modelo de e-mail para o cliente final

O envio é do sistema do usuário. O texto não promete prazo e não diz que os cartões foram transferidos. Ajuste as formas de pagamento da frase da fatura às que a conta tem ativas.

```text
Assunto: Atualize o cartão da sua assinatura do <NOME_DO_PRODUTO>

Olá, <NOME_DO_CLIENTE>.

Mudamos o sistema que processa os pagamentos da sua assinatura do
<NOME_DO_PRODUTO>. O plano, o valor de <VALOR> e a data de renovação,
<DATA_DA_RENOVACAO>, continuam os mesmos.

Os dados do seu cartão não foram levados para o novo sistema. Para a
renovação continuar automática, cadastre o cartão neste link:

<LINK_DE_ATUALIZACAO>

O link é pessoal. Não encaminhe esta mensagem.

Se a renovação chegar antes do cadastro, você recebe por e-mail uma fatura
da Chargefy, a empresa que passa a processar nossos pagamentos. A fatura
pode ser paga com Pix, boleto ou cartão.

Você não será cobrado duas vezes pelo mesmo período.

Dúvidas: <CANAL_DE_ATENDIMENTO>

<NOME_DA_EMPRESA>
```

Cuidados com o modelo:

- A frase sobre cobrança em dobro só é verdadeira se a assinatura na Stripe estiver com `cancel_at_period_end: true` antes do envio. Envie o e-mail depois desse passo da virada (fase 7), nunca antes.
- `<LINK_DE_ATUALIZACAO>` vale 30 dias. Para quem não concluiu, gere outro.
- Se o caminho A se confirmar para parte da base, essa parte recebe outro texto, sem pedido de cadastro.
- Como o nome da empresa aparece na fatura do cartão do cliente depois da virada é a pendência P-13. Não descreva a fatura do cartão no e-mail antes da resposta.

## 9. Como escolher o caminho

| Situação | Caminho |
| - | - |
| Base sem assinatura cobrada em cartão: só Pix e boleto | Nenhum. Não há cartão para levar |
| Venda avulsa com cartão, sem cartão salvo para recompra | Nenhum. O cliente digita o cartão na próxima compra, já na Chargefy |
| Assinaturas em cartão, P-01 sem resposta | Caminho B para todas as coortes. Abra o pedido do passo 1 do caminho A em paralelo |
| Assinaturas em cartão, P-01 respondido com sim | Caminho A para a base, caminho B para Link, cartões vencidos e coortes com renovação antes do fim da transferência |
| Assinaturas em cartão, P-01 respondido com não | Caminho B para toda a base |

Em todos os casos, leve o usuário a `https://chargefy.io/conversar` antes da primeira coorte de produção. O time da Chargefy acompanha o pedido de portabilidade e confirma a condição da conta.

## 10. Pendências deste arquivo

- **P-01**: `A confirmar`. A Chargefy, ou o processador de cartões que ela usa, recebe a exportação criptografada de cartões da Stripe? Qual é a entidade PCI DSS nível 1 que recebe, com AOC ou listagem na Visa e chave PGP de 4096 bits ou mais em HTTPS? Como chega ao usuário a correspondência entre `card_...` ou `pm_...` da Stripe e o `pm_...` da Chargefy? Quem responde: produto da Chargefy.
- **P-06**: `A confirmar`. Nas assinaturas importadas em `send_invoice`, dá para suprimir ou personalizar os e-mails de fatura e de lembrete enviados ao cliente final? Quem responde: produto da Chargefy.
- **P-11**: `A confirmar`. Qual é o escopo PCI do lojista que usa formulário próprio com `confirmSetup` do Chargefy.js, em comparação com o Stripe Elements? Quem responde: produto da Chargefy.
- **P-13**: `A confirmar`. Como o nome aparece na fatura do cartão do cliente final e onde uma organização que não é filha de plataforma define esse texto? Quem responde: produto da Chargefy.
- **P-14**: `A confirmar`. A Chargefy atualiza sozinha um cartão salvo que foi reemitido pelo banco? Quem responde: produto da Chargefy.
- **P-16**: `A confirmar`. Qual é o prazo da Stripe para a exportação, o pedido cobre cartões salvos em contas conectadas do Connect, e cobre outras credenciais salvas além de cartão? Quem responde: suporte da Stripe.
