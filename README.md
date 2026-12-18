# Skills da Chargefy

Skills para agentes de código (Claude Code, Codex, ChatGPT e qualquer agente compatível com o padrão Agent Skills) trabalharem com a Chargefy.

Este repositório é um marketplace de plugins para Claude e para Codex. Hoje ele tem seis plugins de migração, um por origem: `chargefy-migracao-stripe`, `chargefy-migracao-pagarme`, `chargefy-migracao-pagseguro`, `chargefy-migracao-mercadopago`, `chargefy-migracao-iugu` e `chargefy-migracao-vindi`. Cada um traz a skill `migrar-<origem>-para-chargefy`, que leva um projeto que cobra por outro gateway a cobrar pela Chargefy, em oito fases e sem virada única: inventário, mapeamento, plano, sandbox, importação da base, webhooks em paralelo, virada por coortes e desligamento. Nenhuma escrita em produção acontece sem confirmação explícita.

Origens cobertas: Stripe, Pagar.me (Core v5 e legado v1 a v4), PagSeguro, hoje PagBank (API atual e legado v2 e v3), Mercado Pago, Iugu e Vindi.

Para integrar a Chargefy fora de uma migração (checkout, cobrança, assinaturas, plataformas), use as skills oficiais `chargefy`, `chargefy-payments`, `chargefy-billing` e `chargefy-platforms`, publicadas em `https://docs.chargefy.io`:

```bash
npx skills add https://docs.chargefy.io --skill chargefy
```

## Dados e serviços externos

As skills não declaram conectores. Ela roda no agente do usuário, com as chaves dele, e fala com estes serviços:

| Serviço | O que a skill faz | Dados envolvidos |
| --- | --- | --- |
| API da origem (`api.stripe.com`, `api.pagar.me`, `api.pagseguro.com` e `ws.pagseguro.uol.com.br`, `api.mercadopago.com`, `api.iugu.com`, `app.vindi.com.br`) | Lê a base para a exportação. Só altera algo na origem, como parar a cobrança de uma assinatura, com confirmação do usuário. | Clientes (nome, e-mail, documento, telefone, endereço), produtos, preços e assinaturas. Nunca número de cartão. |
| API da Chargefy (`api.chargefy.io`) | Cria clientes, produtos, preços, descontos e assinaturas na conta do próprio usuário. Escrita em produção só com confirmação. | Os mesmos registros, que passam a viver na conta Chargefy do usuário, sob a política de privacidade em `https://chargefy.io/privacy`. |

As exportações ficam em `migracao/`, na máquina do usuário e fora do Git, e são apagadas ao final da migração. A Chargefy não recebe nada da skill além do que o usuário importa na própria conta.

## Instalar

Instale o plugin da origem do projeto. Os exemplos usam a Stripe: troque `stripe` por `pagarme`, `pagseguro`, `mercadopago`, `iugu` ou `vindi`.

### Claude Code

```bash
claude plugin marketplace add chargefy-io/chargefy-skills
claude plugin install chargefy-migracao-stripe@chargefy
```

Dentro de uma sessão, o mesmo vale com `/plugin marketplace add chargefy-io/chargefy-skills` e `/plugin install chargefy-migracao-stripe@chargefy`.

### Codex

```bash
codex plugin marketplace add chargefy-io/chargefy-skills
```

Depois, instale o plugin da origem pela lista de plugins.

### Qualquer agente

```bash
npx skills add chargefy-io/chargefy-skills --skill migrar-stripe-para-chargefy
```

## Usar

- Claude Code: `/chargefy-migracao-stripe:migrar-stripe-para-chargefy`, ou peça "quero migrar da Stripe para a Chargefy".
- Codex: `$migrar-stripe-para-chargefy`, ou escolha em `/skills`.

O passo a passo para quem vai usar está no `README.md` de cada skill, como `plugins/chargefy-migracao-stripe/skills/migrar-stripe-para-chargefy/README.md`.

## Estrutura

Cada origem é um plugin completo, para caber no limite de 500 KiB por plugin do diretório da Claude sem baixar nada em tempo de execução:

| Camada | Onde fica | O que tem |
| --- | --- | --- |
| Núcleo | `SKILL.md` | O roteiro das oito fases, as regras e o lado Chargefy. |
| Ficha | `origens/<origem>.md` | O que é próprio da origem: sinais no código, inventário, equivalências principais e o que não migra. Até 20 KiB. |
| Detalhe | `referencias/<origem>/` | Mapeamento campo a campo, webhooks, armadilhas, exportação, importação, cartões e plano de virada. |

O plugin `chargefy-migracao` junta as seis origens numa skill só, `migrar-para-chargefy`, para o pacote da OpenAI. Ele não entra nos marketplaces: no GitHub ele não traz o detalhe, que `scripts/empacotar.sh` copia dos seis plugins para dentro do ZIP.

```
.claude-plugin/marketplace.json        marketplace do Claude Code, com os seis plugins
.agents/plugins/marketplace.json       marketplace do Codex, com os seis plugins
plugins/chargefy-migracao-<origem>/
├── .claude-plugin/plugin.json         manifesto do plugin
├── .claude-plugin/icon.png            ícone dos diretórios
└── skills/migrar-<origem>-para-chargefy/
    ├── SKILL.md                       núcleo
    ├── README.md                      guia rápido de uso
    ├── origens/<origem>.md            ficha
    └── referencias/<origem>/          detalhe
plugins/chargefy-migracao/             as seis origens juntas, para a OpenAI
├── plugin.json                        manifesto para ChatGPT e Codex, com os casos de teste da revisão
└── skills/migrar-para-chargefy/       núcleo e as seis fichas
openai/mcp.json                        MCP da Chargefy, só no pacote da OpenAI
scripts/empacotar.sh                   gera os ZIPs de envio em dist/, com o detalhe dentro
```

## Adicionar uma origem

1. Crie `plugins/chargefy-migracao-<origem>/` no molde dos outros: manifesto, ícone, `SKILL.md` com a seção "Origem" e a `description` da origem, `README.md`, ficha e `referencias/<origem>/`, escritos a partir das documentações oficiais.
2. Acrescente o plugin aos dois marketplaces e à lista de plugins citada nos `SKILL.md` e nos `README.md`.
3. Acrescente a ficha ao plugin `chargefy-migracao`, na tabela "Origens" e na `description` do `SKILL.md`, que tem até 1.024 caracteres.
4. Publique uma nova versão e envie o plugin novo no portal da Claude (Submit new).

## Publicar uma nova versão

1. Suba `metadata.version` nos `SKILL.md` e `version` nos manifestos que mudaram.
2. Valide cada plugin: `claude plugin validate --strict plugins/<plugin>` e `claude plugin validate .`.
3. Faça push na `main`. Quem instalou pelo marketplace recebe a versão nova ao atualizar. No diretório da Claude, envie a atualização de cada plugin pelo portal.
4. Rode `scripts/empacotar.sh` e reenvie os ZIPs onde a versão anterior foi enviada à mão: portal de plugins da OpenAI e uploads de skill no claude.ai e no ChatGPT.

## Como manter

- **Núcleo repetido.** O roteiro comum está no `SKILL.md` de cada um dos seis plugins e no do `chargefy-migracao`. Regra comum muda nos sete; o que é próprio da origem fica na ficha.
- **Nada de fora em tempo de execução.** A skill não baixa programa nem segue instrução buscada na rede: o diretório da Claude recusa isso de organização não verificada. Tudo que ela usa vem no plugin.
- **Frontmatter portátil.** Só `name`, `description`, `compatibility` e `metadata`, que são campos do padrão Agent Skills.
- **Tamanho.** Cada plugin fica abaixo de 500 KiB, fora o ícone, e cada arquivo abaixo de 256 KiB. Ficha passa de 20 KiB? O excesso vai para `referencias/`.
- **Sem scripts.** O diretório da Claude só aceita scripts de organizações verificadas. O inventário e os demais passos ficam em Markdown, com comandos dentro de blocos de código.
- **Fonte.** Fato sobre API só entra com página oficial. O que não tiver fonte fica como `A confirmar`.
- **Sem números de taxa e de prazo de recebimento.** A skill manda o usuário conferir a condição da conta dele.
- **Exemplos de credencial.** Use variável de ambiente (`$CHARGEFY_API_KEY`) ou prefixo com reticências (`ch_test_...`). Nunca uma chave real.

## Licença

MIT. Veja `LICENSE`.
