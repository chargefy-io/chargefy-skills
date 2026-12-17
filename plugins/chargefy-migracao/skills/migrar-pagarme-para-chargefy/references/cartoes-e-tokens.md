# Cartões e tokens: do Pagar.me para a Chargefy

## Para que serve

Decidir o que fazer com os cartões salvos no Pagar.me: quem pede o quê a quem, o que acontece com cada assinatura enquanto o cartão não chega e como coletar o cartão de novo na Chargefy, com as chamadas exatas e um modelo de e-mail.

## Quando ler

- Na fase 3 (plano), para escolher entre pedido de portabilidade e recoleta, e para dimensionar a antecedência das coortes.
- Na fase 4 (sandbox), ao trocar a tokenização do front-end.
- Na fase 7 (virada por coortes), ao enviar os links de recadastro e acompanhar a adesão.

## Resumo

- Token e cartão salvo não mudam de provedor por chamada de API. O `card_*` e o `token_*` do Pagar.me não valem na Chargefy.
- A skill não promete que os cartões migram. Há dois caminhos: pedir a portabilidade da base ao Pagar.me, com apoio do time da Chargefy, ou coletar o cartão de novo.
- A documentação lida do Pagar.me descreve como ele recebe cartões de outro provedor. Não descreve a saída (P-01). A documentação lida da Chargefy não descreve o recebimento de base de cartões (P-12).
- Assinatura importada sem cartão fica em `send_invoice`: no próximo ciclo nasce uma fatura em aberto, paga por Pix, boleto ou cartão na página da fatura.
- Há quatro fluxos de recoleta documentados: link direto de troca de cartão, link público do portal, tela própria com Setup Intent e Chargefy.js, e a caixa da página da fatura.
- Número de cartão nunca passa pelo repositório, pelo agente nem pela conversa.

## Sumário

1. O que existe de cada lado
2. O que a documentação afirma sobre portabilidade
3. Caminho A: pedido de portabilidade da base
4. Caminho B: recoleta do cartão
5. O que acontece com a assinatura enquanto o cartão não chega
6. Como escolher o caminho
7. Comunicação com o cliente final e modelo de e-mail
8. Acompanhamento da recoleta
9. Tokenização no front-end depois da virada
10. O que a skill nunca faz
11. Pendências deste arquivo

## 1. O que existe de cada lado

| Item | Pagar.me | Chargefy |
| - | - | - |
| Cartão salvo | `card`, com ID `card_` mais 16 caracteres, ligado a um `customer`. O conjunto de cartões de um cliente é a carteira | `payment_method`, com ID `pm_*` e `type` `credit_card`, ligado a um `customer` |
| Dados que a API devolve | `first_six_digits`, `last_four_digits`, `brand`, `holder_name`, `exp_month`, `exp_year`, `status` | `card.bin`, `card.last4`, `card.brand`, `card.exp_month`, `card.exp_year` |
| Status do cartão | `active`, `deleted`, `expired` | Não há campo de status no `payment_method`; cartão removido sai pelo evento `payment.method.detached` |
| Token de uso único | `token_*`, criado no navegador com a chave pública. Dura no máximo 60 segundos e vale uma vez | Não há token avulso. O navegador confirma um `payment_intent` ou um `setup_intent` com o `client_secret`, pelo Chargefy.js |
| Legado v1 a v4 | `card_hash`, gerado no navegador com a `encryption_key`, e `card_id` | Não se aplica |
| Reuso do cartão do legado na v5 | A Core v5 aceita o `card_id` do legado nas rotas de cobrança, pedido e assinatura, dentro do mesmo cadastro | Não se aplica: vale só entre as gerações do Pagar.me |
| Bandeiras de crédito | `Elo`, `Mastercard`, `Visa`, `Amex`, `JCB`, `Aura`, `Hipercard`, `Diners`, `Discover` | `visa`, `mastercard`, `amex`, `elo`, `diners`, `discover`, `aura`, `jcb`, `hipercard`, `banescard`, `cabal` |
| Voucher | `type` `voucher`, com as bandeiras `VR`, `Pluxee`, `Ticket`, `Alelo` | `sem equivalente`: não está entre as onze bandeiras aceitas. Assinatura paga com voucher passa a ser cobrada por fatura, ou o cliente cadastra um cartão de crédito |
| Onde o número é digitado | Em campo do tokenizecard.js ou do checkout do Pagar.me | Em campo da sua página, lido pelo Chargefy.js, ou nas páginas hospedadas da Chargefy |

Fontes, lidas em 2026-12-14: `https://docs.pagar.me/reference/cartões-1`, `https://docs.pagar.me/reference/tokenização-1`, `https://docs.pagar.me/reference/pagarme-js`, `https://docs.pagar.me/docs/tokenizecard`, `https://docs.pagar.me/page/solução-de-migração-automática-de-cartões`, `https://docs.chargefy.io/payments/payment-methods` e o objeto `payment_method` do contrato OpenAPI da Chargefy.

## 2. O que a documentação afirma sobre portabilidade

| Afirmação | Lado | Fonte | O que isso permite concluir |
| - | - | - | - |
| Quem vem de outro meio de pagamento pode pedir que os cartões fiquem disponíveis na conta do Pagar.me | Pagar.me, entrada | `https://docs.pagar.me/page/fluxo-de-migração-de-cartões` | O Pagar.me recebe base de cartões |
| O meio de pagamento de origem precisa seguir as normas do PCI | Pagar.me, entrada | Mesma página | A troca de base ocorre só entre provedores com certificação PCI |
| A base chega em arquivo `.CSV`, UTF-8, sem quebra de linha dentro de campo, na ordem `card_number`, `card_holder_name`, `expiration_date` (formato `MMYY`), `customer_id` | Pagar.me, entrada | Mesma página | Mostra quais dados uma portabilidade leva: número, nome e validade. O código de segurança não está na lista |
| O arquivo é criptografado com a chave pública do Pagar.me, publicada em `https://pagar.me/security.pub`, e enviado por e-mail a `security@pagar.me` | Pagar.me, entrada | Mesma página | O arquivo trafega cifrado, entre equipes de segurança |
| A Core v5 aceita o `card_id` do legado, no mesmo cadastro | Pagar.me, interno | `https://docs.pagar.me/page/solução-de-migração-automática-de-cartões` | Vale só entre as gerações do Pagar.me |
| Uma assinatura pode entrar sem cartão. O cliente vai ao portal ou o cartão é salvo antes da primeira cobrança | Chargefy | `https://docs.chargefy.io/migrate` | A recoleta é o caminho documentado pela Chargefy |

O que nenhuma página lida afirma:

- Que o Pagar.me exporta a base de cartões de uma conta para outro provedor. `A confirmar` (P-01).
- Que a Chargefy recebe base de cartões exportada por outro provedor. `A confirmar` (P-12).

Por isso, nunca escreva no plano, em e-mail nem em resposta ao usuário que "os cartões serão migrados". Escreva que o pedido foi aberto e que a recoleta segue em paralelo.

## 3. Caminho A: pedido de portabilidade da base

Quem pede o quê, a quem e por qual canal:

| Passo | Quem | Pede o quê | A quem | Canal | O que informar |
| - | - | - | - | - | - |
| 1 | Usuário, com o agente redigindo a mensagem | Se a Chargefy recebe base de cartões exportada por outro provedor PCI, em qual formato, com qual criptografia e por qual canal de envio (P-12) | Time da Chargefy | `https://chargefy.io/conversar` | Organização (`org_*`), origem (Pagar.me, com a geração da API), quantidade de assinaturas ativas com cartão, data da primeira coorte |
| 2 | Titular da conta no Pagar.me | Se o Pagar.me exporta a base de cartões da conta para outro provedor PCI, quais documentos exige do provedor de destino e qual é o procedimento (P-01) | Suporte do Pagar.me | O atendimento que a conta já usa no Pagar.me | Identificação da conta (`acc_*`), quem é o titular, o provedor de destino |
| 3 | Titular da conta, só com resposta positiva nos passos 1 e 2 | A exportação, direto para a equipe de segurança do destino | Suporte do Pagar.me | O canal indicado na resposta do passo 2 | O que as duas equipes pedirem |
| 4 | Time da Chargefy, só com resposta positiva | Devolve a relação entre o identificador de cada cartão na origem e o `pm_*` criado | Usuário | O canal combinado no passo 1 | A relação entre `customer_id` da origem e `cus_*` da Chargefy, tirada do arquivo de de-para |

Perguntas exatas para o passo 1 (copie na mensagem):

1. A Chargefy recebe base de cartões exportada por outro provedor com certificação PCI?
2. Em qual formato de arquivo, com qual chave de criptografia e por qual canal de envio?
3. Os cartões entram como `payment_method` ligados aos `customer` já importados? Qual campo liga cada cartão ao cliente?
4. Como eu recebo a relação entre o cartão na origem e o `pm_*`?
5. Depois da carga, o que preciso chamar para a assinatura importada passar a cobrar o cartão?

Perguntas exatas para o passo 2:

1. O Pagar.me exporta a base de cartões salvos da minha conta para outro provedor com certificação PCI?
2. Quais documentos do provedor de destino são exigidos?
3. Em qual formato e por qual canal o arquivo é entregue, e a quem?
4. Os cartões criados no legado v1 a v4 entram na mesma exportação?

O que cada lado precisa para o caminho A andar:

| Lado | Precisa |
| - | - |
| Usuário | Clientes já importados na Chargefy e o arquivo de de-para preenchido, para ligar cada cartão a um `cus_*` |
| Pagar.me | A confirmar na resposta do passo 2 |
| Chargefy | A confirmar na resposta do passo 1 |

Regras do caminho A:

- O arquivo de cartões, se existir, trafega entre as equipes de segurança dos dois provedores. Ele não passa pelo usuário, pelo repositório, pelo agente nem pela conversa.
- Não espere a resposta para começar a recoleta. Abra os dois pedidos no primeiro dia do plano e siga o caminho B em paralelo.
- Sem resposta positiva dos dois lados até a data de corte da primeira coorte, a coorte segue só pelo caminho B.
- Não prometa prazo ao cliente final com base nesse pedido.

## 4. Caminho B: recoleta do cartão

Quatro fluxos, todos documentados pela Chargefy. Todos exigem o cliente já criado na Chargefy.

| Fluxo | Quando usar | Chamada ou tela | Validade do link |
| - | - | - | - |
| B1. Link direto de troca de cartão | Assinatura importada; você envia o link por e-mail ou mensagem | `POST /v1/customer-portal-sessions` com `flow_data.type` igual a `payment_method_update` | 30 dias |
| B2. Link público do portal | Rodapé do site, área "Minha conta", e-mails de cobrança | Dashboard, em Configurações, Assinaturas e faturas, Portal do cliente | Não expira |
| B3. Tela própria | O produto tem área logada e você quer o cadastro dentro dela | `POST /v1/setup-intents` no servidor e `chargefy.confirmSetup` no navegador | Não há link: o cadastro ocorre na sua página |
| B4. Página da fatura | Cliente que não recadastrou até a emissão da fatura | Caixa "Usar este cartão nas próximas cobranças" na página hospedada da fatura | 30 dias desde a emissão da fatura |

### B1. Link direto de troca de cartão

```bash
curl -sS -X POST "https://api.chargefy.io/v1/customer-portal-sessions" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "customer": "cus_Qm7Rt2Xv9Lp4Zk1N",
    "flow_data": {
      "type": "payment_method_update",
      "payment_method_update": { "subscription": "sub_Ny3Xc7LpVb9RtK5w" }
    },
    "return_url": "https://app.example.com/conta"
  }'
```

- A resposta traz `url`, `expires_at` e `status` (`created`, `opened`, `completed` ou `expired`).
- Com `flow_data`, o link vale 30 dias e abre só essa ação. Sem `flow_data`, o link vale 1 hora e o cliente confirma o acesso pelo e-mail.
- A chave precisa do escopo `write`.
- O link é pessoal: gere um por cliente e por assinatura. Não publique em página aberta.
- O mesmo link existe na Dashboard, na página da assinatura: "Copiar link de atualização de pagamento".
- Quando o cliente salva um cartão para uma assinatura que era paga por fatura, os próximos ciclos passam a ser cobrados nesse cartão. A fatura já aberta continua disponível até ser paga.

### B2. Link público do portal

- Cada organização tem um link permanente, no formato `https://billing.chargefy.io/portal/login/{public_token}`. O link de teste é diferente do de produção.
- O cliente informa o e-mail da compra e recebe um link de acesso, válido por 1 hora.
- Limite: 5 pedidos de acesso por e-mail e 100 no total por hora.
- Com mais de um cliente no mesmo e-mail, o portal abre o que tem a assinatura ativa, em teste ou em atraso mais recente.
- O portal mostra uma assinatura por vez. Para cliente com mais de uma, use o fluxo B1 com o ID de cada assinatura.
- O portal não abre dentro de `iframe`.

### B3. Tela própria com Setup Intent

1. Garanta o CPF ou CNPJ no cliente. Sem `document`, a criação do cadastro de cartão devolve `422`. Atualize com `POST /v1/customers/{id}` antes.
2. No servidor: `POST /v1/setup-intents` com `customer`. A resposta nasce com `status` `requires_payment_method` e `usage` `off_session`.
3. Envie só o `client_secret` à página do cliente logado.
4. No navegador: `chargefy.confirmSetup` com `client_secret` e os dados digitados.
5. No servidor, ao receber `setup.intent.succeeded`: `POST /v1/subscriptions/{id}` com `default_payment_method` igual ao `pm_*` e `collection_method` igual a `charge_automatically`.

Limites documentados deste fluxo:

- Só `credit_card` pode ser salvo.
- Salvar o cartão não verifica saldo, não faz pré-autorização e não garante aprovação futura.
- Falha devolve `402`, com `single_use_card` ou `card_setup_failed`, e dispara `setup.intent.failed`.
- Não há `DELETE` de `payment_method` pela API. Para desvincular, `POST /v1/payment-methods/{id}/detach`.

### B4. Página da fatura

- Em fatura de assinatura, a caixa "Usar este cartão nas próximas cobranças" vem desmarcada.
- Marcada, o cartão aprovado vira a forma de pagamento padrão da assinatura, e a assinatura passa de `send_invoice` para `charge_automatically`.
- O link da fatura está em `invoice.hosted_invoice_url` e vale 30 dias desde a emissão. Link expirado pede o e-mail cadastrado e envia outro acesso à mesma fatura.

## 5. O que acontece com a assinatura enquanto o cartão não chega

| Momento | Estado da assinatura | O que a Chargefy faz | O que o cliente final vê |
| - | - | - | - |
| Logo depois da importação | `active`, `collection_method` `send_invoice`, `default_payment_method` nulo, `latest_invoice` nulo | Nada até a emissão da fatura | Nada |
| Emissão da fatura do próximo ciclo | `active` | Emite a fatura antes da virada do ciclo. A antecedência é de 0 a 30 dias, padrão 3, em Configurações, Assinaturas e faturas, Assinaturas, "Enviar fatura antes da renovação (dias)" | E-mail com o link da fatura |
| Vencimento | `active` | Vence `days_until_due` dias depois da virada. O padrão é `0`: vence na virada | Lembretes: 3 dias antes, no vencimento e um por dia até 7 dias depois |
| Cliente paga a fatura por Pix, boleto ou cartão | `active` | `invoice.paid` | Página da fatura com a situação "Paga" |
| Cliente paga com cartão e marca a caixa | `active`, `charge_automatically` | Os próximos ciclos são cobrados no cartão | Cobrança automática a partir do ciclo seguinte |
| Fatura vence sem pagamento | `past_due` | `subscription.updated`. O desfecho posterior é configuração da organização: manter em atraso (padrão), marcar como não paga ou cancelar, com prazo de 30, 60 (padrão) ou 90 dias nas duas últimas | A fatura continua aberta e aceita pagamento em atraso |

Consequências para o plano:

- Nenhum cliente fica sem cobrança por falta de cartão: o ciclo vira fatura. O risco é de atraso no pagamento, não de perda da assinatura.
- A fatura de renovação não tem multa nem juros e aceita pagamento depois do vencimento.
- Seu sistema precisa tratar `invoice.paid` como o sinal de acesso. Não use a data do ciclo como prova de pagamento.
- Assinatura importada em trial segue outra regra. No fim do trial, sem cartão, vale `trial_settings.end_behavior.missing_payment_method`: no padrão `create_invoice`, a fatura nasce em aberto e a assinatura passa a `past_due` até o pagamento; as outras opções são `pause` e `cancel`. Colete o cartão antes do fim do trial.

## 6. Como escolher o caminho

| Situação | Caminho |
| - | - |
| Nenhuma assinatura é paga com cartão | Nenhum: as assinaturas seguem por fatura |
| Há assinaturas com cartão e a primeira coorte vira antes das respostas de P-01 e P-12 | B para a primeira coorte; A continua aberto |
| P-01 e P-12 respondidos com "sim" e com procedimento | A para as coortes seguintes; B para quem ficar fora da carga |
| P-01 ou P-12 respondido com "não" | B para toda a base |
| Cartão com `status` `expired` ou `deleted` na origem | B: não há o que portar |
| Cartão do tipo `voucher` | Fatura a cada ciclo, ou B com cartão de crédito |

Peça ao usuário, antes de montar as coortes: quantas assinaturas ativas usam cartão, quantas usam boleto e se existe área logada no produto. A contagem sai da exportação, pelo campo `payment_method` de cada assinatura.

## 7. Comunicação com o cliente final e modelo de e-mail

Régua de avisos. Os números abaixo são `Sugestão inicial, ajuste com o usuário`:

| Quando | Mensagem | Link |
| - | - | - |
| 21 dias antes da próxima cobrança | Aviso da mudança e pedido de recadastro | B1 |
| 10 dias antes | Lembrete, só para quem não recadastrou | B1 |
| 3 dias antes | A Chargefy já envia a fatura (padrão da organização). Não envie outro e-mail no mesmo dia | Fatura (B4) |

Os e-mails da Chargefy (fatura e lembretes) saem sozinhos. Os avisos de recadastro saem do seu sistema: a skill gera a lista e o texto, e quem envia é o serviço de e-mail que o projeto já usa.

Modelo de e-mail. Troque os campos entre chaves. Não acrescente prazo de migração, promessa de que nada muda nem comparação com o provedor anterior.

```text
Assunto: Atualize o cartão da sua assinatura {{nome_do_plano}}

Olá, {{primeiro_nome}}.

Mudamos o sistema que processa os pagamentos da {{nome_da_empresa}}.
Sua assinatura {{nome_do_plano}} continua ativa, com o mesmo valor
({{valor}}) e a mesma data de cobrança.

Por segurança, os dados do seu cartão não são copiados de um sistema
para o outro. Para continuar com a cobrança automática, cadastre o
cartão de novo neste link seguro:

{{link_de_atualizacao}}

Sua próxima cobrança é em {{data_da_proxima_cobranca}}. Se o cartão não
estiver cadastrado até lá, você recebe por e-mail uma fatura que pode
ser paga com Pix, boleto ou cartão.

Na fatura do cartão, a cobrança aparece como {{nome_na_fatura}}.

Dúvidas: {{canal_de_suporte}}.

{{nome_da_empresa}}
```

Regras do envio:

- `{{link_de_atualizacao}}` é o `url` do fluxo B1, um por cliente. O link vale 30 dias: gere de novo antes de cada lembrete enviado depois disso.
- `{{nome_na_fatura}}` é o "Nome na fatura" da organização, em Configurações, Organização. Confira antes do primeiro envio.
- `{{valor}}` sai do preço importado: `18990` centavos vira `R$ 189,90`.
- `{{data_da_proxima_cobranca}}` sai de `next_billing_at`, convertido para o horário de Brasília.
- Envie do remetente que o cliente já recebe hoje, para o pedido de cartão não parecer fraude.
- Não peça cartão por e-mail, formulário próprio, chat nem telefone.

## 8. Acompanhamento da recoleta

| O que medir | Como | Onde gravar |
| - | - | - |
| Cartão cadastrado | Eventos `setup.intent.succeeded` e `payment.method.attached` | Coluna de estado do cliente no seu banco |
| Assinatura em cobrança automática | `GET /v1/subscriptions/{id}`: `collection_method` igual a `charge_automatically` e `default_payment_method` preenchido | Relatório da coorte |
| Assinaturas ainda por fatura | `GET /v1/subscriptions` com `status=active`, lendo `collection_method` de cada item | Lista do próximo lembrete |
| Faturas abertas da coorte | `GET /v1/invoices` com `status=open` e `subscription` igual ao `sub_*`, para cada assinatura da coorte | Relatório da coorte |
| Tentativa de cadastro que falhou | Evento `setup.intent.failed`; detalhe em `GET /v1/setup-attempts` com `setup_intent` igual ao `seti_*` | Fila de atendimento |

Taxa de recadastro da coorte: assinaturas da coorte em `charge_automatically`, dividido pelas assinaturas da coorte que tinham cartão na origem. Com 400 assinaturas com cartão e 300 recadastradas, a taxa é 75%.

## 9. Tokenização no front-end depois da virada

| Antes, no Pagar.me | Depois, na Chargefy |
| - | - |
| Script `https://checkout.pagar.me/v1/tokenizecard.js`, com `data-pagarmecheckout-app-id` igual à chave pública; formulário com `data-pagarmecheckout-form` e campos com `data-pagarmecheckout-element` | `<script src="https://api.chargefy.io/v1/chargefy.js"></script>` e `Chargefy("pk_test_...")`; os campos do cartão são da sua página |
| O formulário envia o campo `pagarmetoken` (ou `pagarmetoken-x`, com mais de um cartão) e o servidor manda `card_token` em `POST https://api.pagar.me/core/v5/orders` | O servidor cria o pagamento e devolve o `client_secret`; o navegador chama `chargefy.confirmPayment` |
| `card_id` de cartão salvo no pedido | `payment_method` com o `pm_*` e `confirm` verdadeiro em `POST /v1/payment-intents` |
| Salvar cartão sem cobrar: `POST https://api.pagar.me/core/v5/customers/{customer_id}/cards` | `POST /v1/setup-intents` e `chargefy.confirmSetup` |
| Legado: `card_hash` gerado com a `encryption_key` | O mesmo fluxo com `client_secret` |
| Criação de token direto na API: `POST https://api.pagar.me/core/v5/tokens?appId=<chave_publica>`, sem cabeçalho de autorização | Não há criação de token pela API: use o Chargefy.js |
| Domínio do site liberado na Dashboard do Pagar.me, nas configurações da conta | Chave `pk_test_*` ou `pk_live_*` da organização |

Remova o script antigo de cada página no mesmo commit em que a página passa a usar o Chargefy.js. O tokenizecard.js intercepta o envio de todo formulário marcado com `data-pagarmecheckout-form`: se o atributo ficar, o número digitado segue também para o Pagar.me.

Sem tela própria, use as páginas hospedadas: checkout, portal e página da fatura. Nelas o número do cartão não passa pelo seu site.

## 10. O que a skill nunca faz

- Não lê, grava, transmite nem registra número de cartão, código de segurança ou validade completa.
- Não exporta cartões pela API da origem. A API devolve só os 6 primeiros e os 4 últimos dígitos, e isso não serve para cobrar.
- Não cria script que leia arquivo de cartões.
- Não pede o cartão ao cliente final em nome do usuário.
- Não envia e-mail sozinha: gera a lista e o texto, e o envio é ação do usuário.
- Não promete que os cartões migram nem em quanto tempo.

## 11. Pendências deste arquivo

Cada item está marcado `A confirmar`. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-01 (suporte do Pagar.me): o Pagar.me exporta a base de cartões salvos de uma conta para outro provedor com certificação PCI? Com quais documentos, em qual formato e por qual canal? As páginas lidas descrevem só a entrada de cartões no Pagar.me.
- P-12 (time da Chargefy, em `https://chargefy.io/conversar`): a Chargefy recebe base de cartões exportada por outro provedor PCI? Em qual formato, com qual criptografia, e como devolve a relação entre o cartão da origem e o `pm_*`?
- P-21 (produto da Chargefy): o cadastro por Setup Intent valida o cartão com o emissor? Existe atualização automática de cartão vencido e uso de token de bandeira? Há análise antifraude configurável? O Pagar.me documenta token de bandeira e renovação de cartão por tokenização de bandeira; sem resposta, trate cartão vencido como recoleta.
