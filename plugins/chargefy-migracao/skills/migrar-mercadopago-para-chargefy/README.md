# Como usar: migrar do Mercado Pago para a Chargefy

Guia rápido para quem vai rodar esta skill no próprio projeto. O roteiro que o agente segue está em `SKILL.md`.

## O que ela faz

Conduz o agente de código (Claude Code ou Codex) na migração de um projeto que cobra pelo Mercado Pago para a Chargefy, em oito fases e sem virada única. As assinaturas entram na Chargefy com o período já pago preservado: o cliente não é cobrado de novo pelo que já pagou.

## Tenha em mãos

- O repositório do projeto que cobra pelo Mercado Pago, aberto no Claude Code ou no Codex.
- Uma conta na Chargefy com chave de teste (`ch_test_...`) na variável de ambiente `CHARGEFY_API_KEY`.
- O Access Token do Mercado Pago em variável de ambiente, para a exportação, e a lista de e-mails dos assinantes tirada do seu banco: a API do Mercado Pago não devolve o e-mail na assinatura.
- Os números do negócio: clientes, assinaturas ativas, meios de pagamento em uso e quem aprova cada virada.

## Instalar

As seis skills de migração vêm juntas no plugin `chargefy-migracao`, publicado em `https://github.com/chargefy-io/chargefy-skills`.

```bash
# Claude Code
claude plugin marketplace add chargefy-io/chargefy-skills
claude plugin install chargefy-migracao@chargefy

# Codex
codex plugin marketplace add chargefy-io/chargefy-skills

# Qualquer agente compatível com Agent Skills, só esta skill
npx skills add chargefy-io/chargefy-skills --skill migrar-mercadopago-para-chargefy
```

No Codex, depois de adicionar o marketplace, instale o plugin `chargefy-migracao` pela lista de plugins.

Sem plugin, copie a pasta da skill para o projeto que vai migrar: `.claude/skills/` (Claude Code) ou `.agents/skills/` (Codex). Para usar em vários projetos, copie para `~/.claude/skills/` ou `~/.agents/skills/`.

## Chamar

- Claude Code: `/chargefy-migracao:migrar-mercadopago-para-chargefy` (plugin) ou `/migrar-mercadopago-para-chargefy` (pasta copiada)
- Codex: `$migrar-mercadopago-para-chargefy`
- Ou peça em texto: "quero migrar do Mercado Pago para a Chargefy".

Pedidos úteis no meio do caminho:

- "Rode só o inventário e me diga o tamanho da migração."
- "Monte as coortes e me mostre o calendário da virada."
- "Continue a migração de onde parou."

O inventário também roda sozinho, sem agente. Ele só lê arquivos, não usa rede e mascara segredos:

```bash
# com a pasta copiada; troque .claude por .agents no Codex
bash .claude/skills/migrar-mercadopago-para-chargefy/scripts/inventario.sh .
```

## O que esperar

| Fase | O que o agente faz | O que ele pede a você |
| --- | --- | --- |
| 1. Inventário | Roda `scripts/inventario.sh` e lista onde o projeto fala com o Mercado Pago. | Responder as perguntas iniciais e confirmar a lista. |
| 2. Mapeamento | Mostra o destino de cada item na Chargefy e o que não tem equivalente. | Decidir cada lacuna. |
| 3. Plano | Escreve `migracao/plano-de-migracao.md`, com coortes, datas e caminho de volta. | Decidir o que acontece com quem paga por cartão e aprovar o plano. |
| 4. Sandbox | Reescreve a integração e testa com a chave de teste. | Revisar o resultado. |
| 5. Importação | Exporta os dados do Mercado Pago, importa clientes, preços e assinaturas e grava a conferência de cada lote. | Confirmar antes de qualquer escrita em produção. |
| 6. Webhooks | Publica a rota da Chargefy ao lado da antiga. | Cadastrar o endpoint e guardar o segredo. |
| 7. Virada | Vira uma coorte de clientes por vez e encerra a cobrança dela no Mercado Pago. | Confirmar cada coorte e avisar os clientes. |
| 8. Desligamento | Remove o código e os webhooks antigos. | Confirmar o encerramento. |

## O que fica no seu projeto

Tudo em `migracao/`, que a skill põe no `.gitignore`:

- `plano-de-migracao.md`: o plano que você aprovou.
- `de-para-ids.csv`: a tabela que liga cada ID antigo ao novo. É ela que permite parar e retomar sem duplicar nada.
- `relatorio-<lote>.md`: a conferência de cada lote importado.
- As exportações do Mercado Pago, apagadas no fim.

## O que ela não faz

- Não copia cartões salvos. Os caminhos são pedir a portabilidade com apoio do time da Chargefy ou recadastrar o cartão pelo cliente. Até o cartão chegar à Chargefy, quem pagava por cartão recebe a cobrança de cada ciclo por fatura no e-mail.
- Não importa histórico de pagamentos e faturas. Ele continua no Mercado Pago.
- Não escreve em produção nem altera nada no Mercado Pago sem a sua confirmação.
- Não informa taxas nem prazo de recebimento: valem as condições da sua conta.
- Não cobre plugin de loja.

## Arquivos da skill

| Arquivo | Para quê |
| --- | --- |
| `SKILL.md` | Roteiro das oito fases. É o que o agente lê primeiro. |
| `references/` | Detalhe de cada fase: mapeamentos, exportação, importação, cartões, armadilhas e plano de virada. |
| `scripts/inventario.sh` | Inventário do código, só leitura. |

## Ajuda

Time da Chargefy: `https://chargefy.io/conversar`. Documentação: `https://docs.chargefy.io`.
