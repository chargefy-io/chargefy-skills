# Fontes

**Para que serve:** registrar de onde veio cada fato deste pacote: a página, a data da leitura, se a leitura foi integral e o que ficou sem resposta.

**Quando ler:** quando o usuário perguntar de onde veio uma afirmação, quando uma chamada se comportar de forma diferente do que os arquivos descrevem, e antes de atualizar o pacote. Em qualquer fase.

**Resumo:**

- Todos os fatos foram lidos em 2026-12-14. Depois dessa data, confira a página antes de confiar num número.
- Chargefy: contrato OpenAPI (`info.version` `527a572d8571d190`), texto completo da documentação e as quatro skills oficiais.
- Iugu: 210 páginas de `https://dev.iugu.com/`, lidas na versão Markdown que o próprio site publica. 84 são citadas nos arquivos e 126 serviram de contexto.
- Nenhuma página foi lida só por resumo. Todas as leituras foram integrais.
- O que não está em página oficial está marcado como `A confirmar`, com número de pendência (P-01 a P-22).
- Em divergência entre este pacote e a página oficial, a página oficial vence. Corrija o arquivo.

## Sumário

1. Como ler este arquivo
2. Chargefy: contrato e documentação
3. Iugu: páginas citadas nos arquivos
4. Iugu: outras páginas lidas
5. Iugu: repositórios e suporte
6. Padrão de skills e ferramentas
7. Fatos a confirmar
8. Divergências e lacunas nas fontes
9. Como refazer a conferência
10. Pendências deste arquivo

## 1. Como ler este arquivo

| Termo | Significado |
| --- | --- |
| Integral | A página inteira foi lida, incluindo a definição OpenAPI embutida quando existe |
| Por resumo | Só um resumo da página foi lido. Fato vindo de resumo leva a marca `Conferir no original`. Não há nenhum caso neste pacote. |
| `A confirmar` | O fato não está em página oficial. O arquivo traz a pergunta exata e o número da pendência. |
| `I:` | Caminho de uma página em `https://dev.iugu.com/`. Exemplo: `I: reference/criar-fatura` é `https://dev.iugu.com/reference/criar-fatura`. |
| `C:` | Operação do contrato OpenAPI da Chargefy (`C: POST /v1/customers`) ou caminho de página em `https://docs.chargefy.io/` (`C: payments/pix`) |
| Temas | Onde o fato é usado: Roteiro, Inventário, Objetos, Webhooks, Exportação, Importação, Exemplos, Cartões, Virada, Armadilhas, Glossário, Problemas, Perguntas, Marketplace, Script |

Data de todas as leituras: 2026-12-14.

## 2. Chargefy: contrato e documentação

Fontes gerais:

| Fonte | O que foi usado | Leitura |
| --- | --- | --- |
| `https://docs.chargefy.io/openapi.json` | Operações, parâmetros obrigatórios e opcionais, enums de status, códigos de resposta e a lista de 72 eventos. `info.version`: `527a572d8571d190`. | Integral |
| `https://docs.chargefy.io/llms-full.txt` | Texto completo das páginas da documentação | Integral |
| `https://docs.chargefy.io/llms.txt` | Índice das páginas | Integral |
| `SKILL.md` das quatro skills oficiais da Chargefy (`chargefy`, `chargefy-payments`, `chargefy-billing`, `chargefy-platforms`), instaladas com `npx skills add https://docs.chargefy.io --skill <nome>` | Regras de idempotência, verificação de webhook, escopo de plataforma e limites do MCP, para este pacote não contradizer nenhuma | Integral |

Páginas de `https://docs.chargefy.io/` usadas, pelo caminho:

| Página | O que foi usado | Leitura | Temas |
| --- | --- | --- | --- |
| `api-reference/introduction` | URL base, autenticação por `Bearer`, formato das respostas | Integral | Objetos, Importação |
| `api-reference/authentication` | Tipos de chave, cabeçalho `Organization` e rotas em que ele não é aceito | Integral | Marketplace, Importação |
| `api-reference/errors` | Tipos e códigos de erro, `request_log_url`, cabeçalho `X-Request-Id` | Integral | Objetos, Importação, Problemas |
| `api-reference/idempotency` | `Idempotency-Key` em `POST` e `DELETE`, até 255 caracteres, 24 horas, `idempotency_key_reused`, `idempotency_key_in_progress` | Integral | Objetos, Importação, Exemplos |
| `api-reference/metadata` | Até 50 chaves, chave de 1 a 40 caracteres, valor de até 500, um nível, atualização substitui | Integral | Objetos, Importação, Perguntas |
| `api-reference/pagination` | `limit`, `starting_after`, `ending_before`, `has_more` | Integral | Objetos, Importação |
| `api-reference/rate-limits` | 120 consultas e 120 escritas por minuto por chave de organização, rajada de 40 em 10 segundos, 12 consultas idênticas por minuto, cotas de plataforma, `429`, `Retry-After` | Integral | Objetos, Importação, Marketplace, Perguntas |
| `api-reference/sandbox` | Chave de teste, e-mails que decidem o resultado de Pix e boleto, CPF de teste, cartões de teste | Integral | Objetos, Problemas, Perguntas |
| `api-reference/events/types` | Catálogo de tipos de evento | Integral | Webhooks, Problemas |
| `api-reference/webhooks/invoice.payment.failed` | Campos do evento | Integral | Webhooks |
| `api-reference/webhooks/subscription.canceled` | Campos do evento | Integral | Webhooks |
| `api-reference/webhooks/organization.review.required` | Campos do evento, `data.object.url` | Integral | Webhooks |
| `api-reference/webhooks/payout.paid` | Campos do evento | Integral | Webhooks |
| `api-reference/webhooks/payout.account.updated` | Campos do evento | Integral | Webhooks |
| `api-reference/webhooks/transaction.created` | Campos do evento | Integral | Webhooks |
| `api-reference/webhooks/transaction.paid` | Campos do evento | Integral | Webhooks |
| `integrate/webhooks/delivery` | Assinatura, tolerância de 5 minutos, tempo limite de 20 segundos, 9 tentativas em produção e 4 em teste, endpoint desativado depois de 68 horas | Integral | Webhooks, Perguntas |
| `integrate/webhooks/events` | Ordem e repetição de eventos | Integral | Webhooks |
| `migrate` | O que a Chargefy publica sobre migração: importação de assinaturas e o que não é importado | Integral | Cartões, Perguntas |
| `payments/import-subscriptions` | Importação por `POST /v1/subscriptions` com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior: "none"`. Três formas: ativa, em trial e cancelada. | Integral | Objetos, Webhooks, Importação, Perguntas |
| `payments/subscriptions-with-pix` | Assinatura cobrada por fatura (`send_invoice`): emissão, vencimento, lembretes e desfecho da fatura vencida | Integral | Webhooks, Cartões, Perguntas |
| `payments/test-subscriptions` | Teste de renovação no sandbox com preço diário | Integral | Problemas, Perguntas |
| `payments/customer-portal` | Portal do cliente, link público e limites de acesso | Integral | Cartões |
| `payments/customer-portal-api` | `POST /v1/customer-portal-sessions` e `flow_data` | Integral | Cartões |
| `payments/customer-portal-deep-links` | Link direto de tarefa e validade | Integral | Cartões, Perguntas |
| `payments/save-card-for-later` | Setup intent e eventos de cartão salvo | Integral | Objetos, Webhooks, Cartões, Perguntas |
| `payments/payment-methods` | Limites mínimo e máximo por forma de pagamento | Integral | Objetos, Perguntas |
| `payments/pix` | Validade do código, `expires_at`, reembolso em até 90 dias | Integral | Objetos, Perguntas |
| `payments/boleto` | Limites do boleto, PDF, ausência de reembolso pela Chargefy | Integral | Objetos, Webhooks |
| `payments/cards` | Nome na fatura do cartão, parcelamento | Integral | Objetos, Perguntas |
| `payments/refunds` | Regras de reembolso | Integral | Objetos |
| `payments/disputes` | Etapas da contestação e eventos `charge.dispute.*` | Integral | Objetos, Webhooks |
| `payments/revenue-recovery` | Retentativas de cobrança | Integral | Objetos |
| `payments/payouts` | Conta para saques e repasse automático do saldo | Integral | Objetos, Webhooks, Marketplace, Perguntas |
| `payments/affiliate-fees` | Base de cálculo, limites, validação, reembolso e assinaturas com afiliados | Integral | Marketplace, Perguntas |
| `business-model/fees` | Página pública de taxas. O pacote aponta para ela e não copia números. | Integral | Objetos, Virada, Marketplace, Perguntas |
| `go-live-checklist` | Itens de entrada em produção, usados nos pré-requisitos da virada | Integral | Virada |
| `get-started/ai-agents` | Tabela das quatro skills oficiais e o comando de instalação de cada uma | Integral | Roteiro |
| `platforms/connected-organizations` | Organização conectada, cabeçalho `Organization`, `charges_enabled`, `payouts_enabled` | Integral | Marketplace, Perguntas |
| `platforms/activate-organization-by-api` | Ativação pela API | Integral | Marketplace, Perguntas |
| `platforms/fee-plans` | Plano de taxas por organização | Integral | Marketplace, Perguntas |
| `platforms/test-in-sandbox` | Documentos de teste e limites do sandbox de plataforma | Integral | Marketplace |
| `platforms/webhooks` | Endpoint com `events_from: "platform"` | Integral | Marketplace |
| `mcp/installation` | Endereço `https://mcp.chargefy.io` e formas de conexão | Integral | Roteiro, Perguntas |
| `mcp/limits` | 30 escritas por minuto por conexão, sem envio em lote, chave de plataforma sem escrita | Integral | Importação, Perguntas |
| `ai-agents/claude-code` | Instalação das skills oficiais e do MCP no Claude Code | Integral | Roteiro |
| `ai-agents/codex` | Instalação das skills oficiais e do MCP no Codex | Integral | Roteiro |
| `api/openapi` | Geração de cliente tipado a partir do contrato | Integral | Importação, Exemplos |

## 3. Iugu: páginas citadas nos arquivos

Cada linha é um caminho em `https://dev.iugu.com/`. A leitura foi da versão Markdown que o site publica para a página (o mesmo endereço com o sufixo `.md`), que traz o texto e a definição OpenAPI da rota.

| Página | Título | Leitura | Temas |
| --- | --- | --- | --- |
| `changelog/30112026-nova-política-de-expiração-dos-tokens-de-api` | 30/11/2026 Nova política de expiração dos tokens de API | Integral | Objetos |
| `docs/bibliotecas` | Bibliotecas SDK | Integral | Inventário |
| `docs/campos-de-boleto-bancario` | Campos dos boletos e linha digitável: o que significam? | Integral | Objetos |
| `docs/cobrança-em-duas-etapas` | Cobrança em Duas Etapas (Captura Tardia) | Integral | Objetos |
| `docs/cobrar-com-pix-automatico-por-api` | Cobrar com Pix Automático via API | Integral | Webhooks |
| `docs/compartilhar-forma-de-pagamento` | Compartilhar forma de pagamento | Integral | Marketplace, Objetos |
| `docs/configuração-plugin-woocommerce-iugu-30` | Configurações do Plugin WooCommerce iugu 3.2.5+ | Integral | Perguntas |
| `docs/estorno` | Reembolso | Integral | Objetos |
| `docs/gatilhos` | Gatilhos | Integral | Perguntas, Webhooks |
| `docs/gatilhos-antecipacao` | Antecipação de Recebíveis | Integral | Webhooks |
| `docs/gatilhos-assinatura` | Assinatura | Integral | Objetos, Webhooks |
| `docs/gatilhos-fatura` | Fatura | Integral | Objetos, Webhooks |
| `docs/gatilhos-kyc` | KYC Verificação de Conta iugu | Integral | Marketplace, Webhooks |
| `docs/gatilhos-metodo-pagamento` | Método de Pagamento de Cliente | Integral | Webhooks |
| `docs/gatilhos-pagamento-boletos` | Pedido de Pagamento Pagamento de Boletos via Conta iugu | Integral | Webhooks |
| `docs/glossario` | Glossário | Integral | Perguntas, Virada |
| `docs/migração-de-dados-chave-gpg` | Migração de Dados: Chave GPG | Integral | Cartões, Perguntas |
| `docs/modulos-de-e-commerce` | Módulos Parceiros | Integral | Inventário |
| `docs/módulos-parceiro` | Plataformas Integradas na iugu | Integral | Inventário |
| `docs/pix-automático` | Pix Automático | Integral | Objetos, Perguntas |
| `docs/plataformas-comunicado` | Outras Plataformas e Módulos | Integral | Inventário |
| `docs/realizar-cobrança-com-pix-por-api` | Cobrar com PIX por API | Integral | Objetos |
| `docs/realizar-uma-cobrança-simples-via-boleto-por-api` | Cobrança simples Boleto Bancário | Integral | Objetos |
| `docs/segurança` | Segurança | Integral | Objetos |
| `docs/split-de-pagamentos` | Split de Pagamentos | Integral | Marketplace, Perguntas |
| `docs/tokenizacao-de-cartao-de-credito` | Tokenização de Cartão de Crédito | Integral | Objetos, Perguntas |
| `reference/adicionar-créditos` | Adicionar Créditos a Assinatura | Integral | Objetos |
| `reference/adicionar-domicilio-bancario` | Adicionar/cadastrar Domicílio Bancário | Integral | Marketplace, Objetos |
| `reference/alterar-assinatura` | Editar Assinatura | Integral | Objetos |
| `reference/alterar-o-plano` | Alterar Plano da Assinatura | Integral | Objetos |
| `reference/alterar-vencimento-da-fatura` | Alterar Vencimento da Fatura | Integral | Objetos |
| `reference/ativar-assinatura` | Ativar Assinatura | Integral | Objetos, Perguntas |
| `reference/autenticação` | Autenticação | Integral | Exportação, Objetos |
| `reference/buscar-assinatura` | Buscar Assinatura | Integral | Exportação |
| `reference/cancelar` | Cancelar Fatura | Integral | Objetos |
| `reference/capturar-fatura` | Capturar Fatura | Integral | Objetos |
| `reference/chave-de-idempotência` | Chave de Idempotência | Integral | Objetos |
| `reference/cobranca-direta` | Cobrança Direta | Integral | Objetos, Perguntas |
| `reference/conciliacao-de-saques` | Conciliação de Saques | Integral | Exportação, Marketplace, Objetos |
| `reference/configurar-conta` | Configurar Conta | Integral | Marketplace, Objetos |
| `reference/considerar-fatura-paga-externamente` | Considerar Fatura Paga Externamente | Integral | Objetos |
| `reference/criar-assinatura` | Criar Assinatura | Integral | Objetos |
| `reference/criar-cliente` | Criar Cliente | Integral | Objetos |
| `reference/criar-fatura` | Criar Fatura | Integral | Objetos, Webhooks |
| `reference/criar-forma-de-pagamento` | Criar Forma de Pagamento | Integral | Objetos |
| `reference/criar-gatilho` | Criar Gatilho | Integral | Webhooks |
| `reference/criar-plano` | Criar Plano | Integral | Objetos, Perguntas |
| `reference/criar-split-1` | Criar Splits | Integral | Marketplace, Objetos |
| `reference/criar-subconta` | Criar Subconta | Integral | Marketplace, Objetos |
| `reference/desativar-subconta` | Desativar Subconta | Integral | Marketplace |
| `reference/enviar-verificação-de-subconta` | Enviar Verificação de Subconta | Integral | Marketplace, Objetos |
| `reference/erros` | Tabela de Erros | Integral | Exportação, Objetos |
| `reference/extrato-de-faturas` | Extrato de Faturas | Integral | Exportação |
| `reference/extrato-financeiro` | Extrato Financeiro | Integral | Exportação, Objetos |
| `reference/gerar-segunda-via` | Gerar 2ª Via de Fatura | Integral | Objetos |
| `reference/informacoes-da-conta` | Informações da Conta | Integral | Exportação, Marketplace, Objetos |
| `reference/introdução-a-api` | Introdução à API | Integral | Exportação, Objetos, Perguntas |
| `reference/listar-as-subcontas` | Listar contas | Integral | Exportação, Marketplace |
| `reference/listar-assinaturas` | Listar Assinaturas | Integral | Exportação, Objetos |
| `reference/listar-cliente` | Listar Clientes | Integral | Exportação, Objetos |
| `reference/listar-contestacao` | Listar Contestação | Integral | Exportação, Virada |
| `reference/listar-eventos-disponíveis` | Listar Eventos Disponíveis | Integral | Exportação, Webhooks |
| `reference/listar-faturas` | Listar/Buscar Faturas | Integral | Exportação, Objetos, Virada |
| `reference/listar-forma-de-pagamento` | Listar Formas de Pagamento | Integral | Exportação, Objetos, Perguntas |
| `reference/listar-gatilhos` | Listar Gatilhos | Integral | Exportação |
| `reference/listar-plano` | Listar Planos | Integral | Exportação, Objetos |
| `reference/listar-recebiveis` | Listar Recebíveis | Integral | Exportação, Objetos |
| `reference/paginação` | Paginação | Integral | Exportação, Objetos |
| `reference/pedido-de-saque` | Pedido de Saque/Transferências Próprias | Integral | Marketplace, Objetos |
| `reference/reembolsar-fatura` | Reembolsar Fatura | Integral | Objetos |
| `reference/reembolso-boleto-bancario` | Reembolso Boleto Bancário Sugestão | Integral | Objetos |
| `reference/reembolso-cartao-de-credito` | Reembolso Cartão de Crédito | Integral | Objetos, Perguntas, Virada |
| `reference/reembolso-pix` | Reembolso Pix | Integral | Objetos |
| `reference/reenviar-gatilho-por-período` | Reenviar Gatilho (por período) | Integral | Webhooks |
| `reference/ref-lista-de-gatilhos-saque-mesmo-domicilio-bancario` | Saque Mesmo Domicílio Bancário | Integral | Marketplace, Webhooks |
| `reference/ref-lista-de-gatilhos-transferencia-entre-contas-iugu` | Transferência entre Contas iugu | Integral | Webhooks |
| `reference/remover-assinatura` | Remover Assinatura | Integral | Objetos |
| `reference/simular-alteração-de-plano` | Simular Alteração de Plano de Assinatura | Integral | Objetos |
| `reference/split-por-assinatura` | Split por Assinatura | Integral | Objetos |
| `reference/split-por-fatura` | Split por Fatura | Integral | Objetos |
| `reference/status` | Status de Fatura | Integral | Objetos |
| `reference/status-de-retorno-de-contestação` | Status de Retorno de Contestação | Integral | Objetos |
| `reference/suspender-assinatura` | Suspender Assinatura | Integral | Objetos, Perguntas |
| `reference/transferir-valor` | Transferir Valor entre contas iugu | Integral | Marketplace, Objetos |

## 4. Iugu: outras páginas lidas

Lidas na íntegra para entender o modelo e para procurar respostas às pendências. Nenhum fato deste pacote depende só delas. A lista serve para saber o que já foi conferido: se a resposta de uma pendência não está aqui, a página ainda não foi lida.

```text
changelog/01092026-pix-automático-suporte-à-jornada-2-de-adesão
changelog/10122026-dois-novos-gatilhos-para-pagamento-de-boleto-bancário
changelog/22102026-alterar-vencimento-da-fatura
changelog/27102026-listar-unidade-de-recebíveis-detalhamento-dos-destinos-de-pagamento
changelog/29072026-busca-de-fatura-por-linha-digitável
docs/agendar-nova-cobranca-com-pix-automatico-via-api
docs/bb-configuracoes-extras
docs/bibliotecas-rsa
docs/cc-configuracoes-extras
docs/chave-de-idempotência-1
docs/checkout
docs/cobranca-com-2-cartoes
docs/cobrança-recorrente-assinaturas
docs/cobranças-recorrentes-por-api-pix-automático
docs/configurar-subconta-por-api
docs/consultar-fatura-duplicada
docs/criar-verificar-e-configurar-subconta
docs/diferença-de-subconta-para-conta-mestre
docs/diferença-entre-cobrança-direta-e-fatura
docs/faturas-1
docs/funcionalidades-plugin-woocommerce-iugu-30
docs/gatilhos-da-iugu
docs/guide-cartoes-de-teste
docs/habilitar-métodos-de-pagamento-via-api
docs/introdução
docs/realizar-cobranças-recorrentes-por-api
docs/realizar-o-reembolso-de-faturas-estorno-por-api
docs/realizar-uma-cobrança-simples-no-cartão-de-crédito-por-api
docs/recursos-extras-cobrança-recorrente-assinaturas
docs/saque
docs/split-de-pagamento
docs/tokens-de-autenticacao
docs/tokens-de-cartão-de-crédito
docs/transferência-entre-contas-iugu
docs/transferências
docs/woocommerce-soluções-de-alguns-problemas
docs/zero-auth
reference/alterar-cartao-padrao-de-assinatura
reference/alterar-cliente
reference/alterar-forma-de-pagamento
reference/alterar-gatilho
reference/alterar-plano
reference/assinatura-cartao-de-credito-checkout-transparente
reference/assinatura-com-checkout-iugu
reference/assinautra-pix-checkout-transparente
reference/ativar-e-configurar-metodos-de-pagamento
reference/atualizar-subconta
reference/boleto-bancário-checkout-transparente
reference/buscar-cliente
reference/buscar-fatura-por-id-externos-de-subcontas
reference/buscar-fatura-por-ids-externos
reference/buscar-fatura
reference/buscar-forma-de-pagamento
reference/buscar-gatilho
reference/buscar-plano-pelo-identificador
reference/buscar-plano
reference/buscar-transferencia-bancaria
reference/buscar-um-agendamento-de-pix-automatico
reference/cancelar-agendamento-pix-automatico
reference/cancelar-pix-agendado-1
reference/cancelar-pix-agendado
reference/cancelar-pix-automatico
reference/cobranca-direta-com-2-cartoes
reference/cobranca-simples-com-boleto
reference/cobranca-simples-pix
reference/cobrança-simples-cartao-de-credito-nao-pci
reference/cobrança-simples-cartao-de-credito-pci
reference/collections
reference/compartilhar-metodo-de-pagamento
reference/configurar-pagamentos
reference/consultar-cancelamento-de-pix-automatico
reference/consultar-envio-de-documentos
reference/consultar-pix-automatico
reference/consultar-unidade-de-recebiveis
reference/consultar-zero-auth
reference/copy-of-reenvio-de-documentos-códigos-e-mensagens
reference/criar-e-verificar-subconta
reference/criar-metodo-de-pagamento
reference/criar-método-de-pagamento-não-pci
reference/criar-subconta-propriedades-do-response
reference/criar-token-de-api
reference/criar-token
reference/current-split
reference/desativar-subconta-copy
reference/disputar-contestacao
reference/extrato-consolidado-de-liquidados
reference/extrato-consolidado
reference/fluxos-de-implementação
reference/forçar-retentativa
reference/gerenciar-todos-os-metodos-de-pagamento-usuario
reference/getting-started-with-your-api
reference/informações-da-conta-propriedades-do-response
reference/int-ref-cartoes-de-teste
reference/listar-agendamentos-do-pix-automático
reference/listar-api-tokens
reference/listar-cancelamentos-de-pix-automatico
reference/listar-pix-automatico
reference/listar-transações-de-cartão-de-crédito
reference/listar-transferencia-bancaria
reference/listar-transferencias
reference/listar-unidade-de-recebiveis
reference/pix-automatico-jornada-2
reference/recebiveis-consolidados
reference/reemissao-de-fatura-expirada
reference/reenviar-documentos-para-verificar-conta-iugu-copy
reference/reenviar-documentos
reference/reenvio-de-documentos-codigos-e-mensagens
reference/ref-cartoes-de-teste
reference/ref-lista-de-gatilhos-antecipacao-de-recebiveis
reference/ref-lista-de-gatilhos-assinaturas
reference/ref-lista-de-gatilhos-faturas
reference/ref-lista-de-gatilhos-kyc
reference/ref-lista-de-gatilhos-metodo-de-pagamento-de-cliente
reference/remover-cliente
reference/remover-créditos
reference/remover-forma-de-pagamento
reference/remover-gatilho
reference/remover-plano
reference/remover-token-de-api
reference/renovar-api-token-de-usuario
reference/solicitar-retentativa-de-agendamento
reference/tabela-de-lrs
reference/tokens-e-iugujs
reference/transações
reference/verificar-envio-de-domicilio-bancario
reference/verificar-status-da-antecipação
```

Também foram lidos o índice `https://dev.iugu.com/llms.txt` e o mapa `https://dev.iugu.com/sitemap.xml`, para montar a lista de páginas.

## 5. Iugu: repositórios e suporte

| Fonte | O que foi usado | Leitura |
| --- | --- | --- |
| `https://github.com/iugu/iugu-node` (README) | Nome do pacote e forma de chamada, para o script de inventário | Integral |
| `https://github.com/iugu/iugu-php` (README) | Idem | Integral |
| `https://github.com/iugu/iugu-ruby` (README) | Idem | Integral |
| `https://github.com/iugu/iugu-python` (README) | Idem, e o nome `IUGU_API_TOKEN` | Integral |
| `https://github.com/iugu/iugu-java` (README) | Idem | Integral |
| `https://github.com/iugu/iugu-net` (README) | Não foi possível ler: o endereço do README respondeu `404` | Não lida (P-20) |
| `https://support.iugu.com/hc/pt-br/articles/25897597655451-Como-entro-em-contato-com-a-iugu` | Só o endereço, citado pela página de migração de dados da Iugu como canal de contato. O conteúdo do artigo não foi lido. | Não lida |

## 6. Padrão de skills e ferramentas

| Fonte | O que foi usado | Leitura |
| --- | --- | --- |
| `https://agentskills.io/specification` | Campos do cabeçalho (`name`, `description`, `license`, `compatibility`, `metadata`), limite de 1024 caracteres na descrição e de 500 em `compatibility`, `SKILL.md` com menos de 500 linhas, referências a um nível de profundidade | Integral |
| `https://code.claude.com/docs/en/skills` | Pastas `.claude/skills/<nome>/` e `~/.claude/skills/<nome>/`, chamada por `/nome`, campos que o Claude Code aceita e ignora | Integral |
| `https://developers.openai.com/codex/skills` | Pastas `.agents/skills` e `~/.agents/skills`, chamada por `$nome`, lista inicial sem descrições a partir do Codex CLI 0.176.0 | Integral |

## 7. Fatos a confirmar

Aqui ficam a pergunta de cada pendência e onde a resposta foi procurada sem sucesso.

| N | Pergunta | Quem responde | Onde foi procurado |
| --- | --- | --- | --- |
| P-01 | A Chargefy recebe uma base de cartões exportada pela Iugu? Por qual canal, com qual atestado PCI e qual chave, em que prazo, e como cada cartão é ligado ao `cus_*`? | Time da Chargefy | `C: migrate`, `C: payments/save-card-for-later`, contrato OpenAPI (sem rota de importação de cartão) |
| P-02 | O campo `canceled_at` é aceito em `POST /v1/subscriptions`? A página de importação e a descrição da operação citam o campo, mas o esquema do corpo não o lista. | Time da Chargefy | `C: payments/import-subscriptions`, contrato OpenAPI |
| P-03 | Qual é o prazo de análise da ativação de uma organização conectada, e existe caminho de ativação em lote? | Time da Chargefy | `C: platforms/connected-organizations`, `C: platforms/activate-organization-by-api`, `C: platforms/test-in-sandbox` |
| P-04 | Existe forma de dividir a venda por valor fixo, por meio de pagamento ou por número de parcelas? | Time da Chargefy | `C: payments/affiliate-fees`, contrato OpenAPI (`affiliates[]` só tem `affiliate_fee_rate`) |
| P-05 | Existe modelo de crédito pré-pago na Chargefy, equivalente à assinatura `credits_based` da Iugu? | Time da Chargefy | Contrato OpenAPI (só há registro de uso em item medido) |
| P-06 | Como pedir e acompanhar a antecipação de recebíveis? O contrato não tem rota nem evento. | Time da Chargefy | Contrato OpenAPI, `C: payments/payouts` |
| P-07 | Qual é o limite de requisições da API da Iugu em produção, e existe cabeçalho de espera na resposta `429`? | Suporte da Iugu | `I: reference/introdução-a-api`, `I: reference/erros`, `I: reference/paginação` |
| P-08 | Na Iugu, o que `cycled_at`, `in_trial` e `active: false` significam exatamente, e qual campo traz o fim do trial? | Suporte da Iugu | `I: reference/criar-assinatura`, `I: reference/buscar-assinatura`, `I: reference/listar-assinaturas` |
| P-09 | `cycles_count` conta o ciclo em andamento? | Suporte da Iugu | `I: reference/criar-assinatura`, `I: reference/criar-plano` |
| P-10 | `add_invoice_items` tem efeito numa assinatura importada, que não gera primeira fatura? | Time da Chargefy | `C: payments/import-subscriptions`, contrato OpenAPI |
| P-11 | Como converter `per_day_interest_value` e `per_day_interest_cents` da Iugu para `interest.percent_per_month`? | Time da Chargefy, com o financeiro do usuário | `I: reference/criar-fatura`, contrato OpenAPI |
| P-12 | Há campo de cópia de e-mail no cliente da Chargefy, equivalente a `cc_emails`? | Time da Chargefy | Contrato OpenAPI (`POST /v1/customers`) |
| P-13 | Qual é o prazo para reembolso de cartão na Chargefy? | Time da Chargefy | `C: payments/refunds`, `C: payments/cards`, contrato OpenAPI |
| P-14 | Numa venda por payment intent, dá para trocar o nome na fatura do cartão por cobrança, como o `soft_descriptor_light` fazia? | Time da Chargefy | `C: payments/cards`, contrato OpenAPI |
| P-15 | O que significam os gatilhos `invoice.partially_refunded`, `invoice.refund_reverted` e `invoice.rejected`, que a Iugu lista sem página de campos? | Suporte da Iugu | `I: reference/listar-eventos-disponíveis`, `I: docs/gatilhos-fatura` |
| P-16 | Qual é o formato exato do cabeçalho que a Iugu envia quando `authorization` está preenchido no gatilho? | Suporte da Iugu | `I: reference/criar-gatilho`, `I: docs/gatilhos` |
| P-17 | A Chargefy publica os IPs de origem dos webhooks? | Time da Chargefy | `C: integrate/webhooks/delivery` |
| P-18 | O painel da Iugu exporta clientes e assinaturas em arquivo? Em que formato e com quais colunas? | Suporte da Iugu | Páginas de `docs/` da seção 4 |
| P-19 | Quais plataformas de loja e ERP têm plugin ou integração pronta da Chargefy? | Time da Chargefy | `https://docs.chargefy.io/llms.txt` |
| P-20 | Qual é o nome do pacote NuGet e das classes do SDK `iugu-net`? | Suporte da Iugu | `I: docs/bibliotecas`, README do repositório (não lido) |
| P-21 | Na Iugu, a assinatura suspensa deixa de gerar faturas de renovação? | Suporte da Iugu | `I: reference/suspender-assinatura`, `I: reference/ativar-assinatura`, `I: docs/gatilhos-assinatura` |
| P-22 | Na Iugu, quem pode assinar o pedido de exportação de cartões, qual é o prazo, quais colunas o CSV traz e como o arquivo chega ao provedor de destino? | Suporte da Iugu | `I: docs/migração-de-dados-chave-gpg` |

## 8. Divergências e lacunas nas fontes

| Tema | O que as fontes dizem | Como o pacote trata |
| --- | --- | --- |
| Cartões salvos | A Iugu publica um pedido de exportação de dados de cartão para outro provedor com certificação PCI. A documentação pública da Chargefy não descreve o recebimento dessa base. | Não promete portabilidade. Explica os dois caminhos e manda falar com o time da Chargefy (P-01). |
| `canceled_at` | A página de importação e a descrição de `POST /v1/subscriptions` citam o campo. O esquema do corpo no contrato não o lista. | Trata como `A confirmar` (P-02). Não há exemplo de importação de histórico cancelado. |
| Taxas e prazo de recebimento | A página pública `business-model/fees` traz a condição padrão e avisa que a condição contratada pela conta sempre prevalece. Em plataforma, o prazo do cartão vem do plano de taxas de cada organização. | Não escreve taxa nem prazo. Aponta a condição da conta no Dashboard, a página pública e a confirmação com o time antes da primeira coorte. |
| Chave de plataforma no MCP | `C: mcp/limits` diz que chave de plataforma opera só para leitura no MCP. A skill oficial `chargefy-platforms` diz que o MCP não aceita chave de plataforma. | Escreve só o que as duas sustentam: o MCP não cria nem altera organização conectada. |
| Suspensão de assinatura na Iugu | A rota existe, mas a página não descreve o efeito sobre faturas futuras. | Mantém a suspensão no roteiro, com teste antes da primeira coorte e releitura no dia da renovação (P-21). |

## 9. Como refazer a conferência

1. Baixe `https://docs.chargefy.io/openapi.json` e compare `info.version` com `527a572d8571d190`. Se mudou, releia as operações citadas nos arquivos de importação e de exemplos.
2. Para cada página da seção 3, abra o endereço com o sufixo `.md` e compare com a linha da tabela que a cita.
3. Para cada pendência da seção 7, procure de novo nas páginas da coluna "Onde foi procurado". Se a resposta apareceu, troque o `A confirmar` pelo fato, com a fonte, e feche a pendência nesta tabela.
4. Atualize a data deste arquivo.

Regra para fato novo: só entra o que foi lido numa página oficial. O endereço entra neste arquivo no mesmo commit. Página lida só por resumo leva a marca `Conferir no original` até ser lida inteira.

## 10. Pendências deste arquivo

Os números são os da seção 7.

- P-20: o README de `https://github.com/iugu/iugu-net` não pôde ser lido. A linha de C# no inventário depende dele.
- P-18: nenhuma página de `docs/` lida descreve a exportação de clientes e assinaturas pelo painel.
