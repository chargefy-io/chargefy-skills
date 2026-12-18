# PagSeguro (PagBank)

Ficha da origem PagSeguro (PagBank) para a skill `migrar-pagseguro-para-chargefy`. O roteiro das fases está no `SKILL.md`; aqui fica só o que muda nesta origem. Os arquivos de detalhe ficam em `referencias/pagseguro/`, lidos como o `SKILL.md` explica.

- **Sinais no código:** api.pagseguro.com, ws.pagseguro.uol.com.br, PagSeguroDirectPayment, notificationCode, pre-approvals ou variáveis PAGSEGURO_* e PAGBANK_*.
- **Código da origem** na `Idempotency-Key`: `mig-pagseguro-<objeto>-<id na origem>`.

## Depois do inventário

Com o resultado do inventário, responda:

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

Tabela completa, campo a campo e status a status: o detalhe `mapeamento-de-objetos.md`.

## O que não migra

Além do que não migra em toda origem (listado no `SKILL.md`):

- **Autorizações OAuth do Connect.** Cada vendedor refaz o cadastro financeiro na Chargefy.
- **Sem equivalente:** fluxo de 3DS, split em valor fixo e nome na fatura do cartão por cobrança.
- **Fora do escopo:** vendas presenciais e plugins de loja.

## Arquivos de detalhe

| Arquivo | Leia quando |
| --- | --- |
| `mapeamento-de-objetos.md` | Fase 2: converter objetos, campos e status. |
| `mapeamento-de-webhooks.md` | Fases 2 e 6: converter eventos e trocar a verificação de assinatura. |
| `armadilhas.md` | Antes de escrever código, antes de cada importação e antes de cada virada. |
| `plano-de-virada.md` | Fases 3, 7 e 8: coortes, sequência de cada virada, volta atrás e desligamento. |
| `exportacao-da-origem.md` | Fase 5: extrair os dados do PagSeguro (PagBank). |
| `importacao-na-chargefy.md` | Fase 5: ordem, idempotência, de-para e assinatura com período preservado. |
| `cartoes-e-tokens.md` | Sempre que houver cartão salvo ou coleta de cartão no navegador. |
| `fontes.md` | Conferir de onde veio um fato e ver a lista completa de itens `A confirmar`. |

## Inventário

**Quando ler.** Na fase 1, depois das perguntas ao usuário. De novo na fase 8, para confirmar que não sobrou código do PagBank.

O inventário mostra onde o projeto fala com o PagSeguro, hoje PagBank, na API atual e no legado v2 e v3. Faça as buscas com as ferramentas de busca do agente, por conteúdo e por nome de arquivo. Se o agente só tiver terminal, use `rg -o` ou `grep -rnoEI`. Os padrões abaixo são expressões regulares estendidas.

### Regras

- **Só leitura.** Não altere arquivos do projeto e não acesse a rede. O único arquivo que o inventário grava é `migracao/inventario.md`.
- **Só o trecho.** Cada achado mostra só o texto que casou com o padrão, nunca a linha inteira.
- **Segredos mascarados.** Nunca mostre o valor de um segredo, nem na conversa nem no relatório.
  - Arquivos de ambiente são `.env`, `.env.*` e `*.env`, em qualquer pasta. Neles, mostre só o nome da variável: `PAGBANK_TOKEN=**** (valor mascarado)`.
  - Credencial fixa no código aparece só com arquivo e linha, sem trecho (categoria 3).
  - Em `email=...&token=` na query string, troque o e-mail por `****` (categoria 9). O valor do token nunca entra no trecho.
- **Fora da busca.** Pastas `.git`, `node_modules`, `vendor`, `dist`, `build`, `.next`, `target`, `venv`, `.venv`, `__pycache__`, `.gradle`, `.idea`, `.terraform`, `coverage` e `Pods`, em qualquer nível. Também a pasta `migracao`, que guarda exportações com dados pessoais, e toda pasta `migrar-*-para-chargefy`, a da própria skill, para o inventário não achar a si mesmo. Arquivos `*.lock`, `package-lock.json`, `pnpm-lock.yaml`, `npm-shrinkwrap.json`, `*.min.js`, `*.map` e `*.svg`, além de binários.
- **Ocultos entram.** Busque também arquivos ocultos e os que estão no `.gitignore`.
- **Linhas.** Mostre cada achado como `arquivo:linha: trecho`. Duas ocorrências na mesma linha viram dois achados; achados idênticos contam uma vez. Ordene por arquivo e por número de linha. Mostre até 200 achados por categoria e diga quantos ficaram de fora. A contagem do resumo é sempre a real.

### Passo 1: arquivos que citam o PagBank

Liste os arquivos que casam com este padrão, sem diferenciar maiúsculas:

```text
pagseguro|pagbank|plugpag|pag_seguro
```

Essa lista alimenta a categoria 10. A categoria 3 usa um recorte dela: os arquivos que casam, sem diferenciar maiúsculas, com o padrão abaixo.

```text
pagseguro|pagbank
```

As demais categorias buscam em todo o repositório, fora do que as regras excluem. Se nenhum arquivo casar, faça o passo 2 mesmo assim: notificações, IDs e rotas do legado nem sempre citam o nome da origem.

### Passo 2: categorias

#### 1. Dependências

Só nos manifestos de pacote, em qualquer pasta: `package.json`, `requirements*.txt`, `pyproject.toml`, `Pipfile`, `setup.py`, `setup.cfg`, `composer.json`, `Gemfile`, `*.gemspec`, `pom.xml`, `build.gradle`, `build.gradle.kts`, `*.csproj`, `packages.config`, `go.mod`, `pubspec.yaml`, `Podfile`, `Package.swift` e `mix.exs`. Sem diferenciar maiúsculas:

```text
[A-Za-z0-9_./@-]*(pagseguro|pagbank|plugpag)[A-Za-z0-9_./-]*
```

#### 2. Variáveis de ambiente

Nos arquivos de ambiente, entram só as linhas de atribuição. Tire os espaços do início e um `export ` opcional. A linha é de atribuição se casar com:

```text
^[A-Za-z_][A-Za-z0-9_]*[ \t]*=
```

Mostre a linha se ela, no nome ou no valor, casar sem diferenciar maiúsculas com o padrão abaixo. O achado é `arquivo:linha: NOME=**** (valor mascarado)`. As outras linhas desses arquivos ficam de fora.

```text
PAGSEGURO|PAGBANK|PAG_SEGURO|PLUGPAG
```

No código, fora dos arquivos de ambiente, as referências a variáveis, diferenciando maiúsculas:

```text
(PAGSEGURO|PAGBANK|PAG_SEGURO|PLUGPAG)_[A-Z0-9_]+
```

Mostre primeiro os achados dos arquivos de ambiente.

#### 3. Credenciais fixas no código

Só nos arquivos do recorte do passo 1, fora os de ambiente. Sem diferenciar maiúsculas:

```text
(token|app_?key|app_?id|client_secret|secret|senha|password)["' ]*(=>|[:=])[ ]*["'][A-Za-z0-9+/_.-]{20,}["']|[?&](token|appKey)=[A-Za-z0-9-]{20,}|Bearer [A-Za-z0-9._-]{30,}
```

Para cada linha que casar, mostre só `arquivo:linha: possível credencial fixa no código (valor omitido)`. Cada linha conta uma vez.

#### 4. Hosts da API

Hosts atuais e legados, sem diferenciar maiúsculas:

```text
(sandbox\.api|secure\.sandbox\.api|secure\.api|api)\.pagseguro\.com|(sandbox\.)?api\.assinaturas\.pagseguro\.com|ws\.(sandbox\.)?pagseguro\.uol\.com\.br|stc\.(sandbox\.)?pagseguro\.uol\.com\.br|connect\.(sandbox\.)?pagseguro\.uol\.com\.br|assets\.pagseguro\.com\.br|edi\.api\.pagbank\.com\.br|(sandbox\.)?pagseguro\.uol\.com\.br|pagamento\.pagbank\.com\.br|assinaturas\.(sandbox\.)?pagbank\.com\.br
```

#### 5. Webhooks e notificações

Sem diferenciar maiúsculas:

```text
notificationCode|notificationType|notificationURL|payment_notification_urls|notification_urls|x-authenticity-token|x-payload-signature|x-product-origin|x-product-id|notifications/preferences|transactions/notifications|pre-approvals/notifications
```

#### 6. IDs e prefixos

IDs, colunas e campos da origem, em código, fixtures e migrations. Dois padrões, diferenciando maiúsculas, na mesma categoria. Primeiro os IDs:

```text
(ORDE|CHAR|QRCO|CUST|CARD|PLAN|SUBS|INVO|PAYM|CHEC|CBKS|ACCO|COUP|TOKE|PREF|NTF|3DS)_[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}
```

Depois as colunas, os campos e os códigos:

```text
(pagseguro|pagbank|pag_seguro)_[a-z0-9_]*(id|code|codigo|token|reference|referencia|status)\b|(pagseguro|pagbank|pagSeguro|pagBank)[A-Z][A-Za-z]*(Id|Code|Token|Reference|Status)\b|\b(transaction_code|pre_?approval_code|notification_code|sender_hash|transactionCode|preApprovalCode|senderHash)\b
```

#### 7. Front-end

SDK JS atual e biblioteca legada, diferenciando maiúsculas:

```text
checkout-sdk-js[A-Za-z0-9/._-]*|pagseguro\.min\.js|pagseguro\.directpayment\.js|PagSeguro\.(encryptCard|setUp|authenticate3DS)|PagSeguroDirectPayment(\.[A-Za-z]+)?|PagSeguroLightbox|createCardToken|onSenderHashReady|getSenderHash|encryptedCard
```

#### 8. Plugins e módulos

- Por nome: arquivos e pastas cujo nome contém `pagseguro` ou `pagbank`, sem diferenciar maiúsculas. As pastas fora da busca ficam de fora aqui também. Mostre `caminho: nome de arquivo ou pasta`.
- No conteúdo, sem diferenciar maiúsculas:

```text
pagbank-for-woocommerce|pagbank/payment-magento|PagBank/PaymentMagento|PagBank_PaymentMagento|pagseguro-modulo-prestashop|split-webkul-magento|split-magento|wp-content/plugins/[A-Za-z0-9_-]*(pagseguro|pagbank)[A-Za-z0-9_-]*|woocommerce[A-Za-z0-9_-]*(pagseguro|pagbank)[A-Za-z0-9_-]*
```

Mostre primeiro os achados por nome.

#### 9. Geração da API

Indícios da geração de API usada. Um projeto pode ter as duas. Cada uma vira uma seção própria no relatório, com contagem própria.

**Geração legada (v2 e v3).** XML, v2 e v3. Sem diferenciar maiúsculas:

```text
/v[23]/transactions[A-Za-z0-9/_-]*|/v2/checkout[A-Za-z0-9/_-]*|/v2/sessions|/pre-approvals[A-Za-z0-9/_-]*|paymentMode=default|creditCardToken|installmentQuantity|noInterestInstallmentQuantity|vnd\.pagseguro\.com\.br[A-Za-z0-9.+;=-]*|[?&]appID=|[?&]email=[^&"' ]*&token=
```

Antes de mostrar, troque por `****` o e-mail de cada trecho que casar com o padrão abaixo. Fica `email=****&token=`. Achados que ficarem idênticos depois da troca contam uma vez.

```text
([?&]email=)[^&]*(&token=)
```

**Geração atual (REST JSON).** Diferenciando maiúsculas:

```text
qr_codes|x-idempotency-key|reference_id|payment_methods_configs|recurrence_plan|next_invoice_at|best_invoice_date|billing_info|/oauth2/(authorize|token|refresh|revoke)|/public-keys|/charges/fees/calculate|/tokens/cards|/checkouts\b|/charges/[A-Za-z0-9_{}$.-]*/(cancel|capture)
```

#### 10. Arquivos que citam a origem

Varredura geral. Pega chamadas a classes do próprio projeto, textos de e-mail, tarefas agendadas e testes que nenhum padrão acima reconhece. Para cada arquivo da lista do passo 1, conte as linhas que casam com o padrão do passo 1, sem diferenciar maiúsculas. Mostre só nome e contagem: `arquivo: menções em N linha(s)`.

### Passo 3: relatório

Grave `migracao/inventario.md` e mostre ao usuário:

1. Cabeçalho: pasta analisada e ferramenta de busca usada.
2. Uma seção por categoria, com a contagem no título e os achados, ou "nada encontrado". A categoria 9 rende duas seções: geração legada e geração atual.
3. Resumo: contagem de cada seção e o total, que é a soma de todas. Na categoria 10, a contagem é de arquivos.
4. Fechamento:
   - Com total zero: a integração pode estar em um plugin de loja fora do repositório, em outro serviço, em uma ferramenta low-code ou em outra conta. Pergunte ao usuário antes de concluir que não há integração.
   - Com achados: o próximo passo é classificar cada ocorrência por geração de API e por perfil de projeto antes de mapear para a Chargefy.

Na fase 8, refaça o inventário. O resultado esperado é total zero, ou cada achado restante com justificativa no plano.
