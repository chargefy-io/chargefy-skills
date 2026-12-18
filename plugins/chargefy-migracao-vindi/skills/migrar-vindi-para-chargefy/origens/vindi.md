# Vindi

Ficha da origem Vindi para a skill `migrar-vindi-para-chargefy`. O roteiro das fases está no `SKILL.md`; aqui fica só o que muda nesta origem. Os arquivos de detalhe ficam em `referencias/vindi/`, lidos como o `SKILL.md` explica.

- **Sinais no código:** app.vindi.com.br/api/v1, sandbox-app.vindi.com.br, VINDI_API_KEY, vindi/vindi-php, gem vindi, plugins Vindi de WooCommerce ou Magento, webhooks como bill_paid e subscription_canceled.
- **Código da origem** na `Idempotency-Key`: `mig-vindi-<objeto>-<id na origem>`.

## Depois do inventário

Com o resultado do inventário, responda:

- **API.** Base `https://app.vindi.com.br/api/v1` (sandbox em `https://sandbox-app.vindi.com.br/api/v1`), HTTP Basic com a chave como usuário e senha vazia.
- **IDs.** Na Vindi são inteiros, únicos por tipo de objeto, e `code` é o identificador externo opcional. Na Chargefy são texto com prefixo. Descubra onde os IDs da Vindi estão guardados.
- **Dinheiro e datas.** Decimal em reais e data no fuso da conta na Vindi. Centavos inteiros e instante em UTC na Chargefy.
- **Webhooks.** Quais eventos o sistema trata, como `bill_paid`, `charge_rejected` e `subscription_canceled`, e o que cada um dispara. A Vindi não assina o corpo.
- **Nota fiscal.** Se a Vindi emite nota por integração, o emissor do cliente passa a ser acionado pelo evento `invoice.paid`.

## Equivalências mais usadas

| Na Vindi | Na Chargefy | Atenção |
| --- | --- | --- |
| `customer` (`id` inteiro, `code`) | `customer` (`cus_*`) | `email` é obrigatório na Chargefy e opcional na Vindi. |
| `registry_code` | `customer.document` | Único entre clientes ativos: duplicado devolve `409 customer_document_exists`. |
| `product` | `product` (`prod_*`) | O valor não fica no produto. |
| `plan_item` (produto no plano, com `pricing_schema`) | `price` (`price_*`) recorrente | Reais em decimal viram centavos inteiros. `days` vira `day`, `months` vira `month`. |
| `subscription` | `subscription` (`sub_*`) | Importe com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. |
| `current_period.start_at` | `backdate_start_date` | É o início do período atual, não o início da assinatura. |
| `next_billing_at` | `billing_cycle_anchor` | Precisa estar no futuro. Converta do fuso da conta para UTC. |
| `product_items` | `items` da assinatura | Preço próprio do item vira `price_data`. |
| `discount` por item | `discount` (`disc_*`) | A Chargefy aceita um desconto por cobrança. |
| `bill` | `invoice` (`inv_*`) | Histórico pago não é importado. |
| `charge` e `transaction` | `payment_intent` (`pi_*`) e `charge` (`ch_*`) | `transaction` na Chargefy é lançamento do extrato. |
| `payment_profile` (`gateway_token`) | `payment_method` (`pm_*`) | O token da Vindi não é aceito pela API da Chargefy. |
| `POST /charges/{id}/refund` | `POST /v1/refunds` | Pagamento feito pela Vindi é reembolsado na Vindi. |
| `POST /subscriptions/{id}/reactivate` | Sem equivalente | Assinatura `canceled` não volta: crie outra. |
| Webhook `event.type` sem assinatura do corpo | Standard Webhooks com HMAC-SHA-256 | Nome com pontos: `bill_paid` vira `invoice.paid`. |

Tabela completa, campo a campo e status a status: o detalhe `mapeamento-de-objetos.md`.

## O que não migra

Além do que não migra em toda origem (listado no `SKILL.md`):

- **Nota fiscal.** A fatura da Chargefy não substitui nota fiscal.
- **Sem equivalente:** débito em conta, PayPal e Pix Automático (Pix em assinatura é pago por fatura a cada ciclo); preço por faixa (`step_usage`, `volume_usage`, `tier_usage`), preço mínimo, desconto do tipo `quantity` e vários descontos somados no mesmo item; reativação de assinatura cancelada e aprovação manual de fatura (`review`). Cartão de débito é `A confirmar`: as páginas públicas da Chargefy divergem.

## Arquivos de detalhe

| Arquivo | Leia quando |
| --- | --- |
| `mapeamento-de-objetos.md` | Fase 2: converter objetos, campos e status. |
| `mapeamento-de-webhooks.md` | Fases 2 e 6: converter eventos e trocar a verificação de assinatura. |
| `armadilhas.md` | Antes de escrever código, antes de cada importação e antes de cada virada. |
| `plano-de-virada.md` | Fases 3, 7 e 8: coortes, sequência de cada virada, volta atrás e desligamento. |
| `exportacao-da-origem.md` | Fase 5: extrair os dados da Vindi. |
| `importacao-na-chargefy.md` | Fase 5: ordem, idempotência, de-para e assinatura com período preservado. |
| `cartoes-e-tokens.md` | Sempre que houver cartão salvo ou coleta de cartão no navegador. |
| `fontes.md` | Conferir de onde veio um fato e ver a lista completa de itens `A confirmar`. |

## Inventário

**Quando ler.** Na fase 1, depois das perguntas ao usuário. De novo na fase 8, para confirmar que não sobrou código da Vindi.

O inventário mostra onde o projeto fala com a Vindi (Vindi Recorrência e Vindi Pagamentos, antiga Yapay). Faça as buscas com as ferramentas de busca do agente, por conteúdo e por nome de arquivo. Se o agente só tiver terminal, use `rg` ou `grep -rnEI`. Os padrões abaixo são expressões regulares estendidas.

### Regras

- **Só leitura.** Não altere arquivos do projeto e não acesse a rede. O único arquivo que o inventário grava é `migracao/inventario.md`.
- **Segredos mascarados.** Nunca mostre o valor de um segredo, nem na conversa nem no relatório. Uma linha sensível vira `NOME = ******** (valor mascarado)`. As demais linhas saem com os trechos longos trocados por `********`. As regras estão em "Máscara", abaixo.
- **Fora da busca.** Pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.claude`, `.agents` e `.codex`, em qualquer nível. Também as pastas cujo nome casa com `migrar-*-para-chargefy`, para a skill não encontrar a si mesma. Arquivos `*.min.js`, `*.min.css`, `*.map`, `*.png`, `*.jpg`, `*.jpeg`, `*.gif`, `*.webp`, `*.ico`, `*.pdf`, `*.zip`, `*.gz`, `*.tar`, `*.jar`, `*.war`, `*.class`, `*.so`, `*.dylib`, `*.dll`, `*.exe`, `*.woff`, `*.woff2`, `*.ttf`, `*.eot`, `*.mp4`, `*.mov`, `*.lock` e qualquer binário. A busca por nome da categoria 7 tem exclusões próprias.
- **Arquivos ocultos.** Entram na busca, inclusive os listados no `.gitignore`. É ali que costumam ficar os arquivos `.env`.
- **Linhas.** Mostre cada achado como `arquivo:linha: trecho`, com o caminho relativo à pasta analisada e sem `./` no início. Ordene e tire as linhas repetidas. Mostre até 200 linhas por categoria e diga quantas ficaram de fora. A contagem do resumo é sempre a real.

### Máscara

Aplique a todas as linhas antes de mostrar.

Uma linha é sensível quando qualquer condição abaixo vale:

- está na categoria 2, que mascara todas as linhas;
- o nome do arquivo, sem a pasta, começa com `.env`, termina em `.env` ou contém `.env.`;
- a linha, sem diferenciar maiúsculas, casa com o padrão abaixo e contém `=` ou `:`:

```text
key|token|secret|senha|password|passwd|credential|authorization|private|chave
```

- a linha, sem diferenciar maiúsculas, traz um cabeçalho Basic ou Bearer com valor:

```text
(basic|bearer) +[a-z0-9+/=_-][a-z0-9+/=_-][a-z0-9+/=_-][a-z0-9+/=_-][a-z0-9+/=_-][a-z0-9+/=_-][a-z0-9+/=_-][a-z0-9+/=_-]
```

- a linha tem credencial dentro de URL (`esquema://usuario:senha` seguido de `@host`):

```text
://[^/ "'@]+@
```

- a linha tem argumento de usuário do curl:

```text
(^|[ \t])(-u|--user)[ \t=]
```

Numa linha sensível, nunca mostre o conteúdo. Procure o primeiro nome atribuído:

```text
[A-Za-z_][A-Za-z0-9_.-]*[ \t"']*[=:]
```

Tire do fim o `=` ou `:` e as aspas e espaços antes dele. Descarte o nome se o trecho logo depois do casamento for `//` (é esquema de URL, como `https:`), se o nome tiver mais de 2 dígitos ou mais de 60 caracteres.

- Com nome, o trecho vira `NOME = ******** (valor mascarado)`.
- Sem nome, o trecho vira `(conteúdo omitido: a linha pode conter segredo)`.

Depois acrescente ` [cita: A, B]` com os nomes de variáveis da origem citados na linha, sem repetir. Os candidatos casam com o padrão abaixo, que diferencia maiúsculas:

```text
[A-Za-z0-9_]*(VINDI|YAPAY|Vindi|Yapay|vindi|yapay)[A-Za-z0-9_]*
```

Um candidato só entra se tiver sublinhado ou for camelCase, se tiver no máximo 2 dígitos e, quando tiver sublinhado, se estiver todo em maiúsculas ou todo em minúsculas. É camelCase o candidato que casa com:

```text
[a-z][A-Z]
```

Não acrescente a lista quando ela for igual ao nome já mostrado.

Numa linha que não é sensível:

- tire os espaços do início e troque cada sequência de espaços e tabulações por um espaço;
- troque por `********` cada trecho que casa com o padrão abaixo, tem 16 caracteres ou mais, mistura letras e números e, sem diferenciar maiúsculas, não contém `vindi` nem `yapay`:

```text
[A-Za-z0-9_+=-]+
```

- corte o trecho em 160 caracteres e termine com `...` quando cortar.

### Passo 1: onde buscar

Não há filtro prévio de arquivos. Cada categoria do passo 2 busca na pasta inteira, fora o que está em "Fora da busca". Os padrões ignoram maiúsculas, exceto a primeira busca da categoria 2.

Nomes de arquivo, como os manifestos e os arquivos de ambiente, são comparados sem a pasta e diferenciando maiúsculas.

### Passo 2: categorias

#### 1. Dependências

Pacotes da origem em manifestos. Sem diferenciar maiúsculas:

```text
vindi|yapay
```

Só nos manifestos `package.json`, `composer.json`, `Gemfile`, `*.gemspec`, `requirements*.txt`, `pyproject.toml`, `Pipfile`, `setup.py`, `setup.cfg`, `pom.xml`, `build.gradle`, `build.gradle.kts`, `*.csproj`, `packages.config`, `go.mod`, `pubspec.yaml`, `Podfile`, `Package.swift` e `mix.exs`.

#### 2. Variáveis de ambiente

Variáveis `VINDI_*` no código e linhas de arquivos de ambiente que citam a origem. Valores nunca são mostrados: todas as linhas desta categoria são sensíveis.

Em todos os arquivos, diferenciando maiúsculas:

```text
(VINDI|YAPAY)_[A-Z0-9_]+
```

Nos arquivos `.env`, `.env.*`, `*.env` e `*.env.*`, sem diferenciar maiúsculas:

```text
vindi|yapay
```

Junte as duas buscas numa só lista.

#### 3. Hosts da API

Chamadas a `app.vindi.com.br`, `sandbox-app.vindi.com.br` e caminhos `/api/v1` típicos da Vindi. Sem diferenciar maiúsculas:

```text
[a-z0-9.-]*vindi\.com\.br|[a-z0-9.-]*yapay\.com\.br|api/v1/(payment_profiles|product_items|plan_items|bill_items|bills|charges|periods|usages|import_batches|export_batches|payment_methods|public/payment_profiles)
```

#### 4. Webhooks

Nomes de eventos da Vindi, o User-Agent `Vindi-Hookshot` e handlers de webhook. Sem diferenciar maiúsculas:

```text
subscription_(created|canceled|reactivated)|charge_(created|refunded|canceled|rejected)|bill_(created|paid|canceled|seen)|period_created|issue_created|payment_profile_(created|renewed)|message_seen|invoice_issued|Vindi-Hookshot|WebhookHandler
```

#### 5. IDs e prefixos

Colunas, campos e migrations que guardam IDs inteiros da Vindi, sem prefixo, ou campos próprios do modelo dela. Sem diferenciar maiúsculas:

```text
vindi_?[a-z_]*id|vindi[a-z]*Id|gateway_token|payment_profile|payment_method_code|billing_trigger_(type|day)|registry_code|pricing_schema|product_items|plan_items
```

#### 6. Front-end

Tokenização no navegador com a chave pública (`public/payment_profiles`) e links da página de pagamento hospedada. Sem diferenciar maiúsculas:

```text
public/payment_profiles|customer/pages/|vindi[a-z_.-]*public|public[a-z_.-]*vindi|NEXT_PUBLIC_[A-Z0-9_]*VINDI|VITE_[A-Z0-9_]*VINDI|REACT_APP_[A-Z0-9_]*VINDI
```

#### 7. Plugins

Plugins de loja (WooCommerce, Magento, OpenCart), SDKs oficiais e caminhos com `vindi` ou `yapay` no nome.

- No conteúdo, sem diferenciar maiúsculas. O `Vindi\\` casa com `Vindi` seguido de uma barra invertida, como em namespaces PHP:

```text
vindi-woocommerce|vindi-magento|vindi/vindi-magento2|Vindi_Payment|vindi-opencart|woo-yapay|vindi/vindi-php|Vindi\\|Vindi::Client
```

- Por nome: arquivos e pastas cujo nome contém `vindi` ou `yapay`, sem diferenciar maiúsculas. Mostre cada um como `caminho:0: (caminho com a origem no nome)`. Esta busca não entra nas pastas `.git`, `node_modules`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.claude`, `.agents`, `.codex` e `migrar-*-para-chargefy`. Ela entra em `vendor` e não exclui tipos de arquivo.

Junte as duas buscas numa só lista.

### Passo 3: relatório

Grave `migracao/inventario.md` e mostre ao usuário:

1. Cabeçalho: pasta analisada, ferramenta de busca usada e o aviso de que os valores de segredo aparecem mascarados.
2. Uma seção por categoria, com a contagem no título, a descrição da categoria e as linhas encontradas, ou "nada encontrado".
3. Resumo: contagem de cada categoria e total de ocorrências.
4. Aviso: uma mesma linha pode aparecer em mais de uma categoria.

Se o total for zero, diga que isso não prova que o projeto não usa a Vindi. A integração pode estar:

- em um plugin de loja;
- em outro repositório ou serviço;
- em uma ferramenta low-code;
- só no painel da Vindi (links e páginas de pagamento).

Pergunte ao usuário onde a cobrança acontece.

Na fase 8, refaça o inventário. O resultado esperado é total zero, ou cada achado restante com justificativa no plano.
