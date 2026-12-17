# Plano de virada

**Para que serve:** definir em que ordem a operação sai da Iugu, como montar as coortes, que números liberam a coorte seguinte e que números mandam parar e voltar.

**Quando ler:** na fase 3 (plano), para preencher o plano de migração com o usuário, e na fase 7 (virada por coortes), no dia de cada coorte.

**Resumo:**

- A virada tem três frentes que andam separadas: vendas novas, assinaturas existentes e notificações.
- Cada coorte é definida por campos da exportação, não por escolha manual. Dois agentes com o mesmo arquivo montam a mesma coorte.
- A coorte seguinte só começa com os critérios de avanço cumpridos e registrados no relatório de verificação.
- Uma única cobrança em dobro para a coorte e abre investigação. Não há tolerância para esse número.
- A conta da Iugu segue aberta depois da última coorte, para faturas em aberto, reembolsos e contestações das vendas antigas.
- Taxas e prazo de recebimento mudam em relação à Iugu. O usuário confirma a condição da conta dele antes da primeira coorte.

## Sumário

1. As três frentes
2. Antes da primeira coorte
3. Como montar as coortes
4. Critérios de avanço
5. Critérios de parada
6. Como voltar atrás
7. Roteiro do dia de uma coorte
8. Período em paralelo
9. Encerramento na Iugu
10. Pendências deste arquivo

## 1. As três frentes

| Frente | O que muda | Como vira | Como volta |
| --- | --- | --- | --- |
| Vendas novas | Checkout, cobrança avulsa e assinaturas criadas a partir de agora | Uma chave de configuração no sistema do cliente escolhe o provedor por percentual ou por produto | Volta a chave. As vendas já feitas na Chargefy continuam lá. |
| Assinaturas existentes | A base que hoje renova na Iugu | Importação por coorte e suspensão na Iugu no mesmo lote | Só antes da primeira cobrança na Chargefy. Seção 6. |
| Notificações | Gatilhos da Iugu e webhooks da Chargefy | Os dois receptores ficam ativos e chamam a mesma regra de negócio | Não volta: o receptor da Iugu só sai no encerramento |

A ordem recomendada é: notificações, vendas novas, assinaturas. O receptor da Chargefy precisa existir antes da primeira venda. As vendas novas testam o caminho de pagamento com clientes que ainda não têm histórico. As assinaturas vêm por último, porque são a única frente com risco de cobrança em dobro.

## 2. Antes da primeira coorte

Todos os itens precisam de um "sim" registrado no plano. Um "não" adia a coorte.

| Nº | Item | Como conferir |
| --- | --- | --- |
| 1 | A organização pode receber: `activation_status: "active"` | Dashboard da Chargefy. Numa plataforma, `GET /v1/organizations/{id}` de cada organização da coorte, com `charges_enabled: true` e `payouts_enabled: true`. |
| 2 | A conta para saques está cadastrada | Dashboard: Configurações → Pagamentos → Conta para saques |
| 3 | Confirmei a condição de taxas e de recebimento da minha conta antes da primeira coorte | Dashboard: Configurações → Pagamentos → Taxas e juros. Página pública: `https://docs.chargefy.io/business-model/fees`. Confirmação com o time: `https://chargefy.io/conversar`. |
| 4 | O ensaio no sandbox passou inteiro | Relatório de verificação da coorte 0 sem pendência |
| 4a | A suspensão foi testada na Iugu: uma assinatura de teste suspensa não gerou fatura no vencimento | Teste com o token de teste da Iugu, anotado no plano (P-21) |
| 5 | Produtos e preços existem em produção | Linhas `product` e `price` no de-para de produção, com IDs `prod_*` e `price_*` criados por chave `ch_live_...` |
| 6 | O endpoint de webhook de produção existe e valida assinatura | `GET /v1/webhook-endpoints` com a chave de produção. Segredo de produção em `CHARGEFY_WEBHOOK_SECRET`, diferente do de teste. A URL cadastrada é a final: a entrega não segue redirecionamento e conta resposta `3xx` como falha. |
| 7 | O receptor guarda o `id` do evento com unicidade | Teste de entrega duplicada no sandbox |
| 8 | A regra de atraso da organização foi escolhida | Dashboard: Configurações → Assinaturas e faturas → Assinaturas |
| 9 | O e-mail aos clientes foi aprovado pelo usuário | Texto final salvo no plano |
| 10 | Existe cópia da exportação e do banco do cliente | Data e local da cópia no plano |
| 11 | Há uma pessoa responsável e um canal de incidente | Nome e canal no plano |

Os itens 1, 2, 5, 6 e 7 vêm do checklist de entrada em produção da Chargefy: `https://docs.chargefy.io/go-live-checklist`. Leia a página inteira antes da primeira coorte: ela cobre também cenários de teste, novas tentativas e operação.

Sobre o item 3: o prazo de recebimento e as taxas da Chargefy não são os mesmos da Iugu. A condição que vale é a contratada pela conta. Ela muda o caixa do mês da migração, porque as vendas das duas plataformas caem em datas diferentes. A antecipação de recebíveis existe e é opcional. Esta skill não escreve valor de taxa nem prazo: quem informa é o Dashboard e o time da Chargefy.

## 3. Como montar as coortes

Monte cada coorte com um filtro sobre os arquivos da exportação. Grave o filtro no plano, para a coorte poder ser refeita.

| Coorte | Filtro | Tamanho | Motivo da posição |
| --- | --- | --- | --- |
| 0. Ensaio | Amostra da exportação, em ambiente de teste, com chave `ch_test_...` | 50 clientes e as assinaturas deles | Prova o script sem tocar em produção |
| 1. Vendas novas, piloto | Vendas criadas a partir da data D, no produto de menor volume ou em 5% do tráfego | 5% por 3 dias corridos | Testa pagamento real sem risco de cobrança em dobro |
| 2. Vendas novas, total | Todas as vendas novas | 100% | Depois disso a Iugu só recebe renovações |
| 3. Assinaturas sem cartão | `suspended: false`, `active: true`, `in_trial` diferente de `true`, `credits_based: false`, `payable_with` sem `credit_card` e diferente de `all`, `expires_at` de 10 a 40 dias à frente, sem fatura `pending` | 5% da base ativa, com mínimo de 20 e máximo de 200 | Não depende de recadastro de cartão |
| 4. Assinaturas com cartão, primeira leva | Mesmo filtro, com `payable_with` contendo `credit_card` ou igual a `all`, cliente com `default_payment_method_id` preenchido, `expires_at` de 21 a 50 dias à frente | 10% da base ativa | Mede a taxa de recadastro antes de escalar |
| 5 em diante. Restante | Mesmo filtro, por semana de `expires_at`: uma coorte por semana de renovação | O que renova naquela semana | Mantém a distância entre a importação e a primeira cobrança |
| Última. Exceções | `suspended: true`, `in_trial: true`, `credits_based: true`, `two_step: true`, `max_cycles` maior que zero, subitem com `recurrent: false`, fatura `pending` no ciclo | Uma a uma | Cada caso tem decisão do usuário |

Os tamanhos e as janelas de dias são sugestão inicial, ajuste com o usuário.

Regras de montagem:

1. Uma assinatura entra em uma coorte só. O de-para guarda a coorte na coluna `lote`.
2. Todas as assinaturas de um mesmo cliente entram na mesma coorte. O cliente recebe um e-mail só.
3. A coorte é importada no mínimo 7 dias antes do menor `expires_at` dela. Sugestão inicial, ajuste com o usuário. Com a antecedência padrão de 3 dias para emitir a fatura, sobram 4 dias de margem.
4. Assinatura com `expires_at` a menos de 10 dias fica para o ciclo seguinte: renova mais uma vez na Iugu e entra na coorte da semana correspondente do mês que vem.
5. Numa plataforma, a coorte é formada por organizações inteiras. Não divida as assinaturas de uma mesma subconta em duas coortes.

Quanto tempo a coorte leva para importar: some clientes novos e assinaturas da coorte, divida por 120 escritas por minuto. Uma coorte com 200 assinaturas e 190 clientes dá 390 escritas: no mínimo 390 / 120 = 3,3 minutos.

## 4. Critérios de avanço

A coorte seguinte só começa quando todos os números abaixo estão no relatório de verificação.

| Nº | Critério | Meta | Como medir | Origem da meta |
| --- | --- | --- | --- | --- |
| 1 | Linhas do de-para da coorte em `verificado` | 100% | Contagem no arquivo, descontadas as `ignorado` com motivo | Regra desta skill |
| 2 | Cobranças em dobro | 0 | Para cada cliente da coorte: faturas `paid` na Iugu e faturas `paid` na Chargefy no mesmo ciclo | Regra desta skill |
| 3 | Assinaturas da coorte suspensas na Iugu | 100% | `GET https://api.iugu.com/v1/subscriptions/{id}` com `suspended: true` | Regra desta skill |
| 4 | `next_billing_at` igual ao dia de `expires_at` | 100% | Leitura de cada assinatura importada | Página de importação da Chargefy |
| 5 | `latest_invoice` das importadas como ativas | `null` em 100% | Leitura de cada assinatura importada | Página de importação da Chargefy |
| 6 | Eventos sem entrega há mais de 1 hora | 0 | `GET /v1/events?delivery_success=false` | Sugestão inicial, ajuste com o usuário |
| 7 | Primeiras renovações da coorte pagas até 7 dias depois do vencimento | No máximo 5 pontos percentuais abaixo da taxa da mesma coorte na Iugu nos 3 ciclos anteriores | `GET /v1/invoices?subscription=` de cada assinatura, com `status` | Sugestão inicial, ajuste com o usuário |
| 8 | Taxa de recadastro de cartão (só coortes com cartão) | 60% ou mais até 3 dias antes da primeira renovação | Assinaturas em `charge_automatically` dividido pelas que eram cobradas no cartão | Sugestão inicial, ajuste com o usuário |
| 9 | Conversão das vendas novas (só coortes 1 e 2) | No máximo 5 pontos percentuais abaixo da conversão medida na Iugu nos 30 dias anteriores | Pedidos pagos dividido por pedidos criados, no banco do cliente, com a mesma conta nos dois provedores | Sugestão inicial, ajuste com o usuário |
| 10 | Chamados de suporte sobre cobrança | No máximo 2% dos clientes da coorte | Contagem do usuário | Sugestão inicial, ajuste com o usuário |

O critério 7 só fecha depois que a primeira renovação da coorte venceu. Por isso a coorte seguinte começa, no mínimo, 7 dias depois do primeiro vencimento da anterior. Quem quer andar mais rápido aceita avançar só com os critérios de 1 a 6, e registra essa decisão no plano.

## 5. Critérios de parada

Parar significa: não importar mais nada, não desligar nada na Iugu e avisar o responsável.

| Nº | Sinal | Limite | Ação imediata | Origem do limite |
| --- | --- | --- | --- | --- |
| 1 | Cobrança em dobro confirmada | 1 caso | Pare. Reembolse a cobrança duplicada no provedor em que ela foi indevida. Ache a causa antes de seguir. | Regra desta skill |
| 2 | Erros na importação da coorte | Mais de 2% das linhas em `erro` | Pare o lote. Corrija a transformação e retome pelo de-para. | Sugestão inicial, ajuste com o usuário |
| 3 | `401` ou `403` da Chargefy | 1 resposta | Pare o lote inteiro. Não tente a próxima linha. | Página de erros da Chargefy |
| 4 | Endpoint de webhook sem entrega com sucesso | 1 hora | Pare novas coortes. Com 6 horas sem sucesso o endpoint aparece como falhando no Dashboard. Com 68 horas de falhas seguidas, ele é desligado. | Página de entrega de webhooks da Chargefy |
| 5 | Conversão das vendas novas | Mais de 10 pontos percentuais abaixo da linha de base por 24 horas | Volte a chave de vendas novas para a Iugu. | Sugestão inicial, ajuste com o usuário |
| 6 | Renovações da coorte em `past_due` no dia seguinte ao vencimento | Mais de 30% | Não avance. Reenvie a comunicação e reveja a regra de acesso. | Sugestão inicial, ajuste com o usuário |
| 7 | Divergência de contagem ou de valor recorrente depois da importação | Qualquer diferença sem explicação | Pare. Refaça a conferência da coorte. | Regra desta skill |

## 6. Como voltar atrás

### 6.1 Vendas novas

Volte a chave de configuração para a Iugu. As vendas já feitas na Chargefy ficam na Chargefy: reembolso, contestação e renovação delas seguem lá. Não recrie essas vendas na Iugu.

### 6.2 Assinatura importada que ainda não foi cobrada na Chargefy

Faça nesta ordem, uma assinatura por vez:

1. Cancele na Chargefy: `DELETE /v1/subscriptions/{id}`, com `Idempotency-Key`. Confirme `status: "canceled"` na resposta.
2. Reative na Iugu: `POST https://api.iugu.com/v1/subscriptions/{id}/activate`. A página da Iugu avisa que a ativação pode gerar uma fatura para o cliente. Leia a resposta e confira `recent_invoices` antes de seguir para a próxima.
3. Atualize o de-para: status `ignorado`, com `revertida` e a data em `observacao`. Não apague a linha.
4. Se o cliente já recebeu o e-mail de recadastro, avise que nada muda para ele.

Cancelar primeiro na Chargefy e reativar depois na Iugu evita as duas ativas ao mesmo tempo. O intervalo entre os dois passos deixa a assinatura sem dono por alguns segundos, o que não cobra ninguém.

### 6.3 Assinatura que já teve cobrança paga na Chargefy

Não volte. O ciclo pago está na Chargefy, e reativar na Iugu criaria outra cobrança para o mesmo período. Trate o problema dentro da Chargefy. Se o usuário decidir sair mesmo assim, o caminho é uma migração no sentido contrário, com a data do próximo ciclo, e não um rollback.

### 6.4 O que não volta

- Um cliente que cadastrou o cartão na Chargefy não tem esse cartão levado de volta para a Iugu.
- Uma fatura paga ou um reembolso feito na Chargefy fica no histórico da Chargefy.
- Uma organização filha criada não é reaproveitada depois de excluída: o mesmo documento cria outro `org_*`.

## 7. Roteiro do dia de uma coorte

| Passo | Ação | Pronto quando |
| --- | --- | --- |
| 1 | Refaça a passada de diferenças da exportação para os clientes e assinaturas da coorte | O arquivo da coorte tem a data de hoje |
| 2 | Rode o script em simulação com a chave de produção | O total de escritas previsto bate com o tamanho da coorte |
| 3 | Peça a confirmação explícita do usuário para escrever em produção | A confirmação está registrada na conversa e no plano |
| 4 | Importe clientes e depois assinaturas, no ritmo de 100 escritas por minuto | Todas as linhas em `importado` ou `verificado` |
| 5 | Confira a coorte: contagens, valor recorrente, `next_billing_at`, `latest_invoice` | Diferença zero |
| 6 | Peça a confirmação explícita do usuário para suspender na Iugu | A confirmação está registrada |
| 7 | Suspenda na Iugu cada assinatura da coorte: `POST https://api.iugu.com/v1/subscriptions/{id}/suspend` | 100% com `suspended: true` |
| 8 | Liste as faturas `pending` da coorte na Iugu. Não deve haver nenhuma para o ciclo que a Chargefy assumiu. | Lista vazia, ou cada fatura tratada com o usuário |
| 8a | Agende a releitura das assinaturas suspensas para o dia do menor `expires_at` da coorte: `recent_invoices` não pode ter fatura nova | Data da releitura anotada no plano |
| 9 | Gere os links diretos e envie o e-mail (só coortes com cartão) | Envio registrado, com data |
| 10 | Preencha o relatório de verificação da coorte | `migracao/relatorio-<lote>.md` salvo |

A suspensão do passo 7 dispara `subscription.suspended` na rota antiga. Antes dela, o handler da Iugu precisa ignorar toda assinatura que tem par no de-para, ou o cliente migrado perde o acesso.

Entre os passos 4 e 7 a assinatura existe nos dois lados. Não deixe esse intervalo atravessar a virada do dia nem a data de emissão da fatura na Iugu. O plano da Iugu cria a fatura de renovação `billing_days` dias antes do vencimento: importe e suspenda antes dessa data.

Não faça a virada de uma coorte numa sexta-feira nem na véspera de feriado. Sugestão inicial, ajuste com o usuário: terça ou quarta de manhã, com o responsável disponível nas 48 horas seguintes.

## 8. Período em paralelo

Depois da última coorte, a Iugu ainda tem trabalho:

| O que continua na Iugu | Até quando | Fonte do prazo |
| --- | --- | --- |
| Faturas em aberto emitidas antes da virada | Até cada uma ser paga, cancelada ou expirar | `https://dev.iugu.com/reference/listar-faturas` |
| Reembolso de vendas antigas no cartão | 180 dias depois do pagamento | `https://dev.iugu.com/reference/reembolso-cartao-de-credito` |
| Contestações de vendas antigas | O titular do cartão pode contestar até 180 dias depois da transação. Depois disso, até fechar a última contestação aberta na listagem. | `https://dev.iugu.com/docs/glossario`, `https://dev.iugu.com/reference/listar-contestacao` |
| Saldo e repasses das vendas antigas | Até o saldo zerar | Painel da Iugu |
| Relatórios para a contabilidade | Pelo prazo que a contabilidade do usuário exigir | Decisão do usuário |

Enquanto durar:

- O receptor de gatilhos da Iugu fica no ar, com o mesmo cuidado de idempotência.
- O token da Iugu fica em variável de ambiente. A partir de 31/01/2027, todo token de API da Iugu vale 90 dias a partir da criação e é recusado na data de expiração, sem tolerância. Agende a troca do token para o período em paralelo não parar por causa disso.
- O código de reembolso escolhe o provedor pelo ID da venda: reembolsa na Iugu o que foi pago na Iugu e na Chargefy o que foi pago na Chargefy.
- A conciliação diária compara as vendas do banco do cliente com os dois provedores.

Os dois prazos de 180 dias são os que a Iugu publica: um para pedir reembolso de cartão, outro para o titular contestar. Conte a partir da última venda feita na Iugu para marcar a data mais cedo de encerramento.

## 9. Encerramento na Iugu

Só depois de todas as condições abaixo:

1. Nenhuma assinatura com `suspended: false` na Iugu. Confira com uma varredura por plano: `GET https://api.iugu.com/v1/subscriptions?plan_identifier=<identifier>&status_filter=active` para cada plano tem de devolver lista vazia. Sem `plan_identifier` nem `customer_id`, a lista só traz o que mudou nos últimos 7 dias, e uma lista vazia não prova nada.
2. Nenhuma fatura `pending` na Iugu.
3. Prazo de reembolso da última venda vencido, ou decisão do usuário de reembolsar por fora.
4. Nenhuma contestação aberta.
5. Saldo zerado.

Passos, cada um com confirmação explícita do usuário:

1. Faça uma exportação final e guarde fora do repositório, no local que o usuário usa para arquivos com dados pessoais.
2. Remova os gatilhos: `DELETE https://api.iugu.com/v1/web_hooks/{id}` para cada um.
3. Remova do código o SDK e as chamadas à Iugu. O inventário diz onde estão.
4. Revogue os tokens de API da Iugu no painel.
5. Apague as variáveis de ambiente da Iugu dos ambientes de execução.
6. Apague os arquivos de exportação em `migracao/export/`. Eles têm dados pessoais.
7. Mantenha o de-para. Ele é a única ligação entre os IDs antigos e os novos.

Encerrar a conta da Iugu é decisão do usuário com a Iugu. Esta skill não encerra conta.

## 10. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-01: sem resposta sobre o recebimento de cartões pela Chargefy, as coortes com cartão dependem só do recadastro. O critério 8 da seção 4 foi escrito para esse caso.
- P-07: o limite de requisições da Iugu em produção não é publicado. Ele define quanto tempo leva o passo 1 e o passo 7 do roteiro.
- P-13: o prazo de reembolso de cartão na Chargefy não está no contrato. Ele define até quando a Chargefy reembolsa as vendas novas.
- P-21: a página da rota de suspensão da Iugu não diz que a assinatura suspensa para de gerar faturas. O roteiro trata isso com o passo 8a e com um teste no ambiente de teste da Iugu antes da primeira coorte.
