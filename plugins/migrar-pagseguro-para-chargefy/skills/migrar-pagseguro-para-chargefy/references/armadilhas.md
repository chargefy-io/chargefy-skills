# Armadilhas da migração

## Para que serve

Lista as diferenças entre o PagSeguro / PagBank e a Chargefy que quebram em produção sem dar erro de compilação. Cada armadilha traz sintoma, causa, como detectar, correção e um exemplo com valores concretos.

## Quando ler

- Na Fase 2, depois do mapeamento, para marcar quais armadilhas valem para o projeto.
- Na Fase 4, ao revisar o código reescrito.
- Na Fase 5 e na Fase 7, quando um resultado não bater com o esperado.

## Resumo

- Valor: o legado usa texto decimal (`149.90`). A API atual da origem e a Chargefy usam centavos inteiros (`14990`). Projeto com as duas gerações erra para os dois lados.
- Datas: a importação exige instante com fuso. Data sem fuso ou do lado errado do presente devolve `400` e nada é criado.
- Retomada: a `Idempotency-Key` dura 24 horas. Depois disso, só o de-para impede a duplicata.
- Cobrança em dobro: importar não desliga nada na origem. Suspender na origem sem trocar o dono no banco do cliente tira o acesso de quem migrou.
- Webhooks: o verificador da origem não serve. Na Chargefy a assinatura é calculada sobre o corpo bruto, e só chegam os eventos listados no endpoint.
- Cartão: o token `CARD_` não vale na Chargefy. A assinatura importada cobra por fatura até o cartão ser cadastrado de novo.

## Sumário

1. Legenda das fontes
2. Valores e formatos (A-01 a A-09)
3. Idempotência e retomada (A-10 a A-15)
4. Assinaturas (A-16 a A-26)
5. Pagamentos avulsos (A-27 a A-35)
6. Webhooks (A-36 a A-42)
7. Limites da API (A-43 a A-46)
8. Plataformas e split (A-47 a A-50)
9. Operação e dados (A-51 a A-55)
10. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Fonte `CF-*` foi lida no contrato OpenAPI ou em página lida por inteiro. Fonte `PB-*` foi lida por resumo automático e leva `Conferir no original`.

| Código | Fonte |
| --- | --- |
| CF-OAS | Contrato `https://docs.chargefy.io/openapi.json` |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` |
| CF-IDEM | `https://docs.chargefy.io/api-reference/idempotency` |
| CF-RL | `https://docs.chargefy.io/api-reference/rate-limits` |
| CF-ERR | `https://docs.chargefy.io/api-reference/errors` |
| CF-META | `https://docs.chargefy.io/api-reference/metadata` |
| CF-WH | `https://docs.chargefy.io/integrate/webhooks/delivery` |
| CF-PM | `https://docs.chargefy.io/payments/payment-methods` |
| CF-PIX | `https://docs.chargefy.io/payments/pix` |
| CF-CARD | `https://docs.chargefy.io/payments/cards` |
| CF-REF | `https://docs.chargefy.io/payments/refunds` |
| CF-REC | `https://docs.chargefy.io/payments/revenue-recovery` |
| CF-SPIX | `https://docs.chargefy.io/payments/subscriptions-with-pix` |
| CF-LIVE | `https://docs.chargefy.io/go-live-checklist` |
| CF-ORG | `https://docs.chargefy.io/platforms/connected-organizations` |
| CF-AFF | `https://docs.chargefy.io/payments/affiliates` |
| PB-02 | `https://developer.pagbank.com.br/reference/objeto-order` |
| PB-04 | `https://developer.pagbank.com.br/reference/criar-pedido-com-qr-code-pix-v2` |
| PB-06 | `https://developer.pagbank.com.br/reference/criar-pagar-pedido-com-token-pagbank` |
| PB-07 | `https://developer.pagbank.com.br/reference/criar-pagar-pedido-com-3ds-validacao-pagbank` |
| PB-08 | `https://developer.pagbank.com.br/reference/cancelar-pagamento` |
| PB-09 | `https://developer.pagbank.com.br/reference/consultar-taxas-transacao` |
| PB-10 | `https://developer.pagbank.com.br/reference/divisao-de-pagamento` |
| PB-11 | `https://developer.pagbank.com.br/reference/webhooks` |
| PB-12 | `https://developer.pagbank.com.br/reference/confirmar-autenticidade-da-notificacao` |
| PB-18 | `https://developer.pagbank.com.br/reference/objeto-plano` |
| PB-20 | `https://developer.pagbank.com.br/reference/objeto-assinatura` |
| PB-24 | `https://developer.pagbank.com.br/reference/suspender-assinatura` e `https://developer.pagbank.com.br/reference/cancelar-assinatura` |
| PB-L1 | `https://developer.pagbank.com.br/v1.0/docs/api-notificacao-v1` |
| PB-L2 | `https://developer.pagbank.com.br/v1.0/reference/autenticacao` |
| PB-L3 | `https://developer.pagbank.com.br/v1.0/reference/api-checkout-transparente-consulta-dos-detalhes-da-transacao` |

## 2. Valores e formatos

### A-01. Texto decimal do legado convertido com ponto flutuante

- **Sintoma:** cobranças saem com 1 centavo a menos em parte dos valores.
- **Causa:** o legado devolve `grossAmount` como texto decimal. O código multiplica por 100 em ponto flutuante e trunca.
- **Como detectar:** compare a soma dos valores exportados com a soma em centavos antes de importar. Procure `parseFloat`, `float(` e `* 100` perto de campos de valor.
- **Correção:** separe o texto pelo ponto e monte o inteiro: reais vezes 100 mais centavos. Sem ponto flutuante.
- **Exemplo:** `149.90` vira `14990` por qualquer caminho. `299.90` vezes 100 dá `29989.999999999996`, e truncar gera `29989`: R$ 299,89 em vez de R$ 299,90.
- **Fonte:** PB-L1, `Conferir no original`. CF-OAS.

### A-02. Valor da API atual multiplicado de novo

- **Sintoma:** um plano de R$ 149,90 aparece na Chargefy como R$ 14.990,00.
- **Causa:** a API atual da origem já usa centavos. Uma função de conversão escrita para o legado foi aplicada a ela.
- **Como detectar:** no `--dry-run`, imprima o maior e o menor `unit_amount` e mostre em reais ao usuário.
- **Correção:** converta por geração de API. Campo `amount.value` com inteiro: cópia. Campo `grossAmount` com texto: conversão da A-01.
- **Exemplo:** `plan.amount.value` igual a `14990` vira `price.unit_amount` igual a `14990`. Multiplicado por 100, vira `1499000`.
- **Fonte:** PB-18, `Conferir no original`. CF-OAS.

### A-03. Nomes com acento corrompidos

- **Sintoma:** clientes aparecem como `JoÃ£o` ou `Jo?o`.
- **Causa:** o legado responde em ISO-8859-1. O script leu como UTF-8.
- **Como detectar:** procure `Ã` e `�` no arquivo `migracao/export/clientes.jsonl`.
- **Correção:** decodifique a resposta do legado como ISO-8859-1 e grave o arquivo intermediário em UTF-8.
- **Exemplo:** `sender/name` com os bytes de `João` em ISO-8859-1 vira `customer.name` igual a `João` em UTF-8.
- **Fonte:** PB-L3, `Conferir no original`.

### A-04. Data sem fuso na importação

- **Sintoma:** `400` com `code` `parameter_invalid` e `param` igual a `billing_cycle_anchor` ou `backdate_start_date`.
- **Causa:** a data foi enviada só com dia, ou sem o deslocamento do fuso.
- **Como detectar:** valide no `--dry-run` que toda data tem hora e fuso.
- **Correção:** monte um instante ISO 8601 com fuso. Combine com o usuário o horário quando a origem só dá o dia.
- **Exemplo:** `2027-01-10` é recusado. `2027-01-10T09:00:00-03:00` é aceito.
- **Fonte:** CF-IMP. O formato de `next_invoice_at` na origem é a pendência P-04.

### A-05. Fuso trocado adianta a cobrança

- **Sintoma:** o cliente é cobrado na noite da véspera.
- **Causa:** o código descartou o deslocamento `-03:00` e marcou o mesmo horário como UTC.
- **Como detectar:** compare `next_billing_at` da resposta com `proxima_cobranca` do arquivo, como instantes e não como texto.
- **Correção:** preserve o deslocamento da origem do começo ao fim. Converta para UTC só com biblioteca de data.
- **Exemplo:** `2027-01-10T00:00:00-03:00` é igual a `2027-01-10T03:00:00Z`. Enviar `2027-01-10T00:00:00Z` cobra às 21h do dia 9, no horário de Brasília.
- **Fonte:** CF-IMP.

### A-06. Telefone em três campos

- **Sintoma:** telefone gravado sem DDD, ou `400` em `phone`.
- **Causa:** a origem separa país, DDD e número. A Chargefy guarda um texto só.
- **Como detectar:** conte quantos telefones do arquivo intermediário não começam com `+55`.
- **Correção:** junte `+`, país, DDD e número.
- **Exemplo:** `country` `55`, `area` `11`, `number` `999990000` vira `+5511999990000`. No legado, `areaCode` `11` e `number` `56713293` vira `+551156713293`.
- **Fonte:** PB-02 e PB-L3, `Conferir no original`. CF-OAS.

### A-07. Documento repetido entre clientes

- **Sintoma:** `409` com `code` `customer_document_exists` no meio da importação de clientes.
- **Causa:** na Chargefy o documento é único por organização. Na origem, o mesmo CPF aparece em mais de um assinante.
- **Como detectar:** agrupe o arquivo de clientes por documento antes de importar e liste os grupos com mais de um registro.
- **Correção:** busque com `GET /v1/customers?document=`, reaproveite o `cus_*` e grave `reaproveitado`. Dois assinantes com o mesmo CPF e e-mails diferentes: decida com o usuário.
- **Exemplo:** `CUST_7F2A...` e `CUST_91BC...` têm o CPF `52998224725`. O primeiro cria `cus_e2wcu85THLyw1Q53`. O segundo recebe `409` e reaproveita o mesmo `cus_*`.
- **Fonte:** CF-OAS, CF-ERR.

### A-08. E-mail duplicado passa sem erro

- **Sintoma:** dois clientes iguais na Chargefy, um com assinatura e outro vazio.
- **Causa:** e-mail não é único na Chargefy. Cliente sem documento não dispara `409`.
- **Como detectar:** `GET /v1/customers?email=` antes de criar cliente sem documento.
- **Correção:** deduplique na exportação. O de-para tem uma linha por `id_origem`, e dois `id_origem` podem apontar para o mesmo `cus_*`.
- **Exemplo:** `cliente@example.com` existe como comprador do legado e como assinante `CUST_`. Sem a busca, nascem dois `cus_*`.
- **Fonte:** CF-OAS.

### A-09. Comparação de e-mail e documento com o formato antigo

- **Sintoma:** o sistema do cliente não acha o usuário pelo e-mail ou pelo CPF devolvido pela Chargefy.
- **Causa:** a Chargefy grava o e-mail em minúsculas e o documento só com dígitos.
- **Como detectar:** procure comparações de texto exato com `email` e `document` nos handlers novos.
- **Correção:** normalize os dois lados antes de comparar. Prefira ligar pelo `cus_*` ou por `metadata.source_id`.
- **Exemplo:** enviado `Cliente@Example.com` e `529.982.247-25`. Devolvido `cliente@example.com` e `52998224725`.
- **Fonte:** CF-OAS.

## 3. Idempotência e retomada

### A-10. Reexecutar no dia seguinte duplica

- **Sintoma:** assinaturas em dobro para o mesmo cliente depois de retomar a importação.
- **Causa:** a `Idempotency-Key` vale por 24 horas. O script confiou só nela.
- **Como detectar:** agrupe as assinaturas da Chargefy por `metadata.source_id`. Nenhum valor pode aparecer duas vezes.
- **Correção:** consulte o de-para antes de cada escrita. Quem impede duplicata numa retomada é o arquivo de de-para de IDs, não a chave.
- **Exemplo:** importação parou no registro 3.200 em 2026-12-14. Retomada em 2026-12-16 sem de-para recria os 3.200 primeiros.
- **Fonte:** CF-IDEM.

### A-11. Registro corrigido devolve `idempotency_key_reused`

- **Sintoma:** `400` com `code` `idempotency_key_reused` depois de corrigir um dado.
- **Causa:** o erro `4xx` anterior ficou guardado na chave. O corpo novo é diferente.
- **Como detectar:** de-para com `erro` e, na nova tentativa, esse código.
- **Correção:** nada foi criado na primeira tentativa. Use a chave com o sufixo `-r2` e anote na coluna `observacao`.
- **Exemplo:** `mig-pagseguro-customer-CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B` falhou por telefone inválido. A nova tentativa usa a mesma chave terminada em `-r2`.
- **Fonte:** CF-IDEM.

### A-12. Reimportar depois de reverter devolve a assinatura cancelada

- **Sintoma:** a importação responde com sucesso e devolve uma assinatura `canceled`.
- **Causa:** a coorte foi revertida e reimportada em menos de 24 horas com a mesma chave. A Chargefy devolve a resposta guardada.
- **Como detectar:** header `Idempotent-Replayed: true` e `status` diferente do esperado.
- **Correção:** registro com `revertido` no de-para só volta com a chave e o sufixo `-r2`.
- **Exemplo:** `sub_ai6C2jrVwuXADkpJ` foi cancelada às 10h. Reimportar às 15h com a chave original devolve a mesma `sub_ai6C2jrVwuXADkpJ`.
- **Fonte:** CF-IDEM.

### A-13. `5xx` tratado como "nada foi criado"

- **Sintoma:** assinatura duplicada depois de uma falha de rede.
- **Causa:** o script trocou a chave ao repetir depois de um `500` ou de um tempo esgotado.
- **Como detectar:** procure geração de chave com data, hora ou número aleatório.
- **Correção:** a chave deriva só do ID da origem. Repita com a mesma chave: a Chargefy retoma a mesma operação.
- **Exemplo:** chave `mig-pagseguro-subscription-SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E` nas 5 tentativas, com esperas de 2, 4, 8, 16 e 32 segundos.
- **Fonte:** CF-IDEM.

### A-14. IDs de sandbox em produção

- **Sintoma:** `404` com `code` `resource_missing` na primeira escrita de produção.
- **Causa:** o script leu `migracao/sandbox/de-para-ids.csv` com chave `ch_live_*`.
- **Como detectar:** confira o caminho do de-para e o prefixo da chave no início da execução, sem imprimir a chave.
- **Correção:** um arquivo por ambiente. Em produção, tudo é criado de novo.
- **Exemplo:** `price_rb78CHEQPo13Gahd` existe em teste. Em produção, o mesmo plano recebe outro `price_*`.
- **Fonte:** CF-ERR.

### A-15. De-para no Git

- **Sintoma:** arquivo com ID de cliente e observações aparece em um commit.
- **Causa:** a pasta `migracao/` não foi posta no `.gitignore` antes da primeira execução.
- **Como detectar:** `git check-ignore migracao/` precisa responder `migracao/`. `git status` não pode listar a pasta.
- **Correção:** adicione `migracao/` ao `.gitignore` antes de criar qualquer arquivo. Se já houve commit, avise o usuário: remover do histórico é decisão dele.
- **Exemplo:** `migracao/export/clientes.jsonl` tem nome, e-mail, CPF e endereço de 8.000 pessoas.
- **Fonte:** regra de segurança da skill.

## 4. Assinaturas

### A-16. Preço criado como avulso

- **Sintoma:** `400` ao criar a assinatura, com `param` em `items`.
- **Causa:** `POST /v1/prices` sem `type`. O padrão é `one_time`.
- **Como detectar:** `GET /v1/prices?product_id=` e confira `type` igual a `recurring`.
- **Correção:** envie `type: "recurring"` e `recurring.interval`. O preço errado é desativado com `is_active` falso e outro é criado.
- **Exemplo:** plano mensal de R$ 149,90: `unit_amount` `14990`, `type` `recurring`, `recurring.interval` `month`, `interval_count` `1`.
- **Fonte:** CF-OAS.

### A-17. Assinatura renovou na origem entre a exportação e a importação

- **Sintoma:** `400` porque `billing_cycle_anchor` está no passado. Ou a assinatura entra com a data do ciclo anterior.
- **Causa:** o arquivo de exportação tem mais de um dia. A origem já cobrou o ciclo.
- **Como detectar:** compare a data do arquivo com a menor `proxima_cobranca` da coorte.
- **Correção:** exporte de novo só a coorte no dia da importação.
- **Exemplo:** exportado em 2026-12-10 com `next_invoice_at` em 2026-12-13. Importado em 2026-12-14: a âncora está no passado e nada é criado.
- **Fonte:** CF-IMP.

### A-18. Cobrança em dobro no mesmo ciclo

- **Sintoma:** o cliente paga a renovação na origem e recebe a fatura da Chargefy.
- **Causa:** a assinatura foi importada e continuou ativa na origem.
- **Como detectar:** todo dia até a renovação, confira o status na origem dos registros `criado` da coorte.
- **Correção:** suspenda na origem no mesmo dia da importação, depois da verificação. A página da origem não diz se a assinatura suspensa deixa de gerar fatura (P-23): no piloto, suspenda uma assinatura, espere a data de cobrança dela e confira antes de suspender as outras. A sequência completa está em `references/plano-de-virada.md`, seção 7. Um caso já ocorrido: devolva no mesmo dia a cobrança duplicada e pare as coortes.
- **Exemplo:** coorte importada em 2027-02-08, sem suspensão. Em 2027-02-20, a origem cobra R$ 149,90 e a Chargefy emite fatura de `14990`.
- **Fonte:** CF-IMP. PB-24, `Conferir no original`.

### A-19. Suspender na origem tira o acesso de quem migrou

- **Sintoma:** clientes da coorte perdem o acesso minutos depois da suspensão.
- **Causa:** o handler antigo recebeu o aviso de suspensão e bloqueou o usuário.
- **Como detectar:** antes da coorte, teste com 1 assinatura do piloto.
- **Correção:** campo de dono por assinatura no banco do cliente. Troque para `chargefy` antes de suspender. O handler da origem ignora quem não é dele.
- **Exemplo:** `billing_provider` igual a `chargefy` para `SUBS_0B1C...`. O evento `subscription.suspended` da origem chega e é gravado, sem efeito no acesso.
- **Fonte:** regra do plano de virada.

### A-20. Cancelar na origem em vez de suspender

- **Sintoma:** não há como voltar atrás quando a coorte precisa ser revertida.
- **Causa:** a página da origem diz que a assinatura cancelada não pode ser reativada.
- **Como detectar:** revise o script do passo de parada na origem: ele chama `/cancel` ou `/suspend`?
- **Correção:** suspenda no dia da coorte. Cancele só depois da primeira renovação paga na Chargefy.
- **Exemplo:** `PUT https://sandbox.api.assinaturas.pagseguro.com/subscriptions/{subscription_id}/suspend` no dia da coorte. `PUT` com final `/cancel` semanas depois.
- **Fonte:** PB-24, `Conferir no original`.

### A-21. Intervalo do plano mapeado errado

- **Sintoma:** plano trimestral cobrado todo mês, ou anual cobrado a cada 12 anos.
- **Causa:** a unidade e o tamanho do intervalo foram trocados ou somados.
- **Como detectar:** no `--dry-run`, mostre ao usuário cada plano com intervalo de origem e de destino lado a lado.
- **Correção:** `interval.unit` vira `recurring.interval`, e `interval.length` vira `recurring.interval_count`.
- **Exemplo:** origem com `unit` `month` e `length` `3` vira `interval` `month` e `interval_count` `3`. Anual: `interval` `year` e `interval_count` `1`, nunca `month` com `12` junto de `year`.
- **Fonte:** PB-18, `Conferir no original`. CF-OAS. O enum completo de `interval.unit` é a pendência P-24.

### A-22. Cupom da origem some na importação

- **Sintoma:** o cliente com desconto é cobrado pelo valor cheio.
- **Causa:** a assinatura foi importada só com o preço do plano. O cupom da origem não foi recriado.
- **Como detectar:** compare o valor da última fatura paga na origem com o `unit_amount` do preço.
- **Correção:** crie o desconto com `POST /v1/discounts` e envie `discount` na assinatura. Para valor negociado sem cupom, use `price_data` no item.
- **Exemplo:** plano de R$ 149,90 com 20% de desconto. A origem cobra R$ 119,92. Sem o desconto, a Chargefy cobra `14990`.
- **Fonte:** CF-OAS. Os campos do cupom da origem são a pendência P-26.

### A-23. Taxa de adesão cobrada de novo

- **Sintoma:** a primeira fatura na Chargefy traz a taxa de adesão.
- **Causa:** o script enviou `add_invoice_items` na importação.
- **Como detectar:** procure `add_invoice_items` no script de importação.
- **Correção:** na importação, a adesão já foi paga na origem. Não envie. O campo serve só para assinatura nova.
- **Exemplo:** `plan.setup_fee` de `9900` na origem. Importação sem `add_invoice_items`.
- **Fonte:** PB-18, `Conferir no original`. CF-OAS.

### A-24. Cliente estranha a fatura por e-mail

- **Sintoma:** chamados de clientes dizendo que "nunca receberam boleto" e agora receberam uma fatura.
- **Causa:** assinatura importada sem cartão fica em `send_invoice`. A Chargefy envia a fatura do ciclo por e-mail.
- **Como detectar:** conte as assinaturas da coorte com `collection_method` igual a `send_invoice`.
- **Correção:** avise antes, no e-mail de recoleta. Ajuste a antecedência da fatura no Dashboard.
- **Exemplo:** renovação em 2027-02-20. Com a antecedência padrão de 3 dias, a fatura sai em 2027-02-17.
- **Fonte:** CF-IMP, CF-SPIX.

### A-25. Duas réguas de cobrança ao mesmo tempo

- **Sintoma:** o cliente recebe tentativas e e-mails em dobro depois de uma recusa.
- **Causa:** a tarefa agendada do cliente continua tentando cobrar, junto com as novas tentativas automáticas da Chargefy.
- **Como detectar:** procure no inventário tarefas que reenviam cobrança ou e-mail de falha.
- **Correção:** desligue a tarefa própria para assinaturas cujo dono é a Chargefy. Configure a agenda no Dashboard.
- **Exemplo:** política padrão da Chargefy: até 8 novas tentativas em 2 semanas, contadas da primeira falha.
- **Fonte:** CF-REC.

### A-26. Trial importado sem cartão entra em atraso

- **Sintoma:** assinatura em trial vira `past_due` no fim do período grátis.
- **Causa:** sem cartão, o fim do trial gera fatura em aberto.
- **Como detectar:** liste as assinaturas `trialing` da coorte sem `default_payment_method`.
- **Correção:** recolete o cartão antes de `trial_end`. Avise o usuário de que a regra de acesso precisa tratar `past_due`.
- **Exemplo:** `trial_end` em `2027-01-05T09:00:00-03:00`. Sem cartão até essa data, a assinatura fica `past_due` até a fatura ser paga.
- **Fonte:** CF-IMP.

## 5. Pagamentos avulsos

### A-27. Boleto criado por payment intent

- **Sintoma:** `400` ao enviar `boleto` em `payment_method_types`.
- **Causa:** o payment intent aceita `credit_card` e `pix`. Boleto sai pelo checkout hospedado ou por fatura.
- **Como detectar:** procure no código novo a criação de boleto por `POST /v1/payment-intents`.
- **Correção:** use `POST /v1/checkout-sessions`, ou `POST /v1/invoices` seguido de `POST /v1/invoices/{id}/issue_boleto`.
- **Exemplo:** boleto de R$ 149,90: fatura com item de `14990` e o endereço completo do cliente.
- **Fonte:** CF-OAS, CF-PM.

### A-28. Boleto sem endereço ou fora do limite

- **Sintoma:** a emissão do boleto é recusada para parte dos clientes.
- **Causa:** o boleto exige endereço completo do pagador e valor entre R$ 3,00 e R$ 10.000,00.
- **Como detectar:** conte os clientes de boleto sem `billing_address` completo e os planos fora da faixa.
- **Correção:** complete o endereço na exportação ou pelo portal do cliente. Fora da faixa, ofereça Pix ou cartão.
- **Exemplo:** plano de R$ 12.000,00 por ano: `1200000` está acima do teto do boleto.
- **Fonte:** CF-PM.

### A-29. Reembolso de boleto

- **Sintoma:** `422` com `code` `refund_not_supported`.
- **Causa:** a Chargefy não reembolsa boleto pela API.
- **Como detectar:** procure fluxos de devolução que não olham o meio de pagamento.
- **Correção:** trate boleto fora da API, com o usuário. Cartão é reembolsável. Pix é reembolsável em até 90 dias.
- **Exemplo:** `POST /v1/refunds` para um pagamento de boleto de `14990` devolve `422`.
- **Fonte:** CF-REF, CF-ERR.

### A-30. Pix com validade longa

- **Sintoma:** o cliente tenta pagar um QR Code no dia seguinte e ele não vale mais.
- **Causa:** na origem, o QR Code sem `expiration_date` vale até 23h59 do dia seguinte. Na Chargefy, o código Pix vale 15 minutos.
- **Como detectar:** procure telas e e-mails que mostram o QR Code muito depois de criar.
- **Correção:** mostre o código na hora. Para gerar outro no mesmo pagamento, `POST /v1/payment-intents/{id}/regenerate_pix`.
- **Exemplo:** payment intent criado às 14h00. `next_action.pix_display_qr_code.expires_at` marca 14h15.
- **Fonte:** PB-04, `Conferir no original`. CF-PIX.

### A-31. Juros de parcela calculados no código

- **Sintoma:** o valor da parcela na tela difere do valor cobrado.
- **Causa:** o código antigo calculava o parcelamento com a tabela da origem.
- **Como detectar:** procure funções de cálculo de juros e chamadas a `GET /charges/fees/calculate`.
- **Correção:** liste as opções com `POST /v1/payment-previews`. Envie `payment_method_options.credit_card.installments.count` e `interest_payer`.
- **Exemplo:** R$ 149,90 em 3 vezes: use a opção devolvida pela prévia. Cada parcela precisa ter pelo menos R$ 7,00.
- **Fonte:** PB-09, `Conferir no original`. CF-OAS, CF-PM.

### A-32. Fluxo de 3DS mantido

- **Sintoma:** a tela de pagamento espera um desafio que nunca vem.
- **Causa:** o código antigo chama `PagSeguro.authenticate3DS` e envia `authentication_method`. O cartão de crédito na Chargefy não tem desafio 3DS.
- **Como detectar:** procure `authenticate3DS` e `authentication_method` no front-end.
- **Correção:** remova o fluxo. Trate a recusa pelo status do pagamento e pelo evento `charge.failed`.
- **Exemplo:** cartão de débito da origem, que dependia de 3DS, não tem par por API. Veja a pendência P-25.
- **Fonte:** PB-07, `Conferir no original`. CF-CARD.

### A-33. Pré-autorização sem captura

- **Sintoma:** pagamentos ficam parados em `requires_capture` e o valor não entra.
- **Causa:** a origem usava `capture` falso. O código novo criou com `capture_method` `manual` e não captura.
- **Como detectar:** liste payment intents com `status` `requires_capture`.
- **Correção:** capture com `POST /v1/payment-intents/{id}/capture`, ou use `capture_method` `automatic`.
- **Exemplo:** reserva de `14990` criada no pedido e capturada no envio.
- **Fonte:** PB-06, `Conferir no original`. CF-OAS.

### A-34. Nome na fatura do cartão por cobrança

- **Sintoma:** o nome na fatura do cartão do cliente muda depois da virada.
- **Causa:** a origem aceita `soft_descriptor` de até 17 caracteres por pedido. Na Chargefy, o `statement_descriptor` é um só, da organização, com 5 a 22 caracteres.
- **Como detectar:** procure `soft_descriptor` com valor variável no código.
- **Correção:** escolha um nome único com o usuário e avise os clientes. O que aparece na fatura do cartão é a pendência P-22.
- **Exemplo:** antes, `LOJA*PLANO PRO` e `LOJA*CREDITOS`. Depois, um só: `LOJAEXEMPLO`.
- **Fonte:** PB-02, `Conferir no original`. CF-OAS.

### A-35. Produto liberado no retorno do checkout

- **Sintoma:** pedidos de Pix e boleto liberados sem pagamento.
- **Causa:** o código libera em `checkout.session.completed`. Com Pix ou boleto emitido, a sessão fica `complete` com `payment_status` `unpaid`.
- **Como detectar:** procure liberação de pedido em `checkout.session.completed` sem olhar `payment_status`.
- **Correção:** libere em `payment.intent.succeeded` ou em `checkout.session.async.payment.succeeded`.
- **Exemplo:** boleto de `14990` emitido às 10h: sessão `complete`, `payment_status` `unpaid`. O pagamento entra 2 dias depois.
- **Fonte:** CF-OAS, CF-LIVE.

## 6. Webhooks

### A-36. Assinatura conferida sobre o JSON reprocessado

- **Sintoma:** toda entrega falha na verificação, mesmo com o segredo certo.
- **Causa:** o framework interpretou o JSON e o código gerou o texto de novo. A assinatura é sobre o corpo bruto.
- **Como detectar:** teste com uma entrega real de sandbox. Procure `JSON.stringify(req.body)` no verificador.
- **Correção:** leia o corpo bruto na rota do webhook. Calcule HMAC-SHA-256 sobre `{webhook-id}.{webhook-timestamp}.{corpo bruto}`.
- **Exemplo:** corpo recebido com `"amount":14990`. Reescrito como `"amount": 14990`, com um espaço, a assinatura muda.
- **Fonte:** CF-WH.

### A-37. Segredo usado como texto

- **Sintoma:** assinatura calculada nunca bate.
- **Causa:** o código usou o texto `whsec_...` como chave do HMAC. A chave são os bytes decodificados de Base64 depois do prefixo.
- **Como detectar:** revise a linha que monta a chave do HMAC.
- **Correção:** remova o prefixo `whsec_` e decodifique o restante de Base64.
- **Exemplo:** na origem, o modelo anterior fazia SHA-256 de `{token}-{payload}` e comparava com `x-authenticity-token`. Nenhum pedaço desse código é reaproveitado.
- **Fonte:** PB-12, `Conferir no original`. CF-WH.

### A-38. Evento que nunca chega

- **Sintoma:** falhas de renovação não geram aviso no sistema do cliente.
- **Causa:** o endpoint foi criado sem o evento na lista. Não há curinga.
- **Como detectar:** `GET /v1/webhook-endpoints` e compare `events` com a tabela de eventos do mapeamento.
- **Correção:** atualize o endpoint com a lista completa que o handler trata.
- **Exemplo:** endpoint com `payment.intent.succeeded` e `invoice.paid`, sem `invoice.payment.failed`.
- **Fonte:** CF-WH, CF-OAS.

### A-39. Evento duplicado ou fora de ordem

- **Sintoma:** acesso liberado duas vezes, ou assinatura reativada depois de cancelada.
- **Causa:** a entrega é pelo menos uma vez e a ordem entre eventos diferentes não é garantida.
- **Como detectar:** reenvie o mesmo evento em sandbox e confira o efeito.
- **Correção:** grave `event.id` com unicidade e ignore repetidos. Decida o estado pelo objeto em `data.object`, não pela ordem de chegada.
- **Exemplo:** `evt_` repetido 2 vezes: a segunda entrega responde `2xx` e não faz nada.
- **Fonte:** CF-WH.

### A-40. URL de webhook com redirecionamento ou sem `https`

- **Sintoma:** todas as entregas aparecem como falha.
- **Causa:** a URL precisa ser `https` e pública, também em teste. Resposta `3xx` conta como falha.
- **Como detectar:** `curl -sS -o /dev/null -w "%{http_code}" -X POST` na URL cadastrada, de fora da rede.
- **Correção:** cadastre a URL final. Em desenvolvimento, use um túnel `https`.
- **Exemplo:** `https://app.example.com/webhooks/chargefy` responde `301` para a versão com barra final. Cadastre a versão final.
- **Fonte:** CF-WH, CF-LIVE.

### A-41. Handler lento

- **Sintoma:** entregas repetidas do mesmo evento e, depois, endpoint desligado.
- **Causa:** o handler processa tudo antes de responder e passa de 20 segundos.
- **Como detectar:** meça o tempo de resposta da rota. Veja as entregas no Dashboard.
- **Correção:** valide, grave o evento, responda `2xx` e processe depois, em fila.
- **Exemplo:** handler que envia e-mail e gera nota antes de responder leva 25 segundos. A Chargefy tenta de novo.
- **Fonte:** CF-WH.

### A-42. Regra presa ao status "Disponível" do legado

- **Sintoma:** comissões ou repasses internos nunca são liberados depois da virada.
- **Causa:** a regra antiga esperava o status 4 do legado. O par na Chargefy é outro evento.
- **Como detectar:** procure comparações com o status `4` e com `Disponível` no handler antigo.
- **Correção:** use o evento `transaction.paid`.
- **Exemplo:** antes, `status` igual a `4` liberava a comissão do vendedor. Depois, `transaction.paid` faz o mesmo.
- **Fonte:** PB-L1, `Conferir no original`. CF-OAS.

## 7. Limites da API

### A-43. Importação em paralelo estoura a rajada

- **Sintoma:** muitos `429` com `Retry-After` igual a `10`.
- **Causa:** 10 processos em paralelo passam de 40 chamadas em 10 segundos.
- **Como detectar:** conte os `429` no log do script.
- **Correção:** importe em série, com 500 milissegundos entre escritas. Respeite o `Retry-After`.
- **Exemplo:** 6.500 assinaturas a 120 por minuto levam 55 minutos, no mínimo. Paralelizar não baixa esse piso.
- **Fonte:** CF-RL.

### A-44. Consulta repetida ao mesmo pagamento

- **Sintoma:** `429` na tela que espera o Pix.
- **Causa:** a mesma leitura repetida passa de 12 por minuto.
- **Como detectar:** procure laços que consultam o mesmo `pi_*` em intervalo curto.
- **Correção:** espere o webhook `payment.intent.succeeded`. Se a tela precisar consultar, faça no máximo 1 leitura a cada 6 segundos.
- **Exemplo:** consulta a cada 2 segundos são 30 leituras por minuto do mesmo objeto.
- **Fonte:** CF-RL.

### A-45. Objeto da origem inteiro em `metadata`

- **Sintoma:** `400` com `param` em `metadata`.
- **Causa:** valor com mais de 500 caracteres, mais de 50 chaves ou objeto aninhado.
- **Como detectar:** valide o tamanho no `--dry-run`.
- **Correção:** guarde só as quatro chaves de rastreio. O objeto completo fica no arquivo de exportação, fora do Git.
- **Exemplo:** `metadata.source_id` igual a `SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E` tem 41 caracteres. O JSON da assinatura tem milhares.
- **Fonte:** CF-META.

### A-46. Atualização apaga os metadados de rastreio

- **Sintoma:** assinaturas migradas somem do filtro por `migration_batch`.
- **Causa:** uma atualização enviou `metadata` só com a chave nova. Em atualização, `metadata` substitui o objeto inteiro.
- **Como detectar:** procure `POST` de atualização com `metadata` parcial.
- **Correção:** leia o `metadata` atual, junte as chaves e envie tudo.
- **Exemplo:** enviar `{"plano_interno": "pro"}` remove `migrated_from`, `source_id`, `source_object` e `migration_batch`.
- **Fonte:** CF-META.

## 8. Plataformas e split

### A-47. Split em valor fixo

- **Sintoma:** não há como reproduzir o repasse de R$ 10,00 por venda.
- **Causa:** na origem, o split aceita `FIXED` e `PERCENTAGE`. Na Chargefy, a comissão de afiliado é em percentual, em basis points.
- **Como detectar:** procure `"method": "FIXED"` nas chamadas de split.
- **Correção:** converta para percentual com o usuário, ou faça o repasse fixo por fora.
- **Exemplo:** 15% vira `affiliate_fee_rate` igual a `1500`. O percentual incide sobre o valor líquido.
- **Fonte:** PB-10, `Conferir no original`. CF-AFF.

### A-48. Header `Organization` esquecido ou sobrando

- **Sintoma:** clientes da organização filha aparecem na organização da plataforma.
- **Causa:** com chave de plataforma, as chamadas em nome da filha pedem o header `Organization`. As rotas de organização não usam o header: a organização vem do corpo ou do `{id}` do caminho.
- **Como detectar:** confira o campo `organization` dos objetos criados no ensaio.
- **Correção:** envie o header em clientes, produtos, preços, assinaturas e pagamentos da filha. Não envie em `POST /v1/organizations`.
- **Exemplo:** `Organization: org_5Nq8rT2wX7mK4pV9` ao criar o cliente do vendedor.
- **Fonte:** CF-ORG, CF-OAS.

### A-49. Link de cadastro financeiro vencido

- **Sintoma:** o vendedor abre o link de cadastro e ele não funciona.
- **Causa:** a URL inicial da sessão de ativação expira em 60 segundos. Ela foi gerada em lote e enviada por e-mail.
- **Como detectar:** procure `POST /v1/activation-sessions` fora de uma rota de redirecionamento.
- **Correção:** o e-mail leva a uma rota do sistema do cliente. Essa rota cria a sessão e redireciona na hora.
- **Exemplo:** `https://app.example.com/vendedor/ativar` cria a sessão e responde `303` para a URL devolvida.
- **Fonte:** CF-ORG.

### A-50. `fee_plan` no sandbox

- **Sintoma:** `400` com `code` `livemode_mismatch` ao criar a organização filha em teste.
- **Causa:** `fee_plan` foi enviado com chave de teste.
- **Como detectar:** o ensaio em sandbox falha na primeira organização.
- **Correção:** envie `fee_plan` só em produção.
- **Exemplo:** corpo de teste com `document` `00000000000000` e `name`, sem `fee_plan`.
- **Fonte:** CF-OAS.

## 9. Operação e dados

### A-51. Token do legado em log

- **Sintoma:** o token da conta aparece em log de acesso e em ferramenta de monitoramento.
- **Causa:** o legado autentica com `email` e `token` na query string. A URL completa é gravada em log.
- **Como detectar:** procure `token=` nos logs e no código. Não copie o valor.
- **Correção:** avise o usuário e recomende rotacionar o token ao fim da migração. No código novo, a chave vai só no header.
- **Exemplo:** linha de log com `/v3/transactions/...?email=...&token=...`.
- **Fonte:** PB-L2, `Conferir no original`.

### A-52. Corpo da requisição em log

- **Sintoma:** CPF, e-mail e endereço de clientes aparecem no log da importação.
- **Causa:** o script registra o corpo enviado quando há erro.
- **Como detectar:** procure `console.log(body)`, `print(body)` e similares no script.
- **Correção:** registre só o status HTTP, `code`, `param` e `X-Request-Id`.
- **Exemplo:** linha correta: `erro subscription SUBS_0B1C... 400 parameter_invalid billing_cycle_anchor req_...`.
- **Fonte:** regra de segurança da skill.

### A-53. Caixa do mês da migração calculado pela regra antiga

- **Sintoma:** o financeiro esperava o dinheiro em uma data e ele chega em outra.
- **Causa:** o prazo de recebimento e as taxas mudam em relação à origem. A projeção usou a condição da origem.
- **Como detectar:** pergunte ao usuário se a condição da conta na Chargefy já foi conferida.
- **Correção:** a condição que vale está no Dashboard, em Configurações → Pagamentos → Taxas e juros. O usuário confirma com o time em `https://chargefy.io/conversar` antes da primeira coorte.
- **Exemplo:** item do checklist: "confirmei a condição de taxas e de recebimento da minha conta antes da primeira coorte".
- **Fonte:** `https://docs.chargefy.io/business-model/fees`.

### A-54. Origem desligada cedo demais

- **Sintoma:** uma disputa ou devolução de venda antiga não chega ao sistema.
- **Causa:** o handler e as credenciais da origem foram removidos junto com a última coorte.
- **Como detectar:** confira no plano a data do fim da janela de eventos tardios.
- **Correção:** mantenha o handler da origem até o fim da janela. `Sugestão inicial, ajuste com o usuário`: 120 dias depois da última venda na origem.
- **Exemplo:** última venda na origem em 2027-04-12. Handler desligado só depois de 2027-08-10.
- **Fonte:** regra do plano de virada.

### A-55. Devolução de venda antiga pedida na Chargefy

- **Sintoma:** `404` com `code` `resource_missing` ao devolver uma compra de antes da virada.
- **Causa:** o histórico não é importado. O pagamento antigo só existe na origem.
- **Como detectar:** o fluxo de devolução usa o ID do pedido sem olhar em qual plataforma ele nasceu.
- **Correção:** guarde a plataforma em cada pedido. Venda da origem é devolvida na origem. Venda da Chargefy, em `POST /v1/refunds`.
- **Exemplo:** pedido com `CHAR_` é devolvido em `POST https://api.pagseguro.com/charges/{charge_id}/cancel`. Pedido com `pi_*` é devolvido na Chargefy.
- **Fonte:** `https://docs.chargefy.io/migrate`. PB-08, `Conferir no original`.

## 10. Pendências deste arquivo

- P-04. `A confirmar` com o suporte do PagBank: o formato de `next_invoice_at`. Vale para A-04 e A-17.
- P-22. `A confirmar` com o produto da Chargefy: o que aparece na fatura do cartão do cliente final. Vale para A-34.
- P-23. `A confirmar` com o suporte do PagBank: o comportamento de uma assinatura suspensa. Vale para A-18, A-19 e A-20.
- P-24. `A confirmar` com o suporte do PagBank: o enum completo de `interval.unit`. Vale para A-21.
- P-25. `A confirmar` com o produto da Chargefy: cartão de débito aparece na página de taxas e não na página de meios de pagamento. Vale para A-32.
- P-26. `A confirmar` com o suporte do PagBank: os campos do cupom. Vale para A-22.
