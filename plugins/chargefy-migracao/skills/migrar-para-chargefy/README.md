# Como usar: migrar para a Chargefy

Guia rápido para quem vai rodar esta skill no próprio projeto. O roteiro que o agente segue está em `SKILL.md`.

## O que ela faz

Conduz o agente de código (Claude Code, Codex ou ChatGPT) na migração de um projeto que cobra por outro gateway para a Chargefy, em oito fases e sem virada única. As assinaturas entram na Chargefy com o período já pago preservado: o cliente não é cobrado de novo pelo que já pagou.

Origens cobertas: Stripe, Pagar.me, PagSeguro (PagBank), Mercado Pago, Iugu e Vindi.

## Tenha em mãos

- O repositório do projeto que cobra pela origem, aberto no agente.
- Uma conta na Chargefy com chave de teste (`ch_test_...`) na variável de ambiente `CHARGEFY_API_KEY`.
- Uma chave da origem só de leitura, quando a origem oferece, em variável de ambiente, para a exportação.
- Os números do negócio: clientes, assinaturas ativas, meios de pagamento em uso e quem aprova cada virada.

## Dados e serviços externos

A skill não declara conectores. Ela roda no agente do usuário, com as chaves dele, e fala com estes serviços:

| Serviço | O que a skill faz | Dados envolvidos |
| --- | --- | --- |
| API da origem (`api.stripe.com`, `api.pagar.me`, `api.pagseguro.com` e `ws.pagseguro.uol.com.br`, `api.mercadopago.com`, `api.iugu.com`, `app.vindi.com.br`) | Lê a base para a exportação. Só altera algo na origem, como parar a cobrança de uma assinatura, com confirmação do usuário. | Clientes (nome, e-mail, documento, telefone, endereço), produtos, preços e assinaturas. Nunca número de cartão. |
| API da Chargefy (`api.chargefy.io`) | Cria clientes, produtos, preços, descontos e assinaturas na conta do próprio usuário. Escrita em produção só com confirmação. | Os mesmos registros, que passam a viver na conta Chargefy do usuário, sob a política de privacidade em `https://chargefy.io/privacy`. |
| GitHub (`raw.githubusercontent.com`) | Baixa os arquivos de detalhe desta skill, na versão fixada. | Nenhum dado do usuário é enviado. |

As exportações ficam em `migracao/`, na máquina do usuário e fora do Git, e são apagadas ao final da migração. A Chargefy não recebe nada da skill além do que o usuário importa na própria conta.

## Instalar

A skill vem no plugin `chargefy-migracao`, publicado em `https://github.com/chargefy-io/chargefy-skills`.

```bash
# Claude Code
claude plugin marketplace add chargefy-io/chargefy-skills
claude plugin install chargefy-migracao@chargefy

# Codex
codex plugin marketplace add chargefy-io/chargefy-skills

# Qualquer agente compatível com Agent Skills
npx skills add chargefy-io/chargefy-skills --skill migrar-para-chargefy
```

No Codex, depois de adicionar o marketplace, instale o plugin `chargefy-migracao` pela lista de plugins.

## Chamar

- Claude Code: `/chargefy-migracao:migrar-para-chargefy`
- Codex: digite `$` e escolha `migrar-para-chargefy`, ou escolha em `/skills`
- Ou peça em texto: "quero migrar da Stripe para a Chargefy".

Pedidos úteis no meio do caminho:

- "Faça só o inventário e me diga o tamanho da migração."
- "Monte as coortes e me mostre o calendário da virada."
- "Continue a migração de onde parou."

## O que esperar

| Fase | O que o agente faz | O que ele pede a você |
| --- | --- | --- |
| 1. Inventário | Busca no código, só lendo, e lista onde o projeto fala com a origem. | Responder as perguntas iniciais e confirmar a lista. |
| 2. Mapeamento | Mostra o destino de cada item na Chargefy e o que não tem equivalente. | Decidir cada lacuna. |
| 3. Plano | Escreve `migracao/plano-de-migracao.md`, com coortes, datas e caminho de volta. | Decidir o que acontece com quem paga por cartão e aprovar o plano. |
| 4. Sandbox | Reescreve a integração e testa com a chave de teste. | Revisar o resultado. |
| 5. Importação | Exporta os dados da origem, importa clientes, preços e assinaturas e grava a conferência de cada lote. | Confirmar antes de qualquer escrita em produção. |
| 6. Webhooks | Publica a rota da Chargefy ao lado da antiga. | Cadastrar o endpoint e guardar o segredo. |
| 7. Virada | Vira uma coorte de clientes por vez e encerra a cobrança dela na origem. | Confirmar cada coorte e avisar os clientes. |
| 8. Desligamento | Remove o código e os webhooks antigos. | Confirmar o encerramento. |

## O que fica no seu projeto

Tudo em `migracao/`, que a skill põe no `.gitignore`:

- `inventario.md`: onde o projeto fala com a origem.
- `plano-de-migracao.md`: o plano que você aprovou.
- `de-para-ids.csv`: a tabela que liga cada ID antigo ao novo. É ela que permite parar e retomar sem duplicar nada.
- `relatorio-<lote>.md`: a conferência de cada lote importado.
- As exportações da origem, apagadas no fim.

## O que ela não faz

- Não copia cartões salvos. Os caminhos são pedir a portabilidade com apoio do time da Chargefy ou recadastrar o cartão pelo cliente. Até o cartão chegar à Chargefy, quem pagava por cartão recebe a cobrança de cada ciclo por fatura no e-mail.
- Não importa histórico de pagamentos e faturas. Ele continua na origem.
- Não escreve em produção nem altera nada na origem sem a sua confirmação.
- Não informa taxas nem prazo de recebimento: valem as condições da sua conta.
- Não migra preço, cupom ou assinatura em moeda diferente de `brl`.

## Arquivos da skill

| Arquivo | Para quê |
| --- | --- |
| `SKILL.md` | Roteiro das oito fases, igual para toda origem. É o que o agente lê primeiro. |
| `origens/<origem>.md` | Ficha de cada origem: sinais no código, inventário, equivalências e o que não migra. |
| `referencias/<origem>/` | Detalhe campo a campo de cada fase. Vem junto em alguns pacotes; nos outros, o agente lê do GitHub, na versão fixada no `SKILL.md`. |

## Ajuda

Time da Chargefy: `https://chargefy.io/conversar`. Documentação: `https://docs.chargefy.io`.
