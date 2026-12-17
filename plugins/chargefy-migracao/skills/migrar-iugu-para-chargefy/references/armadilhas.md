# Armadilhas

**Para que serve:** listar os erros que esta migração provoca na prática, cada um com sintoma, causa, forma de detectar, correção e exemplo.

**Quando ler:** antes de escrever o script de exportação e o de importação, antes de cada coorte, e quando um número da conferência não bate.

**Resumo:**

- IDs da Iugu não têm prefixo: cliente, plano, assinatura e fatura têm a mesma forma. O tipo vem de onde o ID foi lido, nunca do próprio ID.
- As listas de clientes e de assinaturas da Iugu só devolvem, por padrão, o que mudou nos últimos 7 dias. Uma exportação sem filtro sai incompleta e sem erro.
- O plano da Iugu cria a fatura de renovação dias antes do vencimento (`billing_days`). Suspender depois dessa data deixa uma fatura viva e cobra em dobro.
- Fatura `canceled` ou `expired` na Iugu ainda pode virar `paid`. O receptor de gatilhos fica ligado depois da virada.
- Na Chargefy, a chave de idempotência guarda também o erro `4xx` e para de proteger depois de 24 horas.
- A data da próxima cobrança de uma assinatura importada não muda por update. Âncora errada pede cancelar e importar de novo.

## Sumário

1. Identificadores
2. Exportação da Iugu
3. Datas e valores
4. Importação na Chargefy
5. Assinaturas e cobrança em dobro
6. Meios de pagamento
7. Webhooks
8. Plataforma e subcontas
9. Operação
10. Pendências deste arquivo

## 1. Identificadores

### A-01. ID da Iugu sem prefixo tratado como outro tipo

- **Sintoma:** `404` com `Subscription Not Found` ao consultar um ID que existe, ou linha do de-para com `objeto` trocado.
- **Causa:** na Iugu, `id` de cliente, de plano, de assinatura, de fatura, de forma de pagamento e de conta tem a mesma forma: 32 caracteres hexadecimais em maiúsculas, sem prefixo. Nada no texto diz o tipo.
- **Como detectar:** no inventário, procure colunas e variáveis genéricas (`iugu_id`, `external_id`, `gateway_id`). No de-para, procure o mesmo `id_origem` em duas linhas com `objeto` diferente.
- **Correção:** defina o tipo pela origem do valor, nesta ordem: a rota que devolveu o ID, o nome do campo (`customer_id`, `subscription_id`, `plan_identifier`), o gatilho que o trouxe (`invoice.*` traz fatura em `data[id]`, `subscription.*` traz assinatura em `data[id]`). Grave sempre o par `objeto` e `id_origem` no de-para e em `metadata` (`source_object` e `source_id`). Na dúvida sobre um ID avulso, consulte as três rotas de leitura e veja qual devolve `200`.
- **Exemplo:** `6A7BE09792BA40CFB13AA504367E5E12` é cliente e `282BF13F9DBF4D3D8C5D344FEA370F78` é assinatura. Na Chargefy os dois viram `cus_QiCDEd21hLKBQKpM` e `sub_SjGBCQXo6DDSQ97Z`, e o prefixo passa a dizer o tipo.

### A-02. Plano identificado por dois valores

- **Sintoma:** assinaturas sem preço correspondente na importação.
- **Causa:** o plano da Iugu tem `id` (32 caracteres) e `identifier` (texto escolhido pelo cliente). A assinatura guarda `plan_identifier`, não o `id` do plano.
- **Como detectar:** conte as assinaturas cujo `plan_identifier` não aparece em nenhum `identifier` da exportação de planos.
- **Correção:** ligue assinatura e plano por `plan_identifier` igual a `identifier`. Use o `id` do plano só como `id_origem` e na chave de idempotência. Guarde o `identifier` em `metadata.plan_identifier` do produto.
- **Exemplo:** assinatura com `plan_identifier: "master_plan"` aponta para o plano `id: "CA1D0620A8434B2CABFF951A72EA70D6"`, `identifier: "master_plan"`.

### A-03. Código que decide o provedor pela forma do ID

- **Sintoma:** reembolso de uma venda antiga enviado à Chargefy devolve `404 resource_missing`.
- **Causa:** depois da virada, o banco tem vendas dos dois provedores e o código passou a chamar só a Chargefy.
- **Como detectar:** procure rotas de reembolso e de consulta que recebem um ID de venda sem a coluna do provedor.
- **Correção:** grave o provedor em coluna própria em cada venda. Para os registros antigos, preencha uma vez: ID de 32 hexadecimais sem prefixo é Iugu, ID com prefixo (`pi_`, `inv_`, `sub_`) é Chargefy. Daí em diante, decida pela coluna.
- **Exemplo:** a fatura `1757E1D7FD5E410A9C563024250015BF` é reembolsada em `POST https://api.iugu.com/v1/invoices/1757E1D7FD5E410A9C563024250015BF/refund`. O pagamento `pi_3FnF2oJH3xBjRqB4` é reembolsado em `POST /v1/refunds`.

### A-04. `ch_` é prefixo de chave e de cobrança

- **Sintoma:** um filtro de log esconde IDs de cobrança, ou deixa passar uma chave.
- **Causa:** as chaves da Chargefy começam com `ch_test_` e `ch_live_`, e o ID de uma cobrança começa com `ch_`.
- **Como detectar:** revise a expressão que mascara segredos nos logs.
- **Correção:** mascare o que começa com `ch_test_` ou `ch_live_`. Não mascare `ch_` seguido direto de letras e números.
- **Exemplo:** `ch_live_...` é segredo. `ch_8sKq2LmP0aZx91Bc` é o ID público de uma cobrança.

## 2. Exportação da Iugu

### A-05. Lista que só traz os últimos 7 dias

- **Sintoma:** a exportação termina rápido, sem erro, com muito menos clientes ou assinaturas que o painel mostra.
- **Causa:** `GET https://api.iugu.com/v1/customers` e `GET https://api.iugu.com/v1/subscriptions`, sem filtro de data, devolvem só os registros atualizados nos últimos 7 dias.
- **Como detectar:** compare o total exportado com o total do painel da Iugu e com a contagem do banco do cliente.
- **Correção:** clientes: varra por janelas de até 90 dias com `updated_since` e `updated_until`, da criação da conta até hoje. Assinaturas: varra por `plan_identifier`, que não tem janela de data.
- **Exemplo:** conta com 8.400 clientes devolve 310 na primeira chamada sem filtro. Com 12 janelas de 90 dias, a soma chega a 8.400.

### A-06. Paginação funda recusada

- **Sintoma:** `400 Bad Request` ao pedir `start=200`.
- **Causa:** em clientes, `start` acima de 100 exige `updated_since` ou `created_at_from`. Em assinaturas, exige `customer_id` ou `plan_identifier`.
- **Como detectar:** o erro aparece na terceira página de uma varredura sem filtro.
- **Correção:** sempre envie o filtro exigido junto com `start`.
- **Exemplo:** `GET https://api.iugu.com/v1/subscriptions?limit=100&start=200&plan_identifier=master_plan` funciona. A mesma chamada sem `plan_identifier` devolve `400`.

### A-07. `totalItems` usado como total do filtro

- **Sintoma:** a barra de progresso da exportação de faturas nunca chega a 100%, ou a conferência acusa faturas faltando.
- **Causa:** em `GET https://api.iugu.com/v1/invoices`, `totalItems` é o total de faturas da conta, e não o total do filtro aplicado.
- **Como detectar:** `totalItems` não muda quando o filtro muda.
- **Correção:** termine a varredura quando a página vier com menos itens que `limit`. Conte o que foi gravado, não o que `totalItems` diz.
- **Exemplo:** filtro `status_filter=pending` devolve 42 faturas e `totalItems: 91350`.

### A-08. Valor lido do campo formatado

- **Sintoma:** preço criado com valor 100 vezes maior ou menor, ou erro ao converter texto.
- **Causa:** a Iugu devolve o mesmo valor em centavos (`price_cents: 9900`) e em texto (`total: "R$ 99,00"`). O pedido de saque usa reais com ponto (`amount: 500.0`).
- **Como detectar:** procure no script leitura de `total`, `price`, `paid` e `amount` sem o sufixo `_cents`.
- **Correção:** leia só os campos `_cents`. Não converta texto formatado.
- **Exemplo:** `price_cents: 9900` vira `unit_amount: 9900`. `"R$ 99,00"` não é lido.

### A-09. Token de API que vence no meio da migração

- **Sintoma:** a exportação ou o receptor de conciliação passa a receber `401 Unauthorized` da Iugu sem mudança de código.
- **Causa:** a partir de 31/01/2027, todo token de API da Iugu vale 90 dias a partir da criação, inclusive os que já existiam. Na data de expiração a recusa é imediata.
- **Como detectar:** veja a data de criação do token no painel da Iugu e some 90 dias.
- **Correção:** crie um token novo antes de começar e anote a data de expiração no plano. Se o período em paralelo passa dessa data, agende a troca.
- **Exemplo:** token criado em 14/12/2026 vence em 14/03/2027. Um período em paralelo de 180 dias pede duas trocas.

## 3. Datas e valores

### A-10. Dia civil da Iugu lido como meia-noite em UTC

- **Sintoma:** a próxima cobrança aparece um dia antes no relatório, ou a fatura é emitida na véspera.
- **Causa:** `expires_at` e `due_date` da Iugu são dias civis (`2026-12-20`), sem hora. `2026-12-20T00:00:00Z` é 21h do dia 19 em Brasília.
- **Como detectar:** compare o dia de `next_billing_at`, convertido para o fuso de Brasília, com `expires_at`.
- **Correção:** monte o instante ao meio-dia em UTC (`2026-12-20T12:00:00Z`), que é 9h do mesmo dia em Brasília. Sugestão inicial, ajuste com o usuário se ele cobra em outro horário.
- **Exemplo:** `expires_at: "2026-12-20"` vira `billing_cycle_anchor: "2026-12-20T12:00:00Z"`.

### A-11. Data sem hora enviada à Chargefy

- **Sintoma:** `400 parameter_invalid` com `param: "due_date"` ou `param: "billing_cycle_anchor"`.
- **Causa:** a Chargefy pede instante completo, com `Z` ou com offset.
- **Como detectar:** o erro aparece na primeira escrita.
- **Correção:** converta todo dia civil para instante antes de enviar. Em fatura avulsa, a alternativa é `days_until_due`.
- **Exemplo:** `"due_date": "2026-12-20"` é recusado. `"due_date": "2026-12-20T12:00:00Z"` é aceito.

### A-12. Parcela abaixo do mínimo

- **Sintoma:** `400 amount_too_small` em vendas parceladas de valor baixo que passavam na Iugu.
- **Causa:** a Iugu aceita parcela a partir de R$ 5,00. A Chargefy pede R$ 7,00 por parcela, sobre o principal, a partir de 2 parcelas.
- **Como detectar:** liste as combinações de valor e parcelas que o checkout oferece e divida.
- **Correção:** limite o número de parcelas no checkout pelo mínimo da Chargefy. A resposta de erro traz `minimum_amount`. Simule com `POST /v1/payment-previews`.
- **Exemplo:** R$ 30,00 em 6 vezes dá R$ 5,00 por parcela: passa na Iugu e não passa na Chargefy, que pede no mínimo `4200` para 6 parcelas.

## 4. Importação na Chargefy

### A-13. Chave de idempotência que guardou o erro

- **Sintoma:** depois de corrigir um corpo recusado, a nova tentativa devolve `400 idempotency_key_reused`.
- **Causa:** a Chargefy guarda o resultado definitivo `2xx` ou `4xx` por 24 horas. A mesma chave com corpo diferente é recusada.
- **Como detectar:** o `code` da resposta. No de-para, a linha está em `erro` e a chave é a mesma.
- **Correção:** reenvie com sufixo de revisão na chave (`mig-iugu-customer-<id>-r2`) e anote o sufixo em `observacao`. Depois de 24 horas, a chave original volta a servir.
- **Exemplo:** `mig-iugu-customer-6A7BE09792BA40CFB13AA504367E5E12` recebeu `400` por CEP inválido. O reenvio corrigido usa `mig-iugu-customer-6A7BE09792BA40CFB13AA504367E5E12-r2`.

### A-14. Retomada depois de 24 horas sem consultar o de-para

- **Sintoma:** clientes ou assinaturas em dobro na Chargefy depois de retomar uma importação interrompida.
- **Causa:** a chave de idempotência expira 24 horas depois da operação. Repetir a chave cria um registro novo.
- **Como detectar:** `GET /v1/subscriptions?customer=cus_...` devolve duas assinaturas com o mesmo `metadata.source_id`.
- **Correção:** o script consulta `migracao/de-para-ids.csv` antes de cada `POST` e pula o que já tem `id_chargefy`. Para desfazer uma duplicata: cancele a mais nova com `DELETE /v1/subscriptions/{id}` antes da primeira cobrança.
- **Exemplo:** importação parou no registro 3.200 na sexta. Na segunda, o script sem de-para recria os 3.200 primeiros. Com de-para, começa no 3.201.

### A-15. Documento repetido

- **Sintoma:** `409 customer_document_exists` na criação de cliente.
- **Causa:** na Chargefy, `document` é a identidade do cliente dentro da organização. O e-mail pode repetir, o documento não.
- **Como detectar:** antes de importar, agrupe a exportação por `cpf_cnpj` só com dígitos e conte os grupos com mais de um cliente.
- **Correção:** decida com o usuário, por grupo: unir os registros num cliente só (todas as assinaturas apontam para o mesmo `cus_*`, e cada `id_origem` ganha a sua linha no de-para com o mesmo `id_chargefy`) ou importar o segundo sem `document`.
- **Exemplo:** dois cadastros na Iugu com CPF `529.982.247-25` e e-mails diferentes viram um `cus_*`, com duas linhas no de-para.

### A-16. `custom_variables` que não cabem em `metadata`

- **Sintoma:** `400 invalid_request` com mensagem sobre `metadata`.
- **Causa:** `metadata` aceita até 50 chaves, chave de 1 a 40 caracteres sem acento nem espaço, valor em texto de até 500 caracteres, um nível. `custom_variables` da Iugu é uma lista de pares `name` e `value` sem essas regras.
- **Como detectar:** valide todos os nomes e valores na simulação.
- **Correção:** normalize o nome (minúsculas, sem acento, espaço vira `_`), converta número para texto e corte ou recuse valor acima de 500 caracteres com decisão do usuário. Reserve 6 chaves para o rastreio da migração.
- **Exemplo:** `{ "name": "Código do Vendedor", "value": 1042 }` vira `"codigo_do_vendedor": "1042"`.

### A-17. Update de `metadata` que apaga o rastreio

- **Sintoma:** objetos importados sem `source_id` depois de uma rotina de atualização.
- **Causa:** atualizar `metadata` troca o objeto inteiro. Enviar só a chave nova apaga as outras.
- **Como detectar:** `GET` do objeto depois do update, conferindo as quatro chaves de rastreio.
- **Correção:** leia, junte e envie todas as chaves.
- **Exemplo:** enviar `{ "metadata": { "segmento": "b2b" } }` apaga `migrated_from`, `source_id`, `source_object` e `migration_batch`.

### A-18. Campo de resposta enviado na requisição

- **Sintoma:** `400 parameter_invalid` ou campo ignorado na criação de preço.
- **Causa:** o objeto `price` devolve `product`, mas a criação pede `product_id`.
- **Como detectar:** compare o corpo com a operação do contrato, não com o objeto devolvido.
- **Correção:** monte o corpo a partir dos campos de requisição do contrato OpenAPI.
- **Exemplo:** `POST /v1/prices` com `"product_id": "prod_MR4Wsq1PN633CAEv"`. A resposta traz `"product": "prod_MR4Wsq1PN633CAEv"`.

### A-19. De-para de teste usado em produção

- **Sintoma:** `404 resource_missing` em toda criação de assinatura.
- **Causa:** `cus_*`, `prod_*` e `price_*` criados com chave `ch_test_...` não existem em produção.
- **Como detectar:** `livemode: false` nos objetos do de-para.
- **Correção:** um arquivo por ambiente: `migracao/de-para-ids.teste.csv` e `migracao/de-para-ids.csv`. O script escolhe pelo prefixo da chave.
- **Exemplo:** `price_rb78CHEQPo13Gahd` criado no ensaio não serve para a coorte 3. O preço de produção tem outro ID.

## 5. Assinaturas e cobrança em dobro

### A-20. Fatura de renovação já criada na Iugu

- **Sintoma:** o cliente recebe duas cobranças do mesmo ciclo: uma fatura da Iugu e uma da Chargefy.
- **Causa:** o plano da Iugu tem `billing_days`: a fatura da renovação nasce esse número de dias antes do vencimento. Suspender a assinatura depois disso não cancela a fatura que já existe.
- **Como detectar:** para cada assinatura da coorte, leia `recent_invoices` e procure fatura `pending` com `due_date` igual a `expires_at`.
- **Correção:** importe e suspenda antes de `expires_at` menos `billing_days`. Se a fatura já existe, escolha com o usuário: cancelar a fatura na Iugu (`PUT https://api.iugu.com/v1/invoices/{id}/cancel`) ou deixar esse ciclo na Iugu e importar com a data do ciclo seguinte.
- **Exemplo:** plano com `billing_days: 5` e `expires_at: 2026-12-20`. A fatura nasce em 15/12. A coorte tem de estar importada e suspensa até 14/12.

### A-21. Assinatura ativa nos dois lados

- **Sintoma:** duas cobranças no mesmo ciclo, uma em cada provedor.
- **Causa:** a assinatura foi importada na Chargefy e não foi suspensa na Iugu.
- **Como detectar:** `GET https://api.iugu.com/v1/subscriptions/{id}` com `suspended: false` para uma linha `subscription` do de-para em `verificado`.
- **Correção:** suspenda na Iugu no mesmo lote da importação: `POST https://api.iugu.com/v1/subscriptions/{id}/suspend`. Grave `suspensa na origem` e a data em `observacao`. No dia da renovação, releia a assinatura e confirme que `recent_invoices` não ganhou fatura nova: a página da rota não descreve esse efeito (P-21).
- **Exemplo:** 200 assinaturas importadas às 10h e suspensas às 10h20 do mesmo dia.

### A-22. Fatura cancelada ou expirada que vira paga

- **Sintoma:** chega um gatilho `invoice.status_changed` com `paid` para uma fatura que o sistema já deu como encerrada.
- **Causa:** a tabela de status da Iugu permite `canceled` para `paid` e `expired` para `paid`.
- **Como detectar:** o receptor de gatilhos registra a mudança. Sem receptor, a conciliação diária por `updated_since` mostra.
- **Correção:** mantenha o receptor da Iugu no período em paralelo. Se o ciclo já foi cobrado na Chargefy, reembolse um dos dois pagamentos com o usuário.
- **Exemplo:** boleto vencido em 10/12, fatura `expired` em 13/12, pagamento compensado em 15/12: a fatura passa para `paid`.

### A-23. Âncora errada que não se corrige por update

- **Sintoma:** `next_billing_at` errado em assinaturas importadas, e o update da data é recusado.
- **Causa:** no update, `billing_cycle_anchor` só aceita `unchanged` ou `now`. Data específica só na criação.
- **Como detectar:** conferência da coorte: `next_billing_at` diferente de `expires_at`.
- **Correção:** cancele com `DELETE /v1/subscriptions/{id}` antes da primeira cobrança e importe de novo com a data certa e sufixo de revisão na chave. A linha antiga do de-para vira `ignorado`.
- **Exemplo:** assinatura importada com âncora em 20/11 em vez de 20/12: cancelar, reimportar com `mig-iugu-subscription-<id>-r2`.

### A-24. Cliente de cartão que passa a receber fatura

- **Sintoma:** aumento de assinaturas em `past_due` e de chamados na primeira renovação da coorte.
- **Causa:** sem `default_payment_method`, a assinatura importada fica em `send_invoice`. Quem pagava no cartão sem agir passa a receber uma fatura por e-mail.
- **Como detectar:** conte, por coorte, as assinaturas em `send_invoice` que tinham `payable_with` com `credit_card` na Iugu.
- **Correção:** envie o link direto de troca de cartão antes da primeira renovação, repita o envio para quem não cadastrou e combine com o usuário a regra de acesso em `past_due`.
- **Exemplo:** coorte com 300 assinaturas de cartão e 40% de recadastro: 180 clientes recebem fatura na primeira renovação.

### A-25. Suspensa tratada como cancelada sem volta

- **Sintoma:** o cliente pede para reativar e a assinatura importada não reativa.
- **Causa:** na Iugu, uma assinatura suspensa volta com `POST https://api.iugu.com/v1/subscriptions/{id}/activate`. Na Chargefy, `canceled` é definitivo: o cliente assina de novo.
- **Como detectar:** conte as suspensas na exportação e pergunte ao usuário quantas reativam por mês.
- **Correção:** importe as suspensas como histórico (`canceled_at`) só se o usuário aceita que a volta é uma assinatura nova. Para manter a volta, importe como ativa e pause com `pause_collection`.
- **Exemplo:** 120 suspensas, 15 reativações por mês: o usuário decide manter essas como ativas com cobrança pausada.

### A-26. Trial com `send_invoice` explícito

- **Sintoma:** `400` ao importar assinatura em trial.
- **Causa:** o contrato recusa trial com `collection_method: "send_invoice"` enviado no corpo.
- **Como detectar:** o erro aparece na primeira assinatura em trial.
- **Correção:** na importação em trial, não envie `collection_method`. Sem cartão, ao fim do trial a assinatura vai para `past_due` até a fatura ser paga.
- **Exemplo:** corpo com `backdate_start_date`, `trial_end` e `proration_behavior: "none"`, sem `collection_method`.

## 6. Meios de pagamento

### A-27. Boleto criado por payment intent

- **Sintoma:** o código que cobrava boleto por chamada direta não tem rota equivalente: `POST /v1/payment-intents` não cria boleto.
- **Causa:** `payment_method_types` do payment intent só aceita `credit_card` e `pix`. Boleto nasce de fatura ou de checkout hospedado.
- **Como detectar:** no inventário, toda chamada `POST https://api.iugu.com/v1/charge` com `method: "bank_slip"`.
- **Correção:** troque por `POST /v1/invoices` com `payment_method_types: ["boleto"]`, ou por checkout hospedado. O boleto exige endereço completo do pagador.
- **Exemplo:** cobrança direta de boleto na Iugu vira fatura na Chargefy, com `due_date` e `customer`.

### A-28. Pix tratado como válido até o vencimento

- **Sintoma:** clientes dizem que o código Pix não funciona mais.
- **Causa:** na Iugu, o Pix vive na fatura e a validade é escolhida por fatura em `pix_qr_code_expires_at`. Na Chargefy, o código vale 15 minutos, e o vencimento de cada um vem em `next_action.pix_display_qr_code.expires_at`.
- **Como detectar:** compare o `expires_at` devolvido com o tempo que a tela do produto deixa o código exposto.
- **Correção:** mostre a validade lida da resposta e ofereça gerar outro código com `POST /v1/payment-intents/{id}/regenerate_pix`.
- **Exemplo:** tela que exibia o mesmo código por 3 dias passa a exibir um contador e um botão de novo código.

### A-29. Reembolso pedido pelo ID da fatura

- **Sintoma:** a rotina de reembolso tem só o ID da fatura e `POST /v1/refunds` não aceita esse ID.
- **Causa:** a Iugu reembolsa pela fatura (`POST https://api.iugu.com/v1/invoices/{id}/refund`). A Chargefy reembolsa por `charge` ou por `payment_intent`, um dos dois, nunca os dois.
- **Como detectar:** no inventário, toda chamada de reembolso e o ID que ela recebe.
- **Correção:** guarde o `pi_*` de cada venda nova. Para uma fatura da Chargefy, leia `payment_intent` em `GET /v1/invoices/{id}` e reembolse por ele.
- **Exemplo:** `{ "payment_intent": "pi_3FnF2oJH3xBjRqB4", "amount": 5000, "reason": "requested_by_customer" }`.

### A-30. Cartão salvo dado como migrado

- **Sintoma:** o plano conta com cobrança automática na primeira renovação e ela não acontece.
- **Causa:** nenhuma chamada de API copia cartão entre os provedores, e a Chargefy não documenta o recebimento de base de cartões.
- **Como detectar:** `default_payment_method: null` nas assinaturas importadas.
- **Correção:** trate o cartão como pendente até existir um `pm_*`. Siga o roteiro de recadastro e o pedido de portabilidade.
- **Exemplo:** o plano registra "cartões: caminho B em andamento, caminho A pendente de resposta (P-01)".

## 7. Webhooks

### A-31. Corpo lido como JSON no receptor da Iugu, ou como formulário no da Chargefy

- **Sintoma:** o receptor novo recebe eventos e não encontra os campos, ou a assinatura nunca confere.
- **Causa:** a Iugu envia `application/x-www-form-urlencoded` com `event` e `data[...]`. A Chargefy envia JSON e assina o corpo cru.
- **Como detectar:** registre o `Content-Type` recebido e o resultado da verificação de assinatura.
- **Correção:** duas rotas, uma por provedor. Na rota da Chargefy, leia o corpo cru antes de qualquer conversão e só converta depois de validar a assinatura.
- **Exemplo:** num servidor que converte JSON em toda rota, a rota `/webhooks/chargefy` precisa ser registrada antes desse conversor, com leitura do corpo cru.

### A-32. Evento processado duas vezes

- **Sintoma:** acesso liberado duas vezes, e-mail em dobro, saldo creditado em dobro.
- **Causa:** a Chargefy entrega ao menos uma vez. O gatilho da Iugu não traz ID de evento.
- **Como detectar:** envie a mesma entrega duas vezes no sandbox.
- **Correção:** Chargefy: grave o `id` do evento (`evt_*`) com unicidade antes de processar. Iugu: use `event` + `data[id]` + `data[status]` como chave.
- **Exemplo:** `evt_1NqX0R2eZvKYlo2C` chega às 10h00 e às 10h05. A segunda entrega responde `200` sem efeito.

### A-33. Regra que depende da ordem dos eventos

- **Sintoma:** assinatura fica `past_due` no sistema do cliente depois de paga.
- **Causa:** a ordem de eventos diferentes não é garantida. `invoice.paid` chega antes de `invoice.payment.failed` de uma tentativa anterior.
- **Como detectar:** envie os eventos fora de ordem no teste.
- **Correção:** decida pelo estado do objeto, não pela sequência. Na dúvida, leia o objeto com `GET` antes de mudar o acesso.
- **Exemplo:** ao receber `invoice.payment.failed`, o receptor lê `GET /v1/invoices/{id}` e vê `status: "paid"`: não muda nada.

### A-34. `event: "all"` copiado para a Chargefy

- **Sintoma:** `400` ao criar o endpoint.
- **Causa:** a Iugu aceita um gatilho com `event: "all"`. A Chargefy pede a lista de nomes exatos em `events`, sem curinga.
- **Como detectar:** gatilho com `all` na lista exportada da Iugu.
- **Correção:** escolha os eventos pelo perfil do projeto e cadastre a lista.
- **Exemplo:** `"events": ["payment.intent.succeeded", "invoice.paid", "invoice.payment.failed", "subscription.updated", "subscription.canceled"]`.

## 8. Plataforma e subcontas

### A-35. Exportação com o token da conta mestre

- **Sintoma:** a exportação traz os clientes da conta principal e nenhum das subcontas.
- **Causa:** cada subconta da Iugu tem os próprios tokens (`live_api_token`, `test_api_token`, `user_token`) e gerencia transações e saldo separados da conta mestre. Cada chamada lê os dados da conta dona do token. O token da conta mestre lista as subcontas em `GET https://api.iugu.com/v1/marketplace`.
- **Como detectar:** compare a contagem de clientes com a soma das subcontas no painel.
- **Correção:** exporte subconta por subconta, com o token de cada uma, lido de variável de ambiente. Grave `conta=<account_id>` em `observacao`.
- **Exemplo:** plataforma com 40 subcontas roda a exportação 40 vezes, com um arquivo por subconta.

### A-36. Objeto criado na organização errada

- **Sintoma:** clientes de um vendedor aparecem no Dashboard de outro.
- **Causa:** com chave de plataforma, o cabeçalho `Organization` decide onde o objeto nasce. Um laço que não troca o cabeçalho cria tudo na mesma organização.
- **Como detectar:** `GET /v1/customers?limit=1` com cada `Organization`, comparando com o esperado.
- **Correção:** o script recebe a organização como parâmetro obrigatório e confere, antes do lote, que o `org_*` é o da linha `organization` do de-para para aquela subconta. Objeto criado no lugar errado não muda de dono: exclua e recrie.
- **Exemplo:** subconta `70CA234077134ED0BF2E0E46B0EDC36F` usa sempre `Organization: org_...` da sua linha do de-para.

### A-37. Split em centavos convertido para percentual

- **Sintoma:** o repasse ao parceiro muda de valor depois da virada.
- **Causa:** o split da Iugu aceita valor fixo (`cents`), percentual e regras por meio de pagamento e por parcela. Na Chargefy, a parte do parceiro é um percentual (`affiliate_fee_rate`, em pontos-base).
- **Como detectar:** liste os splits com `cents` maior que zero ou com campos por meio de pagamento.
- **Correção:** refaça a conta com o financeiro do usuário, produto por produto. Não converta em silêncio (P-04).
- **Exemplo:** split de R$ 10,00 fixos numa venda de R$ 100,00 é 10%. Se o preço sobe para R$ 120,00, 10% vira R$ 12,00.

## 9. Operação

### A-38. Mesma leitura repetida em laço

- **Sintoma:** `429 rate_limit_exceeded` com `Retry-After: 60` em consulta de baixa frequência.
- **Causa:** além das 120 leituras por minuto, a Chargefy limita a 12 por minuto a mesma consulta repetida.
- **Como detectar:** a mensagem do erro cita requisições de leitura idênticas.
- **Correção:** não faça espera ativa com `GET`. Use webhook para saber que algo mudou e leia uma vez.
- **Exemplo:** tela que consulta `GET /v1/payment-intents/{id}` a cada 2 segundos estoura em 24 segundos. Consulte a cada 5 segundos ou mais e pare quando o status mudar.

### A-39. Página de sucesso que libera o produto

- **Sintoma:** acesso liberado para Pix ou boleto que não foi pago.
- **Causa:** a tela de retorno foi tratada como confirmação. Pix e boleto são confirmados depois.
- **Como detectar:** no inventário, procure liberação de acesso na rota de retorno do checkout.
- **Correção:** libere só no webhook (`payment.intent.succeeded`, `invoice.paid`). A tela de retorno informa que o pagamento está pendente.
- **Exemplo:** boleto emitido na segunda, pago na quarta: o acesso sai na quarta, pelo webhook.

### A-40. Exportação com dados pessoais no Git

- **Sintoma:** arquivo `.ndjson` ou `.csv` com nomes, e-mails e CPFs aparece em `git status` ou num commit.
- **Causa:** a pasta `migracao/` não foi ignorada antes da primeira exportação.
- **Como detectar:** `git status --short migracao/` devolve linhas. `git log --all -- migracao/` devolve commits.
- **Correção:** acrescente `migracao/` ao `.gitignore` antes de exportar. Se já foi commitado, pare e avise o usuário: remover do histórico é decisão dele.
- **Exemplo:** `echo "migracao/" >> .gitignore` é o primeiro passo da exportação.

## 10. Pendências deste arquivo

A pergunta completa de cada número está em `references/fontes.md`, seção 7.

- P-01: recebimento de base de cartões pela Chargefy (A-30).
- P-04: split em valor fixo, por meio de pagamento e por parcela (A-37).
- P-07: limite de requisições da Iugu em produção, que define o ritmo das varreduras de A-05.
- P-08: significado exato de `cycled_at`, `in_trial` e `active: false` na Iugu, usado em A-20 e A-26.
- P-21: efeito da suspensão de uma assinatura na Iugu sobre faturas futuras (A-21).
