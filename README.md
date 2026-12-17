# Skills da Chargefy

Skills para agentes de código (Claude Code, Codex e qualquer agente compatível com o padrão Agent Skills) trabalharem com a Chargefy.

Este repositório é um marketplace de plugins para Claude e para Codex. Hoje ele tem seis plugins de migração, um por plataforma de origem. Cada plugin traz uma skill com o mesmo nome:

| Plugin e skill | Origem |
| --- | --- |
| `migrar-stripe-para-chargefy` | Stripe |
| `migrar-pagarme-para-chargefy` | Pagar.me (Core v5 e legado v1 a v4) |
| `migrar-pagseguro-para-chargefy` | PagSeguro, hoje PagBank (API atual e legado v2 e v3) |
| `migrar-mercadopago-para-chargefy` | Mercado Pago |
| `migrar-iugu-para-chargefy` | Iugu |
| `migrar-vindi-para-chargefy` | Vindi |

Cada uma leva um projeto que cobra por outra plataforma a cobrar pela Chargefy, em oito fases e sem virada única: inventário, mapeamento, plano, sandbox, importação da base, webhooks em paralelo, virada por coortes e desligamento. Nenhuma escrita em produção acontece sem confirmação explícita.

Para integrar a Chargefy fora de uma migração (checkout, cobrança, assinaturas, plataformas), use as skills oficiais `chargefy`, `chargefy-payments`, `chargefy-billing` e `chargefy-platforms`, publicadas em `https://docs.chargefy.io`:

```bash
npx skills add https://docs.chargefy.io --skill chargefy
```

## Instalar

### Claude Code

```bash
claude plugin marketplace add chargefy-io/chargefy-skills
claude plugin install migrar-stripe-para-chargefy@chargefy
```

Troque `migrar-stripe-para-chargefy` pelo plugin da sua origem. Dentro de uma sessão, o mesmo vale com `/plugin marketplace add chargefy-io/chargefy-skills` e `/plugin install migrar-stripe-para-chargefy@chargefy`.

### Codex

```bash
codex plugin marketplace add chargefy-io/chargefy-skills
```

Depois, instale o plugin da sua origem pela lista de plugins.

### Uma skill só, em qualquer agente

```bash
npx skills add chargefy-io/chargefy-skills --skill migrar-stripe-para-chargefy
```

Ou copie a pasta da skill, de `plugins/<plugin>/skills/`, para `.claude/skills/` (Claude Code) ou `.agents/skills/` (Codex) no projeto que vai migrar.

## Usar

- Claude Code: `/migrar-stripe-para-chargefy:migrar-stripe-para-chargefy`, ou peça "quero migrar da Stripe para a Chargefy".
- Codex: `$migrar-stripe-para-chargefy`, ou escolha em `/skills`.

O passo a passo de cada uma está no `README.md` da pasta dela: o que ter em mãos, o que esperar em cada fase e o que a skill não faz.

## Estrutura

```
.claude-plugin/marketplace.json        marketplace do Claude Code
.agents/plugins/marketplace.json       marketplace do Codex
plugins/migrar-<origem>-para-chargefy/
├── .claude-plugin/plugin.json         manifesto do plugin para Claude
├── .claude-plugin/icon.png            ícone dos diretórios
├── plugin.json                        manifesto do plugin para ChatGPT e Codex
└── skills/migrar-<origem>-para-chargefy/
    ├── README.md                      guia rápido de uso
    ├── SKILL.md                       roteiro do agente
    └── references/                    detalhe, lido só na fase que precisa; inventario.md acha a integração no código
scripts/empacotar.sh                   gera os ZIPs de envio em dist/
```

A Iugu tem também `references/marketplace-e-split.md`. Iugu, PagSeguro e Vindi têm `references/fontes.md`, com as páginas lidas e a lista de itens `A confirmar`.

## Publicar uma nova versão

1. Suba `metadata.version` no frontmatter de cada skill alterada e `version` nos dois `plugin.json`.
2. Valide cada plugin com `claude plugin validate --strict plugins/<plugin>` e o marketplace com `claude plugin validate .`.
3. Faça push na `main`. Quem instalou pelo marketplace recebe a versão nova ao atualizar.
4. Rode `scripts/empacotar.sh` e reenvie os ZIPs onde a versão anterior foi enviada à mão: portal de plugins da OpenAI, diretório da Claude e uploads de skill no claude.ai e no ChatGPT. Esses envios são cópias e não acompanham o repositório.

## Como manter

- **Um molde só.** O `SKILL.md` tem as mesmas seções nas seis. Mudou uma regra comum, mude nas seis.
- **Frontmatter portátil.** Só `name`, `description`, `compatibility` e `metadata`, que são campos do padrão Agent Skills. O `name` é igual ao nome da pasta e a `description` tem até 1.024 caracteres.
- **Corpo neutro.** Nada no texto depende de uma ferramenta específica.
- **Guia de uso.** O `README.md` de cada pasta é curto e igual nas seis, fora o nome da origem.
- **Tamanho.** O `SKILL.md` fica perto de 170 linhas. Detalhe novo vai para `references/`, não para o roteiro. Cada plugin fica abaixo de 500 KiB, fora o ícone: é o limite do diretório da Claude.
- **Sem scripts.** O diretório da Claude só aceita scripts de organizações verificadas. O inventário e os demais passos ficam em Markdown, com os comandos dentro de blocos de código.
- **Fonte.** Fato sobre API só entra com página oficial. O que não tiver fonte fica como `A confirmar`. Em divergência, vale `https://docs.chargefy.io` e o contrato `https://docs.chargefy.io/openapi.json`.
- **Sem números de taxa e de prazo de recebimento.** As skills mandam o usuário conferir a condição da conta dele.
- **Exemplos de credencial.** Use variável de ambiente (`$CHARGEFY_API_KEY`) ou prefixo com reticências (`ch_test_...`). Nunca uma chave real.

## Licença

MIT. Veja `LICENSE`.
