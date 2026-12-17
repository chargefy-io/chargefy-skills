# Cartões e tokens

**Para que serve:** decidir o que fazer com os cartões guardados na Vindi, sem prometer o que nenhuma das duas plataformas documenta, e executar o recadastro na Chargefy com as chamadas exatas.

**Quando ler:** na fase 3, ao montar o plano, e na fase 7, antes de cada coorte que tenha assinatura paga com cartão.

**Resumo:**

- O token de cartão da Vindi (`payment_profile.gateway_token`) só vale dentro da Vindi. Ele não serve como `payment_method` na Chargefy.
- A API da Vindi devolve bandeira, seis primeiros e quatro últimos dígitos e validade. Não devolve o número do cartão. Não dá para recriar o cartão na Chargefy a partir da exportação.
- Há dois caminhos: pedir a portabilidade da base de cartões entre os provedores, ou pedir ao cliente que cadastre o cartão de novo. Nenhuma fonte pública garante o primeiro.
- A Chargefy não publica processo de entrada de base de cartões. A posição pública é que a portabilidade de tokens depende do provedor atual e que o caso é tratado com o time, em `https://chargefy.io/conversar`.
- A assinatura pode ser importada sem cartão. Ela fica em `send_invoice` e a renovação sai como fatura em aberto, paga com Pix, boleto ou cartão.
- Planeje a virada contando só com o recadastro. Se a portabilidade for confirmada, ela reduz o recadastro, não muda o plano.

## Sumário

1. Fontes citadas
2. O que cada plataforma guarda e devolve
3. Os dois caminhos
4. Caminho A: pedido de portabilidade
5. Caminho B: recadastro do cartão
6. O que acontece com a assinatura enquanto não há cartão
7. Parcelamento precisa do cartão antes da importação
8. Medir a base de cartões antes de planejar
9. Modelos de mensagem
10. Acompanhar a adesão
11. O que a skill nunca faz
12. Pendências deste arquivo

## 1. Fontes citadas

Lidas em 2026-12-14.

| Rótulo | Endereço |
| --- | --- |
| Contrato Chargefy | `https://docs.chargefy.io/openapi.json` |
| Migrar para a Chargefy | `https://docs.chargefy.io/migrate` |
| Importação | `https://docs.chargefy.io/payments/import-subscriptions` |
| Salvar cartão | `https://docs.chargefy.io/payments/save-card-for-later` |
| Links do portal | `https://docs.chargefy.io/payments/customer-portal-deep-links` |
| Portal do cliente | `https://docs.chargefy.io/payments/customer-portal` |
| Trocar cartão | `https://docs.chargefy.io/payments/change-subscription-payment-method` |
| Assinaturas com Pix | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| Página da fatura | `https://docs.chargefy.io/payments/hosted-invoice-page` |
| Cartões | `https://docs.chargefy.io/payments/cards` |
| Especificação Vindi | `https://vindi.github.io/api-docs/dist/` |
| Vindi: Gateway | `https://atendimento.vindi.com.br/hc/pt-br/articles/232002627` |
| Vindi: perfis via API | `https://atendimento.vindi.com.br/hc/pt-br/articles/115009609107` |
| Vindi: entrada de cartões | `https://atendimento.vindi.com.br/hc/pt-br/articles/360047017092` |
| Vindi: Área do Cliente | Artigo "Área do Cliente Vindi", em `https://atendimento.vindi.com.br` |

## 2. O que cada plataforma guarda e devolve

| Tema | Vindi | Chargefy | Fonte |
| --- | --- | --- | --- |
| Objeto do cartão salvo | `payment_profile`, ID inteiro (exemplo `330118`) | `payment_method`, ID `pm_*` (exemplo `pm_3FnF2oJH3xBjRqB4`) | Especificação Vindi, Contrato Chargefy |
| Onde o cartão fica | No cofre do Gateway Vindi, em ambiente com certificação PCI | Na Chargefy. Só bandeira, quatro últimos dígitos e validade ficam visíveis | Vindi: Gateway, Salvar cartão |
| O que a API devolve | `card_number_first_six`, `card_number_last_four`, `card_expiration` (formato `MM/AA`), `holder_name`, `payment_company`, `token`, `gateway_token`, `status`, `type` | `card.bin`, `card.brand`, `card.last4`, `card.exp_month`, `card.exp_year`, `billing_details`, `customer` | Especificação Vindi, Contrato Chargefy |
| Número completo do cartão | Não é devolvido | Não é devolvido | Especificação Vindi, Salvar cartão |
| Como o cartão entra | Tokenização com chave pública em `POST https://app.vindi.com.br/api/v1/public/payment_profiles`. O `gateway_token` vale 5 minutos | `POST /v1/setup-intents` no servidor e `confirmSetup` do Chargefy.js no navegador | Vindi: perfis via API, Salvar cartão |
| Entrada de base de outro provedor | Processo documentado: arquivo no leiaute padrão, cifrado com PGP, acompanhado pelo gerente de contas | Sem processo público (pendência P-01) | Vindi: entrada de cartões |
| Saída da base para outro provedor | Sem documento público encontrado (pendência P-13) | Fora do escopo desta migração | |

Consequência: a exportação da Vindi serve para saber quantos cartões existem, de quem são e quando vencem. Não serve para cobrar.

## 3. Os dois caminhos

| | Caminho A: portabilidade | Caminho B: recadastro |
| --- | --- | --- |
| O que é | Os provedores transferem a base de cartões entre si, em canal seguro | Cada cliente cadastra o cartão de novo, numa página da Chargefy |
| Quem executa | O provedor de origem e o time da Chargefy | O usuário (envio dos links) e o cliente final (cadastro) |
| Está documentado | Não, em nenhum dos dois lados (pendências P-01 e P-13) | Sim, com endpoints públicos |
| Depende de quem | Da resposta da Vindi e da resposta da Chargefy | Da ação de cada cliente |
| Risco principal | Não acontecer, ou acontecer depois da data da virada | Parte dos clientes não cadastrar antes da renovação |
| Papel da skill | Redigir os pedidos e preparar o de-para. Nunca tocar no arquivo de cartões | Gerar links, mensagens e relatórios de adesão |

Regra de planejamento: monte o plano com o caminho B para 100% da base. Abra o caminho A em paralelo, no primeiro dia. Uma resposta positiva de A diminui o volume de B.

## 4. Caminho A: pedido de portabilidade

### 4.1 Quem pede o quê, a quem e por onde

| Passo | Quem pede | A quem | Canal | O que pede |
| --- | --- | --- | --- | --- |
| 1 | O usuário, como titular da conta | Time da Chargefy | `https://chargefy.io/conversar` | Se a Chargefy recebe a base de cartões de outro provedor, e o que precisa receber (pendência P-01) |
| 2 | O usuário, como titular da conta | Vindi | Gerente de contas da Vindi, ou chamado aberto na Área do Cliente da Vindi (no site da Vindi, opção Suporte) | Se a Vindi exporta os cartões do cofre para outro provedor com certificação PCI, em que formato e com que prazo (pendência P-13) |
| 3 | O time da Chargefy e a Vindi | Um ao outro | Canal seguro definido pelos dois | A transferência do arquivo. O usuário e a skill não participam |
| 4 | O usuário | Time da Chargefy | O mesmo atendimento do passo 1 | A lista de `pm_*` criados e a que cliente cada um pertence |

Faça o passo 1 antes do passo 2. A resposta da Chargefy diz o que pedir à Vindi.

### 4.2 O que cada lado precisa

O que a Chargefy exige está em aberto (pendência P-01). O que a Vindi exige para a saída também (pendência P-13). Leve pronto o que a skill consegue levantar sem tocar em dado de cartão:

| Dado | De onde sai | Para quem |
| --- | --- | --- |
| Identificação da conta na Vindi: CNPJ e `id` da conta | `GET https://app.vindi.com.br/api/v1/merchants/current` | Vindi |
| Quantidade de perfis de cartão ativos | `GET https://app.vindi.com.br/api/v1/payment_profiles` com `query` igual a `status=active type=PaymentProfile::CreditCard`, lendo o cabeçalho `Total` | Vindi e Chargefy |
| Quantidade de assinaturas ativas pagas com cartão | Exportação de assinaturas, filtrando `payment_method.code` igual a `credit_card` | Chargefy |
| Distribuição por bandeira | Campo `payment_company.code` dos perfis exportados | Chargefy |
| Data da primeira renovação de cada coorte | `next_billing_at` das assinaturas | Vindi e Chargefy, para avaliar se o prazo cabe |
| De-para de clientes | Arquivo `migracao/de-para-ids.csv`, linhas com `objeto` igual a `customer` | Chargefy, para ligar cada cartão ao `cus_*` certo |
| De-para de perfis | Lista com `payment_profile.id`, `customer.id` e o `sub_*` de destino. Sem dígitos de cartão | Chargefy |

O leiaute que a Vindi publica para a entrada de cartões usa estas colunas: `customer.id`, `customer.code`, `customer.name`, `payment_profile.id`, `payment_company.code`, `payment_profile.gateway_token`, `payment_profile.created_at`, `payment_profile.card_number_first_six`, `payment_profile.card_number_last_four`, `payment_profile.holder_name` e `payment_profile.card_dueat`. Ele descreve a entrada na Vindi. Não há fonte que diga que a saída usa o mesmo leiaute.

### 4.3 Texto do pedido à Vindi

```text
Assunto: Portabilidade da base de cartões da conta <CNPJ>

Olá,

Somos titulares da conta <CNPJ>, id <id da conta>. Estamos mudando o processamento
das nossas assinaturas para outro provedor com certificação PCI DSS.

Precisamos saber:
1. A Vindi exporta os cartões guardados no cofre do Gateway Vindi para outro
   provedor com certificação PCI DSS?
2. Quais dados entram no arquivo e como cada cartão é ligado ao payment_profile.id
   e ao customer.id?
3. Qual é o formato do arquivo e como ele é cifrado e entregue?
4. Qual é o prazo e existe custo?
5. De quem a Vindi precisa receber o pedido e quais documentos são exigidos?

Temos hoje <N> perfis de pagamento de cartão ativos.

Obrigado.
```

Registre a resposta, com a data, em `migracao/plano-de-migracao.md`.

### 4.4 Se a portabilidade for confirmada

Estes passos só valem depois que o time da Chargefy confirmar que os cartões foram criados como `payment_method` dos clientes.

1. Para cada cliente da coorte, liste os cartões: `GET /v1/payment-methods?customer=cus_ESYjFSb97WsTEvsC&type=credit_card`.
2. Compare com o perfil da Vindi. O cartão certo tem `card.last4` igual a `card_number_last_four`, `card.bin` igual a `card_number_first_six` e validade igual a `card_expiration`. Exemplo: perfil `330118` com final `4444` e validade `08/29` corresponde a `card.last4` igual a `4444`, `card.exp_month` igual a `8` e `card.exp_year` igual a `2029`.
3. Com um único cartão correspondente, atualize a assinatura: `POST /v1/subscriptions/sub_ai6C2jrVwuXADkpJ` com `collection_method` igual a `charge_automatically` e `default_payment_method` igual ao `pm_*`.
4. Sem correspondência, ou com mais de uma, não escolha. Deixe a assinatura em `send_invoice` e mande o cliente para o caminho B.
5. Releia a assinatura e confira `default_payment_method` e `collection_method`.

Cartão transferido pode ser recusado na primeira cobrança. Trate essa recusa como qualquer renovação que falha: a fatura fica `open`, a assinatura vai para `past_due` e o cliente recebe o link de atualização.

## 5. Caminho B: recadastro do cartão

Há quatro formas. Escolha pela situação do cliente.

| Forma | Quando usar | Chamada | O que o cliente faz |
| --- | --- | --- | --- |
| B1. Link direto do portal | Padrão. Não exige tela nova | `POST /v1/customer-portal-sessions` com `flow_data.type` igual a `payment_method_update` | Abre o link e digita o cartão |
| B2. Tela própria com Chargefy.js | O produto já tem área logada com troca de cartão | `POST /v1/setup-intents` e `confirmSetup` no navegador | Digita o cartão na tela do produto |
| B3. Link público do portal | Sem envio individual: um link só, no site ou no rodapé dos e-mails | Nenhuma. Link copiado do Dashboard | Informa o e-mail, recebe um link de acesso e cadastra o cartão |
| B4. Página da fatura | O cliente só reage quando a cobrança chega | Nenhuma. A fatura de renovação é enviada por e-mail | Paga a fatura com cartão e marca **Usar este cartão nas próximas cobranças** |

### 5.1 B1: link direto do portal

1. Crie a sessão para a assinatura importada:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_ESYjFSb97WsTEvsC",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "subscription": "sub_ai6C2jrVwuXADkpJ" }
    },
    "return_url": "https://app.example.com/conta"
  }'
```

2. Envie o campo `url` da resposta ao próprio cliente. O link vale 30 dias, permite só essa tarefa e deixa de aceitar mudanças quando a tarefa é concluída.
3. Quem tem o link consegue concluir a tarefa. Envie só para o e-mail do cadastro. Não coloque o link em log nem em ferramenta de análise.
4. Depois de 30 dias sem uso, crie outra sessão.

Para cobrar uma fatura já aberta no momento do cadastro, envie `invoice` no lugar de `subscription`: quando o cliente adiciona um cartão novo, a Chargefy tenta cobrar a fatura com ele.

### 5.2 B2: tela própria

1. No servidor: `POST /v1/setup-intents` com `customer`. Guarde o `id` (`seti_*`) e envie o `client_secret` à página.
2. No navegador: `confirmSetup` do Chargefy.js com a chave publicável e os dados do cartão. O carregamento do script está em `https://docs.chargefy.io/api/chargefy-js`.
3. Com `status` igual a `succeeded`, o campo `payment_method` traz o `pm_*`.
4. No servidor: `POST /v1/subscriptions/{id}` com `collection_method` igual a `charge_automatically` e `default_payment_method` igual ao `pm_*`.
5. Para o cartão valer como padrão do cliente em cobranças futuras: `POST /v1/payment-methods/{id}/attach` com `customer`.

Cartão de uso único ou não aceito para cobrança futura devolve `402` com `code` igual a `single_use_card`. Falha sem recusa identificada devolve `card_setup_failed`. Nos dois casos o cadastro volta para `requires_payment_method` e aceita outra tentativa.

### 5.3 B3: link público do portal

O link fica em **Configurações → Assinaturas e faturas → Portal do cliente**, no Dashboard. O link do modo de teste é diferente do de produção. O cliente informa o e-mail da compra e recebe um link de acesso. O portal aceita 5 pedidos por e-mail e 100 no total por hora: num envio em massa, prefira B1.

### 5.4 B4: página da fatura

Sem ação do usuário. A fatura de renovação de uma assinatura sem cartão sai antes da data de cobrança e oferece Pix, boleto e cartão. Na página da fatura, a caixa **Usar este cartão nas próximas cobranças** vem desmarcada. Marcada, o cartão aprovado vira o padrão da assinatura e ela passa para `charge_automatically`. O aviso da fatura e o portal também oferecem o cadastro de um cartão.

### 5.5 Depois do cadastro

| Conferir | Como | Esperado |
| --- | --- | --- |
| A assinatura cobra no cartão | `GET /v1/subscriptions/{id}` | `collection_method` igual a `charge_automatically` e `default_payment_method` com um `pm_*` |
| O evento chegou | Handler do evento `payment.method.attached` e `subscription.updated` | Registro local atualizado |
| O de-para registra | Coluna `observacao` da linha da assinatura | `cartao_cadastrado` e a data |

A página de assinaturas com Pix informa que a assinatura passa sozinha para `charge_automatically` quando o assinante define um cartão como padrão, e a página da fatura informa o mesmo para a caixa marcada no pagamento. Confirme em modo de teste, na fase 4, com uma assinatura importada: se `collection_method` continuar `send_invoice` depois do cadastro pelo portal, o handler de `payment.method.attached` faz a atualização do passo 4 de B2.

## 6. O que acontece com a assinatura enquanto não há cartão

| Momento | Estado na Chargefy | O que o cliente recebe | O que o sistema do usuário faz |
| --- | --- | --- | --- |
| Logo depois da importação | `status` igual a `active`, `collection_method` igual a `send_invoice`, `latest_invoice` nulo | Nada da Chargefy | Envia a mensagem de recadastro (seção 9) |
| Antes da data de cobrança | A fatura do próximo ciclo é emitida com a antecedência configurada: 3 dias por padrão, de 0 a 30 | E-mail da fatura, com Pix, boleto e cartão | Processa `invoice.finalized` |
| No vencimento, sem pagamento | A assinatura passa para `past_due` e sai `subscription.updated` | Lembretes fixos: 3 dias antes, no vencimento e um por dia até 7 dias depois | Mantém ou suspende o acesso conforme a regra do produto |
| Fatura paga | `invoice.paid`. A assinatura volta para `active` | Recibo | Libera o acesso do ciclo |
| Atraso além do limite | Conforme a escolha em **Configurações → Assinaturas e faturas → Assinaturas**: manter em atraso (padrão), marcar como não paga (`unpaid`) ou cancelar. O prazo é de 30, 60 (padrão) ou 90 dias | | Processa `subscription.updated` ou `subscription.canceled` |

Exemplo com datas: assinatura importada com `billing_cycle_anchor` igual a `2026-12-20T03:00:00Z` e antecedência de 3 dias. A fatura sai em 17/12/2026 e vence em 20/12/2026. O cliente que cadastrar o cartão até 16/12/2026 é cobrado no cartão em 20/12/2026, sem fatura por e-mail.

A antecedência fica em **Configurações → Assinaturas e faturas → Assinaturas → Enviar fatura antes da renovação (dias)**. Confira o valor antes da primeira coorte.

Assinatura importada em trial e sem cartão passa para `past_due` no fim do trial, até a fatura ser paga.

## 7. Parcelamento precisa do cartão antes da importação

O plano de parcelas de uma assinatura (`payment_settings.payment_method_options.credit_card.installments.plan`) só é aceito na criação, é somente leitura na atualização e é recusado em assinatura cobrada por fatura, com `400 subscription_installments_not_supported`.

Consequência para assinatura anual parcelada na Vindi (`subscription.installments` maior que `1`):

1. Sem cartão na Chargefy, a assinatura importada fica em `send_invoice` e não leva o plano de parcelas.
2. Para manter o parcelamento, o cliente cadastra o cartão antes (B1 sem `subscription`, ou B2). Depois a assinatura é importada já com `default_payment_method` e com o plano de parcelas.
3. Se o cartão não chegar antes da renovação, importe sem parcelas. A renovação sai como fatura do valor inteiro. A página da fatura oferece parcelamento no cartão conforme a configuração em **Configurações → Assinaturas e faturas → Faturas**, seção **Parcelamento na página da fatura**.

Marque estas assinaturas no plano como coorte própria: elas precisam do cartão antes da carga.

## 8. Medir a base de cartões antes de planejar

Calcule estes números com a exportação, sem abrir dado de cartão além de bandeira, final e validade.

| Número | Como calcular | Para que serve |
| --- | --- | --- |
| Assinaturas ativas com cartão | `payment_method.code` igual a `credit_card` e `status` igual a `active` | Tamanho do recadastro |
| Assinaturas ativas com boleto ou Pix | Os demais códigos de método | Viram `send_invoice` sem recadastro |
| Cartões vencidos | `card_expiration` anterior ao mês da virada | Clientes que teriam de trocar o cartão de qualquer forma |
| Cartões que vencem até a primeira renovação | `card_expiration` anterior a `next_billing_at` | Prioridade no envio |
| Clientes com mais de um perfil ativo | Contagem de perfis por `customer.id` | Casos em que a portabilidade exigiria escolha manual |
| Assinaturas parceladas | `installments` maior que `1` | Coorte que precisa do cartão antes da carga |

Exemplo: 2.000 assinaturas ativas, 1.400 com cartão, 600 com boleto. Dos 1.400 cartões, 90 já venceram. O recadastro atinge 1.400 clientes e 90 deles trocariam o cartão mesmo sem migração.

## 9. Modelos de mensagem

Regras para qualquer mensagem: não prometer prazo, não dizer que o cartão foi transferido, dizer o nome que vai aparecer na fatura do cartão, dar um canal de dúvida. O nome na fatura é o campo **Nome na fatura**, em **Configurações → Organização**, com 5 a 22 caracteres, sem acentos e em maiúsculas.

Primeira mensagem:

```text
Assunto: Atualize a forma de pagamento da sua assinatura {{nome_do_plano}}

Olá, {{primeiro_nome}}.

Estamos mudando o sistema que processa os pagamentos da {{nome_da_empresa}}.
Sua assinatura continua a mesma: mesmo plano, mesmo valor ({{valor}}) e mesma
data de cobrança ({{data_da_proxima_cobranca}}).

Por segurança, os dados do seu cartão não são levados de um sistema para o outro.
Para continuar pagando com cartão, cadastre-o de novo neste link:

{{link_de_atualizacao}}

O link é pessoal. Não encaminhe.

Se você não cadastrar o cartão, vamos enviar a próxima cobrança por e-mail, e
você poderá pagar com Pix, boleto ou cartão.

Na fatura do cartão, a cobrança vai aparecer como {{nome_na_fatura}}.

Dúvidas: {{canal_de_suporte}}.

{{assinatura_da_empresa}}
```

Lembrete, para quem não cadastrou:

```text
Assunto: Sua próxima cobrança chega por e-mail em {{data_da_fatura}}

Olá, {{primeiro_nome}}.

Ainda não recebemos o novo cadastro do seu cartão. Sua assinatura {{nome_do_plano}}
continua ativa.

A próxima cobrança, de {{valor}}, vence em {{data_da_proxima_cobranca}} e vai chegar
por e-mail, com opção de Pix, boleto ou cartão.

Para voltar à cobrança automática no cartão, use este link:

{{link_de_atualizacao}}

Dúvidas: {{canal_de_suporte}}.

{{assinatura_da_empresa}}
```

Antes de enviar: o usuário aprova o texto, a lista de destinatários e a data. A skill não envia e-mail por conta própria. Em contas com marca própria da plataforma, troque o nome da empresa pelo nome que o cliente final conhece.

Calendário de envio. Sugestão inicial, ajuste com o usuário:

| Quando | O quê |
| --- | --- |
| 30 dias antes da primeira renovação na Chargefy | Primeira mensagem |
| 15 dias antes | Lembrete para quem não cadastrou |
| 5 dias antes | Último lembrete. A fatura sai 3 dias antes, com a antecedência padrão |

O link de B1 vale 30 dias. No lembrete, gere um link novo se o primeiro foi criado há mais de 25 dias.

## 10. Acompanhar a adesão

Conte, por coorte, quantas assinaturas importadas já cobram no cartão.

```bash
curl -sS -G "https://api.chargefy.io/v1/subscriptions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  --data-urlencode "status=active" \
  --data-urlencode "limit=100"
```

Para cada assinatura cujo `metadata.migration_batch` é o da coorte, leia `collection_method` e `default_payment_method`. A API não filtra por `metadata`: percorra as páginas com `starting_after` e filtre no código.

| Indicador | Conta | Uso |
| --- | --- | --- |
| Taxa de recadastro | Assinaturas com `default_payment_method` preenchido, divididas pelas assinaturas com cartão na Vindi | Decide o envio do lembrete |
| Faturas abertas da coorte | `GET /v1/invoices` com `status` igual a `open` e `subscription` de cada assinatura | Mostra quem vai pagar por fatura |
| Assinaturas em atraso | `status` igual a `past_due` | Entra no critério de avanço da coorte seguinte |

Exemplo: coorte de 200 assinaturas com cartão na Vindi. Dez dias depois da primeira mensagem, 124 têm `default_payment_method`. Taxa de recadastro: 124 dividido por 200, igual a 62%. As outras 76 recebem o lembrete.

## 11. O que a skill nunca faz

- Não pede, não lê, não grava e não transmite número de cartão nem código de segurança.
- Não abre o arquivo de portabilidade. Se o usuário receber esse arquivo, a orientação é não o colocar no repositório nem no computador de desenvolvimento, e combinar a entrega direto entre os provedores.
- Não usa `gateway_token` nem `token` da Vindi em chamada à Chargefy.
- Não afirma que os cartões migram.
- Não envia mensagem a cliente final sem aprovação do usuário.
- Não cria cartão de teste em produção. Cartões de teste ficam em `https://docs.chargefy.io/api-reference/sandbox`, só com chave `ch_test_*`.

## 12. Pendências deste arquivo

- P-01: a Chargefy recebe a base de cartões exportada do cofre de outro provedor? Quais dados, formato, canal e prazo? Responde: time da Chargefy.
- P-09: a Chargefy atualiza sozinha um cartão vencido ou reemitido? A Vindi tem esse serviço com o nome Renova. Responde: time da Chargefy.
- P-13: a Vindi exporta a base de cartões do cofre do Gateway Vindi para outro provedor com certificação PCI? Processo, formato e prazo. Responde: suporte da Vindi.
