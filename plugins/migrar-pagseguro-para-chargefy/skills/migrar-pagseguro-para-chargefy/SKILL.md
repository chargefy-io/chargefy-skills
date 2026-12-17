---
name: migrar-pagseguro-para-chargefy
description: "Migra um projeto que cobra pelo PagSeguro (hoje PagBank) para a Chargefy, em fases: inventário do código, mapeamento de objetos, status e webhooks, plano de virada por coortes, exportação e importação idempotente de clientes, planos e assinaturas (com o período já pago preservado) e conferência. Cobre API de Pedidos, Checkout PagBank, Link de Pagamento, API de Pagamento Recorrente, legado v2 e v3 (Checkout Transparente, pre-approvals, notificationCode), Connect e split. Use quando alguém quiser migrar, trocar, substituir ou sair do PagSeguro ou do PagBank, portar assinaturas dele, ou usar a Chargefy num projeto que já tem api.pagseguro.com, ws.pagseguro.uol.com.br, PagSeguroDirectPayment ou variáveis PAGSEGURO_* e PAGBANK_*, mesmo sem a palavra migração. Também em inglês: migrate from PagSeguro to Chargefy, migrate from PagBank, replace PagSeguro. Não use para integração nova com a Chargefy sem PagSeguro no projeto nem para outra plataforma de origem."
compatibility: "Formato Agent Skills: funciona no Claude Code e no Codex. Precisa de shell e de rede para api.chargefy.io e api.pagseguro.com."
metadata:
  version: "0.2.0"
---

# Migrar do PagSeguro (PagBank) para a Chargefy

Responda no idioma em que o usuário escrever.

Esta skill leva um projeto que cobra pelo PagSeguro (PagBank) a cobrar pela Chargefy, em fases e sem virada única. Este arquivo traz o roteiro. Os detalhes, campo a campo, ficam em `references/` e só precisam ser lidos na fase que os usa.

O PagSeguro hoje se chama PagBank. As referências usam os dois nomes para a mesma plataforma.

## Regras

- **Segredos.** Chaves ficam em variável de ambiente: `CHARGEFY_API_KEY` e `CHARGEFY_WEBHOOK_SECRET`, ou os nomes que o projeto já usa. Não peça chave na conversa, não imprima, não registre em log e não grave em arquivo versionado.
- **Sandbox primeiro.** A URL `https://api.chargefy.io/v1` é a mesma nos dois ambientes. Quem decide é a chave: `ch_test_...` ou `ch_live_...`. Confira o prefixo antes de cada execução.
- **Confirmação.** Peça confirmação explícita antes de escrever em produção na Chargefy e antes de cancelar, pausar ou alterar qualquer coisa no PagBank. Mostre antes a quantidade de registros, os valores e o ambiente.
- **Dados pessoais.** Tudo o que a migração gera fica em `migracao/`. Acrescente essa pasta ao `.gitignore` antes de criar o primeiro arquivo e apague as exportações ao final. Não cole registros de clientes na conversa além do necessário para depurar.
- **Cartão.** Nenhum script lê, grava ou transporta número de cartão, CVV ou validade.
- **Sem invenção.** As referências foram escritas a partir das documentações oficiais lidas em 2026-12-14. Campo, endpoint ou regra que não esteja nelas é `A confirmar`: pergunte ao usuário ou ao time da Chargefy em `https://chargefy.io/conversar`. Em divergência, vale a documentação oficial: `https://docs.chargefy.io` e o contrato `https://docs.chargefy.io/openapi.json`.
- **Taxas e prazo de recebimento.** Não cite números. Vale a condição da conta do usuário, visível no Dashboard em Configurações, Pagamentos, Taxas e juros.

## Antes de começar

Pergunte ao usuário, em uma rodada só, o que não está no código:

1. Volume: clientes, assinaturas ativas e cobranças por mês.
2. Meios de pagamento em uso: cartão (com ou sem parcelas), Pix, boleto.
3. Recorrência: planos, ciclos, período de teste, descontos, cobrança por uso.
4. Plataforma ou marketplace: quantos recebedores e qual a regra de divisão.
5. Cartões salvos: quantos clientes pagam com cartão guardado no PagBank.
6. Checkout: página própria, página hospedada, link de pagamento ou plugin de loja.
7. Contas e ambientes no PagBank: há mais de uma conta ou chave de produção?
8. Data desejada, janela de menor movimento e quem aprova cada virada.
9. Conta na Chargefy: já existe organização ativa e chave de teste?

Depois descubra no código. Faça o inventário com `references/inventario.md`. Ele só lê arquivos, não acessa a rede e mascara segredos.

Com o resultado, responda:

- **Geração da API.** Um projeto pode ter mais de uma ao mesmo tempo:
  - API de Pedidos (atual): `api.pagseguro.com`, `/orders`, `Authorization: Bearer`, IDs `ORDE_` e `CHAR_`, JSON com centavos inteiros.
  - Checkout PagBank e Link de Pagamento: `/checkouts`, IDs `CHEC_`.
  - API de Pagamento Recorrente: `api.assinaturas.pagseguro.com`, IDs `PLAN_`, `CUST_` e `SUBS_`. As páginas oficiais lidas só mostram o host de sandbox: para produção, use o host que o projeto já chama e registre no plano (pendência P-01).
  - Legado v2 e v3: `ws.pagseguro.uol.com.br`, `email` e `token` na query string, `notificationCode`, `PagSeguroDirectPayment`, formulário ou XML com valor em texto decimal.
  - Recorrência legada: `/pre-approvals` e `preApprovalCode`.
  - Connect: `connect.pagseguro.uol.com.br/oauth2/authorize`, `client_id` e `refresh_token`.
- **Unidade de valor.** `149.90` no legado; `14990` na API atual e na Chargefy.
- **IDs guardados.** Onde ficam os IDs e códigos do PagBank (tabelas, colunas, caches).
- **Notificações.** Quais o sistema trata, em qual formato (JSON atual ou `notificationCode` legado), e o que cada uma dispara.

## Fases

Trabalhe uma fase por vez e só avance quando o critério de pronto for cumprido. Coorte é o grupo de clientes que vira junto.

### Fase 1: Inventário

- Siga `references/inventario.md` e grave o resultado em `migracao/inventario.md`. Em monorepo, uma vez por serviço que cobra.
- Zero achados não prova ausência: a cobrança pode estar em plugin de loja, em outro repositório ou em ferramenta sem código. Pergunte onde a cobrança acontece.
- Classifique o projeto: venda avulsa, checkout hospedado ou link, assinatura, plataforma com divisão de valores, loja com plugin, app mobile. Sem assinatura, a fase 5 se resume a clientes. Com plugin de loja não há código para reescrever: confirme com a Chargefy se existe integração para a loja.
- **Pronto quando:** cada ponto de contato está listado com arquivo e linha e o usuário confirmou que a lista está completa.

### Fase 2: Mapeamento

- Para cada item do inventário, escreva o destino na Chargefy com `references/mapeamento-de-objetos.md` e `references/mapeamento-de-webhooks.md`.
- Leia `references/armadilhas.md` antes de escrever código.
- Liste o que não tem equivalente e proponha uma decisão por lacuna: adaptar, manter no PagBank por um tempo ou levar ao time da Chargefy.
- **Pronto quando:** nenhum item do inventário está sem destino ou sem decisão.

### Fase 3: Plano

- Escreva `migracao/plano-de-migracao.md` com: contexto e volumes, inventário, mapeamento, lacunas e decisões, coortes, critério de avanço e de volta atrás, responsáveis, datas e itens `A confirmar`.
- Monte as coortes, a antecedência mínima de cada uma e o caminho de volta com `references/plano-de-virada.md`.
- Decida com o usuário o que acontece com quem paga por cartão. Sem portabilidade de cartões, a assinatura importada nasce sem cartão e cada ciclo vira uma fatura com link de pagamento, enviada por e-mail, até o cliente cadastrar um cartão na Chargefy. Essa decisão define o aviso ao cliente e o tamanho das coortes.
- Migração parcial é um plano válido: vendas novas na Chargefy e base antiga no PagBank por um período, com data de revisão.
- **Pronto quando:** o usuário aprovou o plano.

### Fase 4: Sandbox

- Reescreva a integração atrás de uma configuração que escolhe o provedor por cliente ou por coorte. Não remova o código antigo agora: ele é o caminho de volta.
- A Chargefy não publica SDK de servidor: use HTTP direto. Para tipos em TypeScript, gere a partir do contrato com `npx openapi-typescript https://docs.chargefy.io/openapi.json -o src/chargefy-api.d.ts`.
- Teste em sandbox cada fluxo do inventário: cartão aprovado e recusado, Pix, boleto, parcelamento, reembolso, assinatura nova, falha de renovação e webhook com assinatura verificada. Cartão de teste: `4242 4242 4242 4242`.
- **Pronto quando:** todos os fluxos do inventário passam em sandbox e a rota de webhook rejeita assinatura inválida.

### Fase 5: Importação da base

- Exporte os dados com `references/exportacao-da-origem.md`. Os arquivos gravados em `migracao/` são a entrada da importação.
- Importe nesta ordem: clientes, produtos, preços e assinaturas. Em plataforma, as organizações vêm antes; se houver descontos, eles entram antes das assinaturas. Regras em `references/importacao-na-chargefy.md`.
- Não existe endpoint de importação em massa. A assinatura entra por `POST /v1/subscriptions` com `backdate_start_date` (início do período atual, no passado), `billing_cycle_anchor` (próxima cobrança, no futuro) e `proration_behavior: "none"`, para não cobrar de novo o período já pago.
- Cartões salvos seguem `references/cartoes-e-tokens.md`. A assinatura pode entrar sem cartão: não envie `default_payment_method` nem `collection_method`. Ela fica em `send_invoice` e a Chargefy cobra cada ciclo por fatura enviada ao cliente.
- Rode nesta sequência: simulação sem escrita, sandbox e, só então, produção com confirmação do usuário.
- Depois de cada lote, grave o relatório de verificação em `migracao/relatorio-<lote>.md`: contagem por objeto na origem e na Chargefy, soma do valor recorrente dos dois lados, assinaturas com data de próxima cobrança diferente, amostra conferida à mão e a explicação de cada divergência.
- **Pronto quando:** contagens, somas e datas de próxima cobrança batem com a origem e cada divergência tem explicação.

### Fase 6: Webhooks em paralelo

- Publique a rota de webhook da Chargefy ao lado da rota antiga. As duas ficam ativas até o desligamento e chamam a mesma regra de negócio.
- Converta cada evento com `references/mapeamento-de-webhooks.md`. A Chargefy segue o padrão Standard Webhooks: HMAC-SHA-256 sobre o corpo bruto, com os headers `webhook-id`, `webhook-timestamp` e `webhook-signature`.
- A entrega é pelo menos uma vez e sem ordem garantida: deduplique por `event.id` e decida pelo estado do objeto.
- O objeto do evento vem em `data.object`. Em `invoice.paid`, `data.object.subscription` é o ID da assinatura e `data.object.customer` o do cliente. Para saber até quando o acesso vale, leia a assinatura com `GET /v1/subscriptions/{id}` e use `current_period_end`.
- **Pronto quando:** o período combinado no plano passou sem evento perdido e a conciliação entre os dois lados fecha.

### Fase 7: Virada por coortes

- Uma coorte por vez, começando pela menor e de menor risco. Antes de cada uma: conferência da fase 5 limpa e confirmação do usuário.
- Uma assinatura só pode estar ativa para cobrança em um dos lados. Siga a sequência de `references/plano-de-virada.md`: importar, conferir, parar a cobrança no PagBank antes da data da próxima cobrança e conferir de novo.
- Parar a cobrança no PagBank gera evento de cancelamento ou de suspensão na rota antiga. Antes disso, faça o handler antigo ignorar toda assinatura que tem par no de-para, ou o cliente migrado perde o acesso.
- **Pronto quando:** a coorte passou um ciclo de cobrança na Chargefy dentro dos critérios do plano.

### Fase 8: Desligamento

- Só depois da última coorte estável e do prazo de reembolsos e disputas das vendas antigas.
- Mantenha acesso de leitura ao PagBank: pagamentos antigos não são importados.
- Remova código, variáveis e webhooks antigos e apague as exportações.
- **Pronto quando:** nenhuma chamada ao PagBank aparece em log por um ciclo completo e o usuário confirmou o encerramento.

## Convenções da importação

Use as mesmas em todos os scripts, para que a carga possa ser retomada e conferida:

- `Idempotency-Key`: `mig-pagseguro-<objeto>-<id na origem>`. A Chargefy guarda a chave por 24 horas.
- `metadata` de cada objeto criado: `migrated_from`, `source_id`, `source_object` e `migration_batch`.
- De-para de IDs em `migracao/de-para-ids.csv`, fora do Git, com o cabeçalho `objeto,id_origem,id_chargefy,status,lote,importado_em,observacao`. Depois das 24 horas, é ele que evita duplicata. Use um arquivo por ambiente: IDs de teste não valem em produção.
- Ao retomar um trabalho interrompido, leia o plano e o de-para antes de qualquer ação.

## Equivalências mais usadas

| No PagBank | Na Chargefy | Atenção |
| --- | --- | --- |
| Pedido `ORDE_` e cobrança `CHAR_` | `payment_intent` (`pi_`) e `charge` (`ch_`) | Não há objeto de pedido. O pedido fica no sistema do cliente. |
| QR Code Pix em `qr_codes` | Payment intent com `payment_method_types` igual a `["pix"]` | O código vale 15 minutos. |
| Boleto por `POST /orders` | Checkout hospedado ou fatura | O payment intent não cria boleto. |
| Checkout `CHEC_` e Link de Pagamento | `checkout_session` (`cs_`) e `payment_link` (`plink_`) | A sessão expira em 24 horas. |
| Assinante `CUST_` ou comprador | `customer` (`cus_`) | Documento único por organização. |
| Plano `PLAN_` | `product` (`prod_`) e `price` (`price_`) | O padrão de `type` é `one_time`. Envie `recurring`. |
| Assinatura `SUBS_` ou adesão legada | `subscription` (`sub_`) | Importe com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. |
| Cartão salvo `CARD_` | `payment_method` (`pm_`) | Não migra por API. |
| Devolução em `/charges/{id}/cancel` | `refund` (`re_`) | Boleto não é reembolsável pela API. |
| Chargeback `CBKS_` | `dispute` (`dp_`) | A disputa antiga termina no PagBank. |
| `notification_urls` e `notificationCode` | `webhook_endpoint` (`we_`) e eventos | Assinatura sobre o corpo bruto, lista explícita de eventos. |
| Connect e `splits` | Organização filha (`org_`) e `affiliates` | Comissão só em percentual. |
| `x-idempotency-key` | `Idempotency-Key` | Vale 24 horas. |
| Valor `149.90` no legado, `14990` na API atual | `14990` | Centavos inteiros. |

Tabela completa, campo a campo e status a status: `references/mapeamento-de-objetos.md`.

## O que não migra

- **Histórico** de pagamentos, faturas, reembolsos e disputas. Fica no PagBank para consulta e conciliação.
- **Cartões salvos.** Nenhuma chamada de API copia cartão de um provedor para outro, e a Chargefy não documenta publicamente a portabilidade de cofre. Não prometa que os cartões migram. Os dois caminhos (pedido de portabilidade com apoio do time da Chargefy, ou recadastro pelo cliente final) estão em `references/cartoes-e-tokens.md`. Enquanto o cartão não chega à Chargefy, a assinatura importada é cobrada por fatura enviada por e-mail: o usuário precisa saber disso antes de aprovar o plano.
- **Saldo, recebíveis e cobranças já emitidas.** Liquidam no PagBank.
- **Autorizações OAuth do Connect.** Cada vendedor refaz o cadastro financeiro na Chargefy.
- **Sem equivalente:** fluxo de 3DS, split em valor fixo e nome na fatura do cartão por cobrança.
- **Fora do escopo:** vendas presenciais e plugins de loja.

Fale com o time da Chargefy em `https://chargefy.io/conversar` quando houver cartões salvos em volume, plataforma com recebedores, base grande para importar (o limite é de 120 escritas por minuto por chave de organização) ou item `A confirmar` que trave o plano.

## Referências

| Arquivo | Leia quando |
| --- | --- |
| `references/inventario.md` | Fases 1 e 8: achar a integração no código, só lendo. |
| `references/mapeamento-de-objetos.md` | Fase 2: converter objetos, campos e status. |
| `references/mapeamento-de-webhooks.md` | Fases 2 e 6: converter eventos e trocar a verificação de assinatura. |
| `references/armadilhas.md` | Antes de escrever código, antes de cada importação e antes de cada virada. |
| `references/plano-de-virada.md` | Fases 3, 7 e 8: coortes, sequência de cada virada, volta atrás e desligamento. |
| `references/exportacao-da-origem.md` | Fase 5: extrair os dados do PagSeguro (PagBank). |
| `references/importacao-na-chargefy.md` | Fase 5: ordem, idempotência, de-para e assinatura com período preservado. |
| `references/cartoes-e-tokens.md` | Sempre que houver cartão salvo ou coleta de cartão no navegador. |
| `references/fontes.md` | Conferir de onde veio um fato e ver a lista completa de itens `A confirmar`. |

Para a API da Chargefy fora da migração (checkout, cobrança, assinaturas, plataformas), use as skills oficiais `chargefy`, `chargefy-payments`, `chargefy-billing` e `chargefy-platforms`, publicadas em `https://docs.chargefy.io/.well-known/skills/<nome>/SKILL.md`, ou o MCP `https://mcp.chargefy.io`. Nada nesta skill depende do MCP.
