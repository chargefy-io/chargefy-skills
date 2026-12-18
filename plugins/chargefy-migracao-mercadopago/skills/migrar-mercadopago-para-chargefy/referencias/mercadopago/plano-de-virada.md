# Plano de virada

## Para que serve

Definir como a cobrança sai do Mercado Pago e passa para a Chargefy sem cobrar ninguém em dobro e sem deixar assinatura sem cobrança: frentes da virada, coortes com critério objetivo, critérios numéricos para avançar e para reverter, convivência dos dois provedores e desligamento.

## Quando ler

Na Fase 3 (plano), para preencher coortes, critérios e desligamento no plano de migração. Na Fase 7 (virada por coortes), antes e depois de cada coorte. Na Fase 8 (desligamento), antes de remover qualquer coisa da origem.

## Resumo

- Cada pedido e cada assinatura têm um provedor dono por vez. O banco do projeto guarda quem é o dono, e cada handler ignora o que é do outro.
- A assinatura é importada primeiro, conferida depois e só então pausada na origem. Pausar no Mercado Pago é reversível por até 90 dias; cancelar é definitivo.
- As assinaturas viram em coortes, escolhidas pela data da próxima cobrança. Os tamanhos e os critérios numéricos deste arquivo são `Sugestão inicial, ajuste com o usuário`.
- Uma cobrança em dobro confirmada para a coorte e aciona a reversão.
- O prazo de recebimento e as taxas mudam em relação à origem. O usuário confirma a condição da conta dele antes da primeira coorte.
- A conta, as credenciais e o webhook do Mercado Pago ficam ativos enquanto houver reembolso, contestação ou saldo a liberar na origem.

## Sumário

1. Princípios
2. As três frentes da virada
3. Antes da primeira coorte
4. Como montar as coortes
5. Sequência de uma coorte
6. Critérios de avanço
7. Critérios de reversão
8. Como reverter
9. Vendas novas
10. Convivência dos dois provedores
11. Recebimento e fluxo de caixa
12. Desligamento da origem
13. Pendências deste arquivo

## 1. Princípios

1. **Um dono por registro.** Guarde no banco do projeto, em cada pedido e em cada assinatura, qual provedor é o dono: `mercadopago` ou `chargefy`. Toda regra de cobrança, de webhook e de reembolso consulta esse campo.
2. **Importa, confere, só então desliga na origem.** Enquanto a conferência não passa, a origem continua cobrando como antes.
3. **Nada irreversível sem confirmação.** Escrita em produção, pausa e cancelamento na origem exigem uma linha na seção 13 do plano de migração.
4. **Coortes pequenas primeiro.** O primeiro ciclo cobrado pela Chargefy em uma coorte pequena é a prova que libera a coorte seguinte.
5. **Números combinados antes.** Os critérios de avanço e de reversão são escritos no plano antes da coorte, não depois de ver o resultado.

## 2. As três frentes da virada

| Frente | O que vira | Como vira | Reversível |
| --- | --- | --- | --- |
| Assinaturas existentes | A cobrança das próximas renovações | Por coorte, com importação na Chargefy e pausa na origem | Sim, enquanto a assinatura da origem estiver `paused` |
| Vendas novas | Checkout, links de pagamento e assinaturas novas | Por chave de configuração no código, por percentual de tráfego | Sim, voltando a chave |
| Pós-venda da origem | Reembolso, contestação e conciliação de vendas feitas no Mercado Pago | Não vira. Fica no Mercado Pago até acabar. | Não se aplica |

Uma venda feita no Mercado Pago é reembolsada no Mercado Pago. A Chargefy não reembolsa pagamento de outro provedor, e o histórico não é importado.

## 3. Antes da primeira coorte

Todos os itens precisam estar marcados no plano:

1. O ensaio em sandbox terminou com 0 divergência no relatório de verificação.
2. O endpoint de webhook da Chargefy em produção está cadastrado, valida assinatura, deduplica por `event.id` e responde `2xx` em até 20 segundos.
3. O handler do Mercado Pago e o da Chargefy rodam ao mesmo tempo, e cada um ignora registros do outro provedor.
4. Clientes, produtos e preços estão importados em produção e conferidos.
5. O caminho dos cartões está decidido e o aviso ao cliente final está aprovado pelo usuário.
6. O usuário marcou o item: confirmei a condição de taxas e de recebimento da minha conta antes da primeira coorte.
7. O financeiro do cliente sabe em que data cada coorte passa a ser cobrada pela Chargefy.
8. O atendimento do cliente sabe o que responder sobre a troca e sobre os e-mails que o Mercado Pago envia ao assinante quando a assinatura é pausada ou cancelada.
9. A seção 13 do plano tem a confirmação do usuário para a coorte.

## 4. Como montar as coortes

A unidade da coorte é a assinatura `authorized`. O critério de corte é a data da próxima cobrança, porque é ela que define quando a Chargefy cobra pela primeira vez.

Filtro de entrada, aplicado na origem:

```bash
curl -sS -G "https://api.mercadopago.com/preapproval/search" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  --data-urlencode "status=authorized" \
  --data-urlencode "semaphore=green" \
  --data-urlencode "offset=0" \
  --data-urlencode "limit=20"
```

Ficam fora de qualquer coorte, até a situação mudar:

| Condição objetiva | Motivo | O que fazer |
| --- | --- | --- |
| `status` diferente de `authorized` | `pending` não foi concluída, `paused` não tem próxima cobrança, `cancelled` acabou | Seguir a tabela de status da importação. |
| `summarized.semaphore` igual a `yellow` ou `red` | Há cobrança em nova tentativa ou não paga | Esperar a origem resolver. Reavaliar na coorte seguinte. |
| Cobrança em `recycling` em `GET https://api.mercadopago.com/authorized_payments/search?preapproval_id=<id>` | A origem ainda tenta cobrar o ciclo atual | Esperar o desfecho. |
| `next_payment_date` a menos de 7 dias da importação | Não há tempo de avisar o cliente e coletar o cartão | Deixar renovar na origem e importar no ciclo seguinte. `Sugestão inicial, ajuste com o usuário`. |
| Assinatura que já terminou: `auto_recurring.end_date` no passado, ou `summarized.charged_quantity` igual a `summarized.quotas` | O Mercado Pago mantém `authorized` em assinatura encerrada | Não importar. Gravar `ignorado`. |
| Cliente sem e-mail válido no banco do projeto | A fatura e o aviso não chegam | Corrigir o cadastro antes. |
| Último pagamento com `status` igual a `in_mediation` ou `charged_back` | Há disputa aberta na origem | Decidir caso a caso com o usuário. |

Tamanho das coortes. Todos os números desta tabela são `Sugestão inicial, ajuste com o usuário`:

| Coorte | Critério objetivo | Tamanho |
| --- | --- | --- |
| 0 (piloto) | Assinaturas de pessoas da própria empresa ou de clientes avisados um a um, com próxima cobrança entre 7 e 14 dias depois da importação | Até 10 |
| 1 | As primeiras assinaturas por `next_payment_date`, com próxima cobrança entre 7 e 14 dias depois da importação | 5% das ativas, com mínimo de 20 e máximo de 100 |
| 2 | As seguintes por `next_payment_date`, mesma janela de 7 a 14 dias | 25% das ativas |
| 3 em diante | O restante, em janelas semanais de `next_payment_date` | O que cada janela trouxer |

Exemplo com 2.150 assinaturas ativas:

```text
coorte 0 = 10
coorte 1 = 5% de 2.150 = 107,5, limitado ao máximo de 100
coorte 2 = 25% de 2.150 = 537,5, arredondado para 538
restante = 2.150 - 10 - 100 - 538 = 1.502, em janelas semanais
```

Cada coorte gera uma lista fechada de IDs da origem, gravada no plano com o nome do lote (`migration_batch`), por exemplo `2026-12-16-coorte-1`. Assinatura que não está na lista não é tocada.

Em plataforma, monte as coortes por organização filha: comece por um vendedor pequeno e avisado, e só depois abra para os demais.

## 5. Sequência de uma coorte

Para cada assinatura da lista, nesta ordem:

1. **Releia na origem.** `GET https://api.mercadopago.com/preapproval/{id}`. Confirme `status` igual a `authorized`, `summarized.semaphore` igual a `green` e `next_payment_date` a 7 dias ou mais.
2. **Importe na Chargefy.** `POST /v1/subscriptions` com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. Nada é cobrado.
3. **Confira a resposta.** `status` igual a `active`, `current_period_end` igual a `next_payment_date` em UTC, `latest_invoice` igual a `null`. Divergência para a assinatura e não toca na origem.
4. **Troque o dono no banco do projeto** para `chargefy`.
5. **Pause na origem**, com confirmação do usuário registrada:

```bash
curl -sS -X PUT "https://api.mercadopago.com/preapproval/2c9380848f1a2b3c018f1a2b3c4d5e6f" \
  -H "Authorization: Bearer $MP_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{ "status": "paused" }'
```

6. **Confirme a pausa.** Releia a assinatura e confira `status` igual a `paused`.
7. **Envie o aviso ao cliente** com o link de recadastro do cartão.
8. **Acompanhe o primeiro ciclo** na Chargefy: fatura emitida, fatura paga, evento `invoice.paid` tratado.
9. **Cancele na origem** depois do primeiro ciclo pago na Chargefy, com nova confirmação do usuário: mesma chamada, com `{ "status": "cancelled" }`.

Fatos do Mercado Pago que moldam esta ordem:

- Pausar interrompe as cobranças novas até a reativação. Não cancela uma cobrança em andamento nem as tentativas dela. Por isso o passo 1 exige `semaphore` igual a `green`.
- Assinatura que fica `paused` por 90 dias é cancelada automaticamente e não pode ser reativada. A janela de reversão tem no máximo 90 dias.
- Cancelar é definitivo. Depois do cancelamento, qualquer alteração devolve `400`, e cobrar de novo exige uma assinatura nova, com cartão digitado de novo pelo cliente.
- O Mercado Pago pode enviar e-mail automático ao assinante quando a assinatura é pausada, reativada ou cancelada (`A confirmar` na conta do usuário, com uma assinatura do piloto). O aviso do projeto precisa chegar antes, explicando que a assinatura continua.

Intervalo entre o passo 3 e o passo 5: o mais curto possível, e sempre antes de `next_payment_date`. Enquanto a origem está `authorized` e a Chargefy está `active`, as duas cobrariam o próximo ciclo.

Decisão a registrar no plano: pausar e depois cancelar (reversível por até 90 dias, duas mudanças de status na origem) ou cancelar direto no passo 5 (uma mudança, sem reversão). Esta skill recomenda pausar primeiro nas coortes 0, 1 e 2.

## 6. Critérios de avanço

A coorte seguinte só começa quando todos os critérios da anterior foram atingidos. Os números são `Sugestão inicial, ajuste com o usuário`, exceto onde a tabela diz que o valor é exato.

| Critério | Como medir | Valor |
| --- | --- | --- |
| Importação completa | Linhas `verificado` no de-para dividido por assinaturas da coorte | 100% (exato) |
| Divergência de valor ou de data | Seção 3 do relatório de verificação | 0 (exato) |
| Cobrança em dobro | Assinaturas da coorte com cobrança na Chargefy e no Mercado Pago no mesmo ciclo | 0 (exato) |
| Origem desligada | Assinaturas da coorte ainda `authorized` no Mercado Pago | 0 (exato) |
| Falha de assinatura de webhook | Entregas recusadas por assinatura inválida no período | 0 |
| Evento sem tratamento | Eventos recebidos cujo `type` o handler não trata e deveria | 0 |
| Entrega de webhook | Entregas com resposta `2xx` dividido pelo total, no período | 99% ou mais |
| Primeiro ciclo cobrado | Assinaturas da coorte com a fatura do primeiro ciclo emitida | 100% |
| Primeiro ciclo pago | Faturas pagas em até 7 dias depois do vencimento, dividido por faturas emitidas | No máximo 5 pontos percentuais abaixo da taxa de renovação que a mesma coorte tinha no Mercado Pago |
| Chamados de cobrança | Chamados no atendimento sobre cobrança, por 100 assinaturas da coorte | No máximo 5 |
| Janela de observação | Dias corridos depois da primeira cobrança da coorte na Chargefy | 7 |

A taxa de renovação da origem sai do banco do projeto ou do relatório de cobranças do Mercado Pago, medida nos três ciclos anteriores à virada.

A queda na taxa de pagamento do primeiro ciclo é esperada quando o cartão precisa ser recadastrado: o cliente passa de cobrança automática para fatura. Combine o limite com o usuário antes da coorte 1, com base no que ele aceita perder de receita no mês.

## 7. Critérios de reversão

Qualquer um destes para a coorte em andamento e bloqueia a seguinte. Os números são `Sugestão inicial, ajuste com o usuário`, exceto onde a tabela diz que o valor é exato.

| Critério | Valor | Ação imediata |
| --- | --- | --- |
| Cobrança em dobro confirmada | 1 (exato) | Parar a coorte. Reembolsar a cobrança indevida no provedor que cobrou sem ser o dono. Abrir a reversão da assinatura. |
| Divergência de valor em assinatura já importada | 1 (exato) | Parar a coorte. Corrigir o mapeamento. Reimportar as afetadas. |
| Assinatura da coorte sem dono definido no banco | 1 (exato) | Parar a coorte. Corrigir o registro antes de qualquer cobrança. |
| Entregas de webhook com falha | Acima de 1% por 1 hora | Parar a coorte. Corrigir o handler. Reentregar os eventos pelo Dashboard. |
| Primeiro ciclo pago | Mais de 15 pontos percentuais abaixo da taxa da origem | Parar a coorte. Rever o aviso e o caminho dos cartões com o usuário. |
| Assinaturas da coorte em `past_due` 7 dias depois do vencimento | Acima de 20% | Parar a coorte. Rever a régua de avisos. |
| Erro `5xx` da Chargefy em chamadas da importação | 3 seguidos, depois das novas tentativas | Parar o lote. Guardar os `X-Request-Id` e falar com o suporte. |

Parar a coorte não é reverter. A reversão é uma decisão do usuário, registrada na seção 13 do plano.

## 8. Como reverter

Reversão de uma assinatura que ainda está `paused` na origem:

1. Cancele a assinatura na Chargefy, anulando faturas em aberto:

```bash
curl -sS -X DELETE "https://api.chargefy.io/v1/subscriptions/sub_L8pX3vN6qR2tW9Ym" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: mig-mercadopago-subscription-2c9380848f1a2b3c018f1a2b3c4d5e6f-reversao" \
  -d '{ "void_open_invoices": true }'
```

2. Confira na resposta `status` igual a `canceled`. Chega o evento `subscription.canceled`: o handler não pode retirar o acesso do cliente neste caso, porque a assinatura continua na origem. Trate pelo campo de dono no banco.
3. Reative na origem com `PUT https://api.mercadopago.com/preapproval/{id}` e `{ "status": "authorized" }`.
4. Releia a assinatura na origem e confira `next_payment_date`. O Mercado Pago retoma as cobranças conforme a configuração da assinatura; a data devolvida pela API é a que vale.
5. Troque o dono no banco do projeto de volta para `mercadopago`.
6. Atualize a linha do de-para para `ignorado`, com a observação `revertido` e a data.
7. Se o cliente já pagou um ciclo na Chargefy, não reembolse por padrão: ele pagou por um período que usou. Ajuste a data da próxima cobrança na origem com o usuário, caso a caso.

Reversão depois do cancelamento na origem: não há reativação. Voltar para o Mercado Pago exige uma assinatura nova lá, com o cliente digitando o cartão de novo. Por isso o cancelamento do passo 9 da seção 5 só acontece depois do primeiro ciclo pago.

Cobrança em dobro já ocorrida:

1. Identifique qual provedor cobrou sem ser o dono, pelo campo do banco.
2. Reembolse nesse provedor. Na Chargefy, `POST /v1/refunds` com `payment_intent`. No Mercado Pago, `POST https://api.mercadopago.com/v1/payments/{id}/refunds`.
3. Avise o cliente final no mesmo dia, com o valor e o meio do reembolso. Não prometa data de crédito.
4. Registre o caso na seção 4 do relatório de verificação, com os dois IDs de pagamento.

## 9. Vendas novas

A venda nova vira por configuração, não por importação.

1. Crie uma chave de configuração no projeto que decide o provedor de cada checkout novo. O valor inicial é 0% para a Chargefy.
2. Grave o provedor escolhido no pedido, no momento da criação. O retorno, o webhook e o reembolso daquele pedido seguem esse provedor até o fim.
3. Aumente por degraus: 5%, 25%, 100%. `Sugestão inicial, ajuste com o usuário`. Fique pelo menos 2 dias em cada degrau.
4. Em cada degrau, compare a taxa de aprovação por meio de pagamento com a da origem no mesmo período.
5. Assinatura nova: quando a chave chegar a 100%, nenhuma assinatura nova nasce no Mercado Pago. A partir daí, a quantidade de assinaturas a importar só diminui.
6. Reversão: volte a chave. Pedidos já criados na Chargefy continuam na Chargefy.

Em loja com plugin, não há percentual: a troca é a ativação do meio de pagamento novo na loja, em horário de baixo movimento, com o plugin do Mercado Pago mantido instalado e desativado para novas compras até o fim da convivência.

## 10. Convivência dos dois provedores

Durante a convivência, os dois lados precisam funcionar:

| Item | Mercado Pago | Chargefy |
| --- | --- | --- |
| Credenciais | Mantidas e válidas | Chave de produção e segredo de webhook |
| Endpoint de webhook | Ativo, tratando só registros cujo dono é `mercadopago` | Ativo, tratando só registros cujo dono é `chargefy` |
| Reembolso | De vendas feitas na origem | De vendas feitas na Chargefy |
| Contestação | Respondida no painel ou na API da origem | Respondida na Chargefy |
| Conciliação | Relatórios da origem | `GET /v1/transactions` e `GET /v1/payouts` |

Quanto tempo manter a origem ativa depois da última venda feita nela:

| Motivo | Prazo | Fonte |
| --- | --- | --- |
| Reembolso de pagamento | 180 dias a partir da aprovação | Documentação do Mercado Pago, exato |
| Assinatura pausada à espera de reversão | Até 90 dias | Documentação do Mercado Pago, exato |
| Contestação de cartão | Combine com o usuário. O prazo das bandeiras não está na documentação lida. | `Sugestão inicial, ajuste com o usuário`: 180 dias |
| Saldo a liberar | Até a última `money_release_date` | Relatório de Liberações da origem |

Use o maior dos prazos que se aplicam à conta.

## 11. Recebimento e fluxo de caixa

O prazo de recebimento e as taxas mudam em relação à origem. A condição que vale é a contratada pela conta, visível no Dashboard em Configurações → Pagamentos → Taxas e juros. A página pública é `https://docs.chargefy.io/business-model/fees`. O usuário confirma a condição dele com o time em `https://chargefy.io/conversar` antes da virada, porque isso afeta o fluxo de caixa no mês da migração.

A antecipação de recebíveis existe na Chargefy e é opcional.

Na origem, o Mercado Pago libera o saldo de cada venda em uma data (`money_release_date`) e também oferece antecipação. A condição de lá é a da conta do usuário no Mercado Pago.

O que o financeiro do cliente precisa projetar, com os números da própria conta:

1. Até quando ainda entra saldo de vendas feitas no Mercado Pago: a maior `money_release_date` do Relatório de Liberações.
2. A partir de quando entram os depósitos da Chargefy, pela condição contratada.
3. Se há um intervalo entre os dois em que o caixa fica menor, e de quanto.
4. O efeito das assinaturas que passam de cobrança automática para fatura no primeiro ciclo.

Esta skill não calcula essa projeção e não compara condições entre os dois provedores. Ela só garante que o item esteja marcado no plano antes da primeira coorte.

## 12. Desligamento da origem

Só depois de todos estes itens:

1. `GET https://api.mercadopago.com/preapproval/search?status=authorized` devolve `paging.total` igual a `0`, e a mesma busca com `status=paused` também.
2. Nenhuma venda nova é criada no Mercado Pago há pelo menos o prazo definido na seção 10.
3. Não há reembolso em andamento, contestação aberta nem saldo a liberar.
4. O histórico foi exportado por relatório e está guardado no sistema do cliente.
5. O usuário confirmou por escrito a remoção.

Ordem da remoção:

1. Desative o endpoint de webhook na aplicação do Mercado Pago, no painel Suas integrações.
2. Remova o código de cobrança, o handler e as dependências do Mercado Pago, em um pull request próprio.
3. Renove as credenciais no painel do Mercado Pago, para invalidar as antigas, e remova as variáveis de ambiente de todos os ambientes.
4. Refaça o inventário com a seção Inventário da ficha `origens/mercadopago.md`. O resultado esperado é `Total` igual a `0`, ou cada achado restante com justificativa no plano.
5. Apague os arquivos de exportação com dados pessoais de `migracao/exportacao/`. O de-para pode ficar: ele só tem IDs.

A conta do Mercado Pago não precisa ser encerrada para concluir a migração. Encerrar a conta é decisão do usuário.

## Pendências deste arquivo

- P-04: qual condição pública de taxas e de prazo de recebimento vale como padrão. Duas fontes oficiais da Chargefy divergem; por isso este arquivo não escreve números e aponta para a condição da conta.
