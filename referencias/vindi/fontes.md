# Fontes e pendências

**Para que serve:** registrar de onde veio cada fato desta skill, como a fonte foi lida e o que ainda está sem confirmação.

**Quando ler:** quando precisar conferir um fato, citar a origem de uma regra para o usuário, ou ver a lista de itens `A confirmar` antes de depender de um comportamento.

**Resumo:**

- Todas as fontes foram lidas em 2026-12-14.
- Lado Chargefy: contrato OpenAPI oficial e páginas em Markdown integral. Nenhum fato veio de resumo.
- Lado Vindi: especificação da API (Swagger) e artigos da central de ajuda em texto integral. Nenhum fato veio de resumo.
- Quatro divergências entre fontes oficiais estão registradas: três da Chargefy e uma da Vindi.
- Há 22 pendências numeradas, de P-01 a P-22. Cada uma tem a pergunta exata e quem responde.

## Sumário

1. Como as fontes foram lidas
2. Fontes da Chargefy
3. Fontes da Vindi
4. Fontes sobre o formato da skill
5. Fontes procuradas e não lidas
6. Divergências entre fontes oficiais
7. Lista de `A confirmar`
8. Pendências deste arquivo

## 1. Como as fontes foram lidas

| Marca | Significado |
| --- | --- |
| Contrato | Lido no contrato OpenAPI (`openapi.json`), campo a campo. É a fonte de verdade para endpoint, campo, tipo, enum e obrigatoriedade. |
| Integral | Página lida inteira, em Markdown ou em HTML convertido para texto, sem resumo de ferramenta. |
| Resumo | Lida por resumo de ferramenta de busca. Fato tirado só de resumo leva a marca `Conferir no original`. |

Nenhum fato desta skill tem a marca `Conferir no original`: não foi usado resumo.

## 2. Fontes da Chargefy

Base: `https://docs.chargefy.io`. Cada página também responde em Markdown com `.md` no fim do caminho.

| URL | Como foi lida | O que foi tirado |
| --- | --- | --- |
| `https://docs.chargefy.io/openapi.json` | Contrato | 111 caminhos, 53 objetos e 72 eventos de webhook. Campos, enums e obrigatoriedade de clientes, produtos, preços, assinaturas, itens, agendamentos, descontos, faturas, payment intents, setup intents, métodos de pagamento, reembolsos, sessões do portal, endpoints de webhook e eventos. |
| `https://docs.chargefy.io/llms-full.txt` | Integral | Documentação inteira em um arquivo. Usada para confirmar regras que o contrato não traz: um desconto por cobrança, antecedência da fatura de renovação, devolução por meio de pagamento, nome na fatura do cartão. |
| `https://docs.chargefy.io/migrate` | Integral | O que entra e o que não entra na migração, roteiro oficial, coleta de cartão antes da primeira renovação. |
| `https://docs.chargefy.io/payments/import-subscriptions` | Integral | As três formas de importar, de-para das datas, regras de validação, comportamento sem cartão e com cartão. |
| `https://docs.chargefy.io/api-reference/introduction` | Integral | Base `https://api.chargefy.io/v1`, autenticação por `Authorization: Bearer`, chaves `ch_test_*` e `ch_live_*`. |
| `https://docs.chargefy.io/api-reference/idempotency` | Integral | `Idempotency-Key` em `POST` e `DELETE`, 255 caracteres, 24 horas, `idempotency_key_reused`, `idempotency_key_in_progress`, `Idempotent-Replayed`, retomada em `POST /v1/subscriptions`. |
| `https://docs.chargefy.io/api-reference/rate-limits` | Integral | 120 consultas e 120 escritas por minuto, rajada de 40 em 10 segundos, 12 consultas idênticas por minuto, limites de chave de plataforma, `429` com `Retry-After`. |
| `https://docs.chargefy.io/api-reference/metadata` | Integral | 50 chaves, chave de 1 a 40 caracteres, valor de até 500, um nível, substituição na atualização. |
| `https://docs.chargefy.io/api-reference/errors` | Integral | Envelope de erro, tipos, códigos, o que pode ser repetido, valores mínimos e máximos por meio de pagamento. |
| `https://docs.chargefy.io/api-reference/pagination` | Integral | `limit` de 1 a 100, `starting_after`, `ending_before`, envelope `object`, `data`, `has_more`, `url`. |
| `https://docs.chargefy.io/api-reference/sandbox` | Integral | Cartões de teste, e-mails de teste para Pix e boleto, CPF fictício `529.982.247-25`, sandbox disponível antes da ativação. |
| `https://docs.chargefy.io/api-reference/dates-timezones-currencies` | Integral | Datas como instante em UTC, ISO 8601 com `Z` ou deslocamento, moeda `brl`, valores em centavos. |
| `https://docs.chargefy.io/api-reference/events/types` | Integral | Catálogo de eventos. Conferido contra os 72 eventos do contrato. |
| `https://docs.chargefy.io/integrate/webhooks/delivery` | Integral | Standard Webhooks, cabeçalhos, algoritmo, tolerância de 5 minutos, 20 segundos de timeout, 9 tentativas em cerca de 3 dias (4 em teste), endpoint falhando após 6 horas e desligado após 68 horas, reentrega manual. |
| `https://docs.chargefy.io/api/manage-webhook-endpoints` | Integral | Cadastro de endpoint pelo Dashboard e pela API, acompanhamento das entregas. |
| `https://docs.chargefy.io/payments/customers` | Integral | Modelo de cliente, documento único entre clientes ativos, busca. |
| `https://docs.chargefy.io/products-prices-discounts/manage-products-and-prices` | Integral | Produto e preço, campos financeiros imutáveis no preço. |
| `https://docs.chargefy.io/products-prices-discounts/create-and-apply-discounts` | Integral | Tipos e duração de desconto, no máximo um desconto por cobrança. |
| `https://docs.chargefy.io/payments/subscriptions` | Integral | Ciclo de vida e status da assinatura. |
| `https://docs.chargefy.io/payments/create-subscriptions-without-checkout` | Integral | `collection_method`, `payment_behavior`, cobrança por fatura. |
| `https://docs.chargefy.io/payments/subscriptions-with-pix` | Integral | Renovação por fatura, antecedência padrão de 3 dias configurável de 0 a 30, lembretes, trial exige cartão. |
| `https://docs.chargefy.io/payments/subscription-schedules` | Integral | Fases, `iterations`, `end_behavior`, cobrar N vezes e encerrar, assinatura criada com `customer`. |
| `https://docs.chargefy.io/payments/change-subscription-payment-method` | Integral | Troca de cartão pela API, pelo Dashboard e pelo portal, mudança de `collection_method`. |
| `https://docs.chargefy.io/payments/cancel-subscriptions` | Integral | Cancelar agora, cancelar no fim do período, desfazer cancelamento agendado. |
| `https://docs.chargefy.io/payments/revenue-recovery` | Integral | Retentativas padrão, ação final, e-mails de falha. |
| `https://docs.chargefy.io/payments/usage-based-billing` | Integral | Itens `metered`, registros de uso. |
| `https://docs.chargefy.io/payments/save-card-for-later` | Integral | Setup intent, `confirmSetup` no Chargefy.js, o que fica guardado do cartão, erros `single_use_card` e `card_setup_failed`. |
| `https://docs.chargefy.io/payments/customer-portal` | Integral | O que o cliente faz no portal, link público, validade dos links, limitações. |
| `https://docs.chargefy.io/payments/customer-portal-deep-links` | Integral | `flow_data.type`, troca de cartão do cliente, de uma assinatura e de uma fatura aberta. |
| `https://docs.chargefy.io/payments/test-subscriptions` | Integral | Como testar renovação, recusa e cobrança por fatura no modo de teste. Não há relógio de teste. Pix e boleto de fatura ficam pendentes no modo de teste. |
| `https://docs.chargefy.io/payments/hosted-invoice-page` | Integral | Página da fatura: `hosted_invoice_url`, validade de 30 dias do link, caixa **Usar este cartão nas próximas cobranças**, parcelamento conforme a configuração da organização. |
| `https://docs.chargefy.io/payments/payment-intents-and-setup-intents` | Integral | Diferença entre cobrar e salvar cartão. |
| `https://docs.chargefy.io/payments/create-payment` | Integral | Payment intent com cartão salvo e com Pix. |
| `https://docs.chargefy.io/payments/pix` e `https://docs.chargefy.io/payments/boleto` | Integral | Validade do código Pix, limites de valor do boleto. |
| `https://docs.chargefy.io/payments/payment-methods` | Integral | Comparação de cartão de crédito, Pix e boleto: valores mínimo e máximo, parcelamento, cobrança automática, reembolso. |
| `https://docs.chargefy.io/payments/installments` | Integral | Regra efetiva de parcelas, mínimo por parcela. |
| `https://docs.chargefy.io/payments/refunds` e `https://docs.chargefy.io/payments/refund-payment` | Integral | Reembolso total e parcial, devolução por meio de pagamento, `refund_period_expired`, `refund_not_supported`. |
| `https://docs.chargefy.io/payments/disputes` | Integral | Disputas e eventos `charge.dispute.*`. |
| `https://docs.chargefy.io/payments/invoices` | Integral | Fatura não substitui nota fiscal, multa e juros, página da fatura. |
| `https://docs.chargefy.io/payments/cards` | Integral | Nome na fatura do cartão: 5 a 22 caracteres, sem acentos, em maiúsculas. |
| `https://docs.chargefy.io/payments/split-sales-with-coproducers` | Integral | Split por parceria (`aff_*`) e `affiliate_fee_rate` em pontos-base. |
| `https://docs.chargefy.io/payments/create-hosted-checkout-page` | Integral | Checkout hospedado e sessão de checkout. |
| `https://docs.chargefy.io/payments/receivables-schedule` e `https://docs.chargefy.io/payments/payouts` | Integral | Onde ver a agenda de recebíveis e os saques. Nenhum prazo foi copiado para a skill. |
| `https://docs.chargefy.io/business-model/fees` | Integral | Página pública de taxas e disponibilidade. Nenhum valor foi copiado para a skill (pendência P-05). |
| `https://docs.chargefy.io/api/sdks` e `https://docs.chargefy.io/api/openapi` | Integral | Não há SDK de servidor. Tipos gerados do contrato. |
| `https://docs.chargefy.io/api/chargefy-js` | Integral | Chargefy.js no navegador, `confirmSetup` e `confirmPayment`. |
| `https://docs.chargefy.io/mcp/installation` | Integral | MCP em `https://mcp.chargefy.io`, transporte Streamable HTTP, comandos de instalação. |
| `https://docs.chargefy.io/ai-agents/claude-code` e `https://docs.chargefy.io/ai-agents/codex` | Integral | Como instalar as skills oficiais e o MCP em cada ferramenta. |
| `https://docs.chargefy.io/.well-known/skills/chargefy/SKILL.md` e as de `chargefy-payments`, `chargefy-billing`, `chargefy-platforms` | Integral | Regras das skills oficiais que esta skill não contradiz. |
| `https://docs.chargefy.io/go-live-checklist` | Integral | Itens de entrada em produção. |
| `https://docs.chargefy.io/platforms/connected-organizations` | Integral | Organizações filhas, header `Organization`, chave de plataforma. |

## 3. Fontes da Vindi

| URL | Como foi lida | O que foi tirado |
| --- | --- | --- |
| `https://vindi.github.io/api-docs/dist/` com a especificação em `https://app.vindi.com.br/api/v1/docs` | Integral (Swagger em JSON) | Todos os caminhos, parâmetros, modelos e enums: clientes, planos, produtos, assinaturas, itens, períodos, faturas, cobranças, transações, perfis de pagamento, métodos de pagamento, descontos, uso, notas fiscais, mensagens, notificações, pendências, lotes de remessa e de retorno. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/203020644` (Introdução à API de Recorrência da Vindi) | Integral | Base da API, HTTP Basic com `:` obrigatório, convenção de `id` e `code`, datas no fuso da conta, valores monetários como texto, paginação com `Total`, `Per-Page` e `Link`, `per_page` até 50. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/204163150` (consulta de listas, buscas e filtros usando query) | Integral | Operadores do parâmetro `query`. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/204075034` (limite de requisições) | Integral | 120 requisições por minuto, cabeçalhos `Rate-Limit-*`, `429` com `Retry-After`, pedido de aumento temporário por até uma semana. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/203063084` (códigos de retorno HTTP) | Integral | 200, 201, 400, 401, 402, 403, 404, 406, 422, 429, 500 e o formato de `errors`. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/29176832455963` (padrão RFC 2617) | Integral | `401` quando falta o separador `:`. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/203305800` (O que são e como funcionam os webhooks), com as imagens do artigo. Saiu do ar em 2026-12-15: a lista de eventos e os payloads atuais estão em `https://developers.vindi.com.br/reference/payload-dos-webhooks` | Integral | Formato do corpo, `User-Agent`, prazo de 20 segundos, até 8 tentativas em cerca de 48 horas, ordem não garantida, autenticação por usuário e senha na URL ou parâmetro secreto, TLS mútuo opcional, os 17 eventos. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/9223778888859` (Webhooks: boas práticas) | Integral | De 1 a 10 envios, desligamento de webhook com 100% de falha em 30 dias, limite de 10 cobranças nos eventos de fatura paga e cancelada. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/214920737` (endereços IP dos webhooks) | Integral | Existe lista de IPs de envio. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/115012242388` (área de testes, sandbox) e o artigo "Trial, Sandbox e Produção" | Integral | Sandbox em `sandbox-app.vindi.com.br`, conta independente, criada pelo painel. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/208756888` (cartões de teste) | Integral | Números de cartão de teste da Vindi. Não foram copiados. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/204406204` (Perfis de pagamento) e `https://atendimento.vindi.com.br/hc/pt-br/articles/115009609107` (perfis de pagamento via API) | Integral | Perfil de pagamento, chave pública para `POST /v1/public/payment_profiles`, `gateway_token` com validade de 5 minutos. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/23774343275547` (Tokenização de cartões) | Integral | Tokenização no navegador. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/232002627` (O que é o Gateway Vindi) e `https://atendimento.vindi.com.br/hc/pt-br/articles/115006049368` (A Vindi é segura?) | Integral | Os cartões ficam no cofre do Gateway Vindi, com certificação PCI. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/10393278799387` e `https://atendimento.vindi.com.br/hc/pt-br/articles/215606227` (Renova) | Integral | Atualização automática de cartões. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/4414742006555` (Vindi Pagamentos) | Integral | Diferença entre Vindi Recorrência e Vindi Pagamentos. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/360045673231` e `https://atendimento.vindi.com.br/hc/pt-br/articles/43288495934235` (adquirentes) | Integral | A conta processa por adquirentes configurados. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/360047017092` (Migração da base de cartões para entrada na Vindi) | Integral | Processo de entrada de cartões na Vindi. Não há artigo equivalente para saída. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/222116147` (Relatórios) | Integral | Relatórios do painel e exportação em planilha. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/360001856212` (remessa) | Integral | `export_batches` é arquivo de remessa bancária, não exportação de dados. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/203303380` (precificação de produtos) | Integral | Tipos de precificação. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/360041706992` (cancelar e reativar assinaturas) | Integral | Cancelamento, reativação durante o período e depois do término. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/360042139031` (estorno) | Integral | Estorno total e parcial, janela por adquirente. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/204146444` e `https://atendimento.vindi.com.br/hc/pt-br/articles/360002273312` (parcelamento) | Integral | Plano parcelado. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/224937988` e `https://atendimento.vindi.com.br/hc/pt-br/articles/204022814` (início, emissão, vencimento e modelo de cobrança) | Integral | Gatilho de cobrança pré-pago, pós-pago e dia fixo. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/23336173477019` (retentativas) e `https://atendimento.vindi.com.br/hc/pt-br/articles/12944844537499` (recuperação de inadimplência) | Integral | Retentativas automáticas e régua de comunicação. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/115005454887` (métodos de pagamento), `https://atendimento.vindi.com.br/hc/pt-br/articles/4770295332123` (Pix) e `https://atendimento.vindi.com.br/hc/pt-br/articles/115005359927` (débito em conta) | Integral | Métodos aceitos. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/9352403097243` (split na recorrência) | Integral | Split com participantes. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/12144588457115` (conciliação) | Integral | Conciliação entre Vindi Pagamentos e Recorrência. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/115010567727` (SDK PHP) e `https://atendimento.vindi.com.br/hc/pt-br/articles/35348728513691` (links para integrar) | Integral | SDK oficial em PHP e bibliotecas REST nas demais linguagens. |
| `https://atendimento.vindi.com.br/hc/pt-br/articles/215230548`, `https://atendimento.vindi.com.br/hc/pt-br/articles/360041053192` e `https://atendimento.vindi.com.br/hc/pt-br/articles/203532364` (página e link de pagamento) | Integral | Página de pagamento hospedada, link de pagamento e parâmetros da URL. |
| Artigo "Área do Cliente Vindi", em `https://atendimento.vindi.com.br` | Integral | A Área do Cliente é um portal de chamados de suporte, não um portal do assinante. |
| `https://github.com/vindi` e os arquivos README de `vindi-php`, `vindi-ruby`, `vindi-woocommerce`, `vindi-woocommerce-subscriptions` e `vindi-magento2` | Integral | Nomes de pacote, classes e variáveis de ambiente dos SDKs e plugins oficiais. |

## 4. Fontes sobre o formato da skill

| URL | Como foi lida | O que foi tirado |
| --- | --- | --- |
| `https://developers.openai.com/codex/skills.md` | Integral | Formato de skill lido pelo Codex. |
| `https://docs.chargefy.io/mcp/installation` | Integral | URL do MCP citada no `SKILL.md`. |

## 5. Fontes procuradas e não lidas

| Fonte | Situação | Efeito |
| --- | --- | --- |
| `https://developers.vindi.com.br/` | Respondeu HTTP 429 em 2026-12-14. Não foi lida. | Os fatos da Vindi vêm da especificação e da central de ajuda. Pendência P-20. |
| Artigos `10651680188827` (API de gestão do split), `360033694012` (excluir cliente), `15607699453339` (boas práticas de estorno), `29897421130907` (métodos alternativos), `203051744` (entidades básicas), `4769936725531` (retentativa com troca de perfil), `8517188432795` (filtros de relatórios) | Baixados e não lidos por inteiro. | Nenhum fato desta skill depende deles. |
| Política de portabilidade de saída de cartões da Vindi | Não foi encontrado documento oficial. | Pendência P-13. |

## 6. Divergências entre fontes oficiais

| Lado | Divergência | Como a skill trata |
| --- | --- | --- |
| Chargefy | A página de importação usa `canceled_at` em `POST /v1/subscriptions`. O contrato OpenAPI dessa operação não lista o campo. | Descreve a forma documentada e marca a pendência P-02. Valide em modo de teste antes de usar. |
| Chargefy | Na operação `POST /v1/prices`, a descrição diz `unit_amount` igual a `0` ou a partir de `500`. A descrição do campo diz que valores positivos podem começar em `1`. | Marca a pendência P-03 e manda testar em modo de teste todo preço abaixo de `500`. |
| Chargefy | O site e a página `business-model/fees` divergem sobre taxas e prazo de disponibilidade por método. | A skill não cita taxa nem prazo. Pendência P-05. |
| Vindi | O artigo de webhooks diz até 8 tentativas em cerca de 48 horas. O artigo de boas práticas diz de 1 a 10 envios. | A skill cita os dois e não depende do número. Pendência P-17. |

## 7. Lista de `A confirmar`

Quem responde: "Chargefy" é o time de produto, pelo canal `https://chargefy.io/conversar`. "Vindi" é o suporte ou o gerente de conta da Vindi.

| ID | Pergunta | Quem responde |
| --- | --- | --- |
| P-01 | Existe processo para a Chargefy receber a base de cartões exportada do cofre de outro provedor? Quais dados, formato, canal e prazo? | Chargefy |
| P-02 | `canceled_at` é aceito em `POST /v1/subscriptions`, como mostra a página de importação, apesar de não constar no contrato? | Chargefy |
| P-03 | Qual é o valor mínimo de `unit_amount` em preço recorrente: `1` ou `500`? | Chargefy |
| P-04 | Bolepix e cartão de débito, citados na página de taxas, existem como método na API? O contrato lista `credit_card`, `pix` e `boleto`. | Chargefy |
| P-05 | Qual fonte vale para taxas e prazo de recebimento por método: o site ou a página `business-model/fees`? | Chargefy |
| P-06 | Há forma documentada de importar assinatura ativa que está em atraso na origem, já como `past_due`? | Chargefy |
| P-07 | Como representar assinatura pós-paga de valor fixo (cobrança no fim do período)? | Chargefy |
| P-08 | O split aceita valor fixo, além do percentual de `affiliate_fee_rate`? | Chargefy |
| P-09 | A Chargefy atualiza automaticamente cartão vencido ou reemitido? | Chargefy |
| P-10 | A Chargefy publica plugin para WooCommerce, Magento ou OpenCart? | Chargefy |
| P-11 | A régua de cobrança envia SMS ou WhatsApp, além de e-mail? | Chargefy |
| P-12 | Agendamento com fases em assinatura importada, e assinatura com início futuro criada por agendamento: o comportamento é o mesmo de uma assinatura nativa? | Chargefy |
| P-13 | A Vindi exporta a base de cartões do cofre do Gateway Vindi para outro provedor com certificação PCI? Qual o processo, o formato e o prazo? | Vindi |
| P-14 | O corpo das listagens vem como lista na raiz ou dentro de uma chave com o nome do recurso? Com quantas casas decimais vêm os valores monetários em texto? | Vindi |
| P-15 | A paginação por `page` tem limite de profundidade, isto é, um teto de registros alcançáveis? A skill pagina por faixa de `id` para não depender disso. | Vindi |
| P-16 | O limite de 120 requisições por minuto vale por conta, por chave ou por IP? | Vindi |
| P-17 | Quantas tentativas de webhook valem: 8 ou 10? Existe identificador único por entrega? | Vindi |
| P-18 | Como obter os ciclos restantes de um desconto com `cycles`? | Vindi |
| P-19 | Quais são os valores de `trigger_type` das notificações, e o cancelamento de assinatura dispara mensagem ao cliente? | Vindi |
| P-20 | O portal `developers.vindi.com.br` traz alguma regra diferente da especificação e da central de ajuda? | Vindi |
| P-21 | A importação de assinatura ativa ou em trial emite o evento `subscription.created`? | Chargefy |
| P-22 | Na importação, `collection_method` igual a `send_invoice` e `days_until_due` podem ser enviados junto com `backdate_start_date`? | Chargefy |

## 8. Pendências deste arquivo

- P-20: ler `https://developers.vindi.com.br/` quando o portal voltar a responder e comparar com a especificação.
- Reler todas as URLs deste arquivo a cada nova versão da skill e atualizar a data de leitura.
