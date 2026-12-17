# Armadilhas: Stripe para Chargefy

**Para que serve.** Listar os erros que mais custam caro nesta migração, com o sintoma e o que fazer.

**Quando ler.** Antes de escrever código (fase 2), antes de cada importação (fase 5) e antes de cada virada (fase 7).

## 1. Nomes iguais, plataformas diferentes

- **IDs com o mesmo prefixo.** `cus_`, `prod_`, `price_`, `sub_`, `pi_`, `pm_`, `ch_`, `re_` e `evt_` existem nas duas plataformas. Um ID da Stripe nunca vale na Chargefy. Localize registros pelo de-para (`migracao/de-para-ids.csv` ou a tabela equivalente no banco) e guarde o provedor em coluna própria.
- **`ch_` também começa chave secreta.** Na Chargefy, `ch_test_` e `ch_live_` são chaves. Um ID de cobrança nunca tem `test_` nem `live_` depois do prefixo.
- **Dois segredos `whsec_`.** Os segredos de webhook dos dois lados começam igual. Use variáveis com nomes diferentes e rotas separadas.
- **Fatura muda de prefixo.** `in_...` na Stripe, `inv_...` na Chargefy.

## 2. Formato das chamadas

- **Corpo.** A Stripe recebe form-encoded. A Chargefy recebe JSON.
- **Caminhos.** Underscore e barra viram hífen: `payment_intents` vira `/v1/payment-intents`, `checkout/sessions` vira `/v1/checkout-sessions`.
- **Datas.** Unix em segundos na Stripe. Texto ISO 8601 na Chargefy.
- **Campos renomeados.** `active` vira `is_active` em produtos; `product` vira `product_id` na criação do preço; `line_items[].price` vira `line_items[].price_id` em payment links; `mode` não é enviado no checkout.
- **Metadata.** Na Chargefy são até 50 chaves, com valor em texto de até 500 caracteres, e a atualização substitui o conjunto inteiro. Leia, altere e envie tudo de volta.
- **Sem SDK de servidor.** O pacote `stripe` não tem substituto: troque por chamadas HTTP.
- **Moeda.** Só `brl`. Qualquer objeto em outra moeda fica fora.

## 3. Importação

- **Datas da assinatura.** `backdate_start_date` é o início do período atual, não a data de criação. `billing_cycle_anchor` é o fim do período atual e precisa estar no futuro. Nas versões recentes da API da Stripe, o período fica em cada item (`items.data[].current_period_start` e `current_period_end`). Datas incoerentes devolvem `400`.
- **`proration_behavior: "none"`.** Sem ele, a Chargefy cobra o período que o cliente já pagou na Stripe.
- **Cliente sem e-mail.** A Stripe aceita; a Chargefy exige `email`. Decida antes da carga o que fazer com esses registros.
- **`pm_...` da Stripe.** Não envie como `default_payment_method`. A assinatura entra sem cartão e o cartão segue `references/cartoes-e-tokens.md`.
- **Um desconto por assinatura** e todos os itens com o mesmo intervalo. Assinatura fora dessa regra pede decisão do usuário.
- **Status que pedem decisão.** `past_due`, `unpaid`, `paused` e `incomplete` não entram sozinhos numa coorte. A tabela de tratamento está em `references/exportacao-da-origem.md`.
- **Cobrança pausada.** Com `pause_collection` na Stripe, importe como ativa e aplique `pause_collection` depois, por atualização.
- **Idempotência vale 24 horas.** Depois disso, quem evita duplicata é o de-para. Nunca reexecute uma carga sem ele.
- **Ritmo.** O limite é de 120 escritas por minuto por chave de organização. Calcule o tempo da carga antes de marcar a janela e respeite o `Retry-After` no `429`.

## 4. Webhooks

- **Trocar underscore por ponto não basta.** `customer.subscription.deleted` vira `subscription.canceled`, `invoice.payment_succeeded` vira `invoice.paid` e `payment_intent.payment_failed` vira `charge.failed`. A lista completa está em `references/mapeamento-de-webhooks.md`.
- **Verificação reescrita.** O código que valida `Stripe-Signature` não valida um evento da Chargefy: mudam os headers, o texto assinado, a codificação e o tratamento do segredo.
- **Corpo bruto.** A assinatura cobre o corpo como chegou. Reserializar o JSON invalida a verificação.
- **Sem wildcard.** Cada tipo de evento é listado no cadastro do endpoint.
- **Chave de deduplicação.** Grave a origem junto com o `id` do evento: os dois lados usam `evt_`.

## 5. Virada e cobrança em dobro

Uma assinatura só pode estar ativa para cobrança em um dos lados. A sequência de cada coorte, com prazos, critérios de parada e caminho de volta, está em `references/plano-de-virada.md`. Em resumo: importar, conferir, marcar `cancel_at_period_end: true` na Stripe antes do fim do período e só então avisar o cliente.

Cuidados:

- **O cancelamento na Stripe não pode cortar o acesso.** No fim do período a Stripe envia `customer.subscription.deleted`. No handler antigo, antes de revogar acesso, consulte o de-para: se a assinatura tem par no de-para (`importado` ou `verificado`), só registre.
- **Não desligue o endpoint da Stripe na virada.** Reembolsos, disputas e repasses das vendas antigas continuam gerando eventos lá.
- **Reembolso de venda antiga** é feito na Stripe, não na Chargefy.
- **E-mails automáticos.** Confira no painel da Stripe quais avisos ao cliente estão ligados (renovação, falha de pagamento, cartão a vencer), para o cliente não receber aviso das duas plataformas.
- **Volta atrás.** Enquanto o período não termina, desfazer é reverter `cancel_at_period_end` na Stripe para o valor original e cancelar a assinatura importada na Chargefy. Depois do fim do período a assinatura da Stripe não volta.
