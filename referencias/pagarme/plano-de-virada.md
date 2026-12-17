# Plano de virada: do Pagar.me para a Chargefy

## Para que serve

Definir a ordem da virada, como montar as coortes por critério objetivo, o roteiro de cada coorte, os critérios numéricos de avanço e de volta, como desfazer em cada momento e quando desligar o Pagar.me.

## Quando ler

- Na fase 3 (plano), para preencher o plano de migração com coortes e datas.
- Na fase 7 (virada por coortes), antes de cada coorte e ao decidir se a próxima começa.
- Na fase 8 (desligamento da origem), para conferir os critérios de saída.

## Resumo

- Nada de virada única. Primeiro as vendas novas, depois as assinaturas em coortes, por último o desligamento.
- A regra que evita cobrança em dobro: uma assinatura só é cancelada no Pagar.me depois de conferida na Chargefy, e sempre antes da próxima cobrança na origem.
- A coorte é definida pela data da próxima cobrança, pelo meio de pagamento e pelo estado da assinatura, tirados da exportação.
- A antecedência mínima soma três parcelas: dias de emissão da fatura (0 a 30, padrão 3), janela de recadastro do cartão e margem de conferência.
- Número que não vem de documentação está marcado `Sugestão inicial, ajuste com o usuário`.
- Antes da primeira coorte, o usuário confirma a condição de taxas e de recebimento da conta dele.

## Sumário

1. Regras que valem para toda a virada
2. Antes da primeira coorte
3. Ordem geral
4. Virada das vendas novas
5. Como montar as coortes de assinaturas
6. Roteiro de uma coorte
7. Critérios de avanço
8. Critérios de parada e de volta
9. Como voltar, por momento
10. Plataformas e marketplaces
11. Desligamento da origem
12. Pendências deste arquivo

## 1. Regras que valem para toda a virada

| Regra | Por quê |
| - | - |
| Cada pedido e cada assinatura tem um campo que diz o provedor (`pagarme` ou `chargefy`) | O prefixo do ID não distingue os dois lados: `ch_`, `cus_`, `sub_` existem nos dois |
| Os dois endpoints de webhook ficam ativos até o desligamento | Reembolso, chargeback e confirmação de Pix ou boleto de venda antiga ainda chegam do Pagar.me |
| Reembolso é feito no provedor que recebeu a venda | A Chargefy não importa pagamento já processado na origem |
| Cancelamento no Pagar.me exige confirmação explícita do usuário, coorte a coorte | É escrita em produção e muda a cobrança de clientes reais |
| Nenhuma assinatura fica ativa nos dois lados na data da cobrança | Os dois provedores cobrariam o mesmo ciclo |
| Nenhuma assinatura fica sem dono | Cancelada na origem sem estar conferida na Chargefy deixa de ser cobrada |
| O arquivo de de-para é a fonte de verdade da coorte | A chave de idempotência protege só por 24 horas |

## 2. Antes da primeira coorte

Checklist de entrada. Todo item precisa de resposta "sim".

| Item | Como conferir |
| - | - |
| Confirmei a condição de taxas e de recebimento da minha conta antes da primeira coorte | Dashboard da Chargefy, em Configurações, Pagamentos, Taxas e juros. Página pública: `https://docs.chargefy.io/business-model/fees`. Dúvida sobre a condição contratada: `https://chargefy.io/conversar` |
| A organização pode receber pagamentos reais | `activation_status` igual a `active`. Antes disso, a confirmação de pagamento em produção devolve `409 organization_not_activated` |
| A conta para saques está cadastrada | Dashboard da Chargefy |
| O nome na fatura do cartão está definido | Configurações, Organização, campo "Nome na fatura": 5 a 22 caracteres |
| Marca das páginas e dos e-mails conferida | Configurações, Branding. A fatura e os lembretes saem com essa marca |
| Antecedência da fatura de renovação definida | Configurações, Assinaturas e faturas, Assinaturas, "Enviar fatura antes da renovação (dias)": 0 a 30, padrão 3 |
| Desfecho da fatura vencida definido | Mesma tela, "Se a fatura vencer sem pagamento": manter em atraso (padrão), marcar como não paga ou cancelar |
| Régua de novas tentativas do cartão definida | Mesma tela. Padrão: até 8 tentativas em 2 semanas e, ao esgotar, assinatura marcada como não paga |
| Portal do cliente com o link público ativo | Configurações, Assinaturas e faturas, Portal do cliente |
| Métodos de pagamento habilitados | Configurações, Pagamentos, Métodos de pagamento |
| Endpoint de webhook de produção criado, com secret próprio | `GET /v1/webhook-endpoints` com a chave de produção |
| Catálogo recriado em produção | Dados de teste não passam para produção: produtos e preços são criados de novo com `ch_live_*` |
| Fase 4 (sandbox) aprovada | Relatório de verificação preenchido, com os cenários de cartão, Pix, boleto, webhook repetido e renovação |
| Pedidos P-01 e P-12 abertos | Mensagens enviadas ao suporte do Pagar.me e ao time da Chargefy |
| Equipe de suporte avisada | Data da primeira coorte e texto de resposta sobre o recadastro do cartão |

O fluxo de caixa muda no mês da migração: o prazo de recebimento e as taxas mudam em relação à origem. A condição que vale é a contratada pela conta. A antecipação existe e é opcional. Não planeje o caixa com a regra do Pagar.me.

## 3. Ordem geral

| Etapa | O que vira | Risco se falhar | Volta |
| - | - | - | - |
| 1 | Vendas novas avulsas (cartão, Pix, boleto) | Venda perdida no checkout | Chave de configuração volta para `pagarme` |
| 2 | Assinaturas novas | Assinatura nova nasce no provedor errado | Mesma chave |
| 3 | Coorte piloto de assinaturas existentes | Poucas assinaturas afetadas | Seção 9 |
| 4 | Coortes seguintes | Proporcional ao tamanho | Seção 9 |
| 5 | Desligamento do Pagar.me | Perda de notificação de venda antiga | Não desligue antes dos critérios da seção 11 |

A etapa 2 vem antes das coortes para a base da origem parar de crescer. Sem isso, toda coorte encontra assinaturas criadas depois da exportação.

## 4. Virada das vendas novas

1. Crie uma chave de configuração, por exemplo `PAYMENT_PROVIDER`, lida no servidor a cada venda.
2. Grave o provedor em cada pedido no momento da criação.
3. Comece por uma fração das vendas. `Sugestão inicial, ajuste com o usuário`: 5% por 2 dias, 25% por 2 dias, 100%.
4. Compare, em cada degrau, os números da tabela abaixo com os 30 dias anteriores no Pagar.me.

| Medida | Como medir na Chargefy | Limite para avançar |
| - | - | - |
| Aprovação de cartão | `GET /v1/charges` com `payment_method_type=credit_card`, contando `status` | `Sugestão inicial, ajuste com o usuário`: no máximo 5 pontos percentuais abaixo da origem |
| Conclusão do checkout | Sessões concluídas dividido por sessões criadas, no seu banco | `Sugestão inicial, ajuste com o usuário`: no máximo 5 pontos percentuais abaixo |
| Pedido pago sem liberação | Pedidos com `payment.intent.succeeded` recebido e sem acesso liberado | Zero |
| Entrega de webhook | `GET /v1/events` com `delivery_success=false` | Zero evento sem entrega depois de 24 horas |
| Erros `5xx` e `429` do servidor | `GET /v1/requests` com `status=failed` | Nenhum `401` ou `403`; `429` só com espera e nova tentativa bem-sucedida |

Pix e boleto criados no Pagar.me antes da troca continuam sendo confirmados pelo webhook do Pagar.me. Não cancele pedido pendente da origem por causa da virada.

## 5. Como montar as coortes de assinaturas

### Critérios de entrada

Uma assinatura entra em uma coorte quando todos os critérios são verdadeiros. Todos saem da exportação.

| Critério | Campo na exportação | Valor exigido |
| - | - | - |
| Ativa | `status` | `active` |
| Ciclo atual pago | Faturas da assinatura | Nenhuma fatura com `status` `pending` |
| Cobrança no início do ciclo | `billing_type` | `prepaid`. Outros valores ficam fora até a resposta de P-17 |
| Data da próxima cobrança conhecida | `next_billing_at` | Preenchida e no futuro |
| Antecedência | `next_billing_at` menos a data da importação | Maior ou igual à antecedência mínima da coorte |
| Início no passado | `current_cycle.start_at` | Anterior à data da importação |
| Preço mapeado | Itens da assinatura | Todos os itens ativos com `price_*` no de-para |
| Cliente mapeado | `customer.id` | Com `cus_*` no de-para |

Ficam fora, com o motivo gravado no de-para como `ignorado`: assinatura `future`, assinatura com fatura pendente, assinatura com `billing_type` diferente de `prepaid`, assinatura com incremento ou com desconto sem equivalente, e assinatura de cliente sem e-mail.

### Antecedência mínima

```text
antecedência = dias de emissão da fatura + janela de recadastro + margem de conferência
```

| Parcela | Valor | Origem do número |
| - | - | - |
| Dias de emissão da fatura | 0 a 30; padrão 3 | Configuração documentada da Chargefy |
| Janela de recadastro do cartão | 21 dias | `Sugestão inicial, ajuste com o usuário` |
| Margem de conferência | 2 dias | `Sugestão inicial, ajuste com o usuário` |

Com os valores acima, uma assinatura paga com cartão precisa de 26 dias de antecedência (3 + 21 + 2). Uma assinatura que já é paga por boleto não precisa da janela de recadastro: 5 dias (3 + 2).

Em plano mensal, num mês de 30 dias, 26 dias de antecedência significa importar a assinatura até 4 dias depois da última cobrança na origem (30 menos 26). Por isso a coorte é definida por uma janela de `next_billing_at`.

### Tamanho e ordem

`Sugestão inicial, ajuste com o usuário`:

| Coorte | Tamanho | Quem entra |
| - | - | - |
| Piloto | 10 a 20 assinaturas | Contas internas, contas de teste em produção e clientes que aceitaram participar |
| 1 | 5% da base | Plano de menor valor, pago por boleto ou por fatura |
| 2 | 20% da base | Mesmo critério, incluindo cartão |
| 3 | 50% da base | Todos os planos |
| 4 | O restante | Inclui os casos que dependiam de pendência respondida |

Exemplo com 1.320 assinaturas ativas, em 2026-12-14: piloto com 15, coorte 1 com 66, coorte 2 com 264, coorte 3 com 660, coorte 4 com 315.

Critérios para dividir, na ordem: data de `next_billing_at`, meio de pagamento (`boleto` antes de `credit_card`), plano (menor valor antes) e, em plataformas, organização filha.

Nome do lote: a data da importação e o número da coorte, por exemplo `2026-12-14-coorte-1`. O mesmo texto vai em `metadata.migration_batch` e na coluna `lote` do de-para.

### Janela de exemplo

Importação em 2026-12-14, com 26 dias de antecedência: entram as assinaturas com `next_billing_at` a partir de 2027-01-09T00:00:00Z. A coorte 1 cobre de 2027-01-09 a 2027-01-15. Quem vence antes de 2027-01-09 é cobrado pelo Pagar.me mais uma vez e entra em coorte posterior.

## 6. Roteiro de uma coorte

`D` é o dia da importação. `C` é a data da próxima cobrança da assinatura.

| Quando | Passo | Chamada ou comando | Pronto quando |
| - | - | - | - |
| D menos 1 | Congele mudanças das assinaturas da coorte na origem: troca de plano e cancelamento pelo seu produto passam a valer na Chargefy depois da importação | Chave de configuração no seu sistema | A tela do produto não escreve no Pagar.me para a coorte |
| D | Exporte de novo as assinaturas da coorte | `GET https://api.pagar.me/core/v5/subscriptions/{subscription_id}` para cada uma | `status`, `next_billing_at` e itens iguais aos da exportação anterior; quem mudou sai da coorte |
| D | Simule | Script de importação com `--dry-run` | Zero linha rejeitada sem motivo |
| D | Importe | `POST /v1/subscriptions` com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior` igual a `none` | De-para com zero `pendente` e zero `erro` |
| D | Confira o lote | Contagem, amostra de 20, soma dos valores e próximas cobranças por dia | Diferença zero |
| D | Peça a confirmação do usuário para cancelar na origem | Mostre a lista, a contagem e a data limite | Resposta explícita |
| D, e no máximo até C menos 2 dias | Cancele na origem | `DELETE https://api.pagar.me/core/v5/subscriptions/{subscription_id}` | Resposta com `status` igual a `canceled`; grave na coluna `observacao` do de-para |
| D | Confira o cancelamento | `GET https://api.pagar.me/core/v5/subscriptions?status=active`, filtrando os IDs da coorte | Nenhum ID da coorte na lista |
| D mais 1 | Envie o aviso de recadastro do cartão | Link direto de troca de cartão, um por assinatura | Lista enviada |
| C menos os dias de emissão | A Chargefy emite a fatura das assinaturas sem cartão | Automático | `GET /v1/invoices` com `subscription` igual ao `sub_*` e `status=open` devolve a fatura do ciclo |
| C | A Chargefy cobra o cartão das assinaturas recadastradas | Automático | `invoice.paid` ou `invoice.payment.failed` recebido |
| C mais 3 dias | Feche a coorte | Relatório de verificação | Critérios da seção 7 |

O limite de 2 dias antes de `C` para cancelar na origem é `Sugestão inicial, ajuste com o usuário`. A regra fixa é: o cancelamento na origem ocorre antes de `C`.

Cuidados no cancelamento na origem:

- O corpo aceita `cancel_pending_invoices`, booleano, com padrão `true`: cobranças e faturas pendentes da assinatura são canceladas junto. A coorte não tem fatura pendente (critério de entrada), então o padrão é seguro.
- O Pagar.me dispara `subscription.canceled`. O handler antigo precisa ignorar esse evento para toda assinatura que consta no de-para, ou o cliente perde o acesso.
- Respeite o limite de chamadas da origem. Cancele em série, com pausa de 400 milissegundos: 264 cancelamentos levam cerca de 2 minutos.
- O cartão continua na carteira do cliente no Pagar.me, porque pertence ao `customer` e não à assinatura. Isso mantém aberto o caminho de volta da seção 9.
- Pergunte ao usuário se a conta do Pagar.me envia e-mail ao cliente final no cancelamento. Se enviar, o aviso de recadastro precisa chegar antes.

## 7. Critérios de avanço

A próxima coorte só começa quando a anterior cumpre todos os critérios.

| Critério | Medida | Limite | Origem do número |
| - | - | - | - |
| Importação íntegra | Linhas `criado` dividido por assinaturas da coorte | 100% | Regra desta skill |
| Sem duplicata | `id_origem` com dois `id_chargefy` | 0 | Regra desta skill |
| Valor recorrente igual | Soma dos itens na Chargefy menos soma na origem | 0 centavos | Regra desta skill |
| Origem cancelada | Assinaturas da coorte ainda `active` no Pagar.me | 0 | Regra desta skill |
| Cobrança em dobro | Clientes cobrados pelos dois provedores no mesmo ciclo | 0 | Regra desta skill |
| Webhooks entregues | Eventos com `delivery_success=false` há mais de 24 horas | 0 | `Sugestão inicial, ajuste com o usuário` |
| Primeiro ciclo cobrado | Assinaturas da coorte com fatura `paid` 3 dias depois de `C` | Pelo menos 90% da taxa de pagamento da mesma coorte no ciclo anterior, na origem | `Sugestão inicial, ajuste com o usuário` |
| Recadastro de cartão | Assinaturas em `charge_automatically` dividido pelas que tinham cartão | Pelo menos 60% até 3 dias antes de `C` | `Sugestão inicial, ajuste com o usuário` |
| Atendimento | Contatos de suporte sobre cobrança dividido pelo tamanho da coorte | Abaixo de 2% | `Sugestão inicial, ajuste com o usuário` |

Como calcular a taxa de pagamento do ciclo anterior na origem: faturas `paid` da coorte dividido pelas faturas emitidas no ciclo anterior, com `GET https://api.pagar.me/core/v5/invoices` filtrando por `subscription_id`.

## 8. Critérios de parada e de volta

Pare a coorte em andamento e não inicie a próxima quando qualquer linha ocorrer.

| Gatilho | Limite | Ação imediata |
| - | - | - |
| Cobrança em dobro | 1 caso | Pare tudo. Reembolse no provedor que cobrou a mais. Descubra por que a assinatura ficou ativa nos dois lados |
| Assinatura importada com data diferente da origem | 1 caso | Pare o lote. Não cancele nada na origem. Corrija o script e desfaça as linhas erradas |
| Resposta `401`, `403` ou `409 organization_not_activated` na importação | 1 ocorrência | Pare o lote. Corrija a chave, o escopo ou a ativação |
| Linha `erro` sem decisão | 1 linha | Não cancele na origem as assinaturas com erro |
| Endpoint de webhook desativado ou com falhas | Qualquer evento sem entrega há mais de 24 horas | Corrija o endpoint antes de `C`. A Chargefy desativa o endpoint depois de 68 horas de falhas |
| Queda na aprovação do primeiro ciclo | `Sugestão inicial, ajuste com o usuário`: mais de 10 pontos percentuais abaixo da origem | Não inicie a próxima coorte. Analise os códigos de recusa em `GET /v1/charges` com `status=failed` |
| Recadastro baixo | `Sugestão inicial, ajuste com o usuário`: abaixo de 40% a 3 dias de `C` | Reenvie o aviso. Aumente a janela de recadastro da próxima coorte |
| Atendimento acima do limite | `Sugestão inicial, ajuste com o usuário`: 5% da coorte | Revise o texto do aviso antes da próxima coorte |

Parar não é voltar. A volta é uma decisão do usuário, tomada com os números acima, e segue a seção 9.

## 9. Como voltar, por momento

| Momento | Estado | Como voltar | Efeito colateral |
| - | - | - | - |
| Antes do cancelamento na origem | Ativa nos dois lados; nenhuma cobrança na Chargefy | `DELETE /v1/subscriptions/{id}` na Chargefy e de-para como `desfeito` | A Chargefy dispara `subscription.canceled`. O handler novo precisa ignorar o evento para assinatura com de-para `desfeito` |
| Depois do cancelamento na origem e antes de `C` | Ativa só na Chargefy; nenhuma cobrança ainda | Recrie no Pagar.me com `POST https://api.pagar.me/core/v5/subscriptions`, usando `plan_id`, `customer_id`, `card_id` e `start_at` igual a `C`. Confira. Só então `DELETE /v1/subscriptions/{id}` na Chargefy | A assinatura ganha um ID novo no Pagar.me: atualize seu banco. Sem `start_at`, a documentação diz que a assinatura começa imediatamente. Teste antes com a chave de teste do Pagar.me |
| Depois de `C`, com o ciclo pago na Chargefy | O cliente pagou o ciclo na Chargefy | Não volte o ciclo pago. Se a decisão for voltar, recrie na origem com `start_at` igual ao fim do ciclo pago e use `cancel_at_period_end` igual a `true` na Chargefy | Um ciclo fica na Chargefy: reembolso e contestação desse ciclo são tratados na Chargefy |
| Depois de `C`, com fatura aberta na Chargefy | Fatura `open`, sem pagamento | Decida com o usuário: manter a cobrança por fatura ou voltar. Para voltar, anule a fatura com `POST /v1/invoices/{id}/void`, recrie na origem e cancele na Chargefy | O cliente já recebeu o e-mail da fatura: avise antes de anular |
| Vendas novas | Venda criada na Chargefy | Volte a chave de configuração para `pagarme` | As vendas já feitas continuam na Chargefy |

Cancelar na Chargefy com `DELETE /v1/subscriptions/{id}` deixa as faturas abertas como `open`, a menos que a chamada leve `void_open_invoices` igual a `true`.

Toda volta em produção exige confirmação explícita do usuário e fica registrada na coluna `observacao` do de-para.

## 10. Plataformas e marketplaces

| Diferença | O que muda no plano |
| - | - |
| Cada recebedor vira uma organização conectada, que passa pela ativação | A coorte é formada por organizações com `activation_status` igual a `active`. Organização em análise fica para a coorte seguinte |
| A chave de plataforma tem cota de 720 escritas por minuto, somada entre as organizações | Importe uma organização por vez |
| A ativação depende do responsável de cada organização | Envie o link de ativação com antecedência. `Sugestão inicial, ajuste com o usuário`: 15 dias antes da coorte |
| Clientes, preços e assinaturas pertencem a cada organização | Um arquivo de de-para por organização, ou a organização na coluna `observacao` |
| Divisão do valor | Só percentual. Regra fixa em centavos depende de P-18 |

## 11. Desligamento da origem

Critérios de saída. Todos precisam ser verdadeiros.

| Critério | Como conferir | Limite |
| - | - | - |
| Nenhuma assinatura ativa na origem | `GET https://api.pagar.me/core/v5/subscriptions?status=active&page=1&size=1` | `data` vazio |
| Nenhuma cobrança pendente na origem | `GET https://api.pagar.me/core/v5/charges?status=pending&page=1&size=1` | `data` vazio |
| Nenhum pedido criado na origem | `GET https://api.pagar.me/core/v5/orders` com `created_since` igual à data da virada das vendas novas | `data` vazio |
| Saldo e recebíveis encerrados | Dashboard do Pagar.me e `GET https://api.pagar.me/core/v5/payables` | Nenhum recebível em aberto |
| Janela de contestação encerrada | Resposta de P-30 | Data informada pelo suporte do Pagar.me |
| Nenhum evento da origem com efeito no sistema | Log do endpoint antigo | `Sugestão inicial, ajuste com o usuário`: 30 dias sem evento com efeito |
| Relatórios guardados | Exportação de transações pela Dashboard do Pagar.me | Arquivo entregue a quem cuida do financeiro, fora do repositório |

Passos do desligamento, cada um com confirmação do usuário:

1. Remova o código do Pagar.me: chamadas, SDK, script do tokenizecard.js e handler de webhook.
2. Remova as variáveis de ambiente do Pagar.me de todos os ambientes.
3. Desative o webhook na Dashboard do Pagar.me.
4. Revogue as chaves do Pagar.me na Dashboard. A skill não faz isso: é ação do titular.
5. Apague `migracao/export/`. O arquivo de de-para fica guardado fora do Git, porque responde "qual era o ID antigo deste cliente".
6. Mantenha no banco as colunas com os IDs do Pagar.me. Elas ligam o histórico financeiro antigo aos clientes.
7. Refaça o inventário com a seção Inventário da ficha `origens/pagarme.md`. O resumo precisa mostrar zero ocorrência de código ativo.

Não encerre a conta do Pagar.me pela skill. O encerramento é decisão do titular, depois do último recebível e da última contestação.

## 12. Pendências deste arquivo

Cada item está marcado `A confirmar`. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-26 (time da Chargefy, em `https://chargefy.io/conversar`): qual condição de taxas e de recebimento vale para a conta do usuário? A resposta é por conta e entra no checklist da primeira coorte.
- P-30 (suporte do Pagar.me): por quanto tempo depois da última venda a conta ainda pode receber chargeback e aceitar pedido de estorno? O que acontece com o saldo e com os recebíveis quando a conta é encerrada? A resposta define a data do desligamento.
- P-15 (produto da Chargefy): como importar assinatura inadimplente. Até a resposta, essas assinaturas ficam fora das coortes.
- P-17 (produto da Chargefy): equivalente de `billing_type` `postpaid` e `exact_day`. Até a resposta, essas assinaturas ficam fora das coortes.
