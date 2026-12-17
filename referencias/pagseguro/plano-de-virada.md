# Plano de virada

## Para que serve

Define como passar a cobrança do PagSeguro / PagBank para a Chargefy sem virada única: a ordem das etapas, como montar as coortes, a sequência de um dia de coorte, os critérios numéricos para avançar ou voltar atrás, a operação em paralelo e o encerramento na origem.

## Quando ler

- Na Fase 3, para escrever o plano com o usuário.
- Na Fase 7, antes de cada coorte em produção.
- Quando um critério de avanço falhar e for preciso decidir entre corrigir ou reverter.

## Resumo

- Primeiro as vendas novas, depois a base de assinaturas, em coortes. Nunca tudo no mesmo dia.
- Cada assinatura tem um dono por vez: a origem ou a Chargefy. Um campo no banco do cliente diz qual.
- No dia da coorte, a ordem é: exportar de novo, simular, importar, verificar, trocar o dono, suspender na origem. Suspender vem por último e só com confirmação explícita do usuário.
- Na origem, suspender é reversível e cancelar não é. Cancele só depois da primeira renovação paga na Chargefy.
- Os números deste arquivo que não vêm de documentação levam a marca `Sugestão inicial, ajuste com o usuário`.
- Antes da primeira coorte, o usuário confirma a condição de taxas e de recebimento da conta na Chargefy. Ela muda em relação à origem e afeta o caixa do mês da migração.

## Sumário

1. Legenda das fontes
2. Princípios
3. Etapas da virada
4. O dono de cada assinatura
5. Antes da primeira coorte
6. Como montar as coortes
7. O dia de uma coorte
8. Critérios de avanço
9. Critérios de parada e de reversão
10. Como reverter uma coorte
11. Operação em paralelo
12. Taxas e recebimento
13. Encerramento na origem
14. Exemplo de calendário
15. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Fonte `CF-*` foi lida no contrato OpenAPI ou em página lida por inteiro. Fonte `PB-*` foi lida por resumo automático e leva `Conferir no original`.

| Código | Fonte |
| --- | --- |
| CF-OAS | Contrato `https://docs.chargefy.io/openapi.json` |
| CF-MIG | `https://docs.chargefy.io/migrate` |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| CF-LIVE | `https://docs.chargefy.io/go-live-checklist` |
| CF-WH | `https://docs.chargefy.io/integrate/webhooks/delivery` |
| CF-REC | `https://docs.chargefy.io/payments/revenue-recovery` |
| CF-SPIX | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| CF-RL | `https://docs.chargefy.io/api-reference/rate-limits` |
| CF-FEES | `https://docs.chargefy.io/business-model/fees` |
| PB-24 | `https://developer.pagbank.com.br/reference/suspender-assinatura`, `https://developer.pagbank.com.br/reference/ativar-assinatura` e `https://developer.pagbank.com.br/reference/cancelar-assinatura` |
| PB-L4 | `https://developer.pagbank.com.br/v1.0/reference/suspensão-e-reativação` e `https://developer.pagbank.com.br/v1.0/reference/cancelamento-de-adesão` |

## 2. Princípios

1. Sem virada única. A base muda em coortes, e cada coorte só começa depois de a anterior passar nos critérios.
2. Vendas novas primeiro. Elas não têm histórico a preservar e provam a integração antes de a base entrar.
3. Um dono por assinatura. Nunca duas plataformas cobrando o mesmo ciclo do mesmo cliente.
4. A importação não cobra. A primeira cobrança na Chargefy é a renovação, na data real.
5. Reversível até a primeira renovação. Depois dela, o ciclo daquele cliente pertence à Chargefy e a correção é para a frente.
6. Nenhuma escrita em produção, cancelamento na origem ou importação real sem confirmação explícita do usuário, coorte por coorte.
7. A origem continua ligada até a última obrigação: devoluções, disputas, boletos emitidos e saldo a liberar.

## 3. Etapas da virada

| Etapa | O que muda | Onde a base cobra | Termina quando |
| --- | --- | --- | --- |
| A. Ensaio em sandbox | Nada em produção. Importação e webhooks com `ch_test_*` | Origem | Ensaio com 100% dos registros de amostra criados e verificados |
| B. Vendas novas | Checkout, link e assinaturas novas passam a nascer na Chargefy | Origem | Critérios da seção 8.1 atendidos |
| C. Coorte piloto | Primeiras assinaturas existentes mudam de dono | Origem e Chargefy | Primeira renovação do piloto paga na Chargefy |
| D. Coortes seguintes | A base muda em lotes | Origem e Chargefy | Nenhuma assinatura viva na origem |
| E. Paralelo final | Só eventos tardios chegam da origem | Chargefy | Fim da janela de eventos tardios |
| F. Encerramento | Código, credenciais e arquivos da origem saem | Chargefy | Checklist da seção 13 completo |

A etapa B pode ser gradual. `Sugestão inicial, ajuste com o usuário`: uma opção de configuração envia 5% dos checkouts novos para a Chargefy, depois 25%, depois 100%, com pelo menos 2 dias em cada degrau.

## 4. O dono de cada assinatura

Crie no banco do cliente um campo por assinatura que diz quem cobra. Exemplo: coluna `billing_provider`, com `pagseguro` ou `chargefy`, e coluna `chargefy_subscription_id`.

- A regra de acesso do produto lê o estado da plataforma dona. Assinatura com `billing_provider` igual a `chargefy` ignora evento da origem.
- O handler da origem continua recebendo tudo, mas só age em registros cujo dono é a origem.
- O handler da Chargefy só age em registros cujo dono é a Chargefy.
- A troca do dono acontece depois da verificação da importação e antes de suspender na origem. Assim, o aviso de suspensão que a origem envia não tira o acesso de ninguém.

Sem esse campo, suspender na origem derruba o acesso dos clientes migrados: o handler antigo recebe a suspensão e bloqueia o usuário.

## 5. Antes da primeira coorte

Todos os itens precisam estar marcados. Os itens da Chargefy vêm do checklist de produção. Fonte: CF-LIVE.

| Item | Como conferir |
| --- | --- |
| Organização ativa | O Dashboard mostra a conta ativa para receber. Com chave de plataforma, `GET /v1/organizations/{id}` responde `activation_status` igual a `active`. Essa rota não aceita chave de organização padrão |
| Chave de produção criada | Chave `ch_live_*` só com os escopos usados, guardada em gerenciador de segredos |
| Catálogo recriado em produção | Produtos e preços existem com `livemode` verdadeiro. IDs de teste não estão em configuração de produção |
| Endpoint de webhook de produção | Criado com `ch_live_*`, com segredo próprio, URL final sem redirecionamento. Resposta `3xx` conta como falha |
| Handler novo validado | Assinatura conferida sobre o corpo bruto, `event.id` gravado com unicidade, resposta `2xx` em até 20 segundos |
| Etapa A concluída | Relatório de verificação do sandbox sem diferença |
| Etapa B estável | Critérios da seção 8.1 |
| Régua de cobrança escolhida | No Dashboard: novas tentativas de cartão, antecedência da fatura e ação para fatura vencida |
| Recoleta de cartão pronta | Fluxo escolhido, e-mail revisado e link testado com um cliente interno |
| Taxas e recebimento | O usuário declarou: "confirmei a condição de taxas e de recebimento da minha conta antes da primeira coorte" |
| Comunicação ao cliente final | Texto aprovado por quem responde pela marca |
| Suporte avisado | O time de atendimento sabe o que muda na fatura e no e-mail de cobrança |
| Aprovação | A pessoa que aprova a virada confirmou a coorte por escrito |

## 6. Como montar as coortes

Uma coorte é uma lista fechada de `id_origem`, gravada antes da importação. O critério é objetivo e sai do arquivo de exportação.

Quem pode entrar em uma coorte comum:

| Critério | Regra | Motivo |
| --- | --- | --- |
| Status na origem | Só `ACTIVE` | Os outros estados pedem revisão um a um |
| Fatura em aberto na origem | Nenhuma | Dívida em aberto continua na origem até ser resolvida |
| Próxima cobrança | Entre 10 e 25 dias depois do dia da importação. `Sugestão inicial, ajuste com o usuário` | Menos de 10 dias não dá tempo de recoletar o cartão. Mais de 25 deixa a coorte sem resultado por muito tempo |
| Datas | `proxima_cobranca` lida da origem, não derivada | Data derivada pede conferência manual |
| Valor | Igual ao do plano | Valor negociado usa `price_data` e pede revisão |
| Cliente | Com e-mail válido e CPF ou CNPJ com dígito verificador correto | O e-mail recebe a fatura e o link do cartão |

Tamanho e ordem. `Sugestão inicial, ajuste com o usuário`:

| Coorte | Quem | Tamanho |
| --- | --- | --- |
| 0, piloto | Contas internas e clientes avisados pessoalmente, plano mensal | De 5 a 20 assinaturas |
| 1 | Plano mensal, critérios da tabela acima | 5% da base, com teto de 200 |
| 2 | Plano mensal, critérios da tabela acima | 20% da base |
| 3 em diante | O restante dos mensais, uma coorte por semana de renovação | Até 1.500 por coorte |
| Especiais | Anuais, em trial, com valor negociado, com cupom, com data derivada | Revisadas uma a uma, depois da coorte 2 |
| Histórico | Canceladas na origem, importadas com `canceled_at` | Depois da coorte 1, em qualquer dia. Não geram cobrança |
| Ficam na origem | Suspensas, em atraso ou com disputa aberta | Só migram depois de regularizadas, ou não migram |

Grave a coorte na coluna `lote` do de-para, com o mesmo valor de `metadata.migration_batch`. Exemplo: `2026-12-14-coorte-1`. Quem não entra recebe o status `fora_da_coorte`.

Tempo de importação de uma coorte: cada assinatura pede até 2 escritas, a do cliente e a da assinatura. Com chave de organização, 1.500 assinaturas são 3.000 escritas, e 3.000 dividido por 120 dá 25 minutos, no mínimo. Fonte do limite: CF-RL.

## 7. O dia de uma coorte

Na ordem. Cada passo tem uma condição para seguir.

| Passo | Ação | Só segue se |
| --- | --- | --- |
| 1 | Exporte de novo só a coorte. As datas da exportação geral podem ter mudado | O arquivo tem o mesmo número de registros da lista da coorte |
| 2 | Rode a importação com `--dry-run` | 0 registros com erro de validação |
| 3 | Mostre ao usuário: quantidade, soma do valor mensal, primeira e última data de cobrança | O usuário confirma a coorte de forma explícita |
| 4 | Importe em produção: clientes, depois assinaturas | 100% dos registros com `criado` ou `reaproveitado` no de-para |
| 5 | Verifique: contagem, `next_billing_at` contra `proxima_cobranca`, valor, `latest_invoice` igual a `null` | 0 diferenças |
| 6 | Troque o dono no banco do cliente para `chargefy`, só nos registros verificados | Leitura do banco confirma a quantidade |
| 7 | Suspenda na origem os mesmos registros, com confirmação explícita do usuário | Consulta na origem mostra todos suspensos |
| 8 | Envie o primeiro e-mail de recoleta de cartão | E-mails entregues ao serviço de envio |
| 9 | Confira todo dia até a primeira renovação: status na origem, `next_billing_at` na Chargefy, entregas de webhook | Sem alerta dos critérios da seção 9 |

Chamadas da origem para o passo 7. `Conferir no original`:

| Geração | Suspender | Reativar | Cancelar em definitivo |
| --- | --- | --- | --- |
| Recorrência atual | `PUT https://sandbox.api.assinaturas.pagseguro.com/subscriptions/{subscription_id}/suspend` | `PUT https://sandbox.api.assinaturas.pagseguro.com/subscriptions/{subscription_id}/activate` | `PUT https://sandbox.api.assinaturas.pagseguro.com/subscriptions/{subscription_id}/cancel` |
| Adesão legada | `PUT https://ws.sandbox.pagseguro.uol.com.br/pre-approvals/{pre-approval}/status`, com `status` igual a `SUSPENDED` | A mesma chamada, com `status` igual a `ACTIVE` | `PUT https://ws.sandbox.pagseguro.uol.com.br/pre-approvals/{pre-approval}/cancel` |

- Os endereços acima são os de sandbox, como aparecem nas páginas. O host de produção da recorrência atual é a pendência P-01.
- Na recorrência atual, o header `x-idempotency-key` é opcional, alfanumérico, com até 64 caracteres. Fonte: PB-24, `Conferir no original`.
- A página da origem diz que, depois de cancelada, a assinatura não pode ser reativada. Por isso o passo 7 suspende e não cancela.
- A reativação na origem responde `409` com `card_no_longer_in_customer_wallet` quando o cartão não está mais na carteira do assinante. Fonte: PB-24, `Conferir no original`.
- A página de suspensão não diz se uma assinatura suspensa continua gerando fatura. Veja P-23. No piloto, suspenda uma assinatura, espere a data de cobrança dela e confira antes de suspender as outras.

Nunca suspenda na origem um registro que não esteja `criado` e verificado na Chargefy. O resultado seria um cliente sem cobrança em nenhuma das duas plataformas.

Cancelamento definitivo na origem: só depois de a primeira renovação da coorte estar paga na Chargefy, em lote separado e com nova confirmação do usuário.

## 8. Critérios de avanço

### 8.1 Para sair da etapa B (vendas novas)

| Critério | Valor | Origem do número |
| --- | --- | --- |
| Pagamentos reais concluídos na Chargefy | Pelo menos 30, com os meios que o cliente vende | `Sugestão inicial, ajuste com o usuário` |
| Dias seguidos sem incidente | 7 | `Sugestão inicial, ajuste com o usuário` |
| Entregas de webhook com falha sem resolver | 0. Confira com `GET /v1/events?delivery_success=false` | Chamada do contrato. O valor 0 é sugestão |
| Pedidos pagos sem liberação no sistema do cliente | 0 | `Sugestão inicial, ajuste com o usuário` |
| Reembolso de teste em produção | 1 total, concluído | `Sugestão inicial, ajuste com o usuário` |

### 8.2 Para passar de uma coorte para a próxima

| Critério | Valor | Origem do número |
| --- | --- | --- |
| Registros da coorte importados | 100% com `criado` ou `reaproveitado` | Regra da skill |
| Diferença de data de próxima cobrança | 0 registros | Regra da skill |
| Diferença de valor recorrente | R$ 0,00 na soma da coorte | Regra da skill |
| Clientes cobrados pelas duas plataformas no mesmo ciclo | 0 | Regra da skill |
| Renovações da coorte que já venceram | Pelo menos 80% das datas de renovação da coorte já passaram | `Sugestão inicial, ajuste com o usuário` |
| Renovações pagas até 7 dias depois do vencimento | Pelo menos 90% da taxa que a mesma coorte teve na origem no ciclo anterior | `Sugestão inicial, ajuste com o usuário` |
| Assinaturas de cartão com cartão cadastrado na data da renovação | Pelo menos 60% | `Sugestão inicial, ajuste com o usuário` |
| Chamados de suporte sobre cobrança | No máximo 5 a cada 100 clientes migrados | `Sugestão inicial, ajuste com o usuário` |
| Entregas de webhook com falha sem resolver | 0 | `Sugestão inicial, ajuste com o usuário` |

Exemplo de conta para a taxa de renovação: a coorte 1 tem 200 assinaturas. Na origem, no ciclo anterior, 188 foram pagas em até 7 dias: 94%. O piso na Chargefy é 90% de 94%, igual a 84,6%. Com 200 assinaturas, isso pede pelo menos 170 pagas em até 7 dias.

A coorte piloto usa os mesmos critérios, com uma exceção: todas as renovações do piloto precisam ter vencido antes da coorte 1.

## 9. Critérios de parada e de reversão

| Sinal | Limite | Ação |
| --- | --- | --- |
| Cliente cobrado pelas duas plataformas no mesmo ciclo | 1 caso | Pare as coortes. Devolva a cobrança duplicada no mesmo dia. Ache a causa antes de seguir |
| Erros na importação da coorte | Mais de 2% dos registros. `Sugestão inicial, ajuste com o usuário` | Pare o lote. Não suspenda nada na origem. Corrija e retome pelo de-para |
| Data de próxima cobrança diferente | 1 registro | Não suspenda na origem. Corrija antes da data de cobrança |
| Endpoint de webhook falhando | Mais de 1 hora sem resposta `2xx`. `Sugestão inicial, ajuste com o usuário` | Pare a coorte seguinte. A Chargefy reenvia por cerca de 3 dias e desliga o endpoint depois de 68 horas de falhas |
| Renovações pagas em até 7 dias | Abaixo de 70% da taxa da origem. `Sugestão inicial, ajuste com o usuário` | Pause as coortes. Revise e-mail, régua de cobrança e recoleta |
| Cliente suspenso na origem e sem assinatura na Chargefy | 1 caso | Reative na origem ou importe no mesmo dia |
| Clientes sem acesso por erro de dono | 1 caso | Corrija o campo de dono e revise o handler antes de seguir |

Os números da Chargefy nesta tabela vêm de CF-WH: 9 tentativas de entrega em produção ao longo de cerca de 3 dias e desligamento do endpoint depois de 68 horas de falhas.

## 10. Como reverter uma coorte

A reversão completa só existe antes da primeira renovação na Chargefy.

Antes da primeira renovação:

1. Peça confirmação explícita do usuário para reverter a coorte.
2. Volte o dono no banco do cliente para `pagseguro`. Faça isso primeiro: o cancelamento na Chargefy dispara `subscription.canceled`, e o handler novo não pode tirar o acesso.
3. Reative na origem cada assinatura suspensa, com a chamada da seção 7. Em `409` com `card_no_longer_in_customer_wallet`, o cliente precisa atualizar o cartão na origem.
4. Cancele na Chargefy cada assinatura da coorte: `DELETE /v1/subscriptions/{id}`, com `void_open_invoices` verdadeiro quando a fatura do ciclo já tiver sido emitida. Com a antecedência padrão, a fatura sai 3 dias antes da renovação.
5. Grave `revertido` no de-para, com a data e o motivo na coluna `observacao`.
6. Avise os clientes que receberam o e-mail de recoleta.

Para importar de novo uma assinatura revertida, use a chave de idempotência com o sufixo `-r2`. Com a chave original, dentro de 24 horas, a Chargefy devolve a resposta guardada da assinatura já cancelada e não cria outra.

Depois da primeira renovação:

- Não há reversão da coorte. O ciclo foi cobrado pela Chargefy e a assinatura segue lá.
- Pause as próximas coortes e corrija para a frente.
- Um cliente que precise voltar é tratado um a um, com o usuário.

## 11. Operação em paralelo

- Os dois handlers ficam ligados da etapa B até o fim da etapa E.
- Cada evento é gravado com a plataforma de origem. A regra de negócio fica em uma função comum, chamada pelos dois handlers.
- Devolução de venda feita na origem é pedida na origem. Venda feita na Chargefy é devolvida na Chargefy. O de-para não liga pagamentos antigos a objetos da Chargefy, porque o histórico não é importado.
- Disputa de venda antiga chega pela origem. Mantenha quem responde disputas com acesso ao painel da origem.
- Conciliação: durante o paralelo, o financeiro soma os dois extratos. Separe os relatórios por plataforma e por mês.
- Janela de eventos tardios. `Sugestão inicial, ajuste com o usuário`: 120 dias depois da última venda na origem.
- Credenciais da origem ficam ativas até o fim da etapa E. Elas saem do código só na etapa F.

## 12. Taxas e recebimento

- O prazo de recebimento e as taxas mudam em relação à origem.
- A condição que vale é a contratada pela conta. Ela aparece no Dashboard, em Configurações → Pagamentos → Taxas e juros.
- A página pública é `https://docs.chargefy.io/business-model/fees`.
- O usuário confirma a condição com o time da Chargefy em `https://chargefy.io/conversar` antes da virada, porque ela afeta o fluxo de caixa no mês da migração.
- A antecipação de recebíveis existe na Chargefy e é opcional. Esta skill não informa valor nem percentual.
- Na origem, o saldo das vendas já feitas é liberado na data do plano de recebimento da conta, e a antecipação também existe. Esse saldo continua chegando pela origem depois da virada.
- No mês da migração, o caixa vem de duas plataformas, cada uma com a própria condição. Peça ao financeiro uma projeção por coorte antes da coorte 1.

A skill não compara taxa nem prazo entre as duas plataformas. Esses números saem do contrato de cada conta.

## 13. Encerramento na origem

Só comece depois da janela de eventos tardios. Cada item pede confirmação do usuário.

| Item | Como conferir |
| --- | --- |
| Nenhuma assinatura viva na origem | Listagem na origem por status `ACTIVE`, `TRIAL`, `OVERDUE` e `SUSPENDED` vazia, ou só com os casos que o usuário decidiu manter |
| Nenhum boleto ou Pix em aberto | Relatório da origem sem cobrança aguardando pagamento |
| Disputas encerradas | Painel da origem sem disputa aberta |
| Saldo liberado e sacado | Extrato da origem sem saldo a liberar |
| Histórico guardado | Relatórios financeiros e fiscais da origem exportados e guardados pelo financeiro, fora do repositório |
| Handler da origem desligado | Rota removida e URL de notificação apagada no painel da origem |
| Biblioteca e código removidos | Busca por `pagseguro` e `pagbank` no repositório sem ocorrência em código de produção |
| Variáveis de ambiente removidas | Nenhum `PAGSEGURO_` ou `PAGBANK_` no gerenciador de segredos |
| Credenciais revogadas | Token revogado no painel da origem |
| Arquivos de exportação apagados | A pasta `migracao/export/` não existe mais. O de-para fica guardado fora do Git enquanto houver consulta por ID antigo |
| Colunas antigas | IDs da origem mantidos em coluna de leitura, para atender suporte e auditoria |

## 14. Exemplo de calendário

Base fictícia: 6.500 assinaturas mensais ativas e 300 anuais. Todas as durações são `Sugestão inicial, ajuste com o usuário`.

| Semana | Data de início | Etapa | O que acontece |
| --- | --- | --- | --- |
| 1 e 2 | 2026-12-14 | A | Inventário, mapeamento, ensaio de importação em sandbox |
| 3 | 2026-12-28 | B | 5% das vendas novas na Chargefy |
| 4 | 2027-01-04 | B | 25%, depois 100% das vendas novas |
| 5 | 2027-01-11 | C | Piloto com 15 assinaturas |
| 6 a 8 | 2027-01-18 | C | Renovações do piloto. Reativação testada com 1 assinatura |
| 9 | 2027-02-08 | D | Coorte 1, com 200 assinaturas |
| 12 | 2027-03-01 | D | Coorte 2, com 1.300 assinaturas |
| 14 a 17 | 2027-03-15 | D | Coortes 3 a 6, com até 1.500 cada |
| 18 | 2027-04-12 | D | Especiais e anuais, revisadas uma a uma |
| 19 em diante | 2027-04-19 | E | Paralelo final, por 120 dias depois da última venda na origem |

Conta do tempo de máquina da maior coorte: 1.500 clientes e 1.500 assinaturas são 3.000 escritas. Com 120 escritas por minuto, 25 minutos. O prazo do calendário vem das renovações, não da importação.

## 15. Pendências deste arquivo

- P-23. `A confirmar` com o suporte do PagBank: depois de suspender ou cancelar uma assinatura pela API, qual é o status final, a fatura em aberto continua cobrável e uma assinatura suspensa gera fatura nova? As páginas lidas não dizem. Até a resposta, o piloto testa com 1 assinatura.
- P-17. `A confirmar` com o dono da conta e o time da Chargefy: qual é a condição de taxas e de recebimento contratada pela conta? A skill não escreve número. A resposta entra no plano de migração do cliente.
- P-01. `A confirmar` com o suporte do PagBank: o host de produção da API de Pagamento Recorrente, usado nas chamadas da seção 7.
- P-31. `A confirmar` com o suporte do PagBank: o corpo exato de `PUT /pre-approvals/{pre-approval}/status` para suspender. A página lida mostra o campo `status` com o exemplo `ACTIVE`.
