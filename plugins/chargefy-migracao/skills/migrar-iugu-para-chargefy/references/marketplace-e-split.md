# Marketplace e split: Iugu para Chargefy

**Para que serve:** converter uma operação de marketplace da Iugu (conta mestre, subcontas, split, transferências e saques) para o modelo da Chargefy (plataforma, organizações conectadas, plano de taxas e afiliados).

**Quando ler:** quando o inventário da fase 1 achar `marketplace/create_account`, `request_verification`, `splits`, `transfers`, `request_withdraw` ou tokens por subconta. Leia antes da fase 2 (mapeamento) e de novo na fase 5, antes de criar a primeira organização.

**Resumo:**

- Subconta da Iugu vira organização conectada (`org_*`). A plataforma usa uma chave só e escolhe a organização pelo cabeçalho `Organization`.
- A verificação feita na Iugu não é reaproveitada. Cada recebedor passa pela ativação da Chargefy, e a organização só recebe depois de ativa.
- A comissão da conta mestre deixa de ser regra de split e vira plano de taxas (`fee_plan`) por organização.
- O split com outros recebedores vira `affiliates[]`, sempre em percentual, com até 7 partes por venda sob uma plataforma. Valor fixo, regra por meio de pagamento e regra por parcela não têm campo igual.
- Transferência entre contas e pedido de saque não têm rota na Chargefy. O repasse do saldo liquidado é automático.
- Este é o perfil em que os dois modelos mais diferem. Envolva o time da Chargefy na fase 2: `https://chargefy.io/conversar`.

## Sumário

1. Os dois modelos
2. De-para de rotas
3. De-para de campos
4. Verificação da subconta e ativação da organização
5. Comissão da plataforma
6. Split com outros recebedores
7. Transferências e saques
8. Ordem da migração para plataformas
9. Ensaio no sandbox
10. Limite de requisições
11. Pendências deste arquivo

Notação da coluna `Fonte`: `I:` é o caminho da página em `https://dev.iugu.com/`. `C:` é a operação no contrato OpenAPI da Chargefy (`https://docs.chargefy.io/openapi.json`) ou o caminho da página em `https://docs.chargefy.io/`. Fatos lidos em 2026-12-14.

## 1. Os dois modelos

Iugu:

- Uma conta mestre cria subcontas com `POST https://api.iugu.com/v1/marketplace/create_account`. Cada subconta é uma conta de pagamento com tokens próprios: `live_api_token`, `test_api_token` e `user_token`.
- A divisão do dinheiro é o split: regras em `splits[]`, por conta (regra padrão), por fatura ou por assinatura.
- O split é liquidado na conta que cria a transação. Essa conta paga as taxas da Iugu e vê a transação no painel. A conta que só participa recebe a parte dela quando o pedido liquida.
- O dinheiro se move também por transferência entre contas (`POST https://api.iugu.com/v1/transfers`) e sai por pedido de saque (`POST https://api.iugu.com/v1/accounts/{id}/request_withdraw`).

Chargefy:

- A plataforma cria organizações conectadas com `POST /v1/organizations`. Na API pública não existe objeto chamado subconta: a conta conectada é um `organization` (`org_*`).
- A plataforma usa uma chave de plataforma e escolhe a organização pelo cabeçalho `Organization: org_...`. Cada organização é dona dos próprios clientes, produtos, pagamentos, assinaturas, faturas e extrato.
- A receita da plataforma vem do plano de taxas (`fee_plan`) atribuído a cada organização.
- A divisão de uma venda com terceiros usa parcerias (`aff_*`) e o campo `affiliates[]`, sempre em percentual.
- Cada organização recebe por repasse automático do saldo liquidado na conta para saques dela. O contrato não tem pedido de saque nem transferência entre organizações.
- O produto Chargefy for Platforms precisa estar habilitado na conta. As condições dos planos de taxa vêm do contrato da plataforma.

Fontes desta seção: I: docs/split-de-pagamento, reference/criar-subconta, reference/transferir-valor, reference/pedido-de-saque. C: platforms/connected-organizations, platforms/fee-plans, payments/affiliate-fees, payments/payouts.

## 2. De-para de rotas

As rotas da coluna Iugu ficam sob `https://api.iugu.com`. As da coluna Chargefy ficam sob `https://api.chargefy.io`.

| Iugu | Chargefy | Observação | Fonte |
| --- | --- | --- | --- |
| Conta mestre | Plataforma: organização titular com Chargefy for Platforms | Decisão de contrato, não de código | C: platforms/connected-organizations |
| `POST /v1/marketplace/create_account` | `POST /v1/organizations` | Na Chargefy só `name` e `document` são obrigatórios. Repetir o mesmo documento devolve a organização que já existe. Na Iugu a criação só funciona em produção. | I: reference/criar-subconta. C: POST /v1/organizations |
| `POST /v1/accounts/{account_id}/request_verification` | Sessão hospedada (`POST /v1/activation-sessions`) ou dados pela API (`POST /v1/organizations/{id}` e `POST /v1/organizations/{id}/submit`) | Seção 4 | I: reference/enviar-verificação-de-subconta. C: POST /v1/activation-sessions |
| `GET /v1/accounts/{id}` (`is_verified?`, `can_receive?`) | `GET /v1/organizations/{id}` (`activation_status`, `requirements`, `charges_enabled`, `payouts_enabled`) | Leia o estado antes de vender em nome da organização | I: reference/informacoes-da-conta. C: GET /v1/organizations/{id} |
| `GET /v1/marketplace` | `GET /v1/organizations` | Na Iugu, `limit` de até 1.000, padrão 100 | I: reference/listar-as-subcontas. C: GET /v1/organizations |
| `POST /v1/marketplace/deactivate` | `POST /v1/organizations/{id}/disable` | Na Chargefy a plataforma não desfaz: só o suporte reabilita. Na Iugu a subconta precisa estar sem saldo e não pode ser excluída, só desativada. | I: reference/desativar-subconta. C: platforms/test-in-sandbox |
| `POST /v1/bank_verification` | `POST /v1/payout-accounts`, com o cabeçalho `Organization` | A conta bancária pertence ao CPF ou CNPJ do cadastro financeiro | I: reference/adicionar-domicilio-bancario. C: POST /v1/payout-accounts |
| `POST /v1/accounts/configuration` | Configurações da organização e plano de taxas | Multa, juros, parcelas e saque automático saem dessa rota da Iugu | I: reference/configurar-conta. C: platforms/fee-plans |
| `splits[]` em fatura, assinatura ou conta | `affiliates[]` na venda | Seção 6 | I: reference/criar-split-1. C: payments/affiliate-fees |
| Sem rota: o split aponta para qualquer `recipient_account_id` | `POST /v1/affiliations` | A parceria precisa existir antes da venda. Seção 6. | C: POST /v1/affiliations |
| `POST /v1/transfers` | sem equivalente | Seção 7 | I: reference/transferir-valor. C: openapi.json |
| `POST /v1/accounts/{id}/request_withdraw` | sem equivalente | Seção 7 | I: reference/pedido-de-saque. C: payments/payouts |
| `GET /v1/withdraw_conciliations` | `GET /v1/payouts` e `GET /v1/transactions` | Leitura | I: reference/conciliacao-de-saques. C: GET /v1/payouts |
| Gatilhos `referrals.verification` e `referrals.document_status_change` | Eventos `organization.updated`, `organization.review.required` e `organization.review.submitted` | Num endpoint com `events_from: "platform"`, o campo `organization` do evento diz de qual organização ele veio | I: docs/gatilhos-kyc. C: platforms/webhooks |
| Gatilho `referrals.bank_verification` | Evento `payout.account.updated` | Leia `payout_account.status` (`new`, `verified`, `errored`) | I: docs/gatilhos-kyc. C: openapi.json |
| Gatilhos `withdraw_request.created` e `withdraw_request.status_changed` | Eventos `payout.created`, `payout.updated`, `payout.paid`, `payout.failed`, `payout.canceled` | Só em produção: no sandbox não há repasse | I: reference/ref-lista-de-gatilhos-saque-mesmo-domicilio-bancario. C: platforms/test-in-sandbox |

## 3. De-para de campos

| Origem (objeto.campo) | Formato na origem | Chargefy (objeto.campo) | Formato na Chargefy | Transformação | Fonte |
| --- | --- | --- | --- | --- | --- |
| `account.account_id` | Texto de 32 caracteres, sem prefixo | `organization.id` | Texto com prefixo `org_` | Gerado por `POST /v1/organizations`. Grave no de-para com `objeto=organization`. | I: reference/criar-subconta. C: POST /v1/organizations |
| `account.name` | Texto | `organization.name` | Texto, obrigatório | Copie | I: reference/criar-subconta. C: POST /v1/organizations |
| `account.cnpj` ou `account.cpf` | Texto, enviado na verificação | `organization.document` | Só dígitos, 11 ou 14 | Remova a máscara. O documento é a chave de idempotência dentro da plataforma e do ambiente. | I: reference/enviar-verificação-de-subconta. C: POST /v1/organizations |
| `account.live_api_token`, `account.test_api_token`, `account.user_token` | Texto, um por subconta | sem equivalente | Não se aplica | A chave de plataforma mais o cabeçalho `Organization` substituem os tokens. Apague a tabela que os guarda no desligamento. | I: reference/criar-subconta. C: platforms/connected-organizations |
| `account.is_verified?` | Booleano | `organization.activation_status` | `not_submitted`, `in_review`, `action_required`, `active`, `rejected`, `disabled` | Não migra. Cada recebedor passa pela ativação. | I: reference/informacoes-da-conta. C: openapi.json |
| `account.can_receive?` | Booleano | `organization.charges_enabled` e `organization.payouts_enabled` | Booleanos | Não migra. Leia depois da ativação. | I: reference/informacoes-da-conta. C: openapi.json |
| `account.splits[]` com `recipient_account_id` da conta mestre (`cents`, `percent`, por meio e por parcela) | Lista de regras | `organization.fee_plan` | ID de plano de taxas | Agrupe as subcontas por regra. Cada grupo vira um plano. Seção 5. | I: reference/criar-subconta. C: platforms/fee-plans |
| `split.recipient_account_id` | Texto de 32 caracteres | `affiliates[].affiliation` | ID de parceria `aff_*` ativa | Troque pelo ID da parceria entre as duas organizações, lido no de-para | I: reference/criar-split-1. C: POST /v1/affiliations |
| `split.percent` | Percentual (`30` é 30%) | `affiliates[].affiliate_fee_rate` | Inteiro de 1 a 10000 em pontos-base (`3000` é 30%) | Multiplique por 100 | I: reference/criar-split-1. C: POST /v1/subscriptions |
| `split.cents` | Inteiro em centavos | sem equivalente | Não se aplica | Decisão de negócio: converter em percentual muda o valor quando o preço muda (P-04) | I: reference/criar-split-1. C: POST /v1/subscriptions |
| `split.bank_slip_cents`, `split.credit_card_percent`, `split.pix_percent` | Valor ou percentual por meio de pagamento | sem equivalente | Não se aplica | `affiliates[]` tem um percentual só por parte (P-04) | I: reference/criar-split-1. C: POST /v1/subscriptions |
| `split.credit_card_1x_cents` até `split.credit_card_12x_percent` | Valor ou percentual por número de parcelas | sem equivalente | Não se aplica | Mesmo caso do item anterior (P-04) | I: reference/criar-split-1. C: POST /v1/subscriptions |
| `split.permit_aggregated` | Booleano: soma percentual e fixo | sem equivalente | Não se aplica | Sem valor fixo na Chargefy, não há o que somar | I: docs/split-de-pagamentos. C: POST /v1/subscriptions |
| `customer.proxy_payments_from_customer_id` | ID de 32 caracteres | sem equivalente | Não se aplica | Cada organização coleta o cartão do próprio cliente | I: docs/compartilhar-forma-de-pagamento. C: POST /v1/customers |

## 4. Verificação da subconta e ativação da organização

Na Iugu, a verificação é uma chamada com dados cadastrais, dados bancários e documentos (`data{}` e `files{}`), feita com o `user_token` da subconta. Só é possível pedir a verificação em até 24 horas depois de criar a subconta, e só uma vez depois da primeira resposta `200`.

Na Chargefy, há dois caminhos de ativação:

| Caminho | Como funciona | Quando usar |
| --- | --- | --- |
| Sessão hospedada | A plataforma chama `POST /v1/activation-sessions` com `organization` e `return_url` e envia o responsável para a página da Chargefy, que coleta os dados | A plataforma não quer guardar documentos dos recebedores |
| Pela API | A plataforma envia os dados em `POST /v1/organizations/{id}` e conclui com `POST /v1/organizations/{id}/submit` | A plataforma já tem os dados e os documentos de cada recebedor |

Nos dois caminhos, acompanhe `activation_status` e `requirements` (`errors`, `missing`, `pending_verification`) e ouça `organization.updated`.

O que isso significa para a migração:

- A verificação feita na Iugu não é reaproveitada. Cada recebedor passa pela ativação da Chargefy.
- A API da Iugu não devolve os documentos enviados na verificação. Se a plataforma não guardou cópia, o recebedor envia de novo.
- A ativação define o ritmo da virada. Planeje as coortes pela ordem de ativação, não pela ordem de cadastro na Iugu.
- Uma organização pode estar `active` e não sacar: `payouts_enabled` só fica `true` com o cadastro aprovado, uma conta para saques válida e os saques sem retenção. Leia os dois campos, não só `activation_status`.
- Organização com `activation_status: "rejected"` não cria cobrança em produção. Decida com o usuário o que fazer com as vendas desse recebedor antes da virada dele.
- A confirmar (P-03): prazo de análise da ativação e se há caminho de ativação em lote para uma base grande de recebedores.

Fontes desta seção: I: reference/enviar-verificação-de-subconta, docs/criar-verificar-e-configurar-subconta. C: POST /v1/activation-sessions, POST /v1/organizations/{id}/submit, platforms/connected-organizations.

## 5. Comissão da plataforma

Na Iugu, a comissão da conta mestre é uma regra de split: `cents`, `percent`, valores por meio de pagamento e por número de parcelas. Com `permit_aggregated: true`, percentual e fixo se somam.

Na Chargefy, a comissão da plataforma é o plano de taxas:

- Um plano reúne as taxas por venda e as tabelas de juros de parcelamento que a organização filha pode usar.
- Os planos são criados no Dashboard, em Configurações da plataforma, Planos e taxas. O sistema confere se a combinação atende aos mínimos de cada forma de pagamento.
- O plano é atribuído por organização, com `fee_plan` em `POST /v1/organizations` ou em `POST /v1/organizations/{id}`. `GET /v1/fee-plans` lista os planos da plataforma.
- No sandbox, enviar `fee_plan` devolve `400 livemode_mismatch`: a organização de teste segue o plano padrão.

Como converter:

1. Leia a regra de split de cada subconta na Iugu e agrupe as subcontas pela regra. Cada grupo vira um plano de taxas.
2. Leve os grupos ao time da Chargefy. As condições que cada plano pode ter vêm do contrato da plataforma.
3. Comissão diferente por número de parcelas não tem campo igual. As tabelas de juros do plano tratam o parcelamento. Leve o caso ao time (P-04).
4. Comissão negociada venda a venda (split por fatura com valor variável para a mestre) não cabe num plano por organização. Registre como lacuna no plano de migração.

Fontes desta seção: I: reference/criar-subconta, docs/split-de-pagamentos. C: platforms/fee-plans, platforms/test-in-sandbox.

Não escreva percentual de taxa nem prazo de recebimento no código, no plano nem em mensagem para recebedores. A condição que vale é a contratada pela plataforma, visível no Dashboard. A página pública é `https://docs.chargefy.io/business-model/fees`. O usuário confirma a condição com o time em `https://chargefy.io/conversar` antes da primeira coorte, porque ela muda o fluxo de caixa de cada recebedor no mês da migração.

## 6. Split com outros recebedores

Na Iugu, `splits[]` distribui valores para qualquer conta Iugu (`recipient_account_id`), em centavos ou percentual. Pela API não há limite de contas por fatura. A soma dos splits não pode chegar a 100% do valor da fatura.

Na Chargefy, a divisão com terceiros usa parcerias:

- Cada recebedor tem uma organização própria, com cadastro financeiro aprovado, e uma parceria ativa (`aff_*`) com a organização que vende.
- A divisão vai em `affiliates[]`, com `affiliation` e `affiliate_fee_rate` em pontos-base, de 1 a 10000. A soma não pode passar de 10000.
- Cada parte recebe um percentual do que a organização receberia na venda, antes das comissões de afiliados.
- Limite: até 8 partes numa venda direta, ou 7 com plataforma.
- As duas organizações precisam ter documentos fiscais diferentes.
- Em assinatura, a divisão vale para as próximas faturas, enquanto a parceria estiver ativa.
- No reembolso parcial, cada parte devolve na proporção do que recebeu. O custo de processamento que não for devolvido fica com a organização que vendeu.

Como criar as parcerias numa base grande:

| Caminho | Como funciona | Requisitos |
| --- | --- | --- |
| Pela API, só para plataformas | `POST /v1/affiliations` com `affiliate_organization` no corpo e o cabeçalho `Organization` da organização que vende. A parceria nasce sem convite, com `source: "platform"`. | Chave do modo real com escopo `platform_admin`. As duas organizações são filhas ativas da mesma plataforma. A afiliada tem cadastro financeiro aprovado. |
| Por convite | A organização que vende convida, e o recebedor aceita | Ação de pessoas. Numa base com muitos recebedores, é o maior prazo da migração. |

Com chave de teste, `POST /v1/affiliations` devolve `livemode_required`. A parceria é compartilhada entre os modos.

Erros de `POST /v1/affiliations` que aparecem na migração:

| `code` | Causa | Correção |
| --- | --- | --- |
| `platform_required` | A chave é de uma organização comum | Use a chave da plataforma |
| `permission_denied` | Uma das organizações não é filha ativa da plataforma | Confira o `org_*` das duas no de-para |
| `affiliate_activation_required` | O cadastro financeiro da afiliada não está aprovado | Conclua a ativação antes de criar a parceria |
| `affiliate_already_recipient` | A afiliada já recebe em toda venda: é a plataforma ou tem o mesmo documento dela | Use o plano de taxas para a plataforma receber mais por venda |
| `affiliation_same_document` | Os documentos fiscais são iguais | Escolha outra organização |
| `affiliation_exists` | Já existe parceria ativa ou convite aceito | Leia a parceria com `GET /v1/affiliations` e grave o ID no de-para |
| `livemode_required` | A chave é de teste | Rode esse passo só em produção, com confirmação do usuário |

Exemplo, em produção e só depois da confirmação explícita do usuário:

```bash
curl -sS -X POST "https://api.chargefy.io/v1/affiliations" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Organization: org_5Nq8rT2wX7mK4pV9" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-iugu-affiliation-9F2C41A7B3D84E56A1C0D7E8F9A0B1C2-0A1B2C3D4E5F60718293A4B5C6D7E8F9" \
  -d '{"affiliate_organization": "org_8Kd3mW1xQ6nB2rT7"}'
```

A chave de idempotência junta o `account_id` de quem vende e o de quem recebe na Iugu. Grave a parceria no de-para com `objeto=affiliation` e os dois `account_id` em `id_origem`, separados por hífen.

Conversão das regras:

| Regra na Iugu | Na Chargefy |
| --- | --- |
| `percent` para uma subconta | `affiliate_fee_rate`: o percentual vezes 100 |
| `cents` para uma subconta | sem equivalente (P-04) |
| Percentual diferente por meio de pagamento | sem equivalente em `affiliates[]` (P-04) |
| Percentual diferente por parcela | sem equivalente em `affiliates[]` (P-04) |
| Mais de 7 recebedores numa venda sob plataforma | sem equivalente. Reúna recebedores ou divida a venda. Decisão de negócio. |

Diferença de base de cálculo: na Iugu, a conta que cria a transação paga as taxas, e as demais recebem o valor do split. Na Chargefy, o percentual de cada parte incide sobre o que a organização receberia na venda, depois das taxas. O mesmo percentual gera valores diferentes nos dois lados. Refaça as contas de repasse com o financeiro do usuário antes de informar valores aos recebedores. Para conferir a comissão estimada por forma de pagamento antes de vender, chame `POST /v1/payment-previews` com o mesmo `affiliates`.

Fontes desta seção: I: docs/split-de-pagamentos, docs/split-de-pagamento, reference/criar-split-1. C: payments/affiliate-fees, POST /v1/affiliations, POST /v1/subscriptions.

## 7. Transferências e saques

| Rotina na Iugu | O que fazer na Chargefy |
| --- | --- |
| `POST https://api.iugu.com/v1/transfers` para repassar comissão ou bônus entre contas | Sem rota igual. Modele o repasse como percentual na venda (`affiliates[]`) ou faça o repasse fora da Chargefy. |
| `POST https://api.iugu.com/v1/accounts/{id}/request_withdraw` a pedido do recebedor | Sem rota igual. O repasse do saldo liquidado é automático. Troque o botão "sacar" por uma tela de repasses, lida de `GET /v1/payouts`. |
| `auto_withdraw` com `auto_withdraw_type` em `daily`, `weekly`, `biweekly` ou `monthly` | Sem escolha de periodicidade no contrato. O campo de saque automático no Dashboard é só de consulta. |
| `GET https://api.iugu.com/v1/withdraw_conciliations` | `GET /v1/payouts` e `GET /v1/transactions` |
| Gatilhos `withdraw_request.*` | Eventos `payout.*`, só em produção |

As rotas de saque e de transferência da Iugu exigem assinatura RSA e só funcionam em produção. O código que as chama guarda uma chave privada. Inclua esse código e essa chave no inventário e na lista de remoção.

O saldo que estiver nas subcontas no dia da virada continua na Iugu. Cada recebedor saca pela Iugu até zerar. Só desative uma subconta sem saldo: a rota de desativação cancela todas as faturas, assinaturas e carnês pendentes dela.

Fontes desta seção: I: reference/transferir-valor, reference/pedido-de-saque, reference/configurar-conta, reference/conciliacao-de-saques, reference/desativar-subconta. C: payments/payouts, GET /v1/payouts, GET /v1/transactions.

## 8. Ordem da migração para plataformas

1. Liste as subcontas com `GET https://api.iugu.com/v1/marketplace` (`limit` de até 1.000). Para cada uma, anote a regra de split e o estado de verificação.
2. Agrupe por regra e desenhe os planos de taxa com o time da Chargefy.
3. Faça o ensaio da seção 9 no sandbox.
4. Em produção, crie as organizações por coorte e dispare a ativação. Grave `account_id`, `org_*`, plano e estado no de-para. A chave de idempotência é `mig-iugu-organization-<account_id>`.
5. Só depois de `charges_enabled: true`, importe os clientes e as assinaturas daquela organização, sempre com o cabeçalho `Organization` dela. Em produção, esse campo só fica `true` com o cadastro aprovado.
6. Crie as parcerias entre as organizações que dividem vendas e grave cada `aff_*` no de-para.
7. Vire as vendas novas daquela organização.
8. Confira o primeiro repasse em `GET /v1/payouts` antes de seguir para a próxima coorte.

Por que essa ordem: cliente, produto, preço e assinatura pertencem a uma organização. Sem a organização criada, não há onde gravar. Sem o cadastro aprovado, a organização não cria cobrança em produção. Sem a parceria ativa, a operação inteira com `affiliates[]` é recusada.

Erro frequente: importar clientes sem o cabeçalho `Organization`, ou com o `org_*` errado. Os registros nascem na organização errada e não mudam de dono. Confira o cabeçalho em cada lote.

O cabeçalho não vale em todas as rotas:

| Rota | Cabeçalho `Organization` |
| --- | --- |
| `POST /v1/organizations`, `GET /v1/organizations`, `GET /v1/organizations/{id}`, `POST /v1/organizations/{id}`, `POST /v1/organizations/{id}/submit` | Não envie. A coleção ou o ID da URL já define o alvo. |
| `GET /v1/fee-plans`, `GET /v1/fee-plans/{id}` | Não envie. O contexto é a plataforma da chave. |
| Produtos, clientes, checkouts, pagamentos, assinaturas, faturas | Envie o `org_*` da organização filha |
| `POST /v1/webhook-endpoints` | Envie o `org_*` para um endpoint da organização. Para receber os eventos de todas as filhas, crie um endpoint com `events_from: "platform"`. |

Enviado onde não é aceito, o cabeçalho devolve `400 invalid_request`.

## 9. Ensaio no sandbox

O sandbox cobre a criação e a ativação de organizações sem documento real. O desfecho do cadastro é escolhido pelo documento da organização:

| Documento da organização | Desfecho | O que o ensaio exercita |
| --- | --- | --- |
| `00000000000` (CPF) ou `00000000000000` (CNPJ) | Aprovado | `in_review` e depois `active` |
| `11111111111` ou `11111111111111` | Correção pedida | `action_required`, com `errors` e `missing` |
| `22222222222` ou `22222222222222` | Recusa final | `rejected`, com `activation_status_reason: "risk_declined"` |
| Outro documento | Fica em análise | `in_review` sem prazo |

Limites do ensaio:

- A organização criada com chave de teste existe só no sandbox. Nada do sandbox migra: em produção, crie as organizações de novo.
- No sandbox, `charges_enabled` é `true` desde a criação e `payouts_enabled` é sempre `false`. Saques e repasses não acontecem.
- `fee_plan` e `POST /v1/affiliations` não funcionam com chave de teste. O primeiro uso real dos dois é na coorte piloto de produção.
- O mesmo documento devolve sempre a mesma organização. Para testar a inabilitação, use um documento fora da tabela.

## 10. Limite de requisições

| Cota | Chave de plataforma |
| --- | --- |
| Consultas por minuto | 1.800 |
| Escritas por minuto | 720 |
| Rajada em 10 segundos | 450 |
| A mesma consulta por minuto | 12 |

As cotas somam todas as chamadas feitas com a mesma chave de plataforma, com ou sem o cabeçalho `Organization`. Importar várias organizações em paralelo não aumenta o teto.

Cálculo: 400 organizações com 300 clientes e 250 assinaturas cada somam 400 + 120.000 + 100.000 = 220.400 escritas, sem contar produtos e preços. A 720 escritas por minuto, o piso é 220.400 / 720 = 306 minutos, pouco mais de 5 horas. Com margem de 20% abaixo do teto (576 escritas por minuto), são 383 minutos. A margem é sugestão inicial, ajuste com o usuário.

Ao receber `429`, espere o tempo do cabeçalho `Retry-After` antes de repetir. A chamada recusada não chega a ser processada.

Fonte: `https://docs.chargefy.io/api-reference/rate-limits`.

## 11. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-03: qual é o prazo de análise da ativação de uma organização conectada, e existe caminho de ativação em lote?
- P-04: existe forma de dividir a venda por valor fixo, por meio de pagamento ou por número de parcelas?
- P-06: a antecipação de recebíveis de uma organização conectada tem rota ou evento? O contrato OpenAPI não tem.
