# Plano de virada: da Stripe para a Chargefy

**Para que serve.** Definir a ordem em que a cobrança sai da Stripe: como montar as coortes, a sequência de cada virada, quando parar, como voltar e quando desligar a Stripe.

**Quando ler.** Na fase 3 (plano), para montar coortes e datas. Na fase 7 (virada por coortes), antes e depois de cada coorte. Na fase 8 (desligamento), antes de remover qualquer coisa da Stripe.

## 1. Regras

- Cada assinatura tem um provedor dono por vez. Guarde o dono no banco do projeto (`stripe` ou `chargefy`) e faça cada handler ignorar o que é do outro.
- Vendas novas viram primeiro: assinatura criada depois da data de corte já nasce na Chargefy e não entra em coorte.
- A assinatura existente é importada, conferida e só então marcada para terminar na Stripe. Marcar antes de conferir pode deixar o cliente sem cobrança nos dois lados.
- Número sem fonte em documentação está marcado como `Sugestão inicial, ajuste com o usuário`.

## 2. Antes da primeira coorte

Todos os itens precisam de um "sim" registrado no plano.

| Item | Como conferir |
| --- | --- |
| Todos os fluxos do inventário passam em sandbox | Registro da fase 4 no plano |
| Ensaio da importação em sandbox sem divergência | `migracao/relatorio-<lote>.md` do ensaio |
| Produtos, preços e descontos criados em produção | Linhas no de-para de produção |
| Endpoint de webhook de produção cadastrado, com segredo próprio | `GET /v1/webhook-endpoints` com a chave de produção |
| Handler da Stripe ignora assinatura que tem par no de-para | Em modo de teste, cancele na Stripe uma assinatura importada e veja que o acesso continua |
| Decisão sobre cartões registrada: portabilidade pedida ou recadastro pelo cliente | Plano, com `references/cartoes-e-tokens.md` |
| Texto do aviso ao cliente aprovado pelo usuário | Plano |
| Condição de taxas e de recebimento da conta confirmada pelo usuário | Dashboard da Chargefy |
| Checklist de produção da Chargefy lido | `https://docs.chargefy.io/go-live-checklist` |

## 3. Como montar as coortes

- Use critério objetivo, tirado da exportação: mesmo intervalo de cobrança, mesmo meio de pagamento e fim do período atual dentro de uma janela de datas. Dois agentes com o mesmo arquivo montam a mesma coorte.
- Entram só assinaturas `active`, sem `cancel_at_period_end`, sem fatura em aberto e em `brl`. As `trialing` formam coorte própria, importada com `trial_end`. As `past_due`, `unpaid`, `paused` e `incomplete` ficam fora até a decisão do usuário (tabela em `references/exportacao-da-origem.md`).
- Coorte 0: de 5 a 20 assinaturas de contas internas ou de clientes avisados. As seguintes crescem aos poucos. `Sugestão inicial, ajuste com o usuário`.

Antecedência mínima entre a importação e o fim do período atual:

```text
antecedência = dias de emissão da fatura + janela de recadastro do cartão + margem de conferência
```

| Parcela | Valor | Origem do número |
| --- | --- | --- |
| Dias de emissão da fatura | 0 a 30; padrão 3 | Configuração da Chargefy para assinatura sem cartão |
| Janela de recadastro do cartão | 14 dias | `Sugestão inicial, ajuste com o usuário` |
| Margem de conferência | 2 dias | `Sugestão inicial, ajuste com o usuário` |

Com esses valores, uma assinatura paga com cartão precisa de 19 dias de antecedência (3 + 14 + 2). A assinatura cujo período termina antes disso fica para o ciclo seguinte: ela renova na Stripe mais uma vez e entra em uma coorte posterior. Em plano anual, essa conta define em que mês cada assinatura vira.

## 4. Sequência de uma coorte

Para cada assinatura, nesta ordem. Todo passo que escreve em produção pede a confirmação do usuário.

1. **Releia na Stripe.** `GET https://api.stripe.com/v1/subscriptions/{id}`. Confirme `status` igual a `active`, o fim do período atual igual ao da exportação e nenhuma fatura em aberto. Guarde o valor original de `cancel_at_period_end`. Quem mudou sai da coorte.
2. **Importe na Chargefy.** `POST /v1/subscriptions` com `backdate_start_date` (início do período atual), `billing_cycle_anchor` (fim do período atual) e `proration_behavior: "none"`. Nada é cobrado.
3. **Confira.** `status` igual a `active`, `current_period_end` igual ao fim do período na Stripe, `latest_invoice` nulo e valor dos itens igual. Grave `verificado` no de-para. Uma divergência para a assinatura e não toca na Stripe.
4. **Troque o dono no banco do projeto** para `chargefy`, só nas linhas `verificado`.
5. **Marque o fim na Stripe.** `POST https://api.stripe.com/v1/subscriptions/{id}` com `cancel_at_period_end=true`. A Stripe não gera a próxima fatura e encerra a assinatura no fim do período, que é o instante da primeira cobrança na Chargefy.
6. **Confirme.** Releia a assinatura na Stripe e confira `cancel_at_period_end` verdadeiro.
7. **Avise o cliente**, com o link de recadastro do cartão quando for o caso. A frase "você não será cobrado duas vezes" só é verdadeira depois do passo 6.
8. **Acompanhe o primeiro ciclo.** Para assinatura sem cartão, a Chargefy emite a fatura antes da data, com a antecedência da seção 3. Na data, a Stripe envia `customer.subscription.deleted`, que o handler antigo só registra. Feche a coorte com o `invoice.paid` ou o `invoice.payment.failed` de cada assinatura e grave `migracao/relatorio-<lote>.md`.

Prazo do passo 5: no mesmo dia do passo 3 e sempre antes do fim do período atual. Entre o passo 3 e o passo 5 a assinatura está ativa dos dois lados: se o período terminar nesse intervalo, as duas plataformas cobram.

## 5. Critérios de avanço e de parada

A coorte seguinte começa quando:

- 100% das linhas da coorte estão em `verificado`.
- Nenhuma assinatura da coorte está sem `cancel_at_period_end` na Stripe depois do passo 6.
- Não há evento da Chargefy sem tratamento nem falha de verificação de webhook no período.
- As primeiras renovações foram pagas em proporção próxima à da mesma coorte na Stripe. Limite: até 5 pontos percentuais abaixo. `Sugestão inicial, ajuste com o usuário`.

Pare tudo e investigue quando houver:

- Uma única cobrança em dobro.
- Um cliente migrado que perdeu o acesso.
- Divergência de data ou de valor em mais de 1% da coorte. `Sugestão inicial, ajuste com o usuário`.

## 6. Como voltar

| Momento | O que fazer |
| --- | --- |
| Antes do passo 5 | Cancele a assinatura importada na Chargefy com `DELETE /v1/subscriptions/{id}`, grave `revertido` no de-para e devolva o dono para `stripe`. |
| Depois do passo 5 e antes do fim do período | Devolva `cancel_at_period_end` ao valor guardado no passo 1, confirme na Stripe e só então cancele a importada na Chargefy. |
| Depois do fim do período | A assinatura da Stripe terminou e não volta. Voltar é criar uma assinatura nova na Stripe, com o cartão que continua salvo no cliente de lá. Decida caso a caso com o usuário. |

O `DELETE` na Chargefy dispara `subscription.canceled`. Durante a volta, o handler novo não pode revogar o acesso de quem voltou para a Stripe. Detalhes em `references/importacao-na-chargefy.md`, seção 11.

## 7. Desligamento da Stripe

- Só depois da última coorte estável e do prazo de reembolsos e disputas das vendas antigas. O prazo de disputa depende da bandeira: confirme com o usuário e registre a data no plano.
- Mantenha o endpoint de webhook da Stripe ativo até lá. Reembolsos, disputas e repasses das vendas antigas continuam chegando por ele.
- Antes de remover a chave, confira que não sobrou assinatura cobrável: `GET https://api.stripe.com/v1/subscriptions` com `status=active`, depois `trialing` e `past_due`, devolve lista vazia nos três casos.
- Guarde as exportações que a contabilidade pedir e apague o resto. Encerrar a conta da Stripe é decisão do usuário.
