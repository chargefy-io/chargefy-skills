# Armadilhas da migração Vindi para Chargefy

**Para que serve:** listar os erros silenciosos desta migração, cada um com sintoma, causa, forma de detectar, correção e um exemplo com valores dos dois lados.

**Quando ler:** no fim da fase 2, antes de fechar o mapeamento, e sempre que um número, uma data ou um ID não bater na fase 5.

**Resumo:**

- Dinheiro: a Vindi usa reais com decimal, a Chargefy usa centavos inteiros. Converta por texto ou com arredondamento, nunca por truncamento.
- Datas: a Vindi devolve o horário no fuso da conta, a Chargefy trabalha em UTC. A importação usa o início do período atual, não o início da assinatura.
- IDs: na Vindi são inteiros sem prefixo, e o mesmo número existe em tipos diferentes. O tipo vem do contexto, nunca do número.
- Nomes: `invoice`, `transaction` e `charge` existem nas duas plataformas com sentidos diferentes.
- Padrões opostos: cancelar assinatura na Vindi cancela as faturas pendentes, na Chargefy não.
- A chave de idempotência protege por 24 horas. Depois disso, quem impede duplicata é o arquivo de de-para.

## Sumário

- Dinheiro e datas: A-01 a A-04
- Identificadores: A-05 a A-08
- Nomes iguais, sentidos diferentes: A-09 e A-10
- Protocolo da API: A-11 a A-16
- Assinaturas e cobrança: A-17 a A-24
- Clientes: A-25 e A-26
- Webhooks e confirmação de pagamento: A-27 a A-29
- Operação da virada: A-30 a A-32
- Pendências deste arquivo

Fontes: contrato da Chargefy (`https://docs.chargefy.io/openapi.json`), página de importação (`https://docs.chargefy.io/payments/import-subscriptions`), especificação da Vindi (`https://vindi.github.io/api-docs/dist/`) e artigos da central da Vindi (`https://atendimento.vindi.com.br`). Lidas em 2026-12-14.

## Dinheiro e datas

### A-01. Valor em reais enviado como centavos

- **Sintoma:** preços e faturas aparecem na Chargefy 100 vezes menores do que na Vindi.
- **Causa:** a Vindi usa decimal em reais. A Chargefy usa inteiro em centavos.
- **Como detectar:** no relatório de verificação, some `items.data[].unit_amount` vezes `quantity` de cada assinatura e compare com o valor do ciclo na Vindi vezes 100.
- **Correção:** converta todo valor antes de enviar. Preço criado errado não se edita: crie outro `price` e arquive o errado com `is_active` falso.
- **Exemplo:** Vindi `pricing_schema.price` igual a `149.9`. Certo na Chargefy: `unit_amount` igual a `14990`. Errado: `149`, que são R$ 1,49.

### A-02. Centavo perdido na conversão

- **Sintoma:** algumas assinaturas ficam com 1 centavo a menos.
- **Causa:** multiplicar por 100 em ponto flutuante e truncar.
- **Como detectar:** compare a soma em centavos das duas bases. A diferença é um número pequeno e sempre negativo.
- **Correção:** converta pelo texto do valor, separando reais e centavos, ou use arredondamento. Nunca use truncamento.
- **Exemplo:** Vindi `19.99`. Em JavaScript, `19.99 * 100` resulta em `1998.9999999999998`. Truncado: `1998`. Arredondado: `1999`, que é o certo.

### A-03. Data no fuso errado

- **Sintoma:** a cobrança acontece 3 horas antes ou depois do esperado, ou em outro dia.
- **Causa:** a Vindi devolve a data no fuso configurado na conta. A Chargefy trabalha com instante em UTC. Cortar o texto da data antes de converter perde o fuso.
- **Como detectar:** compare `current_period_end` da Chargefy com `next_billing_at` da Vindi, os dois convertidos para UTC. Precisam ser iguais ao segundo.
- **Correção:** leia a data com o deslocamento e grave em UTC. Não corte os 10 primeiros caracteres.
- **Exemplo:** Vindi `2026-12-20T00:00:00.000-03:00`. Certo: `2026-12-20T03:00:00Z`. Errado: `2026-12-20T00:00:00Z`, que é 21h do dia 19 em Brasília. Outro caso: `2026-12-31T22:30:00.000-03:00` vira `2027-01-01T01:30:00Z`, já em outro ano.

### A-04. Início da assinatura usado como início do período

- **Sintoma:** a assinatura importada aparece com um período atual de vários meses. A API não devolve erro.
- **Causa:** `backdate_start_date` é o início do período atual, já cobrado na origem. Não é a data em que o cliente assinou.
- **Como detectar:** em cada linha, a distância entre `backdate_start_date` e `billing_cycle_anchor` precisa ser igual a um intervalo do preço.
- **Correção:** envie `current_period.start_at` em `backdate_start_date` e `next_billing_at` em `billing_cycle_anchor`. Guarde o `start_at` da Vindi em `metadata`, chave `source_start_at`.
- **Exemplo:** assinatura mensal criada em `2025-03-20`, período atual de `2026-11-20` a `2026-12-20`. Certo: `backdate_start_date` igual a `2026-11-20T03:00:00Z`. Errado: `2025-03-20T03:00:00Z`.

## Identificadores

### A-05. ID inteiro sem prefixo: cliente, assinatura, fatura ou cobrança?

- **Sintoma:** o código busca uma fatura com o ID de um cliente e recebe outra fatura, de outra pessoa, sem erro.
- **Causa:** na Vindi todo ID é um inteiro, único dentro do tipo de objeto. O mesmo número existe como cliente, como assinatura, como fatura e como cobrança. Na Chargefy o prefixo diz o tipo.
- **Como detectar:** procure no banco do cliente colunas com ID da Vindi sem o tipo no nome (`vindi_id`, `external_id`, `gateway_id`). Cada uma precisa de dono.
- **Correção:** o tipo vem do contexto, nunca do número. Use a tabela abaixo. No de-para, a chave é o par `objeto` mais `id_origem`.
- **Exemplo:** `1042873` é o cliente `customer` e, sem relação nenhuma, pode ser a fatura `bill` de outro cliente. Na Chargefy os dois seriam `cus_ESYjFSb97WsTEvsC` e `inv_9aQauDS1jKeg22Hx`.

Como descobrir o tipo de um ID da Vindi:

| Onde o ID aparece | Como saber o tipo |
| --- | --- |
| Resposta de uma chamada | Pelo caminho chamado: `/customers`, `/subscriptions`, `/bills`, `/charges` |
| Objeto dentro de outro | Pelo nome do campo que o contém: `bill.customer.id` é cliente, `bill.subscription.id` é assinatura, `bill.charges[].id` é cobrança, `charge.last_transaction.id` é transação |
| Webhook | Pela chave dentro de `event.data`: `bill`, `charge`, `subscription`, `period`, `payment_profile`, `issue`, `message` ou `invoice` |
| Coluna no banco | Pelo código que grava a coluna: siga o valor até a chamada de origem |
| Valor solto, sem contexto | Consulte cada tipo e confira um segundo campo. `GET https://app.vindi.com.br/api/v1/customers/1042873` e compare o `email`. Só a resposta `200` não prova: o número pode existir em mais de um tipo |

Não use o tamanho do número para adivinhar o tipo. Nenhuma fonte da Vindi define faixa por objeto.

### A-06. ID guardado em coluna numérica

- **Sintoma:** erro de tipo ao gravar `cus_ESYjFSb97WsTEvsC`, ou o ID gravado como `0`.
- **Causa:** a coluna que guardava o inteiro da Vindi é `INTEGER` ou `BIGINT`. O ID da Chargefy é texto.
- **Como detectar:** liste o tipo das colunas achadas no inventário.
- **Correção:** crie colunas novas de texto para os IDs da Chargefy. Mantenha as antigas até o desligamento. Não reaproveite a mesma coluna para as duas plataformas.
- **Exemplo:** `vindi_subscription_id` com `553117` continua. A coluna nova `chargefy_subscription_id` recebe `sub_ai6C2jrVwuXADkpJ`.

### A-07. `ch_` é ID de cobrança e também começo de chave

- **Sintoma:** o filtro de logs que mascara chaves apaga IDs de cobrança, ou uma validação aceita uma chave onde esperava um ID.
- **Causa:** o ID de `charge` começa com `ch_`. As chaves de API começam com `ch_test_` e `ch_live_`.
- **Como detectar:** procure expressões regulares com `ch_` no código novo.
- **Correção:** chave é `ch_test_` ou `ch_live_` seguido do segredo. ID de cobrança é `ch_` seguido de 16 letras e números, sem outro sublinhado.
- **Exemplo:** `ch_QCRi1go92zjYxWo1` é uma cobrança. Um valor que começa com `ch_live_` é uma chave e nunca vai para log, banco ou mensagem.

### A-08. ID do modo de teste usado em produção

- **Sintoma:** `404 resource_missing` em produção para um preço que existe.
- **Causa:** modo de teste e produção são bases separadas na Chargefy, com a mesma URL. Na Vindi o sandbox é outra conta, em outro endereço.
- **Como detectar:** o campo `livemode` do recurso. Em produção precisa ser verdadeiro.
- **Correção:** recrie produtos, preços, descontos e endpoints em produção. Use um arquivo de de-para por ambiente.
- **Exemplo:** `price_MSbm4BKVx7zTSvdm` criado com `ch_test_*` não existe para `ch_live_*`. Na Vindi, o plano `12` do sandbox (`https://sandbox-app.vindi.com.br/api/v1`) não é o plano `12` de produção.

## Nomes iguais, sentidos diferentes

### A-09. `invoice` é nota fiscal na Vindi e fatura na Chargefy

- **Sintoma:** o handler novo trata `invoice.paid` como nota fiscal emitida, ou o mapeamento liga `invoice` com `invoice`.
- **Causa:** na Vindi, a fatura é `bill` e a nota fiscal é `invoice`. Na Chargefy, a fatura é `invoice` e não existe nota fiscal.
- **Como detectar:** procure `invoice` no código antigo. Cada uso é de nota fiscal.
- **Correção:** `bill` vira `invoice`. `invoice` da Vindi fica sem equivalente: a emissão de nota fiscal passa para outro sistema.
- **Exemplo:** evento `invoice_issued` da Vindi (nota emitida) não corresponde a `invoice.finalized` da Chargefy (fatura finalizada). O par certo de `invoice.paid` é `bill_paid`.

### A-10. `charge` e `transaction` trocam de papel

- **Sintoma:** relatórios de tentativas contam errado, ou o código procura a recusa no objeto errado.
- **Causa:** na Vindi, `charge` agrupa as tentativas de uma fatura, e cada tentativa é uma `transaction`. Na Chargefy, `payment_intent` acompanha o pagamento, cada tentativa é uma `charge`, e `transaction` é lançamento do extrato.
- **Como detectar:** procure `last_transaction`, `gateway_message` e `gateway_response_code` no código antigo.
- **Correção:** tentativa e motivo de recusa ficam em `charge` na Chargefy. Movimento financeiro fica em `transaction`.
- **Exemplo:** Vindi `charge` `8840231` com `attempt_count` igual a `3` e três `transaction`. Chargefy: uma `invoice` com `attempt_count` igual a `3` e três `charge` (`ch_*`).

## Protocolo da API

### A-11. Código de sucesso e verbo de atualização

- **Sintoma:** o cliente HTTP trata a criação na Chargefy como erro, ou a atualização com `PUT` falha.
- **Causa:** a Vindi devolve `201` na criação e atualiza com `PUT`. A Chargefy devolve `200` na criação e atualiza com `POST` no recurso.
- **Como detectar:** procure comparações com `201` e chamadas `PUT` ou `PATCH` no código novo.
- **Correção:** aceite qualquer `2xx`. Troque `PUT` por `POST`.
- **Exemplo:** Vindi `PUT https://app.vindi.com.br/api/v1/customers/1042873`. Chargefy `POST /v1/customers/cus_ESYjFSb97WsTEvsC`.

### A-12. Paginação por número de página

- **Sintoma:** a segunda página nunca chega, e o código novo lê só os 10 primeiros itens de cada lista.
- **Causa:** a Vindi pagina com `page` e `per_page` (padrão 25, até 50). A Chargefy não aceita `page`: pagina com cursor, com `limit` (padrão 10, até 100) e `starting_after`, e devolve `has_more`.
- **Como detectar:** procure `page=` em chamadas à Chargefy.
- **Correção:** use o `id` do último item como `starting_after` enquanto `has_more` for verdadeiro.
- **Exemplo:** Vindi `?page=2&per_page=50`. Chargefy `?limit=100&starting_after=sub_ai6C2jrVwuXADkpJ`.

### A-13. Lista interna cortada em 25 itens

- **Sintoma:** assinatura com muitos itens é importada com valor menor.
- **Causa:** a Vindi devolve só os primeiros 25 itens em `subscription.product_items`, `plan.plan_items` e `bill.bill_items`.
- **Como detectar:** registros com exatamente 25 itens na lista interna.
- **Correção:** para esses registros, leia a lista completa em `GET https://app.vindi.com.br/api/v1/subscriptions/{id}/product_items`, e nos caminhos equivalentes de plano e de fatura.
- **Exemplo:** assinatura com 31 itens de R$ 10,00. A exportação simples soma `25000` centavos. O certo é `31000`.

### A-14. Formato do corpo das respostas da Vindi

- **Sintoma:** o script de exportação grava zero registro ou quebra ao ler a lista.
- **Causa:** a especificação da Vindi declara as listas como vetor na raiz, e exemplos oficiais mostram o objeto dentro de uma chave com o nome do recurso. As duas formas aparecem em fonte oficial (pendência P-14).
- **Como detectar:** leia um registro em `migracao/amostras/` antes de exportar tudo.
- **Correção:** aceite as duas formas: se a raiz é vetor, use a raiz. Se é objeto, use a chave com o nome do recurso.
- **Exemplo:** `[{"id": 1042873}]` e `{"customers": [{"id": 1042873}]}` precisam resultar na mesma lista.

### A-15. Limites de requisição contam coisas diferentes

- **Sintoma:** `429` no meio da exportação ou da carga, mesmo com ritmo calculado.
- **Causa:** na Vindi o limite é de 120 requisições por minuto e as respostas `422` também contam. Na Chargefy a cota é por chave: 120 consultas e 120 escritas por minuto, rajada de 40 em 10 segundos, e 12 consultas idênticas por minuto.
- **Como detectar:** leia `Rate-Limit-Remaining` na Vindi e `Retry-After` nas duas.
- **Correção:** espere o `Retry-After`. Não repita a mesma consulta em laço: guarde o resultado. Use uma chave dedicada para a carga.
- **Exemplo:** conferir a mesma assinatura 20 vezes em um minuto estoura a cota de 12 consultas idênticas na Chargefy, mesmo com as 120 consultas longe do fim.

### A-16. Chave de idempotência vencida

- **Sintoma:** cliente ou assinatura duplicados na Chargefy depois de retomar uma carga no dia seguinte.
- **Causa:** a `Idempotency-Key` vale 24 horas depois que a operação termina. Depois disso, a mesma chave cria outro objeto.
- **Como detectar:** linhas `pendente` no de-para com `importado_em` há mais de 24 horas.
- **Correção:** antes de repetir, procure o objeto na Chargefy. Cliente: `GET /v1/customers?document=52998224725` ou por `email`. Assinatura: `GET /v1/subscriptions?customer=cus_ESYjFSb97WsTEvsC`. Só crie se não existir. Quem impede duplicata é o de-para, não a chave.
- **Exemplo:** carga parada em 14/12/2026 às 18h com a chave `mig-vindi-subscription-553117`. Retomada em 16/12/2026: a chave já não protege. Sem a consulta, o cliente fica com duas assinaturas e é cobrado duas vezes em 20/12/2026.

## Assinaturas e cobrança

### A-17. Cancelar tem padrões opostos para faturas em aberto

- **Sintoma:** depois de cancelar na Chargefy, o cliente continua recebendo cobrança de uma fatura antiga. Ou, ao cancelar na Vindi, uma fatura que deveria ser paga some.
- **Causa:** na Vindi, `cancel_bills` é verdadeiro por padrão: as faturas pendentes são canceladas. Na Chargefy, `void_open_invoices` é falso por padrão: as faturas em aberto continuam cobráveis.
- **Como detectar:** liste as faturas `open` de assinaturas `canceled`: `GET /v1/invoices?subscription=sub_ai6C2jrVwuXADkpJ&status=open`.
- **Correção:** decida o comportamento em cada chamada e envie o parâmetro sempre, nas duas plataformas.
- **Exemplo:** Vindi `DELETE https://app.vindi.com.br/api/v1/subscriptions/553117?cancel_bills=false`. Chargefy `DELETE /v1/subscriptions/sub_ai6C2jrVwuXADkpJ` com `void_open_invoices` verdadeiro.

### A-18. Reativação não existe na Chargefy

- **Sintoma:** o botão "reativar assinatura" do produto devolve erro.
- **Causa:** a Vindi reativa uma assinatura cancelada. Na Chargefy, `canceled` é estado final.
- **Como detectar:** procure `reactivate` no inventário.
- **Correção:** cancelamento agendado se desfaz com `cancel_at_period_end` falso. Assinatura já `canceled` vira uma assinatura nova. Assinatura pausada volta com `POST /v1/subscriptions/{id}/resume`.
- **Exemplo:** Vindi `POST https://app.vindi.com.br/api/v1/subscriptions/553117/reactivate`. Chargefy: `POST /v1/subscriptions` com o mesmo `customer` e o mesmo `price`, que devolve outro `sub_*`.

### A-19. Cobrança pós-paga

- **Sintoma:** o cliente é cobrado na data certa, mas o período pago não é o que o produto registra.
- **Causa:** com `billing_trigger_type` igual a `end_of_period`, a Vindi cobra no fim, pelo período que passou. A Chargefy cobra no início, pelo período que começa.
- **Como detectar:** filtre a exportação por `billing_trigger_type`.
- **Correção:** trate essas assinaturas em coorte própria e decida com o usuário quem cobra o período em curso (pendência P-07).
- **Exemplo:** período de 20/11 a 20/12, cobrado pela Vindi em 20/12. Importada com âncora em 20/12, a Chargefy também cobra em 20/12, pelo período de 20/12 a 20/01. Sem decisão, o período de 20/11 a 20/12 fica sem cobrança ou é cobrado pelas duas.

### A-20. Parcelamento recusado

- **Sintoma:** `400 subscription_installments_not_supported` na importação.
- **Causa:** a Chargefy só aceita plano de parcelas em assinatura com período maior que um mês, sem item medido e cobrada no cartão. O campo é somente leitura na atualização.
- **Como detectar:** filtre a exportação por `installments` maior que `1` e cruze com o intervalo e com o método de pagamento.
- **Correção:** assinatura anual parcelada precisa do cartão na Chargefy antes da carga. Sem cartão, importe sem parcelas, com aceite do usuário.
- **Exemplo:** Vindi: plano anual de R$ 1.200,00 com `installments` igual a `12`. Chargefy: `payment_settings.payment_method_options.credit_card.installments.plan` com `type` igual a `fixed_count`, `interval` igual a `month` e `count` igual a `12`, enviado na criação junto com `default_payment_method`.

### A-21. Mais de um desconto no mesmo item

- **Sintoma:** o valor do ciclo na Chargefy fica maior do que na Vindi.
- **Causa:** na Vindi um item aceita vários descontos, cada um calculado sobre o valor original. Na Chargefy cada cobrança recebe no máximo um desconto.
- **Como detectar:** itens com mais de um desconto `active` na exportação.
- **Correção:** um desconto único com o efeito somado, ou item com `price_data` no valor líquido. A escolha é do usuário.
- **Exemplo:** item de R$ 100,00 com descontos de R$ 10,00 e de 50%. A Vindi cobra R$ 40,00. Na Chargefy: desconto `fixed` com `amount_off` igual a `6000`, ou `price_data.unit_amount` igual a `4000`.

### A-22. Desconto com ciclos contados

- **Sintoma:** o desconto dura mais, ou menos, do que durava na Vindi.
- **Causa:** `discount.cycles` conta a partir da criação do desconto, e a API não devolve quantos ciclos faltam (pendência P-18). Na Chargefy a duração é em meses, em `duration_in_months`.
- **Como detectar:** descontos com `cycles` maior que `1`.
- **Correção:** calcule os ciclos já usados pela data de criação do desconto e pelos períodos faturados desde então. Converta o resto em meses.
- **Exemplo:** desconto criado em `2026-09-20` com `cycles` igual a `6`, em plano mensal. Em 14/12/2026 já foram 3 ciclos (setembro, outubro e novembro). Restam 3: `duration` igual a `repeating` e `duration_in_months` igual a `3`.

### A-23. Intervalo com unidade diferente

- **Sintoma:** `400` ao criar o preço, ou assinatura anual criada como mensal.
- **Causa:** a Vindi usa `interval` com `days` ou `months`. A Chargefy usa `day`, `week`, `month` ou `year`, com teto de 48 meses e de 1460 dias em `interval_count`.
- **Como detectar:** liste os pares `interval` e `interval_count` distintos da exportação.
- **Correção:** `months` vira `month` e `days` vira `day`, com o mesmo `interval_count`. Não troque 12 meses por 1 ano em parte da base: use uma regra só.
- **Exemplo:** Vindi `interval` igual a `months` e `interval_count` igual a `12`. Chargefy `recurring.interval` igual a `month` e `recurring.interval_count` igual a `12`.

### A-24. Pix Automático e outros métodos sem equivalente

- **Sintoma:** assinatura que era debitada sozinha passa a depender de o cliente pagar uma fatura.
- **Causa:** a Chargefy lista `credit_card`, `pix` e `boleto` como métodos. Pix Automático, débito em conta, Bolepix e cartão de débito não estão no contrato (pendência P-04).
- **Como detectar:** `pix_automatic_consent_url` preenchido, ou `payment_method.code` igual a `bank_debit` ou `pix_bank_slip`.
- **Correção:** a assinatura vira `send_invoice`, com fatura paga por Pix ou boleto a cada ciclo. Avise o cliente antes: a experiência muda.
- **Exemplo:** assinatura `553117` com `payment_method.code` igual a `bank_debit`. Na Chargefy: `collection_method` igual a `send_invoice`.

## Clientes

### A-25. Documento repetido

- **Sintoma:** `409 customer_document_exists` na carga de clientes.
- **Causa:** na Chargefy o documento é único entre os clientes ativos. A exportação da Vindi tem dois clientes com o mesmo `registry_code`.
- **Como detectar:** agrupe a exportação por `registry_code` sem máscara e conte.
- **Correção:** decida com o usuário: unir os dois em um cliente só, com as assinaturas dos dois, ou importar o segundo sem `document`.
- **Exemplo:** clientes `1042873` e `1042990` com `registry_code` igual a `52998224725`. O primeiro vira `cus_ESYjFSb97WsTEvsC`. O segundo recebe `409`.

### A-26. Cliente sem e-mail

- **Sintoma:** `400 parameter_missing` com `param` igual a `email`.
- **Causa:** na Vindi só `name` é obrigatório. Na Chargefy só `email` é obrigatório.
- **Como detectar:** conte os clientes com `email` vazio na exportação.
- **Correção:** peça o e-mail ao usuário para esses clientes. Não invente endereço: a fatura e o portal dependem dele.
- **Exemplo:** cliente `1042873` com `name` igual a `Cliente Exemplo` e `email` nulo não é importado até receber um e-mail, como `cliente@example.com`.

## Webhooks e confirmação de pagamento

### A-27. Webhook sem verificação de assinatura

- **Sintoma:** a rota nova aceita qualquer requisição, ou recusa todas as da Chargefy.
- **Causa:** a Vindi não assina o webhook: a proteção é segredo na URL ou autenticação básica. A Chargefy assina com HMAC-SHA-256 sobre o corpo bruto.
- **Como detectar:** envie uma requisição com assinatura inválida. A rota precisa responder `401`.
- **Correção:** verifique `webhook-signature` com o corpo bruto, antes de qualquer conversão de JSON. Confira `webhook-timestamp` com tolerância de 5 minutos.
- **Exemplo:** Vindi: `POST` com `User-Agent: Vindi-Hookshot/1.0` e corpo `{"event": {"type": "bill_paid"}}`. Chargefy: `POST` com `webhook-id`, `webhook-timestamp`, `webhook-signature` e corpo `{"id": "evt_ye8uF8iDV9Gz1Qt9", "type": "invoice.paid"}`.

### A-28. Mesmo cliente atualizado pelas duas plataformas

- **Sintoma:** o acesso do cliente liga e desliga durante a convivência.
- **Causa:** os dois handlers escrevem no mesmo registro. O cancelamento na Vindi, feito na virada, dispara `subscription_canceled`.
- **Como detectar:** registro local com mudanças alternadas de origem em poucos minutos.
- **Correção:** regra de dono por cliente, lida do de-para. Grave `virado` antes de cancelar na Vindi.
- **Exemplo:** assinatura `553117` virada em 21/12/2026. A Vindi envia `subscription_canceled`. O handler antigo lê `virado` no de-para e só registra o evento.

### A-29. Redirecionamento tratado como pagamento

- **Sintoma:** pedido liberado sem pagamento, em compra com Pix ou boleto.
- **Causa:** o retorno do navegador e a resposta da criação não provam pagamento.
- **Como detectar:** procure liberação de acesso fora do handler de webhook.
- **Correção:** libere em `payment.intent.succeeded`, ou em `invoice.paid` para assinatura. Na Vindi o equivalente era `bill_paid`.
- **Exemplo:** `POST /v1/payment-intents` com Pix devolve `status` igual a `requires_action`. O pedido só é liberado quando chega `payment.intent.succeeded`.

## Operação da virada

### A-30. Arquivar cliente para "limpar" a Vindi

- **Sintoma:** assinaturas que ainda não tinham sido viradas aparecem canceladas.
- **Causa:** `DELETE https://app.vindi.com.br/api/v1/customers/{id}` arquiva o cliente e cancela as assinaturas e as faturas pendentes dele.
- **Como detectar:** eventos `subscription_canceled` fora da lista da coorte.
- **Correção:** não arquive clientes durante a migração. Cancele assinatura por assinatura, dentro da coorte.
- **Exemplo:** arquivar o cliente `1042873` cancela a assinatura `553117` e a fatura pendente `9120045`.

### A-31. Reembolso de pagamento antigo

- **Sintoma:** `404 resource_missing` ao reembolsar pela Chargefy um pagamento de antes da virada.
- **Causa:** pagamentos feitos pela Vindi não são importados. Eles não existem na Chargefy.
- **Como detectar:** o pedido de reembolso traz um ID inteiro, sem prefixo.
- **Correção:** estorne na Vindi, com `POST https://app.vindi.com.br/api/v1/charges/{id}/refund`. Mantenha a conta e a chave da Vindi enquanto durar a janela de estorno.
- **Exemplo:** cobrança `8840231`, paga em 20/11/2026 pela Vindi, é estornada na Vindi. A cobrança `ch_QCRi1go92zjYxWo1`, de 20/12/2026, é reembolsada com `POST /v1/refunds`.

### A-32. `metadata` apagado na atualização

- **Sintoma:** as chaves de rastreio da migração somem de um cliente ou de uma assinatura.
- **Causa:** na Chargefy, enviar `metadata` em uma atualização substitui o conjunto inteiro.
- **Como detectar:** objetos importados sem a chave `migrated_from`.
- **Correção:** leia o objeto, junte as chaves e envie o conjunto completo.
- **Exemplo:** atualizar com `{"metadata": {"plano_interno": "pro"}}` apaga `migrated_from`, `source_id`, `source_object` e `migration_batch`. O certo é enviar as cinco chaves.

## Pendências deste arquivo

- P-04: Bolepix e cartão de débito como métodos da API. Responde: time da Chargefy.
- P-07: assinatura pós-paga de valor fixo. Responde: time da Chargefy.
- P-14: formato do corpo das listas e dos decimais nas respostas da Vindi. Responde: suporte da Vindi.
- P-18: ciclos restantes de um desconto. Responde: suporte da Vindi.
