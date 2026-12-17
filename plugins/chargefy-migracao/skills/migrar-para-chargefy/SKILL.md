---
name: migrar-para-chargefy
description: "Migra para a Chargefy um projeto que cobra por outro gateway, em oito fases: inventário do código, mapeamento, plano de virada por coortes, sandbox, importação idempotente de clientes, produtos, preços e assinaturas com o período já pago preservado, webhooks em paralelo, virada e desligamento. Origens: Stripe, Pagar.me, PagSeguro (PagBank), Mercado Pago, Iugu e Vindi. Use quando alguém quiser migrar, trocar ou sair de um desses gateways, ou usar a Chargefy num projeto que já tem stripe, `@stripe/stripe-js`, pagarme, tokenizecard.js, api.pagseguro.com, PagSeguroDirectPayment, mercadopago, sdk.mercadopago.com, iugu, iugu.js, app.vindi.com.br ou variáveis STRIPE_*, PAGARME_*, PAGSEGURO_*, PAGBANK_*, MP_*, MERCADOPAGO_*, IUGU_* e VINDI_*, mesmo sem a palavra migração. Em inglês: migrate to Chargefy, replace Stripe, switch payment provider. Não use para integração nova sem gateway anterior."
compatibility: "Formato Agent Skills: funciona no Claude Code, no Codex e no ChatGPT. Precisa de shell e de rede para api.chargefy.io e para a API da origem."
metadata:
  version: "0.3.0"
---

# Migrar para a Chargefy

Responda no idioma em que o usuário escrever.

Esta skill leva um projeto que cobra por outro gateway a cobrar pela Chargefy, em fases e sem virada única. Este arquivo traz o roteiro, igual para toda origem. O que muda de uma origem para outra fica na ficha dela, em `origens/`. O detalhe campo a campo fica nos arquivos de detalhe de cada origem e só precisa ser lido na fase que o usa.

## Origens

| Origem | Ficha |
| --- | --- |
| Stripe | `origens/stripe.md` |
| Pagar.me (Core v5 e legado v1 a v4) | `origens/pagarme.md` |
| PagSeguro, hoje PagBank (API atual e legado v2 e v3) | `origens/pagseguro.md` |
| Mercado Pago | `origens/mercadopago.md` |
| Iugu | `origens/iugu.md` |
| Vindi (Vindi Recorrência, Vindi Pagamentos, antiga Yapay) | `origens/vindi.md` |

Identifique a origem pelo pedido do usuário ou pelos sinais no código listados em cada ficha, e leia a ficha antes da fase 1. Com mais de uma origem no mesmo projeto, trate cada uma como uma migração, com plano e de-para próprios. Origem fora da tabela não tem ficha: diga isso ao usuário e ofereça o contato do time da Chargefy em `https://chargefy.io/conversar`.

## Arquivos de detalhe

Cada origem tem os mesmos arquivos de detalhe: `mapeamento-de-objetos.md`, `mapeamento-de-webhooks.md`, `armadilhas.md`, `exportacao-da-origem.md`, `importacao-na-chargefy.md`, `cartoes-e-tokens.md` e `plano-de-virada.md`. Algumas têm também `fontes.md` e `marketplace-e-split.md`. A ficha diz quando ler cada um.

Leia de `referencias/<origem>/<arquivo>` ao lado deste `SKILL.md`, quando o pacote os traz. Se a pasta não existir, leia de:

```text
https://raw.githubusercontent.com/chargefy-io/chargefy-skills/v0.3.0/referencias/<origem>/<arquivo>
```

O endereço está fixado na versão desta skill: não troque `v0.3.0` por `main`. Se nenhum dos dois caminhos estiver disponível, siga com a ficha e o roteiro, que bastam até a fase 4, e avise o usuário de que as fases 5 em diante pedem o detalhe.

## Regras

- **Segredos.** Chaves ficam em variável de ambiente: `CHARGEFY_API_KEY` e `CHARGEFY_WEBHOOK_SECRET`, ou os nomes que o projeto já usa. Não peça chave na conversa, não imprima, não registre em log e não grave em arquivo versionado.
- **Sandbox primeiro.** A URL `https://api.chargefy.io/v1` é a mesma nos dois ambientes. Quem decide é a chave: `ch_test_...` ou `ch_live_...`. Confira o prefixo antes de cada execução.
- **Confirmação.** Peça confirmação explícita antes de escrever em produção na Chargefy e antes de cancelar, pausar ou alterar qualquer coisa na origem. Mostre antes a quantidade de registros, os valores e o ambiente.
- **Dados pessoais.** Tudo o que a migração gera fica em `migracao/`. Acrescente essa pasta ao `.gitignore` antes de criar o primeiro arquivo e apague as exportações ao final. Não cole registros de clientes na conversa além do necessário para depurar.
- **Cartão.** Nenhum script lê, grava ou transporta número de cartão, CVV ou validade.
- **Sem invenção.** As fichas e os arquivos de detalhe foram escritos a partir das documentações oficiais lidas em 2026-12-14. Campo, endpoint ou regra que não esteja neles é `A confirmar`: pergunte ao usuário ou ao time da Chargefy em `https://chargefy.io/conversar`. Em divergência, vale a documentação oficial: `https://docs.chargefy.io` e o contrato `https://docs.chargefy.io/openapi.json`.
- **Taxas e prazo de recebimento.** Não cite números. Vale a condição da conta do usuário, visível no Dashboard em Configurações, Pagamentos, Taxas e juros.

## Antes de começar

Pergunte ao usuário, em uma rodada só, o que não está no código:

1. Volume: clientes, assinaturas ativas e cobranças por mês.
2. Meios de pagamento em uso: cartão (com ou sem parcelas), Pix, boleto.
3. Recorrência: planos, ciclos, período de teste, descontos, cobrança por uso.
4. Plataforma ou marketplace: quantos recebedores e qual a regra de divisão.
5. Cartões salvos: quantos clientes pagam com cartão guardado na origem.
6. Checkout: página própria, página hospedada, link de pagamento ou plugin de loja.
7. Contas e ambientes na origem: há mais de uma conta ou chave de produção?
8. Data desejada, janela de menor movimento e quem aprova cada virada.
9. Conta na Chargefy: já existe organização ativa e chave de teste?

Depois descubra no código com o inventário da ficha. Ele só lê arquivos, não acessa a rede e mascara segredos. Com o resultado, responda o que a ficha pede na seção "Depois do inventário".

## Fases

Trabalhe uma fase por vez e só avance quando o critério de pronto for cumprido. Coorte é o grupo de clientes que vira junto.

### Fase 1: Inventário

- Siga a seção "Inventário" da ficha e grave o resultado em `migracao/inventario.md`. Em monorepo, uma vez por serviço que cobra.
- Zero achados não prova ausência: a cobrança pode estar em plugin de loja, em outro repositório ou em ferramenta sem código. Pergunte onde a cobrança acontece.
- Classifique o projeto: venda avulsa, checkout hospedado ou link, assinatura, plataforma com divisão de valores, loja com plugin, app mobile. Sem assinatura, a fase 5 se resume a clientes. Com plugin de loja não há código para reescrever: confirme com a Chargefy se existe integração para a loja.
- **Pronto quando:** cada ponto de contato está listado com arquivo e linha e o usuário confirmou que a lista está completa.

### Fase 2: Mapeamento

- Para cada item do inventário, escreva o destino na Chargefy com as equivalências da ficha e os detalhes `mapeamento-de-objetos.md` e `mapeamento-de-webhooks.md`.
- Leia o detalhe `armadilhas.md` antes de escrever código.
- Liste o que não tem equivalente e proponha uma decisão por lacuna: adaptar, manter na origem por um tempo ou levar ao time da Chargefy.
- **Pronto quando:** nenhum item do inventário está sem destino ou sem decisão.

### Fase 3: Plano

- Escreva `migracao/plano-de-migracao.md` com: contexto e volumes, inventário, mapeamento, lacunas e decisões, coortes, critério de avanço e de volta atrás, responsáveis, datas e itens `A confirmar`.
- Monte as coortes, a antecedência mínima de cada uma e o caminho de volta com o detalhe `plano-de-virada.md`.
- Decida com o usuário o que acontece com quem paga por cartão. Sem portabilidade de cartões, a assinatura importada nasce sem cartão e cada ciclo vira uma fatura com link de pagamento, enviada por e-mail, até o cliente cadastrar um cartão na Chargefy. Essa decisão define o aviso ao cliente e o tamanho das coortes.
- Migração parcial é um plano válido: vendas novas na Chargefy e base antiga na origem por um período, com data de revisão.
- **Pronto quando:** o usuário aprovou o plano.

### Fase 4: Sandbox

- Reescreva a integração atrás de uma configuração que escolhe o provedor por cliente ou por coorte. Não remova o código antigo agora: ele é o caminho de volta.
- A Chargefy não publica SDK de servidor: use HTTP direto. Para tipos em TypeScript, gere a partir do contrato com `npx openapi-typescript https://docs.chargefy.io/openapi.json -o src/chargefy-api.d.ts`.
- Teste em sandbox cada fluxo do inventário: cartão aprovado e recusado, Pix, boleto, parcelamento, reembolso, assinatura nova, falha de renovação e webhook com assinatura verificada. Cartão de teste: `4242 4242 4242 4242`.
- **Pronto quando:** todos os fluxos do inventário passam em sandbox e a rota de webhook rejeita assinatura inválida.

### Fase 5: Importação da base

- Exporte os dados com o detalhe `exportacao-da-origem.md`. Os arquivos gravados em `migracao/` são a entrada da importação.
- Importe nesta ordem: clientes, produtos, preços e assinaturas. Em plataforma, as organizações vêm antes; se houver descontos, eles entram antes das assinaturas. Regras no detalhe `importacao-na-chargefy.md`.
- Não existe endpoint de importação em massa. A assinatura entra por `POST /v1/subscriptions` com `backdate_start_date` (início do período atual, no passado), `billing_cycle_anchor` (próxima cobrança, no futuro) e `proration_behavior: "none"`, para não cobrar de novo o período já pago.
- Cartões salvos seguem o detalhe `cartoes-e-tokens.md`. A assinatura pode entrar sem cartão: não envie `default_payment_method` nem `collection_method`. Ela fica em `send_invoice` e a Chargefy cobra cada ciclo por fatura enviada ao cliente.
- Rode nesta sequência: simulação sem escrita, sandbox e, só então, produção com confirmação do usuário.
- Depois de cada lote, grave o relatório de verificação em `migracao/relatorio-<lote>.md`: contagem por objeto na origem e na Chargefy, soma do valor recorrente dos dois lados, assinaturas com data de próxima cobrança diferente, amostra conferida à mão e a explicação de cada divergência.
- **Pronto quando:** contagens, somas e datas de próxima cobrança batem com a origem e cada divergência tem explicação.

### Fase 6: Webhooks em paralelo

- Publique a rota de webhook da Chargefy ao lado da rota antiga. As duas ficam ativas até o desligamento e chamam a mesma regra de negócio.
- Converta cada evento com o detalhe `mapeamento-de-webhooks.md`. A Chargefy segue o padrão Standard Webhooks: HMAC-SHA-256 sobre o corpo bruto, com os headers `webhook-id`, `webhook-timestamp` e `webhook-signature`.
- A entrega é pelo menos uma vez e sem ordem garantida: deduplique por `event.id` e decida pelo estado do objeto.
- O objeto do evento vem em `data.object`. Em `invoice.paid`, `data.object.subscription` é o ID da assinatura e `data.object.customer` o do cliente. Para saber até quando o acesso vale, leia a assinatura com `GET /v1/subscriptions/{id}` e use `current_period_end`.
- **Pronto quando:** o período combinado no plano passou sem evento perdido e a conciliação entre os dois lados fecha.

### Fase 7: Virada por coortes

- Uma coorte por vez, começando pela menor e de menor risco. Antes de cada uma: conferência da fase 5 limpa e confirmação do usuário.
- Uma assinatura só pode estar ativa para cobrança em um dos lados. Siga a sequência do detalhe `plano-de-virada.md`: importar, conferir, parar a cobrança na origem antes da data da próxima cobrança e conferir de novo.
- Parar a cobrança na origem gera evento de cancelamento ou de suspensão na rota antiga. Antes disso, faça o handler antigo ignorar toda assinatura que tem par no de-para, ou o cliente migrado perde o acesso.
- **Pronto quando:** a coorte passou um ciclo de cobrança na Chargefy dentro dos critérios do plano.

### Fase 8: Desligamento

- Só depois da última coorte estável e do prazo de reembolsos e disputas das vendas antigas.
- Mantenha acesso de leitura à origem: pagamentos antigos não são importados.
- Remova código, variáveis e webhooks antigos e apague as exportações. Refaça o inventário da ficha para confirmar que não sobrou nada.
- **Pronto quando:** nenhuma chamada à origem aparece em log por um ciclo completo e o usuário confirmou o encerramento.

## Convenções da importação

Use as mesmas em todos os scripts, para que a carga possa ser retomada e conferida:

- `Idempotency-Key`: `mig-<origem>-<objeto>-<id na origem>`, com o código da origem que a ficha indica. A Chargefy guarda a chave por 24 horas. Para reenviar um objeto corrigido dentro desse prazo, use o sufixo de revisão descrito no detalhe `importacao-na-chargefy.md`.
- `metadata` de cada objeto criado: `migrated_from`, `source_id`, `source_object` e `migration_batch`.
- De-para de IDs em `migracao/de-para-ids.csv`, fora do Git, com o cabeçalho `objeto,id_origem,id_chargefy,status,lote,importado_em,observacao`. Depois das 24 horas, é ele que evita duplicata. Use um arquivo por ambiente: IDs de teste não valem em produção.
- Ao retomar um trabalho interrompido, leia o plano e o de-para antes de qualquer ação.

## O que não migra, em toda origem

- **Histórico** de pagamentos, faturas, reembolsos e disputas. Fica na origem para consulta e conciliação.
- **Cartões salvos.** Nenhuma chamada de API copia cartão de um provedor para outro, e a Chargefy não documenta publicamente a portabilidade de cofre. Não prometa que os cartões migram. Os dois caminhos (pedido de portabilidade com apoio do time da Chargefy, ou recadastro pelo cliente final) estão no detalhe `cartoes-e-tokens.md`. Enquanto o cartão não chega à Chargefy, a assinatura importada é cobrada por fatura enviada por e-mail: o usuário precisa saber disso antes de aprovar o plano.
- **Saldo, recebíveis e cobranças já emitidas.** Liquidam na origem.
- **Moeda.** A Chargefy só processa `brl`. Preço, cupom ou assinatura em outra moeda não tem destino.

O que mais não migra depende da origem e está na ficha. Fale com o time da Chargefy em `https://chargefy.io/conversar` quando houver cartões salvos em volume, plataforma com recebedores, base grande para importar (o limite é de 120 escritas por minuto por chave de organização) ou item `A confirmar` que trave o plano.

Para a API da Chargefy fora da migração (checkout, cobrança, assinaturas, plataformas), use as skills oficiais `chargefy`, `chargefy-payments`, `chargefy-billing` e `chargefy-platforms`, publicadas em `https://docs.chargefy.io/.well-known/skills/<nome>/SKILL.md`, ou o MCP `https://mcp.chargefy.io`. Nada nesta skill depende do MCP.
