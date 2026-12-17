# Plano de virada

**Para que serve:** definir em que ordem as assinaturas saem da Vindi, quando cada coorte avança, quando volta e como voltar, com critérios em número.

**Quando ler:** na fase 3, para montar as coortes e os critérios, e na fase 7, antes e depois de cada coorte.

**Resumo:**

- Regra central: em cada data de cobrança, cada assinatura está ativa em uma plataforma só. Cobrança dupla e cobrança nenhuma são os dois erros a evitar.
- A ordem dentro de uma coorte é fixa: importar, verificar, marcar `virado` no de-para, cancelar na Vindi, conferir.
- As coortes são formadas por campos da exportação, não por escolha manual. As mais simples vão primeiro.
- Voltar é simples antes da primeira cobrança na Chargefy: a Vindi reativa a assinatura dentro do período como se o cancelamento não tivesse existido. Depois da primeira cobrança, voltar é uma migração no sentido contrário.
- Números que não vêm de documentação estão marcados com `Sugestão inicial, ajuste com o usuário`.
- Antes da primeira coorte, o usuário confirma a condição de taxas e de recebimento da conta dele.

## Sumário

1. Fontes citadas
2. A regra de um dono por assinatura
3. Antes da primeira coorte
4. Vendas novas primeiro
5. Como formar as coortes
6. Calendário de uma coorte
7. Passo a passo de uma coorte
8. Critérios de avanço
9. Critérios de volta
10. Como voltar
11. Casos fora das coortes comuns
12. Desligamento da Vindi
13. Pendências deste arquivo

## 1. Fontes citadas

Lidas em 2026-12-14.

| Rótulo | Endereço |
| --- | --- |
| Contrato Chargefy | `https://docs.chargefy.io/openapi.json` |
| Importação | `https://docs.chargefy.io/payments/import-subscriptions` |
| Checklist de produção | `https://docs.chargefy.io/go-live-checklist` |
| Entrega de webhooks | `https://docs.chargefy.io/integrate/webhooks/delivery` |
| Recuperação de receita | `https://docs.chargefy.io/payments/revenue-recovery` |
| Assinaturas com Pix | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| Taxas | `https://docs.chargefy.io/business-model/fees` |
| Especificação Vindi | `https://vindi.github.io/api-docs/dist/` |
| Vindi: cancelar e reativar | `https://atendimento.vindi.com.br/hc/pt-br/articles/360041706992` |
| Vindi: limite de requisições | `https://atendimento.vindi.com.br/hc/pt-br/articles/204075034` |

## 2. A regra de um dono por assinatura

| Estado no de-para | Quem cobra | Quem recebe mudança (troca de plano, cancelamento) | Handler que decide acesso |
| --- | --- | --- | --- |
| sem linha, ou `pendente` | Vindi | Vindi | Handler da Vindi |
| `importado` | Vindi, até o cancelamento lá | Vindi, e a mudança precisa ser copiada para a Chargefy | Handler da Vindi |
| `virado` | Chargefy | Chargefy | Handler da Chargefy |
| `revertido` | Vindi | Vindi | Handler da Vindi |

O estado `importado` é o único em que a assinatura existe nas duas plataformas. Mantenha esse estado curto: importe e vire no mesmo dia. Cada dia a mais é um dia em que um cancelamento ou uma troca de plano feita na Vindi precisa ser repetida na Chargefy.

Linha do tempo de uma assinatura mensal de R$ 149,90, com cobrança no dia 20:

| Data (Brasília) | O que acontece | Plataforma |
| --- | --- | --- |
| 20/12/2026 | A Vindi cobra o ciclo de 20/12 a 20/01. Fatura `paid` | Vindi |
| 21/12/2026 | Leitura atualizada da assinatura `553117`, importação com `backdate_start_date` igual a `2026-12-20T03:00:00Z` e `billing_cycle_anchor` igual a `2027-01-20T03:00:00Z`. Nada é cobrado | Chargefy |
| 21/12/2026 | Verificação, linha `virado` no de-para, cancelamento na Vindi com `cancel_bills` falso | Vindi |
| 21/12/2026 | Mensagem de recadastro do cartão | Sistema do usuário |
| 17/01/2027 | Sem cartão cadastrado, a fatura da renovação é emitida, 3 dias antes | Chargefy |
| 20/01/2027 | Primeira cobrança na Chargefy: no cartão, ou vencimento da fatura | Chargefy |
| 23/01/2027 | Medição da coorte e decisão de avançar | Sistema do usuário |

## 3. Antes da primeira coorte

Todos os itens precisam de "sim". Um "não" adia a coorte.

- [ ] A organização está ativa para receber em produção. Organização comum: confira no Dashboard. Plataforma: `GET /v1/organizations/{id}` com a chave de plataforma devolve `activation_status` igual a `active`. Sem isso, a cobrança real é recusada com `409 organization_not_activated`.
- [ ] Confirmei a condição de taxas e de recebimento da minha conta antes da primeira coorte. O prazo de recebimento e as taxas mudam em relação à Vindi. A condição que vale é a contratada pela conta, visível no Dashboard em Configurações → Pagamentos → Taxas e juros. A página pública é `https://docs.chargefy.io/business-model/fees`. Confirme com o time em `https://chargefy.io/conversar`, porque isso afeta o fluxo de caixa no mês da migração.
- [ ] Produtos e preços foram criados em produção. IDs do modo de teste não valem em produção.
- [ ] O endpoint de webhook de produção está cadastrado, com segredo próprio, e respondeu 2xx a um evento real.
- [ ] O handler da Vindi consulta o de-para e ignora cliente `virado`.
- [ ] O job diário de reconciliação rodou sem divergência nos últimos 3 dias. Sugestão inicial, ajuste com o usuário.
- [ ] A carga completa rodou em modo de teste com a mesma exportação, e o relatório de verificação fechou sem divergência.
- [ ] O caminho dos cartões está decidido e as mensagens estão aprovadas.
- [ ] As notificações que a Vindi envia ao cliente no cancelamento foram conferidas no painel e desligadas, se existirem. Sem isso, o cliente recebe aviso de cancelamento de uma assinatura que continua (pendência P-19).
- [ ] A antecedência da fatura de renovação foi conferida em **Configurações → Assinaturas e faturas → Assinaturas**. O padrão é 3 dias.
- [ ] A regra de recuperação de receita foi conferida. O padrão é de até 8 novas tentativas em 2 semanas, com a ação final escolhida pela organização.
- [ ] Quem aprova a virada e quem fica de plantão no dia da primeira cobrança estão no plano, com nome e contato.
- [ ] A emissão de nota fiscal depois da virada tem dono. A Chargefy não emite nota fiscal.

## 4. Vendas novas primeiro

Passe os clientes novos para a Chargefy antes de mover a base. Assim a integração roda com dinheiro real em volume baixo.

| Passo | Ação | Pronto quando |
| --- | --- | --- |
| 1 | Ligar a escolha de plataforma para clientes novos em uma fração do tráfego. Sugestão inicial, ajuste com o usuário: 10% | Pagamento real aprovado em cada método usado: cartão, Pix e boleto |
| 2 | Subir para 100% dos clientes novos | 20 pagamentos reais aprovados sem divergência entre o evento recebido e o registro local. Sugestão inicial, ajuste com o usuário |
| 3 | Parar de criar assinatura nova na Vindi | A contagem de assinaturas criadas na Vindi no dia é 0: `GET https://app.vindi.com.br/api/v1/subscriptions` com `query` igual a `created_at>=2026-12-14` |

A chave de retorno é a mesma escolha de plataforma: voltar os clientes novos para a Vindi é mudar a configuração, sem carga.

## 5. Como formar as coortes

Use só campos da exportação. Uma assinatura entra na primeira coorte cujo critério ela atende, de cima para baixo.

| Coorte | Critério objetivo (campos da Vindi) | Por que nesta ordem | Tamanho |
| --- | --- | --- | --- |
| 0. Interna | `customer.email` no domínio da própria empresa | Erro aqui não atinge cliente | Todas as que existirem |
| 1. Fatura simples | `payment_method.code` igual a `bank_slip` ou a um código de Pix, `interval` igual a `months`, `interval_count` igual a `1`, um item, sem desconto, `installments` igual a `1`, `overdue_since` nulo, `billing_trigger_type` igual a `beginning_of_period` | Não depende de cartão | Sugestão inicial, ajuste com o usuário: até 50 assinaturas ou 2% da base, o que for menor |
| 2. Cartão simples | Igual à coorte 1, com `payment_method.code` igual a `credit_card` | Exercita o recadastro e a cobrança automática | Sugestão inicial, ajuste com o usuário: 10% da base |
| 3. Cartão simples, restante | Igual à coorte 2 | Volume | Uma coorte por janela de `next_billing_at`. Sugestão inicial, ajuste com o usuário: janelas de 5 dias |
| 4. Períodos longos | `interval_count` maior que `1`, ou `interval` igual a `months` com `interval_count` igual a `12`, com `installments` igual a `1` | Renovação distante: dá tempo para o recadastro | Todas |
| 5. Parceladas | `installments` maior que `1` | Precisam do cartão antes da carga | Todas, uma a uma conforme o cartão chega |
| 6. Com desconto ou vários itens | `discounts` não vazio, ou mais de um item em `product_items` | O valor do ciclo precisa de conferência item a item | Todas |
| 7. Com ciclos contados | `billing_cycles` preenchido | Precisa de agendamento na Chargefy (pendência P-12) | Todas |
| 8. Com split | `subscription_affiliates` não vazio | Cada recebedor precisa de parceria ativa | Todas |
| 9. Decisão manual | `overdue_since` preenchido, `status` igual a `future`, `billing_trigger_type` igual a `end_of_period`, item com `schema_type` igual a `step_usage`, `volume_usage` ou `tier_usage`, uso lançado nos períodos | Sem equivalente direto: cada caso pede decisão do usuário | Uma a uma |

Dentro das coortes 1 a 3, a janela é definida por `next_billing_at`. Exemplo: a coorte "2027-01-20 a 2027-01-24" reúne as assinaturas com `next_billing_at` nesses cinco dias. Ela é importada e virada logo depois da cobrança anterior na Vindi, entre 21/12/2026 e 26/12/2026.

Uma assinatura só entra na coorte se, no dia da virada:

1. `status` é `active` e `overdue_since` é nulo.
2. Não há fatura `pending`, `review` nem `scheduled` da assinatura: `GET https://app.vindi.com.br/api/v1/bills` com `query` igual a `subscription_id=553117 status=pending` devolve `Total` igual a `0`. Repita para os outros dois status.
3. `next_billing_at` está a mais de 5 dias. Sugestão inicial, ajuste com o usuário: a fatura de renovação sem cartão sai 3 dias antes, e os 2 dias restantes são margem.

Quem não atende fica para a janela seguinte ou vai para a coorte 9.

## 6. Calendário de uma coorte

D é a data da primeira cobrança na Chargefy (`billing_cycle_anchor`).

| Quando | O quê | Origem do número |
| --- | --- | --- |
| Logo depois da última cobrança na Vindi | Importar e virar no mesmo dia | Sugestão inicial, ajuste com o usuário |
| No mesmo dia | Primeira mensagem de recadastro | Sugestão inicial, ajuste com o usuário |
| D menos 15 dias | Lembrete de recadastro | Sugestão inicial, ajuste com o usuário |
| D menos 5 dias | Último dia para importar e virar uma assinatura desta coorte | Sugestão inicial, ajuste com o usuário |
| D menos 3 dias | A Chargefy emite a fatura das assinaturas sem cartão | Padrão documentado, configurável de 0 a 30 |
| D | Primeira cobrança na Chargefy | Data da assinatura |
| D mais 1 dia | Primeira medição: aprovação na primeira tentativa | Sugestão inicial, ajuste com o usuário |
| D mais 14 dias | Medição final: a régua padrão de recuperação terminou | Padrão documentado: até 8 tentativas em 2 semanas |

A coorte seguinte abre depois da primeira medição, se os critérios da seção 8 passarem. Não espere a medição final para abrir coortes de janelas seguintes do mesmo tipo.

## 7. Passo a passo de uma coorte

Cada passo que escreve em produção pede confirmação do usuário.

1. **Congelar a lista.** Gere a lista de IDs da coorte a partir da exportação e grave no plano. A lista não muda depois.
2. **Atualizar.** Para cada assinatura, leia de novo: `GET https://app.vindi.com.br/api/v1/subscriptions/553117`. Se `status`, `next_billing_at`, o plano ou os itens mudaram desde a exportação, monte o corpo de novo.
3. **Importar.** `POST /v1/subscriptions` com `backdate_start_date`, `billing_cycle_anchor`, `proration_behavior` igual a `none`, a chave `mig-vindi-subscription-553117` e os quatro campos de rastreio em `metadata`. O de-para recebe `importado`.
4. **Verificar.** Para cada linha, `GET /v1/subscriptions/{id}`: `status` igual a `active`, `current_period_end` igual a `next_billing_at` convertido para UTC, soma de `items.data[].unit_amount` vezes `quantity` igual ao valor do ciclo em centavos, `latest_invoice` nulo.
5. **Parar em caso de divergência.** Uma divergência de data ou de valor impede o passo 6 para aquela assinatura. Mais de 1% da coorte com divergência impede o passo 6 para todas. Sugestão inicial, ajuste com o usuário.
6. **Marcar.** Grave `virado` na linha do de-para antes de cancelar. O handler da Vindi passa a ignorar o cliente.
7. **Cancelar na Vindi.** `DELETE https://app.vindi.com.br/api/v1/subscriptions/553117?cancel_bills=false&comments=migracao-chargefy-2026-12-14-coorte-1`. Com `cancel_bills` falso, uma fatura pendente que tenha escapado do filtro continua cobrável na Vindi. O padrão do parâmetro é verdadeiro.
8. **Conferir na Vindi.** `GET https://app.vindi.com.br/api/v1/subscriptions/553117` devolve `status` igual a `canceled`.
9. **Conferir o par.** Para cada linha `virado`: `canceled` na Vindi e `active` na Chargefy. Qualquer outra combinação é incidente e para a coorte.
10. **Avisar.** Envie as mensagens aprovadas.
11. **Registrar.** Preencha o relatório de verificação da coorte.

Conta de tempo do cancelamento. A Vindi aceita 120 requisições por minuto. A 100 por minuto (sugestão inicial, ajuste com o usuário), 1.400 cancelamentos levam 1.400 dividido por 100, igual a 14 minutos. A conferência do passo 8 leva outros 14 minutos.

O cancelamento na Vindi dispara o evento `subscription_canceled`. O passo 6 vem antes do 7 por isso: sem a marca, o handler antigo corta o acesso do cliente.

## 8. Critérios de avanço

A coorte seguinte só abre com todos os critérios atendidos.

| Critério | Como medir | Limite | Origem do limite |
| --- | --- | --- | --- |
| Importação completa | Linhas `virado` divididas pelas assinaturas da lista congelada | 100%, ou cada exceção justificada no relatório | Regra da migração |
| Par correto | Linhas `virado` com `canceled` na Vindi e `active` na Chargefy | 100% | Regra da migração |
| Cobrança dupla | Clientes com fatura `paid` na Vindi e `invoice` `paid` na Chargefy para o mesmo período | 0 | Regra da migração |
| Assinatura sem dono | Assinaturas `canceled` na Vindi por causa da virada sem `sub_*` ativo no de-para | 0 | Regra da migração |
| Data da primeira cobrança | Faturas da coorte criadas na Chargefy com data diferente de `next_billing_at` | 0 | Regra da migração |
| Valor da primeira cobrança | Faturas da coorte com `amount_total` diferente do valor do ciclo na Vindi | 0 | Regra da migração |
| Aprovação no cartão | Faturas `paid` em D mais 1 dia, divididas pelas faturas cobradas no cartão | Não mais que 5 pontos percentuais abaixo da taxa da mesma coorte na Vindi nos 3 ciclos anteriores | Sugestão inicial, ajuste com o usuário |
| Recadastro | Assinaturas com `default_payment_method`, divididas pelas que tinham cartão na Vindi, em D menos 5 dias | 60% ou mais | Sugestão inicial, ajuste com o usuário |
| Entrega de webhook | `GET /v1/events?delivery_success=false&created_at[gte]=<início da coorte>` | Nenhum evento sem entrega há mais de 24 horas | Sugestão inicial, ajuste com o usuário |
| Reconciliação | Divergências do job diário | 0 em 3 dias seguidos | Sugestão inicial, ajuste com o usuário |
| Atendimento | Chamados sobre cobrança, divididos pelo tamanho da coorte | 2% ou menos | Sugestão inicial, ajuste com o usuário |

A taxa de base da Vindi sai da exportação de `bills`: faturas `paid` divididas pelas faturas emitidas, por ciclo, para as assinaturas da coorte.

Exemplo: coorte de 200 assinaturas com cartão. Na Vindi, média de 184 pagas em 200 nos 3 ciclos anteriores, igual a 92%. O limite é 87%. Em D mais 1 dia, 124 assinaturas tinham cartão recadastrado e 118 foram aprovadas: 118 dividido por 124, igual a 95%. O critério passa. As outras 76 receberam fatura e contam no critério de recadastro: 124 dividido por 200, igual a 62%.

## 9. Critérios de volta

| Gatilho | Limite | Ação imediata |
| --- | --- | --- |
| Cobrança dupla confirmada | 1 caso | Parar todas as coortes abertas. Reembolsar a cobrança indevida na plataforma que cobrou depois. Achar a causa antes de retomar |
| Assinatura sem dono | 1 caso | Parar. Recriar a cobrança na plataforma certa antes da data |
| Valor ou data errados depois da importação | Mais de 1% da coorte. Sugestão inicial, ajuste com o usuário | Voltar a coorte inteira (seção 10.1) |
| Aprovação no cartão | Mais de 10 pontos percentuais abaixo da base. Sugestão inicial, ajuste com o usuário | Não abrir a próxima coorte. Analisar os códigos de recusa com o time da Chargefy |
| Endpoint de webhook marcado como falhando | O Dashboard marca o endpoint como falhando depois de 6 horas de falhas, e desliga depois de 68 horas | Não abrir a próxima coorte. Corrigir e recuperar os eventos com `GET /v1/events?delivery_success=false` |
| Erro `5xx` ou `409 organization_disabled` na API | Qualquer ocorrência durante a virada | Parar a carga. Falar com o time da Chargefy |

Quem decide a volta é a pessoa nomeada no plano. A skill mostra os números e não decide sozinha.

## 10. Como voltar

### 10.1 Antes da primeira cobrança na Chargefy

Vale enquanto o período pago na Vindi não terminou.

1. Grave `revertido` na linha do de-para. A partir daí o handler da Chargefy ignora o cancelamento da assinatura importada e o handler da Vindi volta a decidir o acesso.
2. Reative na Vindi: `POST https://app.vindi.com.br/api/v1/subscriptions/553117/reactivate`. Dentro do período, a assinatura continua como se o cancelamento não tivesse existido. Com a data de cobrança no futuro, a Vindi fatura sozinha na data programada.
3. Confira na Vindi: `status` igual a `active` e `next_billing_at` igual ao valor de antes do cancelamento.
4. Cancele a assinatura importada: `DELETE /v1/subscriptions/sub_ai6C2jrVwuXADkpJ` com `void_open_invoices` verdadeiro e a chave `mig-vindi-undo-subscription-553117`. A fatura de renovação já emitida é anulada.
5. Confira na Chargefy: `status` igual a `canceled`.
6. Avise o cliente que recebeu a mensagem de recadastro. O cartão cadastrado na Chargefy fica sem uso.

A ordem evita assinatura sem dono: se o passo 4 falhar, a assinatura fica nas duas plataformas antes da data de cobrança, e basta repetir o passo 4. A reativação dispara `subscription_reactivated` na Vindi, e o passo 4 dispara `subscription.canceled` na Chargefy.

### 10.2 Depois da primeira cobrança na Chargefy

O cliente já pagou um ciclo na Chargefy. Reativar na Vindi depois do fim do período inicia um período novo na data da reativação, e a Vindi pode gerar cobrança na hora. Isso cobraria o mesmo ciclo duas vezes.

1. Na Chargefy, agende o fim: `POST /v1/subscriptions/{id}` com `cancel_at_period_end` verdadeiro. O cliente usa o ciclo que pagou.
2. Na Vindi, crie uma assinatura nova com `POST https://app.vindi.com.br/api/v1/subscriptions`, com `start_at` igual ao `current_period_end` da Chargefy, convertido para o fuso da conta. Ela nasce com `status` igual a `future`.
3. Grave no de-para uma linha nova para a assinatura criada e `revertido` na antiga.
4. O cartão volta a ser problema no sentido contrário: o perfil de pagamento antigo da Vindi continua lá se não foi removido. Confira `payment_profile` na assinatura nova.

Reembolso de ciclo pago na Chargefy é feito na Chargefy, com `POST /v1/refunds`.

### 10.3 Voltar as vendas novas

Mude a escolha de plataforma dos clientes novos para a Vindi. As assinaturas já criadas na Chargefy continuam lá.

## 11. Casos fora das coortes comuns

| Caso | Como identificar | Tratamento |
| --- | --- | --- |
| Inadimplente | `overdue_since` preenchido | Opção 1: esperar o pagamento ou o cancelamento na Vindi. Opção 2: importar como ativa e cobrar o atraso com fatura avulsa (`POST /v1/invoices`). A importação não cria `past_due` (pendência P-06) |
| Fatura pendente no dia da virada | `bills` com `status` igual a `pending` | Deixar a Vindi cobrar: cancele a assinatura com `cancel_bills` falso. Ou cancelar a fatura lá e recriar na Chargefy. Nunca as duas coisas |
| Assinatura futura | `status` igual a `future` | Criar agendamento com `POST /v1/subscription-schedules` e `start_date` no futuro, depois de validar em modo de teste (pendência P-12) |
| Pós-paga | `billing_trigger_type` igual a `end_of_period` | A Chargefy cobra o período que começa. Decidir com o usuário quem cobra o período em curso (pendência P-07) |
| Teste simulado | A Vindi não tem período de teste no modelo. O cliente simula com `start_at` no futuro ou com desconto de 100% nos primeiros ciclos | Importar com `trial_end` no futuro, sem enviar `collection_method`. Sem cartão, a assinatura passa para `past_due` no fim do teste, até a fatura ser paga. Fora da importação, `send_invoice` com trial devolve `400` |
| Parcelada | `installments` maior que `1` | Cartão cadastrado antes da carga. Sem cartão, importar sem parcelas, com aceite do usuário |
| Ciclos contados | `billing_cycles` preenchido | Calcular os ciclos que faltam e criar agendamento, ou gravar a data de fim e cancelar com `cancel_at` |
| Uso medido ou preço por faixa | Item com `pricing_schema.schema_type` igual a `step_usage`, `volume_usage` ou `tier_usage`, ou uso lançado nos períodos | Uso sem faixa: item medido na Chargefy e envio com `POST /v1/subscription-item-usage-records`. Preço por faixa não tem equivalente e pede decisão do usuário |
| Pix Automático | `pix_automatic_consent_url` preenchido | Sem equivalente. Vira `send_invoice`, com fatura paga por Pix a cada ciclo |
| Cliente com várias assinaturas | Mais de uma linha com o mesmo `customer.id` | Virar todas na mesma coorte: a regra de dono é por cliente |
| Cancelamento durante a janela | `subscription_canceled` recebido para linha `importado` | Cancelar também na Chargefy antes da âncora |

## 12. Desligamento da Vindi

| Condição | Como conferir |
| --- | --- |
| Nenhuma assinatura ativa ou futura | `GET https://app.vindi.com.br/api/v1/subscriptions` com `query` igual a `status=active`, e depois `status=future`: `Total` igual a `0` |
| Nenhuma fatura pendente | `GET https://app.vindi.com.br/api/v1/bills` com `query` igual a `status=pending`: `Total` igual a `0`, ou lista aceita pelo usuário |
| Janela de reembolso e de disputa encerrada | Decisão do usuário, com a data no plano. Pagamento feito pela Vindi é estornado e contestado na Vindi |
| Notas fiscais emitidas | Conferência do usuário no emissor |
| Histórico guardado | A Chargefy não importa pagamentos antigos. O usuário decide onde o histórico fica depois do fim da conta |

Depois das cinco condições:

1. Remova o endereço de webhook no painel da Vindi.
2. Revogue a chave de API da Vindi usada na migração e a chave dedicada da Chargefy.
3. Remova do código o SDK, as variáveis e o handler da Vindi. Rode o inventário de novo: total 0.
4. Apague `migracao/exportacao/` e `migracao/amostras/`. Registre a data no plano.
5. Guarde `migracao/de-para-ids.csv` fora do Git enquanto houver consulta por ID antigo. Ele tem identificadores, sem dado de cartão.

Não arquive clientes na Vindi para "limpar" a conta: `DELETE https://app.vindi.com.br/api/v1/customers/{id}` cancela as assinaturas e as faturas pendentes do cliente.

## 13. Pendências deste arquivo

- P-05: qual fonte vale para taxas e prazo de recebimento da conta. Responde: time da Chargefy.
- P-06: importar assinatura inadimplente já em `past_due`. Responde: time da Chargefy.
- P-07: assinatura pós-paga de valor fixo. Responde: time da Chargefy.
- P-12: agendamento sobre assinatura importada e início futuro por agendamento. Responde: time da Chargefy.
- P-19: a Vindi envia mensagem ao cliente no cancelamento da assinatura? Responde: suporte da Vindi.
- P-21: a importação emite `subscription.created`? Responde: time da Chargefy.
