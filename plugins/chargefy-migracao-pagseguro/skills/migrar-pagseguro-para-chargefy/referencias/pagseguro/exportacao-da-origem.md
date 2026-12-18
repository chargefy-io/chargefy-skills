# Exportação dos dados do PagSeguro / PagBank

## Para que serve

Diz, objeto por objeto, de onde tirar os dados da origem: chamada exata, filtros, paginação, limite de requisições, campos usados, exemplo de `curl`, resposta enxuta, como retomar e quanto tempo leva.

## Quando ler

- Na Fase 3, para estimar o tempo de exportação no plano.
- Na Fase 5, antes de escrever o script de exportação.
- Quando a exportação parar no meio ou devolver menos registros do que o esperado.

## Resumo

- A API de Pagamento Recorrente lista assinantes, planos, assinaturas, faturas e pagamentos com `offset` e `limit`.
- A API de Pedidos não lista pedidos por período. A fonte de clientes de venda avulsa é o banco do próprio cliente.
- O legado busca transações e adesões por janela de datas, com resposta em XML e credenciais na query string.
- A origem não publica o limite de requisições em número. Comece com 1 requisição por segundo e ajuste.
- Toda exportação fica em `migracao/export/`, fora do Git, e é apagada ao final, porque tem dados pessoais.
- Número de cartão, CVV e token de cartão não entram em nenhum arquivo.

## Sumário

1. Legenda das fontes
2. O que exportar
3. Regras do script de exportação
4. Assinantes (recorrência atual)
5. Planos (recorrência atual)
6. Assinaturas (recorrência atual)
7. Faturas de cada assinatura (recorrência atual)
8. Pagamentos da recorrência (arquivo histórico)
9. Pedidos e compradores (API de Pedidos)
10. Transações (legado v2 e v3)
11. Adesões (recorrência legada)
12. Extrato EDI, painel e plugin de loja
13. Formato intermediário
14. Conversões do legado
15. Pendências deste arquivo

## 1. Legenda das fontes

Data de verificação: 2026-12-14. Todas as fontes abaixo foram lidas por resumo automático da página oficial: cada fato desta página leva `Conferir no original`.

| Código | Fonte |
| --- | --- |
| PB-03 | `https://developer.pagbank.com.br/reference/consultar-pedido` e `/reference/consultar-pedido-parametros` |
| PB-18 | `https://developer.pagbank.com.br/reference/listar-planos` |
| PB-19 | `https://developer.pagbank.com.br/reference/listar-assinantes` |
| PB-20 | `https://developer.pagbank.com.br/reference/listar-assinaturas` e `/reference/consultar-assinatura` |
| PB-21 | `https://developer.pagbank.com.br/reference/listar-faturas-de-assinatura`, `/reference/consultar-fatura` e `/reference/listar-pagamentos` |
| PB-25 | `https://developer.pagbank.com.br/docs/autenticacao-pagamentos-recorrentes` |
| PB-28 | `https://developer.pagbank.com.br/docs/api-do-extrato-edi` |
| PB-29 | `https://developer.pagbank.com.br/docs/codigos-de-status`, `/reference/codigos-de-erro-order` e `/reference/codigos-de-erros-assinaturas` |
| PB-L1 | `https://developer.pagbank.com.br/v1.0/docs/api-notificacao-v1` |
| PB-L2 | `https://developer.pagbank.com.br/v1.0/reference/autenticacao` |
| PB-L3 | `https://developer.pagbank.com.br/v1.0/docs/checkout-web-consulta` |
| PB-L4 | `https://developer.pagbank.com.br/v1.0/reference/consulta-por-intervalo-de-datas` e `/v1.0/docs/recorrencia-guia-fluxo-consulta` |

## 2. O que exportar

| Dado | Para quê | Entra na Chargefy? |
| --- | --- | --- |
| Clientes: nome, e-mail, CPF ou CNPJ, telefone, endereço | Criar os `cus_*` | Sim |
| Planos: valor, intervalo, trial | Criar produtos e preços | Sim |
| Assinaturas ativas e em trial, com a próxima cobrança | Importar sem cobrar o período atual | Sim |
| Assinaturas canceladas | Histórico | Sim, como registro inerte, se o usuário quiser |
| Bandeira e últimos 4 dígitos do cartão | Texto do e-mail de recoleta | Não. Só comunicação |
| Vendas, faturas e pagamentos já processados | Contabilidade e suporte | Não. Guarde em arquivo |
| Boletos e Pix em aberto, pedidos em análise | Saber o que ainda liquida na origem | Não. Terminam na origem |
| Chargebacks em aberto | Prazo de defesa | Não. Terminam na origem |
| Recebíveis futuros | Fluxo de caixa da virada | Não |

## 3. Regras do script de exportação

- Só leitura na origem. Nenhum `POST`, `PUT` ou cancelamento, porque a exportação não pode mudar o que o cliente final paga.
- Credenciais vêm de variável de ambiente. Nunca em argumento de linha de comando, que fica no histórico do shell.
- Antes do primeiro arquivo, acrescente `migracao/` ao `.gitignore` e confirme com `git check-ignore migracao/`.
- Saída em `migracao/export/`. Os arquivos têm dados pessoais (LGPD). Apague ao final da migração.
- Retomável: grave o ponto de controle em `migracao/export/checkpoint.json` depois de cada página. O ponto é o próximo `offset`, a próxima página ou a próxima janela de datas.
- Determinístico: ordene e deduplique por `id_origem`, para que duas execuções deem o mesmo arquivo. A origem não documenta a ordenação das listagens.
- Em `429`, em erro `40004` e em `5xx`, espere e repita com intervalo crescente: 5, 10, 20, 40 e 80 segundos. Depois de 5 falhas seguidas, pare e avise o usuário.
- Nunca grave a URL completa em log quando ela leva `email` e `token`.
- Converta datas para ISO 8601 com fuso e valores para centavos inteiros já na exportação.
- Registre a contagem por status ao final. Ela alimenta o relatório de verificação.

Limite de requisições da origem: a página de status HTTP diz que cada conta tem um limite definido pelo perfil de consumo e não publica número. A API de Pedidos também lista o erro `40004` (`rate_limit`). Sugestão inicial, ajuste com o usuário: 1 requisição por segundo. Fonte: PB-29, Conferir no original.

Conta de tempo: registros dividido pelo tamanho da página, vezes o intervalo entre requisições.

## 4. Assinantes (recorrência atual)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://sandbox.api.assinaturas.pagseguro.com/customers` no sandbox. O host de produção é a pendência P-01 |
| Autenticação | `Authorization: Bearer` com o token da conta |
| Filtros | `offset`, `limit`, `reference_id`, e o header `q` para busca |
| Ordenação | Não documentada. Ordene por `id` depois de baixar |
| Paginação | `offset` começa em 0. `limit` tem padrão 100. O valor máximo é a pendência P-03 |
| Fim da paginação | Página com menos itens do que `limit`, ou `offset` maior ou igual a `result_set.total` |
| Campos usados | `id`, `name`, `email`, `tax_id`, `phones[]`, `address`, e de `billing_info[]` só bandeira e últimos 4 dígitos |
| Fonte | PB-19, Conferir no original |

```bash
# Página 1
curl -sS "$PAGBANK_RECORRENCIA_URL/customers?offset=0&limit=100" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"

# Página 2
curl -sS "$PAGBANK_RECORRENCIA_URL/customers?offset=100&limit=100" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"
```

Resposta enxuta, com dados fictícios:

```json
{
  "result_set": { "total": 8000 },
  "customers": [
    {
      "id": "CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B",
      "name": "Cliente Exemplo",
      "email": "cliente@example.com",
      "tax_id": "52998224725",
      "phones": [{ "country": "55", "area": "11", "number": "999990000" }]
    }
  ]
}
```

Como retomar: leia `checkpoint.json`, continue do `offset` gravado e reescreva a página inteira. Como o arquivo final é deduplicado por `id`, repetir uma página não duplica.

Tempo: 8.000 assinantes dividido por 100 por página dá 80 páginas. A 1 requisição por segundo, 80 segundos.

## 5. Planos (recorrência atual)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://sandbox.api.assinaturas.pagseguro.com/plans` no sandbox |
| Filtros | `offset`, `limit`, `reference_id` de até 65 caracteres |
| Ordenação | Não documentada |
| Paginação | `offset` e `limit`, como em assinantes |
| Campos usados | `id`, `name`, `description`, `reference_id`, `amount.value`, `amount.currency`, `interval.unit`, `interval.length`, `trial.days`, `setup_fee` |
| Fonte | PB-18, Conferir no original. A página publica o schema da resposta vazio: confira os campos na primeira resposta real |

```bash
curl -sS "$PAGBANK_RECORRENCIA_URL/plans?offset=0&limit=100" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"
```

Tempo: até 100 planos cabem em 1 requisição. 12 planos levam 1 segundo.

## 6. Assinaturas (recorrência atual)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://sandbox.api.assinaturas.pagseguro.com/subscriptions` no sandbox |
| Filtros | `reference_id`, `Status`, `payment_method_type`, `created_at_start`, `created_at_end`, e o header `q` |
| Ordenação | Não documentada |
| Paginação | `A confirmar`: a página lida não lista `offset` e `limit` para esta chamada. Veja a pendência P-03 |
| Campos usados | `id`, `reference_id`, `status`, `plan.id`, `customer.id`, `amount.value`, `next_invoice_at`, `best_invoice_date`, `payment_method[].type`, `exp_at`, `split_enabled` |
| Fonte | PB-20, Conferir no original |

Enquanto a paginação não for confirmada, exporte por partição: um status por vez e janelas de criação de 30 dias. Assim cada resposta fica pequena e a retomada é por janela.

```bash
# Janela 1: ativas criadas em novembro de 2026
curl -sS "$PAGBANK_RECORRENCIA_URL/subscriptions?Status=ACTIVE&created_at_start=2026-11-01&created_at_end=2026-11-30" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"

# Janela 2: ativas criadas em outubro de 2026
curl -sS "$PAGBANK_RECORRENCIA_URL/subscriptions?Status=ACTIVE&created_at_start=2026-10-01&created_at_end=2026-10-31" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"
```

O formato das datas dos filtros no exemplo é ilustrativo: confira na página da origem antes de rodar. O nome da chave da lista na resposta (`subscriptions` aqui, `invoices` na seção 7) segue o padrão lido em assinantes (`customers`) e pagamentos (`payments`): confira na primeira resposta real.

Resposta enxuta, com dados fictícios:

```json
{
  "subscriptions": [
    {
      "id": "SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E",
      "status": "ACTIVE",
      "plan": { "id": "PLAN_5E6F7A8B-9C0D-4E1F-A2B3-C4D5E6F7A8B9" },
      "customer": { "id": "CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B" },
      "amount": { "value": 14990, "currency": "BRL" },
      "next_invoice_at": "2027-01-10"
    }
  ]
}
```

Como retomar: o ponto de controle é o par status e janela. Uma janela interrompida é refeita inteira.

Conferência de completude: some as contagens de todas as janelas e compare com o total de assinaturas do painel da origem. Diferença maior que zero indica janela faltando ou paginação escondida.

Tempo: 8 status vezes 24 janelas de 30 dias dá 192 requisições. A 1 por segundo, perto de 3 minutos.

## 7. Faturas de cada assinatura (recorrência atual)

Serve para achar a data da última fatura paga, que vira `backdate_start_date` na importação.

| Item | Valor |
| --- | --- |
| Chamada | `GET https://sandbox.api.assinaturas.pagseguro.com/subscriptions/{subscription_id}/invoices` no sandbox |
| Filtros | `status` com `PAID`, `UNPAID`, `WAITING` ou `OVERDUE`. `offset` com padrão 0. `limit` com padrão 100 |
| Ordenação | Não documentada. Ordene por `created_at` depois de baixar |
| Campos usados | `id`, `status`, `amount.value`, `occurrence`, `created_at` |
| Fonte | PB-21, Conferir no original |

```bash
curl -sS "$PAGBANK_RECORRENCIA_URL/subscriptions/SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E/invoices?status=PAID&offset=0&limit=100" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"
```

Resposta enxuta, com dados fictícios:

```json
{
  "invoices": [
    {
      "id": "INVO_F933C729-F68A-44E3-82ED-9CE380D3C4ED",
      "status": "PAID",
      "amount": { "value": 14990, "currency": "BRL" },
      "occurrence": 7,
      "created_at": "2026-12-10T09:00:00-03:00"
    }
  ]
}
```

Como retomar: o ponto de controle é o ID da última assinatura consultada.

Tempo: é uma chamada por assinatura. 6.500 assinaturas a 1 requisição por segundo levam 6.500 segundos, perto de 1 hora e 48 minutos. É a etapa mais longa da exportação.

## 8. Pagamentos da recorrência (arquivo histórico)

Não entra na Chargefy. Exporte para o arquivo histórico do cliente.

| Item | Valor |
| --- | --- |
| Chamada | `GET https://sandbox.api.assinaturas.pagseguro.com/payments` no sandbox |
| Filtros | `offset` com padrão 0, `limit` com padrão 100, `status` com `APPROVED`, `DENIED`, `IN_ANALYSIS`, `PENDING`, `REFUNDED` ou `UNPAID`, `created_at_start`, `created_at_end`, `payment_method_type`, e o header `q` |
| Fim da paginação | `offset` maior ou igual a `result_set.total` |
| Campos usados | `id` (`PAYM_`), `invoice.id` (`INVO_`), `invoice.amount`, `customer`, `status` |
| Campo proibido | `payment_method.card.token` (`TOKE_`): remova antes de gravar |
| Fonte | PB-21, Conferir no original |

```bash
# Página 1
curl -sS "$PAGBANK_RECORRENCIA_URL/payments?offset=0&limit=100&created_at_start=2026-11-01&created_at_end=2026-11-30" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"

# Página 2
curl -sS "$PAGBANK_RECORRENCIA_URL/payments?offset=100&limit=100&created_at_start=2026-11-01&created_at_end=2026-11-30" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"
```

Tempo: 78.000 pagamentos dividido por 100 por página dá 780 páginas. A 1 por segundo, 13 minutos.

## 9. Pedidos e compradores (API de Pedidos)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://api.pagseguro.com/orders/{order_id}` |
| Busca | `GET https://api.pagseguro.com/orders?charge_id=CHAR_...`. É o único parâmetro de busca lido |
| Listagem por data | Não existe. Não há paginação |
| Retenção | Pedido consultável por até 36 meses depois de criado, com prazo menor em alguns contextos. Depois, `404` |
| Campos usados | `customer.name`, `customer.email`, `customer.tax_id`, `customer.phones[]` |
| Fonte | PB-03, Conferir no original |

```bash
curl -sS "https://api.pagseguro.com/orders/ORDE_F87334AC-BB8B-42E2-AA85-8579F70AA328" \
  -H "Authorization: Bearer $PAGBANK_TOKEN"
```

Como a API não lista pedidos, a exportação de compradores de venda avulsa parte do banco do cliente: a tabela de usuários ou de pedidos, com os IDs `ORDE_` e `CHAR_` gravados. Para venda avulsa quase nada precisa ser exportado da origem, porque vendas já processadas não entram na Chargefy.

Tempo, se for preciso consultar pedido a pedido: 20.000 pedidos a 1 requisição por segundo levam 5 horas e 33 minutos. Prefira o banco do cliente.

## 10. Transações (legado v2 e v3)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://ws.pagseguro.uol.com.br/v2/transactions` |
| Autenticação | `email` e `token` na query string |
| Filtros | `initialDate`, `finalDate`, `page`, `maxPageResults`, ou `reference` |
| Janela | Até 30 dias por consulta |
| Paginação | `page` começa em 1. `maxPageResults` tem padrão 50 |
| Fim da paginação | `currentPage` igual a `totalPages`, ou `resultsInThisPage` igual a 0 |
| Resposta | XML em ISO-8859-1, raiz `transactionSearchResult` |
| Detalhe | `GET https://ws.pagseguro.uol.com.br/v3/transactions/{transactionCode}` |
| Alcance no passado | Pendência P-09: uma página cita 120 dias e outra 6 meses |
| Fonte | PB-L1, PB-L2, PB-L3, Conferir no original |

Use `-G` com `--data-urlencode` para que a credencial venha da variável de ambiente e não fique escrita no comando:

```bash
# Página 1 da janela de novembro de 2026
curl -sS -G "https://ws.pagseguro.uol.com.br/v2/transactions" \
  --data-urlencode "email=$PAGSEGURO_EMAIL" \
  --data-urlencode "token=$PAGSEGURO_TOKEN" \
  --data-urlencode "initialDate=2026-11-01T00:00" \
  --data-urlencode "finalDate=2026-11-30T23:59" \
  --data-urlencode "page=1" \
  --data-urlencode "maxPageResults=50"

# Página 2 da mesma janela: troque page=1 por page=2
```

Resposta enxuta, com dados fictícios:

```xml
<transactionSearchResult>
  <date>2026-12-14T10:15:00.000-03:00</date>
  <currentPage>1</currentPage>
  <resultsInThisPage>50</resultsInThisPage>
  <totalPages>4</totalPages>
  <transactions>
    <transaction>
      <code>79E53362-F6B2-4DFF-B3FD-23B4E0C19B35</code>
      <reference>pedido-8f4c2a</reference>
      <status>3</status>
      <grossAmount>149.90</grossAmount>
    </transaction>
  </transactions>
</transactionSearchResult>
```

Como retomar: o ponto de controle é a janela e a página. Percorra o período em janelas de 30 dias, da mais recente para a mais antiga.

Tempo: 12 meses são 13 janelas. Com 200 transações por janela e 50 por página, são 4 páginas por janela e 52 requisições. A 1 por segundo, perto de 1 minuto.

## 11. Adesões (recorrência legada)

| Item | Valor |
| --- | --- |
| Chamada | `GET https://ws.pagseguro.uol.com.br/pre-approvals/` |
| Header | `Accept: application/vnd.pagseguro.com.br.v3+json;charset=ISO-8859-1` |
| Filtros | `email`, `token`, `initialDate`, `finalDate` |
| Paginação | `A confirmar`: a página lida só mostra `initialDate` e `finalDate`. Veja a pendência P-09 |
| Campos da resposta | `resultsInThisPage`, `currentPage`, `totalPages`, `date`, e em `preApprovalList[]`: `name`, `code`, `date`, `tracker`, `status`, `reference`, `lastEventDate`, `charge` |
| Detalhe | `GET https://ws.pagseguro.uol.com.br/pre-approvals/{preApprovalCode}` |
| Ordens de pagamento | `GET https://ws.pagseguro.uol.com.br/pre-approvals/{preApprovalCode}/payment-orders` |
| Fonte | PB-L4, Conferir no original |

```bash
curl -sS -G "https://ws.pagseguro.uol.com.br/pre-approvals/" \
  -H "Accept: application/vnd.pagseguro.com.br.v3+json;charset=ISO-8859-1" \
  --data-urlencode "email=$PAGSEGURO_EMAIL" \
  --data-urlencode "token=$PAGSEGURO_TOKEN" \
  --data-urlencode "initialDate=2026-11-01T00:00" \
  --data-urlencode "finalDate=2026-11-30T23:59"
```

Resposta enxuta, com dados fictícios:

```json
{
  "resultsInThisPage": 1,
  "currentPage": 1,
  "totalPages": 1,
  "date": "2026-12-14T10:15:00-03:00",
  "preApprovalList": [
    {
      "name": "Plano Pro Mensal",
      "code": "A1B2C3D4E5F60718293A4B5C6D7E8F90",
      "date": "2026-03-10T09:00:00-03:00",
      "status": "ACTIVE",
      "reference": "assinante-1042",
      "lastEventDate": "2026-12-10T09:00:12-03:00",
      "charge": "AUTO"
    }
  ]
}
```

A busca por data tem alcance curto. Para adesões antigas, parta dos `preApprovalCode` gravados no banco do cliente e consulte uma a uma. Depois, para cada adesão ativa, leia as ordens de pagamento: a última com status 5 (Paga) dá `backdate_start_date` e a próxima com status 1 (Agendada) dá `billing_cycle_anchor`.

Como retomar: o ponto de controle é o último `preApprovalCode` consultado.

Tempo: 2 chamadas por adesão ativa. 3.000 adesões são 6.000 requisições. A 1 por segundo, 1 hora e 40 minutos.

## 12. Extrato EDI, painel e plugin de loja

API do extrato EDI. Serve para conciliação e histórico financeiro, não para cadastro.

| Item | Valor |
| --- | --- |
| Chamada | `GET https://edi.api.pagbank.com.br/movement/{ediVersion}/{tipoMovimento}/{AAAA-MM-DD}` |
| Versão lida | `v3.00` |
| Tipos de movimento | `transactional`, `financial`, `cashouts`, `balances` |
| Paginação | `pageNumber` e `pageSize`, com `pageSize` de até 1000. Uma data por requisição |
| Validação | Header de resposta `VALIDADO` com `TRUE` ou `FALSE` |
| Disponibilidade | Extratos do dia anterior. Sem sandbox |
| Credenciais | `USER` (número do estabelecimento) e `TOKEN` próprios da API EDI, pedidos ao PagBank. Como enviá-los é a pendência P-10 |
| Fonte | PB-28, Conferir no original |

Tempo: uma requisição por dia e por tipo. 12 meses de `transactional` são 365 requisições, perto de 6 minutos a 1 por segundo.

Painel da conta: peça ao usuário os relatórios quando a API não cobre o período. A lista de relatórios e formatos é a pendência P-11.

Plugin de loja: com WooCommerce, Magento ou OpenCart, cliente e pedido estão no banco da loja. Exporte pela própria loja. A origem só guarda a cobrança.

Chargebacks em aberto: liste pelo painel da origem. O objeto tem `id` `CBKS_`, `status` e `due_date`. Leve os casos abertos para o plano, com o prazo de cada um.

## 13. Formato intermediário

Normalize tudo em JSON Lines, um registro por linha, antes de importar. Isso separa a leitura da origem da escrita na Chargefy e permite repetir só uma das metades. Os nomes dos campos são desta skill, não de nenhuma das duas APIs.

`migracao/export/clientes.jsonl`:

```json
{"id_origem":"CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B","objeto_origem":"customer","nome":"Cliente Exemplo","email":"cliente@example.com","documento":"52998224725","telefone":"+5511999990000","endereco":{"line1":"Avenida Exemplo, 1000","line2":"Sala 12, Centro","city":"São Paulo","state":"SP","postal_code":"01310100","country":"BR"},"cartao_bandeira":"visa","cartao_final":"4242"}
```

`migracao/export/planos.jsonl`:

```json
{"id_origem":"PLAN_5E6F7A8B-9C0D-4E1F-A2B3-C4D5E6F7A8B9","nome":"Plano Pro","valor_centavos":14990,"intervalo":"month","intervalo_qtd":1,"trial_dias":0}
```

`migracao/export/assinaturas.jsonl`:

```json
{"id_origem":"SUBS_0B1C2D3E-4F5A-4B6C-9D7E-8F9A0B1C2D3E","objeto_origem":"subscription","cliente_id_origem":"CUST_7F2A9C1E-3B4D-4E5F-8A6B-1C2D3E4F5A6B","plano_id_origem":"PLAN_5E6F7A8B-9C0D-4E1F-A2B3-C4D5E6F7A8B9","status_origem":"ACTIVE","inicio_periodo_atual":"2026-12-10T09:00:00-03:00","proxima_cobranca":"2027-01-10T09:00:00-03:00","fim_trial":null,"cancelada_em":null,"data_derivada":true,"meio_origem":"CREDIT_CARD"}
```

## 14. Conversões do legado

- Valores vêm como texto decimal com ponto, exemplo `149.90`. Separe reais e centavos pelo ponto e monte o inteiro `14990`. Não use ponto flutuante.
- Respostas vêm em XML com ISO-8859-1. Decodifique com essa codificação antes de extrair nomes, senão os acentos chegam corrompidos na Chargefy.
- Datas vêm com offset, exemplo `2017-12-04T17:19:31.000-02:00`. Preserve o offset.
- O documento do comprador pode vir com máscara. A Chargefy aceita máscara e guarda só os dígitos.

## 15. Pendências deste arquivo

- P-01. `A confirmar` com o suporte do PagBank: qual é o host de produção da API de Pagamento Recorrente? As páginas lidas só mostram `https://sandbox.api.assinaturas.pagseguro.com`.
- P-02. `A confirmar` com o suporte do PagBank: qual é o limite de requisições por minuto da conta do cliente em cada API?
- P-03. `A confirmar` com o suporte do PagBank: `GET /subscriptions` aceita `offset` e `limit`? Qual é o valor máximo de `limit` em assinantes, planos, assinaturas e pagamentos?
- P-09. `A confirmar` com o suporte do PagBank: até onde volta a busca por data no legado, e quais são os parâmetros de paginação de `GET /pre-approvals/`?
- P-10. `A confirmar` com o suporte do PagBank: como as credenciais `USER` e `TOKEN` da API EDI são enviadas na requisição?
- P-11. `A confirmar` com o suporte do PagBank: quais relatórios o painel exporta hoje, em quais formatos e com quais campos? Existe endpoint para listar chargebacks?
