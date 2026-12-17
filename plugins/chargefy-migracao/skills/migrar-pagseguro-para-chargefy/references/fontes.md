# Fontes consultadas

## Para que serve

Lista cada página oficial que sustenta esta skill, a data da leitura, como foi lida e o que saiu dela. Serve para conferir um fato antes de depender dele e para saber o que revisar quando uma das APIs mudar.

## Quando ler

- Antes de afirmar ao usuário um detalhe da origem que decide dinheiro: status, prazo, limite ou formato.
- Quando uma tabela desta skill divergir do que a API responde.
- Ao atualizar a skill depois de uma mudança na API da origem ou da Chargefy.

## Resumo

- Data de verificação de tudo: 2026-12-14.
- Lado Chargefy: lido no contrato OpenAPI oficial (111 caminhos, 53 objetos, 72 eventos) e em páginas em Markdown lidas por inteiro.
- Lado PagBank: só os dois índices `llms.txt` foram lidos por inteiro. Todas as outras páginas foram lidas por resumo automático, então cada fato da origem leva a marca `Conferir no original`.
- Nenhuma chamada autenticada foi feita a nenhuma API. Nada aqui foi testado contra uma conta real.
- Registros públicos de pacotes foram consultados só para confirmar que um nome existe, não para confirmar quem publica.

## Sumário

1. Níveis de leitura
2. Chargefy: contrato e páginas
3. PagBank: API atual
4. PagBank: legado v2 e v3
5. PagBank: páginas comerciais e repositórios
6. Registros públicos de pacotes
7. Formato de skills
8. Pendências deste arquivo

## 1. Níveis de leitura

| Nível | O que significa | Como tratar |
| --- | --- | --- |
| Contrato | Lido no arquivo `openapi.json` oficial da Chargefy | Nome de campo, enum e caminho são exatos |
| Integral | Página em Markdown lida por inteiro | Texto e números são os da página |
| Resumo | Página lida por meio de um resumo automático do conteúdo | `Conferir no original` antes de depender do detalhe |
| A confirmar | Não foi encontrado em página oficial | Pergunte a quem responde. A pergunta exata está na pendência |

## 2. Chargefy: contrato e páginas

Todas lidas em 2026-12-14. A base das páginas é `https://docs.chargefy.io`.

| Código | URL | Nível | O que foi tirado |
| --- | --- | --- | --- |
| CF-OAS | `https://docs.chargefy.io/openapi.json` | Contrato | Caminhos, campos de requisição, objetos, enums e os 72 eventos |
| CF-IDX | `https://docs.chargefy.io/llms-full.txt` | Integral | Texto completo da documentação, usado para conferir regras em prosa |
| CF-MIG | `https://docs.chargefy.io/migrate` | Integral | O que entra na migração e o que não entra |
| CF-IMP | `https://docs.chargefy.io/payments/import-subscriptions` | Integral | Importação por `POST /v1/subscriptions`, as três formas, validações e o de-para de datas |
| CF-SUB | `https://docs.chargefy.io/api-reference/subscriptions/create` | Integral | Campos da criação de assinatura |
| CF-IDEM | `https://docs.chargefy.io/api-reference/idempotency` | Integral | `Idempotency-Key`, 255 caracteres, 24 horas, `Idempotent-Replayed` |
| CF-RL | `https://docs.chargefy.io/api-reference/rate-limits` | Integral | Cotas por chave, `429`, `Retry-After` |
| CF-ERR | `https://docs.chargefy.io/api-reference/errors` | Integral | Formato do erro, códigos e tratamento por código |
| CF-META | `https://docs.chargefy.io/api-reference/metadata` | Integral | Limites de `metadata` e a regra de substituição |
| CF-PAG | `https://docs.chargefy.io/api-reference/pagination` | Integral | `limit`, `starting_after`, `ending_before`, `has_more` |
| CF-SBX | `https://docs.chargefy.io/api-reference/sandbox` | Integral | Chaves de teste e documentos de teste |
| CF-AUTH | `https://docs.chargefy.io/api-reference/authentication` | Integral | `Authorization: Bearer`, prefixos das chaves |
| CF-DATE | `https://docs.chargefy.io/api-reference/dates-timezones-currencies` | Integral | Datas com fuso, centavos, moeda |
| CF-EVT | `https://docs.chargefy.io/api-reference/events/types` | Integral | Catálogo de eventos |
| CF-WH | `https://docs.chargefy.io/integrate/webhooks/delivery` | Integral | Assinatura Standard Webhooks, tolerância, tentativas, ordem, desligamento do endpoint |
| CF-WHC | `https://docs.chargefy.io/api-reference/webhook-endpoints/create` | Integral | Cadastro do endpoint e o `secret` |
| CF-PORTAL | `https://docs.chargefy.io/payments/customer-portal` | Integral | Portal do cliente, validade dos links, regra do cartão salvo em assinatura paga por fatura |
| CF-PAPI | `https://docs.chargefy.io/payments/customer-portal-api` | Integral | `POST /v1/customer-portal-sessions` e `flow_data` |
| CF-DEEP | `https://docs.chargefy.io/payments/customer-portal-deep-links` | Integral | Link direto de uma tarefa: `flow_data.type`, validade de 30 dias, cartão de assinatura e de fatura aberta |
| CF-SAVE | `https://docs.chargefy.io/payments/save-card-for-later` | Integral | Setup Intent, Chargefy.js, `pm_*` |
| CF-JS | `https://docs.chargefy.io/api/chargefy-js` | Integral | Chargefy.js no navegador |
| CF-SDK | `https://docs.chargefy.io/api/sdks` | Integral | Não há SDK de servidor. Tipos gerados do OpenAPI |
| CF-PM | `https://docs.chargefy.io/payments/payment-methods` | Integral | Meios aceitos, mínimos e máximos por meio |
| CF-PIX | `https://docs.chargefy.io/payments/pix` | Integral | Validade do código Pix e reembolso |
| CF-BOL | `https://docs.chargefy.io/payments/boleto` | Integral | Boleto por checkout ou fatura, endereço completo |
| CF-CARD | `https://docs.chargefy.io/payments/cards` | Integral | Cartão de crédito, sem desafio 3DS |
| CF-INST | `https://docs.chargefy.io/payments/installments` | Integral | Parcelas e quem paga o juro |
| CF-REF | `https://docs.chargefy.io/payments/refunds` | Integral | Reembolso por meio de pagamento |
| CF-DISP | `https://docs.chargefy.io/payments/disputes` | Integral | Disputas e prazo de defesa |
| CF-REC | `https://docs.chargefy.io/payments/revenue-recovery` | Integral | Agenda de novas tentativas e ação final |
| CF-SPIX | `https://docs.chargefy.io/payments/subscriptions-with-pix` | Integral | Renovação por fatura |
| CF-TRIAL | `https://docs.chargefy.io/payments/subscription-trial` | Integral | Trial e o aviso de fim |
| CF-CUS | `https://docs.chargefy.io/payments/customers` | Integral | Cliente, documento único por organização |
| CF-PAY | `https://docs.chargefy.io/payments/payouts` | Integral | Repasses |
| CF-RCV | `https://docs.chargefy.io/payments/receivables-schedule` | Integral | Agenda de recebíveis |
| CF-FEES | `https://docs.chargefy.io/business-model/fees` | Integral | Só o endereço da página pública de taxas. Nenhum valor foi copiado |
| CF-PLAT | `https://docs.chargefy.io/platforms/overview` | Integral | Chargefy for Platforms |
| CF-ORG | `https://docs.chargefy.io/platforms/connected-organizations` | Integral | Organizações filhas, header `Organization` |
| CF-FP | `https://docs.chargefy.io/platforms/fee-plans` | Integral | Plano de taxas da organização filha |
| CF-PSBX | `https://docs.chargefy.io/platforms/test-in-sandbox` | Integral | Documentos de teste para organizações |
| CF-AFF | `https://docs.chargefy.io/payments/affiliates` | Integral | Afiliados e comissões |
| CF-MCP | `https://docs.chargefy.io/mcp/installation` | Integral | Endereço do MCP e comandos de instalação |
| CF-CC | `https://docs.chargefy.io/ai-agents/claude-code` | Integral | Instalação das skills oficiais no Claude Code |
| CF-CX | `https://docs.chargefy.io/ai-agents/codex` | Integral | Instalação das skills oficiais no Codex |
| CF-SK | `https://docs.chargefy.io/.well-known/skills/` | Integral | As quatro skills oficiais: `chargefy`, `chargefy-payments`, `chargefy-billing`, `chargefy-platforms` |
| CF-LIVE | `https://docs.chargefy.io/go-live-checklist` | Integral | Itens de entrada em produção |

## 3. PagBank: API atual

Todas lidas em 2026-12-14, por resumo. Base: `https://developer.pagbank.com.br`. Cada fato vindo destas páginas leva `Conferir no original`.

| Código | URL | O que foi tirado |
| --- | --- | --- |
| PB-IDX | `https://developer.pagbank.com.br/llms.txt` | Índice das páginas. Lido por inteiro |
| PB-01 | `/reference/introducao`, `/docs/apis-pagbank`, `/docs/pedidos-e-pagamentos-order` | Serviços, verbos `GET`, `POST` e `PUT`, formato JSON |
| PB-02 | `/reference/objeto-order`, `/reference/criar-pedido` | Campos do pedido e da cobrança, prefixos `ORDE_` e `CHAR_` |
| PB-03 | `/reference/consultar-pedido`, `/reference/consultar-pedido-parametros` | `GET /orders/{order_id}`, busca por `charge_id`, retenção de 36 meses |
| PB-04 | `/reference/criar-pedido-com-qr-code-pix-v2` | `qr_codes`, validade padrão do QR Code |
| PB-05 | `/reference/criar-pagar-pedido-com-boleto` | Boleto, `due_date`, instruções, valor mínimo |
| PB-06 | `/reference/criar-pagar-pedido-com-cartao`, `/reference/criar-pagar-pedido-com-token-pagbank`, `/reference/validar-armanezar-cartao-pagbank` | `card.encrypted`, `card.store`, `card.id`, as duas frases sobre o token |
| PB-07 | `/reference/criar-pagar-pedido-com-3ds-validacao-pagbank` | `authentication_method` |
| PB-08 | `/reference/cancelar-pagamento`, `/page/passo-a-passo-devolvendo-uma-cobrança-paga` | `POST /charges/{charge_id}/cancel`, devolução parcial e total |
| PB-09 | `/reference/consultar-taxas-transacao` | `GET /charges/fees/calculate` |
| PB-10 | `/reference/divisao-de-pagamento`, `/reference/como-utilizar-a-divisao-de-pagamento` | `splits`, `FIXED` e `PERCENTAGE`, custódia, repasse de chargeback |
| PB-11 | `/reference/webhooks` | `notification_urls`, uma URL por pedido, corpo igual à resposta, formato legado nos eventos pós-transacionais |
| PB-12 | `/reference/confirmar-autenticidade-da-notificacao`, `/reference/validacao-de-autenticidade` | `x-authenticity-token`, `x-payload-signature` |
| PB-13 | `/reference/criar-preferencia` | API de Notificação, `PREF_`, eventos `CHARGEBACK`, `ENROLLMENT`, `CANCELLATION`, `ORDER.CHARGE` |
| PB-14 | `/docs/chaves-publicas`, `/docs/chaves-publicas-e-de-idempotencia` | Chave pública, rotação, menção a chave de idempotência |
| PB-15 | `/docs/token-de-autenticacao`, `/docs/ambientes-disponiveis` | `Authorization: Bearer`, hosts de sandbox e produção |
| PB-16 | `/docs/connect`, `/reference/solicitar-autorizacao-via-connect-authorization` | OAuth, parâmetros e scopes |
| PB-17 | `/docs/checkout`, `/reference/objeto-checkout`, `/reference/webhooks-checkout` | Campos, status e notificações do Checkout PagBank |
| PB-18 | `/reference/objeto-plano`, `/reference/listar-planos` | Plano, `PLAN_`, `GET /plans` |
| PB-19 | `/reference/objeto-assinante`, `/reference/listar-assinantes` | Assinante, `CUST_`, `GET /customers` |
| PB-20 | `/reference/objeto-assinatura`, `/reference/listar-assinaturas`, `/reference/criar-assinatura`, `/reference/consultar-assinatura` | Assinatura, `SUBS_`, status, filtros da listagem |
| PB-21 | `/reference/listar-faturas-de-assinatura`, `/reference/consultar-fatura`, `/reference/listar-pagamentos` | Faturas `INVO_`, pagamentos `PAYM_`, filtros e paginação |
| PB-22 | `/reference/webhooks-assinaturas`, `/docs/preferencias-de-notificacao` | Eventos da recorrência e gatilhos de e-mail |
| PB-23 | `/docs/retentativas-assinaturas` | Retentativas e ação final |
| PB-24 | `/reference/cancelar-assinatura`, `/reference/suspender-assinatura`, `/reference/ativar-assinatura` | `PUT /subscriptions/{id}/cancel`, `/suspend` e `/activate`, `x-idempotency-key`, erro `card_no_longer_in_customer_wallet` |
| PB-25 | `/docs/assinaturas`, `/docs/pagamentos-recorrentes`, `/docs/autenticacao-pagamentos-recorrentes`, `/reference/testar-sua-integracao-pagamentos-recorrentes` | Visão geral da recorrência e host de sandbox |
| PB-26 | `/docs/chargeback`, `/reference/objeto-chargeback` | Chargeback `CBKS_`, status e classificação |
| PB-27 | `/reference/objeto-account` | Conta `ACCO_`, tipos |
| PB-28 | `/docs/edi`, `/docs/api-do-extrato-edi` | API do extrato EDI |
| PB-29 | `/docs/codigos-de-status`, `/reference/codigos-de-erro-order`, `/reference/codigos-de-erros-assinaturas` | Status HTTP, códigos de erro e formato `error_messages` |
| PB-30 | `/docs/woocommerce`, `/docs/processo-de-integracao-woocommerce`, `/docs/modulo-magento`, `/docs/instalando-o-magento-24`, `/docs/opencart` | Plugins e módulos oficiais |

## 4. PagBank: legado v2 e v3

Todas lidas em 2026-12-14, por resumo. Base: `https://developer.pagbank.com.br/v1.0`. Cada fato leva `Conferir no original`.

| Código | URL | O que foi tirado |
| --- | --- | --- |
| PB-IDX1 | `https://developer.pagbank.com.br/v1.0/llms.txt` | Índice das páginas legadas. Lido por inteiro |
| PB-L1 | `/docs/api-notificacao-v1` | `notificationCode`, `notificationType`, reenvio, status de 1 a 9, tipos de meio de pagamento, campos financeiros |
| PB-L2 | `/reference/autenticacao` | `email` e `token` na query string, `appID` e `appKey`, hosts |
| PB-L3 | `/reference/api-checkout-transparente-consulta-dos-detalhes-da-transacao`, `/docs/checkout-web-consulta` | `GET /v3/transactions/{transactionCode}`, campos do XML, busca por data |
| PB-L4 | `/docs/recorrencia-guia-fluxo-consulta`, `/reference/consulta-por-intervalo-de-datas`, `/reference/pagamento-recorrente-tabelas-de-status-e-erros`, `/reference/suspensão-e-reativação`, `/reference/cancelamento-de-adesão` | Adesões (pre-approvals), status, ordens de pagamento, suspensão e cancelamento |
| PB-L5 | `/reference/transparente-introducao`, `/reference/transparente-cartao-de-credito`, `/reference/transparente-biblioteca-javascript` | Checkout Transparente, `PagSeguroDirectPayment`, `createCardToken` |
| PB-L6 | `/reference/api-checkout-transparente-estornar-transacao` | `POST /v2/transactions/refunds` |
| PB-L7 | `/docs/split-introducao` | Split legado, Primário e Secundário |

## 5. PagBank: páginas comerciais e repositórios

| Código | URL | Nível | O que foi tirado |
| --- | --- | --- | --- |
| PB-FAQ | `https://faq.pagbank.com.br/duvida/o-que-e-e-como-funciona-o-link-de-pagamento-do-pagbank/76` | Resumo | Meios aceitos no Link de Pagamento e a existência de plano de recebimento escolhido pela conta. Nenhum prazo nem taxa foi copiado |
| PB-GH | `https://github.com/pagseguro` | Resumo | Nomes dos repositórios de plugins e bibliotecas |

## 6. Registros públicos de pacotes

Consultados em 2026-12-14 só para confirmar que o nome existe. Existir no registro não prova que o pacote é oficial nem que está mantido.

| Registro | Nomes que existem | Nomes testados que não existem |
| --- | --- | --- |
| npm | `pagseguro`, `pagseguro-nodejs`, `pagbank`, `pagseguro-payment`, `pagseguro-node`, `node-pagseguro`, `pagseguro.js`, `react-native-pagseguro-plugpag` | `pagbank-sdk` |
| Packagist | `pagseguro/pagseguro-php-sdk`, `pagseguro/php`, `pagbank/payment-magento`, `michael/laravelpagseguro`, `artistas/laravel-pagseguro` | `pagseguro/pagseguro-sdk-php`, `laravel/pagseguro` |
| PyPI | `pagseguro` | `python-pagseguro`, `pagbank`, `pagseguro-python-sdk` |
| RubyGems | `pagseguro-oficial`, `pagseguro`, `pag_seguro` | nenhum |
| NuGet | `uol.pagseguro` | nenhum |
| Maven Central | grupo `br.com.uol.pagseguro` | nenhum |

## 7. Formato de skills

| Código | URL | Nível | O que foi tirado |
| --- | --- | --- | --- |
| SK-CX | `https://learn.chatgpt.com/docs/build-skills` | Integral | Pastas lidas pelo Codex, invocação com `$nome`, lista inicial sem descrições a partir do Codex CLI 0.176.0 |
| SK-AS | `https://agentskills.io/specification` | Integral | Campos do cabeçalho e seus limites: `name` com até 64 caracteres e igual ao nome da pasta, `description` com até 1024, `compatibility` com até 500, `metadata` de texto para texto. `SKILL.md` com menos de 500 linhas e corpo recomendado abaixo de 5.000 tokens. Referências a um nível de profundidade. Validador `skills-ref validate` |

## 8. Pendências deste arquivo

- P-34. `A confirmar` com quem mantém esta skill na Chargefy: há como obter as páginas da documentação do PagBank em texto integral, para trocar o nível de Resumo por Integral? Nenhuma página do PagBank foi lida por inteiro além dos dois índices.
- O validador `skills-ref validate`, citado em SK-AS, não foi rodado nesta skill, porque exige instalar um pacote. Rode antes de publicar.
- P-29. `A confirmar` com o suporte do PagBank: quais repositórios da organização no GitHub ainda recebem manutenção hoje? Eles foram vistos só pela página da organização.
