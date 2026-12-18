# Armadilhas da migração do Pagar.me para a Chargefy

## Para que serve

Listar os erros que mais custam caro nesta migração, cada um com sintoma, causa, forma de detectar, correção e um exemplo com valor concreto dos dois lados.

## Quando ler

- Na fase 2 (mapeamento), antes de fechar o de-para de campos.
- Na fase 4 (sandbox), como roteiro de testes: cada armadilha vira um caso de teste.
- Na fase 5 (importação da base) e na fase 7 (virada por coortes), quando um número não bater.

## Resumo

- Prefixo de ID não identifica o provedor. `ch_`, `cus_`, `sub_`, `si_`, `pi_`, `plan_`, `re_` e `pk_` existem nos dois lados, e `ch_` na Chargefy também inicia a chave secreta.
- Valores são centavos inteiros nos dois lados: não converta. Moeda, datas, telefone e endereço mudam de formato.
- A chave de idempotência vale 24 horas. Depois disso, só o arquivo de de-para evita duplicata.
- A importação dispara eventos reais (`customer.created`, `subscription.created`). O handler novo precisa reconhecer objeto importado.
- O cancelamento na origem e a volta na Chargefy disparam `subscription.canceled`. Os dois handlers precisam consultar o de-para antes de cortar acesso.
- Cada armadilha tem um identificador `A-nn`, para ser citada no plano e no relatório.

## Sumário

1. IDs, prefixos e chaves (A-01 a A-06)
2. Exportação do Pagar.me (A-07 a A-12)
3. Importação na Chargefy (A-13 a A-21)
4. Valores, datas e ciclos (A-22 a A-27)
5. Pagamentos e front-end (A-28 a A-33)
6. Webhooks (A-34 a A-39)
7. Operação da virada (A-40 a A-44)
8. Pendências deste arquivo

## 1. IDs, prefixos e chaves

### A-01. `ch_` significa três coisas

- **Sintoma:** um filtro de log mascara IDs de cobrança como se fossem chave, ou um validador de "ID de cobrança" aceita uma chave secreta. Em relatório, cobranças dos dois provedores aparecem misturadas.
- **Causa:** no Pagar.me, `ch_` é o prefixo de cobrança. Na Chargefy, `ch_` é o prefixo de cobrança e também o início da chave secreta (`ch_test_*` e `ch_live_*`).
- **Como detectar:** `grep -rnE "ch_(test|live)_[A-Za-z0-9]" . --exclude-dir=.git --exclude-dir=node_modules` não pode devolver nenhuma linha: chave nunca fica no código. Depois, procure as expressões regulares que tratam `ch_`: `grep -rnE "\^?ch_" src`.
- **Correção:** distinga pelo segundo trecho. Chave: `^ch_(test|live)_`. ID de cobrança: `^ch_[A-Za-z0-9]{16}$`. O provedor da cobrança vem de uma coluna própria, nunca do prefixo.
- **Exemplo:** cobrança no Pagar.me `ch_Xy7Kp3LmQw9RtZ2v`; cobrança na Chargefy `ch_Tb4Nc8WqLd2XsR6m`; chave da Chargefy `ch_test_...`. Os dois primeiros têm o mesmo formato.

### A-02. `cus_` e `sub_` existem nos dois lados, com o mesmo formato

- **Sintoma:** a Chargefy devolve `404 resource_missing` para um cliente que "existe". Ou a coluna de ID do cliente passa a ter IDs dos dois provedores sem distinção.
- **Causa:** os dois provedores usam prefixo mais 16 caracteres alfanuméricos. O código gravou o ID novo na coluna antiga, ou enviou o ID antigo para a API nova.
- **Como detectar:** conte no banco os clientes com assinatura na Chargefy e sem linha no de-para. Em SQL: `SELECT count(*) FROM clientes WHERE provedor = 'chargefy' AND chargefy_customer_id IS NULL;` precisa dar zero.
- **Correção:** colunas separadas (`pagarme_customer_id` e `chargefy_customer_id`) e uma coluna `provedor`. Nunca sobrescreva o ID da origem: ele liga o cliente ao histórico financeiro antigo.
- **Exemplo:** o mesmo cliente é `cus_Lm3Qk8ZtYp2RvN7b` no Pagar.me e `cus_Qm7Rt2Xv9Lp4Zk1N` na Chargefy. A assinatura dele é `sub_Hd5Kp9WmRs3TqY8f` na origem e `sub_Ny3Xc7LpVb9RtK5w` na Chargefy.

### A-03. `pi_`, `plan_`, `si_` e `re_` mudam de significado

- **Sintoma:** o código trata `pi_` como item de plano e recebe um pagamento, ou procura um plano com um ID `plan_` da Chargefy e não acha.
- **Causa:** `pi_` é item de plano no Pagar.me e Payment Intent na Chargefy. `plan_` é plano no Pagar.me e plano de taxas na Chargefy. `re_` é recebedor no legado do Pagar.me e reembolso na Chargefy. `si_` é item de assinatura nos dois.
- **Como detectar:** `grep -rnE "startsWith\((\"|')(pi|plan|si|re)_" src` e a busca equivalente da linguagem do projeto.
- **Correção:** remova toda decisão por prefixo. O plano do Pagar.me vira `product` (`prod_*`) e `price` (`price_*`): troque os nomes das colunas junto.
- **Exemplo:** `pi_Gc7Ys3NfKw9ReA5t` é um item de plano no Pagar.me; `pi_Cv8Nr3YsKe5MaP2u` é um pagamento na Chargefy. `plan_Vx4Hn8QeTz2LbM6c` no Pagar.me vira `prod_Ht5Wn9KcQz3LxE7m` e `price_Zr4Kd8WnTc2MvH6p`.

### A-04. `in_` não é `inv_`

- **Sintoma:** busca de fatura por ID falha depois da virada.
- **Causa:** fatura no Pagar.me tem prefixo `in_`. Na Chargefy, `inv_`. Validação por expressão regular copiada rejeita o ID novo.
- **Como detectar:** `grep -rnE "in_\[|\"in_\"|'in_'" src`.
- **Correção:** aceite os dois formatos enquanto houver histórico da origem, cada um na sua coluna.
- **Exemplo:** `in_Wq5Zt9KbHc3NfY7d` no Pagar.me; `inv_Kp8Xn2RvTd6LwQ4s` na Chargefy.

### A-05. Chave pública do Pagar.me no Chargefy.js

- **Sintoma:** o Chargefy.js devolve erro de chave no navegador, só em um dos ambientes.
- **Causa:** as duas plataformas usam `pk_test_` na chave pública de teste. A variável de ambiente antiga continuou apontando para a chave do Pagar.me.
- **Como detectar:** liste as variáveis de front-end e confira a origem de cada `pk_`: `grep -rnE "PAGARME|pk_(test|live)?_?" .env.example src`.
- **Correção:** variáveis com nomes diferentes por provedor, por exemplo `PAGARME_PUBLIC_KEY` e `CHARGEFY_PUBLISHABLE_KEY`. Remova a antiga no desligamento.
- **Exemplo:** Pagar.me: `pk_test_...` e, em produção, `pk_...`. Chargefy: `pk_test_...` e `pk_live_...`.

### A-06. De-para de teste usado em produção

- **Sintoma:** `404 resource_missing` ou `400 livemode_mismatch` na primeira chamada de produção.
- **Causa:** objetos de teste e de produção são isolados. O `price_*` criado com `ch_test_*` não existe para `ch_live_*`.
- **Como detectar:** confira `livemode` na resposta da leitura de validação, `GET /v1/customers?limit=1`, e compare com o ambiente esperado.
- **Correção:** um arquivo de de-para por ambiente: `migracao/de-para-ids.sandbox.csv` no sandbox e `migracao/de-para-ids.csv` em produção. Recrie o catálogo em produção.
- **Exemplo:** `price_Zr4Kd8WnTc2MvH6p` criado no sandbox; em produção o mesmo preço recebe outro ID.

## 2. Exportação do Pagar.me

### A-07. `paging.next` aponta para outro host

- **Sintoma:** a segunda página da exportação falha com erro de conexão, `401` ou `404`.
- **Causa:** nos exemplos oficiais, `paging.next` vem como `https://api.pagar.me:4443/core/v1/customers?page=2&size=10`: outra porta e outra versão.
- **Como detectar:** registre o host e o caminho de cada chamada da exportação. Todo caminho precisa começar por `https://api.pagar.me/core/v5/`.
- **Correção:** monte a URL da próxima página no script, com `page` e `size`. Ignore `paging.next`.
- **Exemplo:** chamada certa da página 2: `https://api.pagar.me/core/v5/customers?page=2&size=100`.

### A-08. O formato de `paging` muda de uma listagem para outra

- **Sintoma:** o script para na primeira página de assinaturas, ou nunca para em clientes.
- **Causa:** clientes devolvem `paging.total` e `paging.next`; assinaturas e planos devolvem `total_items`, `current_page` e `total_pages`; faturas e recebedores devolvem só `total`.
- **Como detectar:** compare a contagem exportada com o total informado pela listagem e com a contagem da Dashboard.
- **Correção:** critério único de parada: `data` vazio.
- **Exemplo:** 1.840 clientes com `size=100` são 19 páginas com dados e a página 20 vazia.

### A-09. Cliente exportado sem documento

- **Sintoma:** a importação cria clientes sem CPF ou CNPJ. Depois, salvar cartão devolve `422` e o boleto não é emitido.
- **Causa:** a listagem de clientes pode não trazer `document`, `phones` e `address` em cada item (P-04).
- **Como detectar:** conte, na exportação, os clientes sem `document`: `grep -c '"document":"' migracao/export/customers.jsonl` comparado com o número de linhas.
- **Correção:** para cada cliente sem os campos, leia `GET https://api.pagar.me/core/v5/customers/{customer_id}` e complete a linha.
- **Exemplo:** 1.840 leituras a 150 por minuto levam cerca de 12 minutos (1.840 dividido por 150).

### A-10. Cartão da assinatura em dois nomes de campo

- **Sintoma:** a contagem de assinaturas com cartão dá zero.
- **Causa:** a página do objeto chama o campo de `card`; o exemplo da listagem traz `credit_card`.
- **Como detectar:** `grep -c '"credit_card":' migracao/export/subscriptions.jsonl` e `grep -c '"card":' migracao/export/subscriptions.jsonl`.
- **Correção:** leia os dois nomes e use o que vier preenchido. A decisão de recoleta usa `payment_method`, que é sempre texto.
- **Exemplo:** `"payment_method": "credit_card"` com `"credit_card": { "id": "card_Nf2Jw6TbZq8LcS4h", "status": "active" }`.

### A-11. Limite de chamadas contado por IP

- **Sintoma:** `429` na exportação, mesmo com um script lento.
- **Causa:** a página de erros do Pagar.me descreve o `429` como excesso de requisições "pelo IP". Outro processo no mesmo IP (a aplicação em produção, outro script) consome a mesma cota. No ambiente de teste o limite é de 10 chamadas por segundo.
- **Como detectar:** rode a exportação de uma máquina que não divide IP de saída com a aplicação e compare.
- **Correção:** um processo, em série, com 400 milissegundos entre chamadas (150 por minuto, abaixo do limite de 200). Em `429`, espere 60 segundos.
- **Exemplo:** a listagem de recebedores tem limite menor, de 100 por minuto: use 800 milissegundos entre chamadas (75 por minuto).

### A-12. Registro criado depois da exportação

- **Sintoma:** assinaturas que existem na origem e não estão na Chargefy.
- **Causa:** a listagem não tem ordenação documentada e a base continua mudando enquanto a exportação roda.
- **Como detectar:** exporte de novo com `created_since` igual ao início da exportação anterior e compare os IDs.
- **Correção:** vire primeiro a criação de assinaturas novas para a Chargefy. Antes de cada coorte, leia de novo cada assinatura da coorte.
- **Exemplo:** exportação em 2026-12-14T12:00:00Z; delta com `created_since=2026-12-14T12:00:00Z`.

## 3. Importação na Chargefy

### A-13. A chave de idempotência vence em 24 horas

- **Sintoma:** depois de retomar uma importação no dia seguinte, clientes têm duas assinaturas ativas.
- **Causa:** a `Idempotency-Key` expira 24 horas depois de a operação concluir. A segunda execução, com a mesma chave, cria outro objeto.
- **Como detectar:** no de-para, procure `id_origem` com dois `id_chargefy`. Na API, `GET /v1/subscriptions` com o filtro `customer` devolve duas assinaturas `active` com o mesmo `metadata.source_id`.
- **Correção:** o script consulta o de-para antes de cada criação e pula o que já tem `id_chargefy`. Linha `pendente` com mais de 24 horas: procure o objeto antes de recriar.
- **Exemplo:** chave `mig-pagarme-subscription-sub_Hd5Kp9WmRs3TqY8f` usada em 2026-12-14T12:00:00Z deixa de proteger em 2026-12-15T12:00:00Z.

### A-14. Mesma chave, corpo corrigido

- **Sintoma:** `400 idempotency_key_reused`.
- **Causa:** a primeira tentativa terminou em `400` por dado inválido, e esse resultado definitivo ficou guardado. A nova tentativa usa a mesma chave com outro corpo.
- **Como detectar:** `error.code` igual a `idempotency_key_reused` na resposta.
- **Correção:** confirme que o objeto não foi criado e repita com o sufixo `-r2` na chave. Registre o sufixo na coluna `observacao`.
- **Exemplo:** `mig-pagarme-customer-cus_Lm3Qk8ZtYp2RvN7b` falhou por CEP com 7 dígitos; a correção segue com `mig-pagarme-customer-cus_Lm3Qk8ZtYp2RvN7b-r2`.

### A-15. Dois clientes da origem com o mesmo documento

- **Sintoma:** `409 customer_document_exists` no segundo cliente.
- **Causa:** na Chargefy, o CPF ou CNPJ identifica o cliente dentro da organização. O e-mail não é único. No Pagar.me, a mesma pessoa pode ter mais de um cadastro.
- **Como detectar:** na exportação, agrupe por `document` e conte os grupos com mais de um `id`.
- **Correção:** consulte `GET /v1/customers` com `document` antes de criar. Achou: grave `reutilizado` e aponte os dois IDs da origem para o mesmo `cus_*`.
- **Exemplo:** `cus_Lm3Qk8ZtYp2RvN7b` e `cus_Rw8Tn4KpZc6HbV2y`, ambos com o CPF de teste `52998224725`, viram um só `cus_Qm7Rt2Xv9Lp4Zk1N`.

### A-16. Não dá para achar o objeto importado por `metadata`

- **Sintoma:** o script de retomada tenta filtrar por `metadata.source_id` e recebe a lista inteira, ou erro.
- **Causa:** as listagens da Chargefy não têm filtro por `metadata`.
- **Como detectar:** os filtros de `GET /v1/subscriptions` são `customer`, `default_payment_method`, `status`, datas de criação e cursores.
- **Correção:** o de-para é a busca por ID da origem. Para reconstruir um de-para perdido: liste as assinaturas de cada cliente com o filtro `customer` e leia `metadata.source_id` de cada resultado.
- **Exemplo:** `GET /v1/subscriptions?customer=cus_Qm7Rt2Xv9Lp4Zk1N&limit=100`, comparando `metadata.source_id` com `sub_Hd5Kp9WmRs3TqY8f`.

### A-17. Atualizar `metadata` apaga o rastreio

- **Sintoma:** objetos importados perdem `migrated_from` e `source_id` depois de uma atualização do sistema.
- **Causa:** na atualização, `metadata` substitui o objeto inteiro. Enviar uma chave só remove as outras.
- **Como detectar:** leia uma amostra de 20 objetos importados depois de um dia de operação e confira as quatro chaves de rastreio.
- **Correção:** toda atualização de `metadata` lê o objeto, mescla e envia o conjunto completo.
- **Exemplo:** enviar `{"metadata": {"plano_interno": "pro"}}` em `POST /v1/customers/{id}` deixa o cliente só com `plano_interno`.

### A-18. A importação dispara e-mails do seu sistema

- **Sintoma:** milhares de clientes recebem "bem-vindo" no dia da importação.
- **Causa:** a importação cria objetos reais e a Chargefy envia `customer.created` e `subscription.created`. O handler novo trata como cliente novo.
- **Como detectar:** no sandbox, importe 3 assinaturas com o handler ligado e conte os e-mails e as liberações de acesso geradas.
- **Correção:** o handler ignora os efeitos de boas-vindas quando `data.object.metadata.migrated_from` é `pagarme`. Assinatura importada como cancelada não gera evento.
- **Exemplo:** 1.320 assinaturas importadas geram 1.320 eventos `subscription.created`.

### A-19. `collection_method` explícito na importação em trial

- **Sintoma:** `400` ao importar assinatura em trial sem cartão.
- **Causa:** o contrato diz que `send_invoice` não aceita trial. O guia de importação diz que a assinatura em trial sem cartão fica em `send_invoice` (P-28).
- **Como detectar:** teste no sandbox as duas formas: com e sem o campo.
- **Correção:** não envie `collection_method` na importação. O resultado vem da presença de `default_payment_method`.
- **Exemplo:** corpo com `trial_end` igual a `2026-12-24T00:00:00Z` e sem `collection_method`.

### A-20. Endereço sem bairro

- **Sintoma:** a emissão de boleto falha para clientes importados.
- **Causa:** no Pagar.me, `line_1` junta "Número, Rua, Bairro" em um texto. O boleto da Chargefy exige rua, bairro, cidade, estado e CEP. Copiar `line_1` inteiro para `line1` não separa o bairro.
- **Como detectar:** no sandbox, emita um boleto para um cliente importado: `POST /v1/invoices/{id}/issue_boleto` em uma fatura `open`.
- **Correção:** separe `line_1` pelas vírgulas e envie as partes. Enquanto P-29 não for respondida, envie também `street`, `number`, `neighborhood` e `complement`.
- **Exemplo:** `375, Av. General Justo, Centro` vira `line1` igual a `Av. General Justo, 375`, `number` `375`, `street` `Av. General Justo` e `neighborhood` `Centro`.

### A-21. Estado e CEP fora do formato

- **Sintoma:** `400 parameter_invalid` em `state` ou `400 postal_code_country_mismatch`.
- **Causa:** com `country` igual a `BR`, a Chargefy aceita só a sigla de uma das 27 unidades da federação e CEP com 8 dígitos.
- **Como detectar:** valide a exportação antes de importar: `state` com 2 letras e `zip_code` com 8 dígitos.
- **Correção:** normalize. Registro que não puder ser corrigido entra sem endereço, e a linha do de-para recebe a observação.
- **Exemplo:** `zip_code` `20021-130` vira `postal_code` `20021130`; `state` `Rio de Janeiro` vira `RJ`.

## 4. Valores, datas e ciclos

### A-22. Converter um valor que já está em centavos

- **Sintoma:** preços cem vezes maiores ou cem vezes menores na Chargefy.
- **Causa:** os dois lados usam inteiro em centavos. Um script copiado de outra migração multiplica ou divide por 100.
- **Como detectar:** some `unit_amount` vezes `quantity` dos itens importados e compare com a soma na origem. A diferença precisa ser zero.
- **Correção:** cópia direta do inteiro. Só a exibição converte.
- **Exemplo:** R$ 189,90 é `18990` em `pricing_scheme.price` no Pagar.me e `18990` em `unit_amount` na Chargefy.

### A-23. `BRL` e `brl`

- **Sintoma:** comparação de moeda falha no seu código depois da virada.
- **Causa:** o Pagar.me devolve `BRL`. A Chargefy aceita `BRL` na entrada e grava e devolve `brl`.
- **Como detectar:** `grep -rnE "=== ?(\"|')BRL" src`.
- **Correção:** compare em minúsculas. Outra moeda devolve `400 unsupported_currency`.
- **Exemplo:** `"currency": "BRL"` na origem; `"currency": "brl"` na Chargefy.

### A-24. `current_cycle.end_at` no lugar de `next_billing_at`

- **Sintoma:** a primeira cobrança na Chargefy sai um segundo antes da data certa, ou a conferência de datas não bate.
- **Causa:** o fim do ciclo vem como o último segundo do dia. A próxima cobrança vem como o início do dia seguinte.
- **Como detectar:** compare `next_billing_at` da resposta da Chargefy com `next_billing_at` da origem, em milissegundos.
- **Correção:** `billing_cycle_anchor` recebe `next_billing_at`. `backdate_start_date` recebe `current_cycle.start_at`.
- **Exemplo:** `current_cycle.end_at` `2026-12-31T23:59:59Z`; `next_billing_at` `2027-01-01T00:00:00Z`. A âncora é a segunda.

### A-25. Meia-noite em UTC é a véspera no Brasil

- **Sintoma:** o cliente vê "próxima cobrança em 31/12" e é cobrado no dia 31 à noite, quando esperava o dia 1.
- **Causa:** as datas vêm em UTC. `00:00:00Z` são 21:00 do dia anterior no horário de Brasília.
- **Como detectar:** exiba a mesma data na sua tela e na Dashboard e compare.
- **Correção:** não altere a data ao importar: a cobrança continua no mesmo instante. Converta para o fuso `America/Sao_Paulo` só na exibição.
- **Exemplo:** `2027-01-01T00:00:00Z` é 31/12/2026 às 21:00 em Brasília.

### A-26. Plano de 30 dias tratado como mensal

- **Sintoma:** depois de alguns ciclos, as cobranças caem em dias diferentes dos da origem.
- **Causa:** no legado, `plan.days` igual a `30` cobra a cada 30 dias. Um preço com `interval` `month` cobra por mês de calendário.
- **Como detectar:** compare as três próximas datas de cobrança calculadas pelos dois modelos.
- **Correção:** `recurring.interval` igual a `day` com `interval_count` igual a `30`. Só troque para `month` com decisão do usuário.
- **Exemplo:** de 2026-12-14, 30 dias dá 2027-01-13; um mês dá 2027-01-14.

### A-27. Juros de parcelamento somados duas vezes

- **Sintoma:** o comprador paga mais do que o total mostrado.
- **Causa:** o sistema atual soma os juros no `amount` antes de criar o pedido. Na Chargefy, com `interest_payer` igual a `customer`, a plataforma soma os juros.
- **Como detectar:** `POST /v1/payment-previews` com o valor base e compare com o total que a sua tela mostra.
- **Correção:** envie o valor base em `amount` e deixe o cálculo com a Chargefy. Quem calcula os juros na origem depende de P-10.
- **Exemplo:** pedido de R$ 1.000,00 (`100000`) em 3 parcelas: envie `amount` `100000` e `installments.count` `3`.

## 5. Pagamentos e front-end

### A-28. Tela de Pix com prazo longo

- **Sintoma:** o comprador paga um código vencido, ou a tela mostra um código que a Chargefy já expirou.
- **Causa:** no Pagar.me o prazo do Pix é definido por `expires_in` ou `expires_at`. Na Chargefy, o código vale 15 minutos.
- **Como detectar:** no sandbox, use o cliente com e-mail `expire_delayed@example.com`: o pagamento volta a `requires_payment_method` em cerca de 3 minutos.
- **Correção:** leia `next_action.pix_display_qr_code.expires_at` e mostre o contador. Depois do vencimento, gere outro código com `POST /v1/payment-intents/{id}/regenerate_pix`. Para prazo longo, use fatura.
- **Exemplo:** `expires_in` `3600` no Pagar.me; na Chargefy, código criado às 12:00:00Z vence às 12:15:00Z.

### A-29. Boleto criado direto pela API de pagamento

- **Sintoma:** a criação de pagamento com `payment_method_types` igual a `boleto` é recusada.
- **Causa:** a criação direta de pagamento na Chargefy aceita cartão e Pix. Boleto sai pelo checkout hospedado e pela fatura.
- **Como detectar:** procure a criação de pedido com `payment_method` `boleto` no código atual.
- **Correção:** crie uma fatura com `POST /v1/invoices` e emita o boleto com `POST /v1/invoices/{id}/issue_boleto`, ou use o checkout hospedado.
- **Exemplo:** pedido com boleto de R$ 189,90 e vencimento em 3 dias vira fatura com `collection_method` `send_invoice` e `days_until_due` `3`.

### A-30. Captura parcial

- **Sintoma:** a captura de parte do valor autorizado é recusada.
- **Causa:** o Pagar.me aceita captura parcial. Na Chargefy a captura é do valor inteiro.
- **Como detectar:** procure chamadas a `POST https://api.pagar.me/core/v5/charges/{charge_id}/capture` com `amount` menor que o total.
- **Correção:** capture o total e reembolse a diferença, ou cancele a autorização e crie um pagamento com o valor final.
- **Exemplo:** autorização de `18990` com captura de `15000` na origem; na Chargefy, captura de `18990` e reembolso de `3990`.

### A-31. Dois scripts de cartão na mesma página

- **Sintoma:** o número do cartão segue para os dois provedores, ou o formulário envia duas vezes.
- **Causa:** o tokenizecard.js intercepta todo formulário com `data-pagarmecheckout-form`. O atributo ficou depois da troca.
- **Como detectar:** `grep -rnE "pagarmecheckout|tokenizecard|pagarmetoken" .`
- **Correção:** remova o script e os atributos no mesmo commit em que a página passa a usar o Chargefy.js.
- **Exemplo:** o campo `pagarmetoken` deixa de existir; o servidor passa a receber só o ID do pagamento.

### A-32. Tratamento de 3DS e de débito sem destino

- **Sintoma:** código de desafio 3DS nunca é chamado, ou vendas no débito param.
- **Causa:** o fluxo de cartão da Chargefy não tem etapa de desafio, e a criação direta aceita `credit_card` e `pix`.
- **Como detectar:** `grep -rnE "debit_card|authentication|threed_secure|3ds" src`.
- **Correção:** remova o tratamento de 3DS. Vendas em `debit_card`, `voucher`, `cash`, `bank_transfer` e `safety_pay` precisam de decisão do usuário antes do plano.
- **Exemplo:** `payment_method` `debit_card` no Pagar.me não tem valor correspondente em `payment_method_types`.

### A-33. Liberar o pedido pela página de sucesso

- **Sintoma:** pedidos liberados sem pagamento, ou Pix pago e pedido preso.
- **Causa:** no fluxo antigo, a resposta síncrona do pedido com cartão já trazia `paid`. Na Chargefy, a confirmação ocorre no navegador e o resultado definitivo chega por webhook.
- **Como detectar:** no sandbox, feche a aba depois de pagar e confira se o pedido é liberado.
- **Correção:** libere em `payment.intent.succeeded` (venda avulsa) e em `invoice.paid` (assinatura). A página de sucesso só informa.
- **Exemplo:** cartão de teste `4000009000000425` deixa o pagamento em `processing`: sem webhook, o pedido nunca fecha.

## 6. Webhooks

### A-34. Assinatura verificada sobre o JSON reprocessado

- **Sintoma:** toda entrega da Chargefy é rejeitada com assinatura inválida.
- **Causa:** o framework converteu o corpo para objeto e o handler serializou de novo. Os bytes mudaram.
- **Como detectar:** compare o tamanho do corpo recebido com o do texto usado no HMAC.
- **Correção:** leia o corpo bruto na rota do webhook e verifique antes de converter.
- **Exemplo:** `{"id":"evt_Jm2Xp7QvTs4NcR8b"}` tem 29 bytes; reserializado com espaço depois dos dois-pontos, tem 30, e a assinatura não confere.

### A-35. Validação do Pagar.me copiada para o endpoint novo

- **Sintoma:** rejeição de todas as entregas, ou aceitação sem verificação nenhuma.
- **Causa:** os modelos são diferentes. No legado, `X-Hub-Signature` com HMAC-SHA1. Na Chargefy, três cabeçalhos e HMAC-SHA-256 sobre `id.timestamp.corpo`.
- **Como detectar:** envie ao endpoint novo uma requisição sem os cabeçalhos `webhook-*`: a resposta precisa ser `401`.
- **Correção:** rota, segredo e verificação próprios para a Chargefy.
- **Exemplo:** cabeçalho `webhook-signature` no formato `v1,<ASSINATURA_BASE64>`.

### A-36. Ler o recurso em `data` em vez de `data.object`

- **Sintoma:** o handler lê `undefined` em todos os campos.
- **Causa:** no Pagar.me o recurso vem em `data`. Na Chargefy, em `data.object`.
- **Como detectar:** teste unitário do handler com o exemplo de evento da Chargefy.
- **Correção:** leia `evento.data.object` e, para o valor anterior, `evento.data.previous_attributes`.
- **Exemplo:** `evento.data.status` no Pagar.me; `evento.data.object.status` na Chargefy.

### A-37. Tipo de evento não cadastrado no endpoint

- **Sintoma:** um caso do handler nunca é executado.
- **Causa:** a Chargefy não tem curinga de eventos: cada tipo é cadastrado pelo nome exato.
- **Como detectar:** compare a lista de `events` em `GET /v1/webhook-endpoints` com os casos tratados no código.
- **Correção:** atualize o endpoint com `POST /v1/webhook-endpoints/{id}` e a lista completa.
- **Exemplo:** o handler trata `charge.refunded`, e o endpoint foi criado só com `payment.intent.succeeded` e `invoice.paid`.

### A-38. Dois eventos para o mesmo efeito

- **Sintoma:** acesso liberado duas vezes, ou dois e-mails de confirmação.
- **Causa:** o handler copiado reagia a `order.paid` e a `charge.paid`. Na Chargefy, eventos diferentes também contam a mesma venda, como `checkout.session.completed` e `payment.intent.succeeded`; o pagamento de uma fatura de assinatura chega em `invoice.paid`.
- **Como detectar:** no sandbox, pague uma fatura de assinatura e conte quantas vezes o efeito ocorreu.
- **Correção:** um evento por efeito. Deduplique por `event.id` e também pela chave de negócio (pedido ou fatura).
- **Exemplo:** venda avulsa libera em `payment.intent.succeeded`; assinatura estende o acesso em `invoice.paid`.

### A-39. Depender da ordem de chegada

- **Sintoma:** `invoice.paid` chega antes de o sistema conhecer a assinatura, e o handler descarta o evento.
- **Causa:** a ordem de entrega não é garantida, e a entrega é de ao menos uma vez.
- **Como detectar:** no teste, entregue os eventos de uma assinatura em ordem invertida.
- **Correção:** cada handler faz gravação por ID do objeto, sem assumir evento anterior. Evento sem o objeto local: busque pela API e siga.
- **Exemplo:** `invoice.paid` da fatura `inv_Kp8Xn2RvTd6LwQ4s` chega antes de `subscription.created` de `sub_Ny3Xc7LpVb9RtK5w`.

## 7. Operação da virada

### A-40. O cancelamento na origem corta o acesso do cliente migrado

- **Sintoma:** clientes da coorte perdem o acesso no dia da virada.
- **Causa:** o cancelamento no Pagar.me dispara `subscription.canceled`, e o handler antigo encerra o acesso.
- **Como detectar:** com a chave de teste do Pagar.me, cancele uma assinatura que consta no de-para de teste e veja o que o handler faz.
- **Correção:** o handler antigo consulta o de-para antes de encerrar. ID no de-para: ignore.
- **Exemplo:** `sub_Hd5Kp9WmRs3TqY8f` cancelada na origem às 12:00:00Z; o acesso continua, agora ligado a `sub_Ny3Xc7LpVb9RtK5w`.

### A-41. A volta na Chargefy corta o acesso do cliente que voltou

- **Sintoma:** depois de desfazer uma coorte, os clientes perdem o acesso.
- **Causa:** `DELETE /v1/subscriptions/{id}` dispara `subscription.canceled`, e o handler novo encerra o acesso.
- **Como detectar:** no sandbox, desfaça uma assinatura importada e veja o que o handler faz.
- **Correção:** marque a linha como `desfeito` antes da chamada. O handler novo ignora cancelamento de assinatura com esse estado.
- **Exemplo:** linha `subscription,sub_Hd5Kp9WmRs3TqY8f,sub_Ny3Xc7LpVb9RtK5w,desfeito,2026-12-14-coorte-1`.

### A-42. Assinatura ativa nos dois lados na data da cobrança

- **Sintoma:** o cliente é cobrado duas vezes no mesmo ciclo.
- **Causa:** a assinatura foi importada e não foi cancelada no Pagar.me antes de `next_billing_at`.
- **Como detectar:** todo dia, para as coortes abertas: `GET https://api.pagar.me/core/v5/subscriptions?status=active` e cruze os IDs com as linhas `criado` do de-para. O cruzamento precisa dar zero.
- **Correção:** cancele na origem antes da data. Se já cobrou: reembolse no provedor que cobrou a mais e registre o caso.
- **Exemplo:** assinatura com `next_billing_at` `2027-01-09T00:00:00Z` precisa estar `canceled` no Pagar.me antes desse instante.

### A-43. Chargeback de venda antiga depois da virada

- **Sintoma:** um cliente migrado aparece com `charge.chargedback` no Pagar.me.
- **Causa:** a contestação de uma cobrança antiga chega pela origem. No Pagar.me, o chargeback de uma cobrança de assinatura cancela a assinatura da origem automaticamente. A assinatura da Chargefy não é afetada.
- **Como detectar:** mantenha o handler antigo registrando `charge.chargedback` e cruze o cliente com o de-para.
- **Correção:** não cancele a assinatura nova automaticamente. Abra uma tarefa de revisão para o usuário decidir.
- **Exemplo:** cobrança `ch_Xy7Kp3LmQw9RtZ2v` contestada em 2027-02-10, de um cliente migrado em 2026-12-14.

### A-44. E-mails duplicados ao cliente final

- **Sintoma:** o cliente recebe dois avisos de fatura ou duas cobranças por e-mail.
- **Causa:** a Chargefy envia a fatura de renovação e os lembretes. O seu sistema continua enviando os avisos que enviava com o Pagar.me.
- **Como detectar:** no sandbox, crie uma assinatura em `send_invoice` com o seu próprio e-mail e conte as mensagens.
- **Correção:** escolha um remetente para cada aviso. Os avisos da Chargefy são configurados em Configurações, Assinaturas e faturas.
- **Exemplo:** fatura emitida 3 dias antes da renovação, com lembretes 3 dias antes do vencimento, no vencimento e um por dia até 7 dias depois.

## 8. Pendências deste arquivo

Cada item está marcado `A confirmar`. O código `P-xx` é o mesmo em todos os arquivos da skill.

- P-04 (suporte do Pagar.me): a listagem de clientes traz `document`, `phones` e `address` em cada item? Afeta A-09.
- P-10 (suporte do Pagar.me e usuário): quem calcula os juros do parcelamento na Core v5? Afeta A-27.
- P-28 (produto da Chargefy): `collection_method` igual a `send_invoice` com `trial_end` devolve `400` na importação? Afeta A-19.
- P-29 (produto da Chargefy): de qual campo de `billing_address` sai o bairro exigido pelo boleto? Afeta A-20.
