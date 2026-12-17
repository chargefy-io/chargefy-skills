# Inventário da integração com o Mercado Pago

**Quando ler.** Na fase 1, depois das perguntas ao usuário. De novo na fase 8, para confirmar que não sobrou código do Mercado Pago.

O inventário mostra onde o projeto fala com o Mercado Pago. Faça as buscas com as ferramentas de busca do agente, por conteúdo e por nome de arquivo. Se o agente só tiver terminal, use `rg` ou `grep -rnEI`. Os padrões abaixo são expressões regulares estendidas.

## Regras

- **Só leitura.** Não altere arquivos do projeto e não acesse a rede. O único arquivo que o inventário grava é `migracao/inventario.md`.
- **Segredos mascarados.** Nunca mostre o valor de um segredo, nem na conversa nem no relatório.
  - Em arquivos de ambiente (`.env*` e `*.env`), mostre só o nome da variável: `MP_ACCESS_TOKEN=<mascarado>`. O tratamento completo está na categoria 2.
  - Nas demais linhas, troque por `<mascarado>` o que vier depois dos prefixos `APP_USR-` e `TEST-`, quando houver 6 ou mais letras, dígitos, `_` ou `-`. O prefixo fica: `APP_USR-<mascarado>`.
  - Troque também o valor atribuído a qualquer nome que contenha `token`, `secret`, `key`, `password` ou `senha`, sem diferenciar maiúsculas. Entre aspas, com `:`, `=` ou `=>`, o valor de 8 caracteres ou mais vira `<mascarado>` e as aspas ficam. Sem aspas, com `:` ou `=`, mascare o valor de 16 caracteres ou mais.
  - Troque o token depois de `Bearer` quando tiver 12 caracteres ou mais.
  - Os padrões que acham o que mascarar, nessa ordem. Nos três últimos, mantenha o trecho até o separador e troque só o valor:

```text
(APP_USR|TEST)-[A-Za-z0-9_-]{6,}
(([A-Za-z0-9_.-]*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Nn][Hh][Aa])[A-Za-z0-9_.-]*)["']?[[:space:]]*(:|=|=>)[[:space:]]*)(["'])[^"']{8,}["']
(([A-Za-z0-9_.-]*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Nn][Hh][Aa])[A-Za-z0-9_.-]*)["']?[[:space:]]*(:|=)[[:space:]]*)[A-Za-z0-9_+/=-]{16,}
(Bearer[[:space:]]+)[A-Za-z0-9_.+/=-]{12,}
```

- **Fora da busca.** Pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.turbo`, `.cache` e `coverage`. Arquivos de lock (`package-lock.json`, `yarn.lock`, `pnpm-lock.yaml`, `composer.lock`, `Gemfile.lock`, `poetry.lock`, `go.sum`), minificados (`*.min.js`), source maps (`*.map`), imagens (`*.png`, `*.jpg`, `*.jpeg`, `*.gif`, `*.ico`), PDFs, compactados (`*.zip`, `*.gz`, `*.jar`), compilados (`*.class`, `*.pyc`, `*.so`, `*.dylib`, `*.exe`), fontes (`*.woff`, `*.woff2`) e binários. Arquivos de ambiente (`.env*` e `*.env`) ficam fora das buscas de conteúdo e entram só na categoria 2. As categorias 2 e 8 têm listas próprias de pastas puladas.
- **Ocultos entram.** Busque também arquivos e pastas ocultos e os que o `.gitignore` ignora.
- **Linhas.** Mostre cada achado como `arquivo:linha:trecho`, com a linha cortada em 220 caracteres. Mostre até 200 linhas por categoria e diga quantas ficaram de fora. A contagem do resumo é sempre a real.

## Passo 1: arquivos da busca

Não há filtro prévio. As buscas de conteúdo do passo 2 rodam em todos os arquivos de texto do projeto, menos os que estão fora da busca. Algumas categorias limitam a busca a certos nomes de arquivo.

Liste à parte os arquivos de ambiente: nomes `.env*` ou `*.env`, em qualquer nível. Nessa busca, pule só as pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv` e `__pycache__`. Esses arquivos entram apenas na categoria 2.

## Passo 2: categorias

### 1. Dependências

Só nos manifestos de pacote: `package.json`, `requirements*.txt`, `pyproject.toml`, `Pipfile`, `setup.py`, `setup.cfg`, `composer.json`, `Gemfile`, `*.gemspec`, `pom.xml`, `build.gradle`, `build.gradle.kts`, `settings.gradle`, `settings.gradle.kts`, `*.csproj`, `packages.config`, `go.mod`, `pubspec.yaml`, `Package.swift` e `Podfile`, em qualquer pasta. Sem diferenciar maiúsculas:

```text
mercado[-_ ]?pago
```

### 2. Variáveis de ambiente

Nos arquivos de ambiente listados no passo 1, considere só as linhas de atribuição:

```text
^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_]+[[:space:]]*=
```

Delas, fique com as que casam com este padrão, sem diferenciar maiúsculas:

```text
^[[:space:]]*(export[[:space:]]+)?(MP_|MELI_|[A-Za-z0-9_]*_(MP|MELI)(_|[[:space:]]*=)|[A-Za-z0-9_]*(MERCADO[_-]?PAGO|MERCADOLIBRE|MERCADOLIVRE))|APP_USR-|=[[:space:]]*["']?TEST-[0-9A-Za-z]
```

Mostre cada uma como `arquivo:linha:NOME=<mascarado>`, sem `export` e sem o valor.

No código, na infraestrutura e no CI, as referências a variáveis, diferenciando maiúsculas:

```text
(^|[^A-Za-z0-9_])(MP|MERCADOPAGO|MERCADO_PAGO|MELI)_[A-Z0-9_]+
```

### 3. Hosts da API

Hosts da API, do OAuth, do SDK de front e do checkout, sem diferenciar maiúsculas:

```text
(api|auth|sdk|www)\.mercadopago\.com|mercadopago\.com(\.br)?/
```

### 4. Webhooks

Webhooks e IPN: verificação de assinatura, URL de notificação, tópicos e nomes de evento, sem diferenciar maiúsculas:

```text
x-signature|WebhookSignatureValidator|notification_url|topic=(payment|merchant_order|chargebacks)|merchant_order|source_news|subscription_(preapproval|authorized_payment)|topic_[a-z_]+_wh|mp-connect|payment\.(created|updated)|order\.processed
```

### 5. IDs e prefixos

Credenciais, colunas e campos que guardam IDs da origem, diferenciando maiúsculas. Mostre com o valor mascarado.

```text
APP_USR-|TEST-[0-9a-f]{6,}|external_reference|preapproval(_plan)?(_id)?|collector_id|payer_id|merchant_order_id|preference_id|payment_id|(mp|mercadopago|mercado_pago)_[a-z_]*id|init_point
```

### 6. Chamadas e campos da API

Rotas, cabeçalhos, campos e SDKs usados no backend, diferenciando maiúsculas:

```text
/v1/payments|/v1/orders|/checkout/preferences|/preapproval|/authorized_payments|/v1/customers|/v1/chargebacks|/merchant_orders|/oauth/token|/v1/account/(release|settlement)_report|X-Idempotency-Key|transaction_amount|payment_method_id|status_detail|money_release_date|application_fee|marketplace_fee|MercadoPagoConfig|mercadopago\.SDK|Mercadopago::SDK|sdk-go/pkg
```

### 7. Front-end e mobile

Diferenciando maiúsculas:

```text
sdk\.mercadopago\.com|new MercadoPago\(|initMercadoPago|@mercadopago/sdk-|\.bricks\(|\.cardForm\(|createCardToken|getInstallments|getIdentificationTypes|getIssuers|MercadoPagoSDK|mercadopago_sdk_flutter|com\.mercadopago\.android
```

### 8. Plugins e pastas

Plugins de loja e módulos: pastas, não arquivos, cujo nome casa com este padrão, sem diferenciar maiúsculas:

```text
mercadopago|mercado-pago|mercado_pago
```

Desça até 7 níveis abaixo da raiz. Aqui `vendor/` e `wp-content/` entram. Pule só as pastas `.git`, `node_modules`, `dist`, `build`, `.next`, `target`, `venv`, `.venv` e `__pycache__`. Mostre só o caminho da pasta.

## Passo 3: relatório

Grave `migracao/inventario.md` e mostre ao usuário:

1. Cabeçalho: pasta analisada, ferramenta de busca usada e o aviso de que segredos aparecem mascarados e nenhum arquivo foi alterado.
2. Uma seção por categoria, com a contagem no título e as linhas encontradas, ou "nada encontrado".
3. Resumo: contagem de cada categoria e total de ocorrências.
4. Se o total for zero, um aviso: nada encontrado não prova que o projeto não usa o Mercado Pago. A cobrança pode estar em um plugin de loja, em outro serviço ou em uma ferramenta sem código. Pergunte ao usuário onde a cobrança acontece antes de concluir que não há integração.

Na fase 8, refaça o inventário. O resultado esperado é total zero, ou cada achado restante com justificativa no plano.
