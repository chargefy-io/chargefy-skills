# Importação na Chargefy

**Para que serve:** escrever a carga que cria organizações filhas, clientes, produtos, preços e assinaturas na Chargefy a partir da exportação da Vindi, sem cobrar ninguém e sem duplicar nada.

**Quando ler:** na fase 5, antes de escrever o script de carga, e sempre que uma carga for interrompida, devolver erro ou precisar ser desfeita.

**Resumo:**

- Não existe endpoint de importação em massa. Cada objeto é criado com o `POST` normal da API, um por vez.
- A importação de assinatura é o `POST /v1/subscriptions` com `backdate_start_date`, `billing_cycle_anchor` e `proration_behavior` igual a `none`. Nada é cobrado na carga.
- Toda escrita leva `Idempotency-Key` no formato `mig-vindi-<objeto>-<id>` e a metadata de rastreio.
- A chave de idempotência vale 24 horas. Depois disso, quem impede duplicata é o arquivo de de-para.
- O limite é de 120 escritas por minuto com chave de organização. N objetos levam pelo menos N ÷ 120 minutos.
- A carga roda primeiro em simulação, depois em modo de teste, depois em produção por coorte, com confirmação do usuário.

## Sumário

1. Fontes citadas
2. Antes da primeira chamada
3. Convenções da carga
4. Ordem e dependências
5. Limite de escritas e conta de tempo
6. Cliente HTTP com espera e repetição
7. Organizações filhas (só em plataforma)
8. Clientes
9. Produtos
10. Preços
11. Descontos
12. Assinaturas
13. Agendamento para ciclos contados
14. Laço da carga: simulação, execução e retomada
15. Verificação da carga
16. Desfazer uma carga
17. Pendências deste arquivo

## 1. Fontes citadas

Lidas em 2026-12-14.

| Rótulo | Endereço |
| --- | --- |
| Contrato Chargefy | `https://docs.chargefy.io/openapi.json` |
| Importação Chargefy | `https://docs.chargefy.io/payments/import-subscriptions` |
| Migração Chargefy | `https://docs.chargefy.io/migrate` |
| Idempotência Chargefy | `https://docs.chargefy.io/api-reference/idempotency` |
| Limites Chargefy | `https://docs.chargefy.io/api-reference/rate-limits` |
| Metadata Chargefy | `https://docs.chargefy.io/api-reference/metadata` |
| Erros Chargefy | `https://docs.chargefy.io/api-reference/errors` |
| Especificação Vindi | `https://vindi.github.io/api-docs/dist/` |

## 2. Antes da primeira chamada

1. Confirme que `migracao/` está no `.gitignore` do repositório do cliente.
2. Use uma chave de API só para a migração. O limite é contado por chave: duas chaves da mesma organização têm cotas independentes, e a carga não disputa o limite com a integração em produção. Revogue a chave no encerramento.
3. Leia a chave de `CHARGEFY_API_KEY`. Comece com `ch_test_*`.
4. Valide a chave com uma leitura. HTTP 200 com lista vazia é válido:

```bash
curl -sS "https://api.chargefy.io/v1/customers?limit=1" \
  -H "Authorization: Bearer $CHARGEFY_API_KEY"
```

5. Em produção, confirme que o cadastro financeiro da organização está aprovado. Sem isso, a API devolve `409 organization_not_activated` nas operações de cobrança.
6. Crie `migracao/de-para-ids.csv` com o cabeçalho, se ainda não existe.

## 3. Convenções da carga

### Chave de idempotência

Formato: `mig-vindi-<objeto>-<id>`, em que `<objeto>` é o tipo do objeto na Vindi e `<id>` é o ID dele na Vindi.

| Objeto na Vindi | Objeto criado na Chargefy | Exemplo de `Idempotency-Key` |
| --- | --- | --- |
| `customer` | `customer` | `mig-vindi-customer-1042873` |
| `product` | `product` | `mig-vindi-product-14` |
| `plan_item` | `price` | `mig-vindi-plan_item-88` |
| `discount` | `discount` | `mig-vindi-discount-6120` |
| `subscription` | `subscription` | `mig-vindi-subscription-553117` |
| `subscription` (agendamento) | agendamento `subsched_*` | `mig-vindi-schedule-553117` |

Regras da Chargefy para a chave:

- Aceita em `POST` e `DELETE`. Até 255 caracteres. Única por organização e por ambiente.
- Vale 24 horas a partir do fim da operação. Repetir a mesma chave com o mesmo corpo nesse prazo devolve a resposta guardada, com o cabeçalho `Idempotent-Replayed: true`.
- Mesma chave com corpo diferente: `400 idempotency_key_reused`. Não mude o corpo entre tentativas.
- Mesma chave com a primeira requisição ainda em andamento: `409 idempotency_key_in_progress`. Espere e repita.
- Respostas `5xx`, `409`, `425` e `429` não são guardadas. A repetição executa de novo.

**Depois de 24 horas a chave não protege mais.** Uma repetição cria outro objeto. Por isso a carga consulta o de-para antes de cada escrita, e o de-para é a proteção que vale em retomada.

### Metadata de rastreio

Todo objeto criado pela carga leva estas quatro chaves:

| Chave | Valor | Exemplo |
| --- | --- | --- |
| `migrated_from` | Sempre `vindi` | `vindi` |
| `source_id` | ID do objeto na Vindi, em texto | `553117` |
| `source_object` | Tipo do objeto na Vindi | `subscription` |
| `migration_batch` | Lote da carga: data e coorte | `2026-12-14-coorte-1` |

Chaves extras permitidas: `source_code` (campo `code` da Vindi), `source_start_at` (início original da assinatura), `source_cycle` (ciclo atual na Vindi), `source_plan_id` e `source_status`.

Limites da metadata na Chargefy: até 50 chaves, chave de 1 a 40 caracteres (letras sem acento, dígitos, `_`, `-` e `.`), valor em texto de até 500 caracteres, um nível só. Na atualização, `metadata` substitui o conjunto inteiro: para mudar uma chave, envie todas.

```typescript
// Converte o metadata livre da Vindi para o formato aceito pela Chargefy.
export function limparMetadata(origem: Record<string, unknown> | null | undefined) {
  const saida: Record<string, string> = {};
  for (const [chave, valor] of Object.entries(origem ?? {})) {
    if (valor === null || valor === undefined) continue;
    const limpa = chave
      .normalize("NFD")
      .replace(/[̀-ͯ]/g, "")
      .replace(/[^A-Za-z0-9_.-]/g, "_")
      .slice(0, 40);
    if (!limpa) continue;
    const texto = typeof valor === "string" ? valor : JSON.stringify(valor);
    saida[limpa] = texto.slice(0, 500);
    if (Object.keys(saida).length === 44) break; // reserva espaço para o rastreio
  }
  return saida;
}
```

### Arquivo de de-para

Caminho: `migracao/de-para-ids.csv`, fora do Git. Cabeçalho:

```text
objeto,id_origem,id_chargefy,status,lote,importado_em,observacao
```

| Coluna | Conteúdo |
| --- | --- |
| `objeto` | Tipo na Vindi: `customer`, `product`, `plan_item`, `discount`, `subscription` |
| `id_origem` | ID na Vindi |
| `id_chargefy` | ID devolvido pela Chargefy. Vazio enquanto `pendente` |
| `status` | `pendente`, `importado`, `erro`, `ignorado`, `virado` ou `revertido` |
| `lote` | O mesmo valor de `migration_batch` |
| `importado_em` | Instante da última mudança, ISO 8601 em UTC |
| `observacao` | `code` do erro, motivo da decisão ou nota. Sem vírgula e sem quebra de linha |

| Status | Significado |
| --- | --- |
| `pendente` | A linha foi gravada antes do `POST`. A resposta ainda não foi registrada |
| `importado` | Criado na Chargefy e conferido |
| `erro` | A API recusou com erro que não se resolve repetindo. `observacao` traz o `code` |
| `ignorado` | Decisão de não importar. `observacao` traz o motivo |
| `virado` | A cobrança na Vindi foi encerrada. A Chargefy é a dona do cliente ou da assinatura |
| `revertido` | Voltou para a Vindi. O objeto na Chargefy foi cancelado |

Use um arquivo por ambiente: sandbox e produção têm IDs diferentes dos dois lados. Em base com mais de 50.000 linhas, use uma tabela no banco do cliente com as mesmas colunas.

## 4. Ordem e dependências

| Ordem | Objeto | Depende de | Por quê |
| --- | --- | --- | --- |
| 1 | Organizações filhas (só em plataforma) | Nada | Todo objeto de um vendedor é criado dentro da organização dele, com o cabeçalho `Organization` |
| 2 | Clientes | Organização | A assinatura exige `customer` com um `cus_*` que já existe |
| 3 | Produtos | Organização | O preço exige `product_id` com um `prod_*` que já existe |
| 4 | Preços | Produtos | O item da assinatura exige `price` com um `price_*` ativo e recorrente |
| 5 | Descontos | Produtos | A assinatura referencia o `disc_*` em `discount` |
| 6 | Assinaturas | Clientes, preços e descontos | Usa os IDs criados nos passos anteriores |
| 7 | Agendamentos | Assinaturas | Só para assinatura com número fechado de ciclos |

Clientes e catálogo podem ser carregados dias antes. Assinaturas entram por coorte, perto da virada, com os dados relidos da Vindi.

## 5. Limite de escritas e conta de tempo

| Cota | Chave de organização | Chave de plataforma |
| --- | --- | --- |
| Consultas por minuto | 120 | 1.800 |
| Escritas (`POST` e `DELETE`) por minuto | 120 | 720 |
| Rajada em 10 segundos | 40 | 450 |
| A mesma consulta por minuto | 12 | 12 |

Ao passar do limite, a resposta é `429`, com `type` igual a `rate_limit_error`, `code` igual a `rate_limit_exceeded` e o cabeçalho `Retry-After` em segundos: `10` quando acabou a rajada, `60` nos outros casos. A chamada não é processada.

Carga serial, com no máximo 120 escritas por minuto:

```text
minutos mínimos = N objetos ÷ 120
```

Exemplo com 48.000 clientes, 60 produtos, 40 preços e 12.000 assinaturas:

| Etapa | Escritas | Minutos a 120 por minuto |
| --- | --- | --- |
| Clientes | 48.000 | 400 |
| Produtos e preços | 100 | 1 |
| Assinaturas | 12.000 | 100 |
| Total | 60.100 | 501 (8 horas e 21 minutos) |

Rode a 110 escritas por minuto (Sugestão inicial, ajuste com o usuário), o que dá 60.100 ÷ 110 = 547 minutos. A 110 por minuto são 18 chamadas a cada 10 segundos, abaixo da rajada de 40. Com chave de plataforma, a 720 por minuto, a mesma carga leva 60.100 ÷ 720 = 84 minutos.

Não paralelize para ganhar tempo com chave de organização: o limite é da chave, e mais conexões só trocam espera por `429`.

## 6. Cliente HTTP com espera e repetição

```typescript
const BASE = "https://api.chargefy.io/v1";
const espera = (ms: number) => new Promise((ok) => setTimeout(ok, ms));

export class ErroChargefy extends Error {
  constructor(public status: number, public code: string, public param: string | null, mensagem: string) {
    super(mensagem);
  }
}

export async function chargefy<T>(
  metodo: "GET" | "POST" | "DELETE",
  caminho: string,
  opcoes: { corpo?: unknown; chaveIdempotencia?: string; organizacao?: string } = {},
): Promise<T> {
  for (let tentativa = 1; tentativa <= 6; tentativa++) {
    const resposta = await fetch(`${BASE}${caminho}`, {
      method: metodo,
      headers: {
        Authorization: `Bearer ${process.env.CHARGEFY_API_KEY}`,
        "Content-Type": "application/json",
        ...(opcoes.chaveIdempotencia ? { "Idempotency-Key": opcoes.chaveIdempotencia } : {}),
        ...(opcoes.organizacao ? { Organization: opcoes.organizacao } : {}),
      },
      body: opcoes.corpo === undefined ? undefined : JSON.stringify(opcoes.corpo),
    });

    if (resposta.ok) return (await resposta.json()) as T;

    const erro = (await resposta.json().catch(() => ({})))?.error ?? {};

    // 429: espera o Retry-After. A chamada não foi processada.
    if (resposta.status === 429) {
      const segundos = Number(resposta.headers.get("Retry-After") ?? "60");
      await espera(segundos * 1000 + Math.random() * 1000);
      continue;
    }
    // 409 de requisição ainda em andamento: espera e repete com a mesma chave.
    if (resposta.status === 409 && erro.code === "idempotency_key_in_progress") {
      await espera(tentativa * 2000);
      continue;
    }
    // 500: repete com espera crescente e a mesma chave de idempotência.
    if (resposta.status === 500) {
      await espera(tentativa * 3000);
      continue;
    }
    // 502 payment_result_unconfirmed: não repete a escrita. Quem chama consulta o recurso.
    throw new ErroChargefy(resposta.status, erro.code ?? "desconhecido", erro.param ?? null, erro.message ?? "");
  }
  throw new ErroChargefy(0, "sem_resposta", null, `Sem resposta em ${caminho}`);
}
```

Registre o `code` e o cabeçalho `X-Request-Id` de cada erro. Não registre o cabeçalho `Authorization`.

Tratamento por código, válido para todos os objetos:

| Status e `code` | Causa | O que a carga faz |
| --- | --- | --- |
| `400 parameter_missing` | Campo obrigatório ausente. `param` diz qual | Marca `erro`, segue. Corrigir o montador |
| `400 parameter_invalid` | Valor fora da validação. `param` diz qual | Marca `erro`, segue. Corrigir o dado |
| `400 idempotency_key_reused` | Mesma chave com corpo diferente | Para a carga. O montador mudou entre tentativas |
| `400 idempotency_key_invalid` | Chave com mais de 255 caracteres | Para a carga. Corrigir o formato da chave |
| `401 unauthorized` ou `401 authentication_failed` | Chave ausente, inválida, revogada ou expirada | Para a carga. Conferir a variável de ambiente |
| `403 permission_denied` | Chave sem escopo, ou organização inacessível | Para a carga. Conferir o escopo e o cabeçalho `Organization` |
| `404 resource_missing` | ID de outro ambiente ou inexistente | Marca `erro`. Conferir se o de-para é do mesmo ambiente da chave |
| `409 idempotency_key_in_progress` | A primeira requisição ainda está rodando | Espera e repete com a mesma chave |
| `409 organization_not_activated` | Organização sem cadastro financeiro aprovado, em produção | Para a carga. Tratar com o time da Chargefy |
| `429 rate_limit_exceeded` | Limite da chave | Espera o `Retry-After` e repete com a mesma chave |
| `500 internal_error` | Falha temporária | Repete com espera crescente. Persistindo, guardar o `X-Request-Id` |

## 7. Organizações filhas (só em plataforma)

Só para quem usa Chargefy for Platforms, com chave de plataforma. Projeto com uma organização só pula este passo.

- **Endpoint:** `POST /v1/organizations`.
- **Obrigatórios:** `name` e `document` (CPF ou CNPJ do vendedor).
- **Origem dos valores:** cadastro do vendedor no sistema do cliente. A Vindi não tem objeto equivalente: os participantes do split vêm de `affiliates`.
- **Depois:** guarde o `org_*` e envie o cabeçalho `Organization` com esse ID em toda escrita de cliente, produto, preço e assinatura daquele vendedor. Não envie o cabeçalho ao criar ou listar organizações.
- **Repetição:** criar de novo com o mesmo documento, na mesma plataforma, devolve a mesma organização.
- **Verificação:** a resposta traz `id` no formato `org_*` e `activation_status`. Receber pagamento real exige a ativação concluída.

## 8. Clientes

- **Endpoint:** `POST /v1/customers`.
- **Chave:** `mig-vindi-customer-<id>`.

| Campo | Obrigatório | Origem na Vindi | Observação |
| --- | --- | --- | --- |
| `email` | Sim | `customer.email` | Pelo menos 1 caractere. Gravado em minúsculas. Não é único |
| `name` | Não | `customer.name` | |
| `document` | Não | `customer.registry_code` | Único entre clientes ativos da organização |
| `document_type` | Não | Não enviar | Inferido: 11 dígitos é `cpf`, 14 é `cnpj` |
| `phone` | Não | Primeiro `phones[].number` com `phone_type` igual a `mobile` | Número sem `+` é lido como brasileiro |
| `billing_address` | Não | `customer.address` | `line1`, `line2`, `city`, `state`, `postal_code`, `country` |
| `billing_name`, `trade_name` | Não | Sem origem na Vindi | Preencher só se o sistema do cliente tem o dado |
| `metadata` | Não | Rastreio, mais `customer.metadata` limpo | |

```typescript
export function montarCliente(c: any, lote: string) {
  if (!c.email) throw new Decisao("cliente sem e-mail");
  const e = c.address ?? {};
  const celular = (c.phones ?? []).find((t: any) => t.phone_type === "mobile") ?? c.phones?.[0];
  return {
    email: c.email,
    name: c.name,
    document: c.registry_code ?? undefined,
    phone: celular?.number ?? undefined,
    billing_address: e.zipcode
      ? {
          line1: [e.street, e.number].filter(Boolean).join(", "),
          line2: [e.additional_details, e.neighborhood].filter(Boolean).join(", ") || undefined,
          city: e.city,
          state: e.state,
          postal_code: e.zipcode,
          country: e.country ?? "BR",
        }
      : undefined,
    metadata: {
      ...limparMetadata(c.metadata),
      migrated_from: "vindi",
      source_id: String(c.id),
      source_object: "customer",
      migration_batch: lote,
      ...(c.code ? { source_code: String(c.code) } : {}),
    },
  };
}
```

`Decisao` é uma classe de erro do script: a carga grava a linha como `ignorado`, com o motivo, e segue.

Erros próprios de cliente:

| Status e `code` | Causa | O que fazer |
| --- | --- | --- |
| `409 customer_document_exists` | Já existe cliente ativo com o mesmo CPF ou CNPJ | Buscar com `GET /v1/customers?document=<documento>`. Se o `metadata.source_id` é o mesmo, usar o `cus_*` encontrado. Se é outro cliente da Vindi com o mesmo documento, decidir com o usuário: unificar no mesmo `cus_*` ou importar sem `document` |
| `400 postal_code_country_mismatch` | CEP não combina com o país | Corrigir o CEP ou importar sem `billing_address`, e anotar em `observacao` |
| `400 parameter_invalid` | `billing_address.state` fora das 27 siglas de UF, com `country` igual a `BR` | Corrigir a UF ou importar sem `billing_address` |
| `400 parameter_invalid`, com `error.param` apontando o documento | CPF ou CNPJ com dígito verificador inválido | Importar sem `document` e listar para correção |

Decisões que pedem o usuário:

| Situação na Vindi | Opções |
| --- | --- |
| Cliente sem e-mail | Pedir o e-mail ao cliente final antes da carga, ou não importar. Não inventar endereço |
| Dois clientes com o mesmo documento | Unificar em um `cus_*`, ou manter dois e enviar `document` só em um |
| Cliente `inactive` (sem assinatura) | Importar para manter o cadastro, ou deixar na Vindi |
| Cliente `archived` | Não importar |

**Verificação logo após criar:** na resposta, `id` começa com `cus_`, `livemode` é falso em teste e verdadeiro em produção, `metadata.source_id` é o ID da Vindi e `document` tem só dígitos.

## 9. Produtos

- **Endpoint:** `POST /v1/products`.
- **Chave:** `mig-vindi-product-<id>`.

| Campo | Obrigatório | Origem na Vindi | Observação |
| --- | --- | --- | --- |
| `name` | Sim | `product.name` | |
| `description` | Não | `product.description` | Só se o texto pode aparecer para o comprador |
| `metadata` | Não | Rastreio, mais `product.metadata` limpo | `unit` da Vindi entra aqui |
| `prices` | Não | Não usar na carga | Crie os preços no passo seguinte, um a um, para ter uma linha de de-para por preço |

O campo `is_active` não existe na criação. Para arquivar um produto depois, use `POST /v1/products/{id}` com `is_active` falso.

**Verificação logo após criar:** `id` começa com `prod_`, `is_active` é verdadeiro e `metadata.source_id` é o ID da Vindi.

## 10. Preços

Um preço recorrente para cada item de plano (`plan_item`) em uso.

- **Endpoint:** `POST /v1/prices`.
- **Chave:** `mig-vindi-plan_item-<id>`.

| Campo | Obrigatório | Origem na Vindi | Observação |
| --- | --- | --- | --- |
| `product_id` | Sim | De-para de `plan_item.product.id` | `prod_*` |
| `currency` | Sim | Constante | `brl` |
| `unit_amount` | Sim | `plan_item.pricing_schema.price` | Centavos. R$ 149,90 vira `14990` |
| `type` | Não | Constante | `recurring` |
| `recurring.interval` | Sim, em preço recorrente | `plan.interval` | `days` vira `day`, `months` vira `month` |
| `recurring.interval_count` | Não | `plan.interval_count` | Máximo 1460 em `day` e 48 em `month` |
| `name` | Não | `plan.name` | Rótulo interno |
| `metadata` | Não | Rastreio, mais `source_plan_id` | |

```typescript
// "149.9" -> 14990, "149.90" -> 14990, 150 -> 15000. Sem ponto flutuante.
export function reaisParaCentavos(valor: string | number): number {
  const m = /^(\d+)(?:\.(\d+))?$/.exec(String(valor).trim());
  if (!m) throw new Decisao(`valor fora do formato: ${valor}`);
  const decimais = m[2] ?? "";
  if (/[1-9]/.test(decimais.slice(2))) throw new Decisao(`fração de centavo: ${valor}`);
  return Number(m[1]) * 100 + Number(decimais.slice(0, 2).padEnd(2, "0"));
}

export function montarPreco(item: any, plano: any, idProduto: string, lote: string) {
  const tipo = item.pricing_schema?.schema_type;
  if (tipo !== "flat" && tipo !== "per_unit") throw new Decisao(`precificação ${tipo} sem equivalente`);
  return {
    product_id: idProduto,
    currency: "brl",
    unit_amount: reaisParaCentavos(item.pricing_schema.price),
    type: "recurring",
    recurring: {
      interval: plano.interval === "days" ? "day" : "month",
      interval_count: plano.interval_count,
    },
    name: plano.name,
    metadata: {
      migrated_from: "vindi",
      source_id: String(item.id),
      source_object: "plan_item",
      migration_batch: lote,
      source_plan_id: String(plano.id),
    },
  };
}
```

Erros próprios de preço:

| Status e `code` | Causa | O que fazer |
| --- | --- | --- |
| `400 unsupported_currency` | Moeda diferente de `brl` | Enviar `brl` |
| `400 amount_too_large` | Valor acima do teto da moeda | Conferir a conversão para centavos: o valor pode ter sido multiplicado duas vezes |
| `400` com `error.param` em `unit_amount` | Valor recusado. A regra do mínimo está em aberto (pendência P-03) | Testar em modo de teste. Persistindo, levar ao time da Chargefy |
| `404 resource_missing` | `product_id` de outro ambiente | Conferir o de-para |

Valor, moeda, tipo, recorrência e produto não mudam depois da criação. Preço errado se corrige com outro preço, e o antigo é arquivado com `POST /v1/prices/{id}` e `is_active` falso.

**Verificação logo após criar:** `id` começa com `price_`, `unit_amount` em centavos é igual ao valor da Vindi vezes 100, `recurring.interval` e `recurring.interval_count` batem com o plano, e `is_active` é verdadeiro.

## 11. Descontos

Só para assinatura com desconto ativo em `product_items[].discounts`.

- **Endpoint:** `POST /v1/discounts`.
- **Chave:** `mig-vindi-discount-<id>`.

| Campo | Obrigatório | Origem na Vindi | Observação |
| --- | --- | --- | --- |
| `name` | Sim | Montado pela carga | Exemplo: `Migrado da Vindi 12,5%` |
| `type` | Sim | `discount.discount_type` | `percentage` continua `percentage`. `amount` vira `fixed` |
| `percent_off_basis_points` | Sim, com `percentage` | `discount.percentage` vezes 100 | `12.5` vira `1250` |
| `amount_off` e `currency` | Sim, com `fixed` | `discount.amount` em centavos, e `brl` | R$ 10,00 vira `1000` |
| `duration` | Não | `discount.cycles` | Nulo vira `forever`. `1` vira `once`. Outro valor vira `repeating` |
| `duration_in_months` | Sim, com `repeating` | Ciclos restantes vezes os meses do intervalo | Os ciclos restantes não vêm na API (pendência P-18) |
| `applies_to.products` | Não | De-para do produto do item | Limita o desconto ao produto |
| `metadata` | Não | Rastreio | |

A Chargefy aplica no máximo um desconto por cobrança. Item com mais de um desconto na Vindi vira um desconto só, com o efeito somado, ou vira `price_data` com o valor líquido. Desconto do tipo `quantity` não tem equivalente: converta em valor fixo.

**Verificação logo após criar:** `id` começa com `disc_`, `is_active` é verdadeiro e o tipo e o valor batem.

## 12. Assinaturas

- **Endpoint:** `POST /v1/subscriptions`.
- **Chave:** `mig-vindi-subscription-<id>`.
- **Antes de montar:** releia a assinatura na Vindi com `GET https://app.vindi.com.br/api/v1/subscriptions/{id}` e use os dados dessa leitura.

### As três formas de importar

| Estado na origem | Campos de data | Como nasce | O que acontece depois |
| --- | --- | --- | --- |
| Ativa | `backdate_start_date` no passado, `billing_cycle_anchor` no futuro, `proration_behavior` igual a `none` | `active`, com `latest_invoice` nulo | A Chargefy gera a primeira fatura no ciclo seguinte, na data da âncora |
| Em período de teste | `backdate_start_date` no passado, `trial_end` no futuro, `proration_behavior` igual a `none` | `trialing` | A primeira fatura sai no fim do teste |
| Já cancelada (histórico) | `backdate_start_date` no passado, `canceled_at` no passado, `proration_behavior` igual a `none` | `canceled` | Nada. Não gera cobrança, renovação nem webhook |

Datas incoerentes devolvem `400` e nada é criado. A Vindi não tem período de teste: a segunda forma só se aplica se o cliente simulava trial. A terceira forma usa `canceled_at`, que a página de importação documenta e o contrato da operação não lista (pendência P-02): valide em modo de teste antes de usar.

### Campos

| Campo | Obrigatório | Origem na Vindi | Observação |
| --- | --- | --- | --- |
| `customer` | Sim | De-para de `subscription.customer.id` | `cus_*` |
| `items` | Sim | `subscription.product_items` com `status` igual a `active` | Pelo menos um. Mesma moeda e mesmo intervalo em todos |
| `items[].price` | Um entre `price` e `price_data` | De-para do `plan_item` do mesmo plano e produto | `price_*` ativo e recorrente |
| `items[].price_data` | Um entre `price` e `price_data` | `product_items[].pricing_schema.price`, quando difere do plano | `unit_amount`, `currency`, `recurring.interval`, `recurring.interval_count`, `name` |
| `items[].quantity` | Não | `product_items[].quantity` | Padrão 1 |
| `backdate_start_date` | Sim, na importação | `subscription.current_period.start_at` em UTC | Início do período já cobrado. Não é `start_at` |
| `billing_cycle_anchor` | Sim, na importação de ativa | `subscription.next_billing_at` em UTC | Precisa estar no futuro |
| `proration_behavior` | Sim, na importação | Constante | `none` |
| `default_payment_method` | Não | Só se o cartão já foi recadastrado | `pm_*`. Com cartão, a cobrança é automática |
| `discount` | Não | De-para do desconto | `disc_*`. Um por assinatura |
| `cancel_at` | Não | `subscription.end_at`, quando futuro | Encerra sozinha na data |
| `payment_settings` | Não | `subscription.installments` maior que 1 | Só com cartão, período maior que um mês e sem item medido |
| `affiliates` | Não | `subscription_affiliates` | `affiliation` com `aff_*` e `affiliate_fee_rate` em pontos-base. Até 8 |
| `metadata` | Não | Rastreio, mais `source_start_at` e `source_cycle` | |

Sem cartão, não envie `default_payment_method`: a assinatura fica com `collection_method` igual a `send_invoice`. A fatura do ciclo seguinte nasce em aberto e é enviada ao cliente antes da âncora, com a antecedência configurada na organização (padrão de 3 dias, ajustável de 0 a 30). A assinatura importada como ativa continua `active`. Vencida a fatura, passa a `past_due`.

`days_until_due` define o vencimento: dias depois do início do novo período. O padrão é `0`, que vence na data da âncora. Enviar `collection_method` e `days_until_due` junto com os campos de importação não está documentado (pendência P-22). Valide em modo de teste. Se a criação recusar, crie sem os dois campos e ajuste depois com `POST /v1/subscriptions/{id}`.

Parcelamento não é aceito em assinatura cobrada por fatura: a API devolve `400 subscription_installments_not_supported`. E `payment_settings` é somente leitura na atualização. Assinatura parcelada na Vindi só mantém o parcelamento se for importada já com cartão. Sem cartão no momento da carga, decida com o usuário: importar à vista, ou esperar o recadastro do cartão para importar.

```typescript
export function paraUtc(dataVindi: string | null | undefined): string | null {
  if (!dataVindi) return null;
  // Exige o deslocamento de fuso na data. Sem ele, a conversão dependeria do servidor.
  if (!/(Z|[+-]\d{2}:\d{2})$/.test(dataVindi)) throw new Decisao(`data sem fuso: ${dataVindi}`);
  return new Date(dataVindi).toISOString(); // "2026-12-20T00:00:00.000-03:00" -> "2026-12-20T03:00:00.000Z"
}

export function montarAssinatura(a: any, dePara: DePara, itensDoPlano: Map<string, any>, lote: string) {
  if (a.status !== "active") throw new Decisao(`status ${a.status}`);
  if (a.overdue_since) throw new Decisao("assinatura em atraso");
  const inicioDoPeriodo = paraUtc(a.current_period?.start_at);
  const proximaCobranca = paraUtc(a.next_billing_at);
  if (!inicioDoPeriodo || !proximaCobranca) throw new Decisao("sem período atual ou sem próxima cobrança");
  if (new Date(proximaCobranca).getTime() <= Date.now()) throw new Decisao("próxima cobrança no passado");

  const items = (a.product_items ?? [])
    .filter((item: any) => item.status === "active")
    .map((item: any) => {
      const doPlano = itensDoPlano.get(`${a.plan.id}:${item.product.id}`);
      const mesmoValor =
        doPlano && reaisParaCentavos(doPlano.pricing_schema.price) === reaisParaCentavos(item.pricing_schema.price);
      if (mesmoValor) {
        return { price: dePara.exigir("plan_item", doPlano.id), quantity: item.quantity ?? 1 };
      }
      return {
        price_data: {
          currency: "brl",
          unit_amount: reaisParaCentavos(item.pricing_schema.price),
          recurring: { interval: a.interval === "days" ? "day" : "month", interval_count: a.interval_count },
          name: item.product.name,
        },
        quantity: item.quantity ?? 1,
      };
    });
  if (items.length === 0) throw new Decisao("assinatura sem item ativo");

  return {
    customer: dePara.exigir("customer", a.customer.id),
    items,
    backdate_start_date: inicioDoPeriodo,
    billing_cycle_anchor: proximaCobranca,
    proration_behavior: "none",
    metadata: {
      ...limparMetadata(a.metadata),
      migrated_from: "vindi",
      source_id: String(a.id),
      source_object: "subscription",
      migration_batch: lote,
      source_start_at: String(a.start_at),
      source_cycle: String(a.current_period.cycle),
    },
  };
}
```

`dePara.exigir` devolve o ID da Chargefy de uma linha `importado` e lança `Decisao` se a linha não existe.

Erros próprios de assinatura:

| Status e `code` | Causa | O que fazer |
| --- | --- | --- |
| `400` com `error.param` em um campo de data | `backdate_start_date` no futuro, `billing_cycle_anchor` no passado, ou `proration_behavior` diferente de `none`. A página de importação não informa o `code`: leia `error.code` e `error.param` | Reler a assinatura na Vindi. Se a cobrança já aconteceu lá, o período mudou: montar de novo |
| `400` com `error.param` em `items` | Item com `price` e `price_data` juntos, sem nenhum dos dois, ou com preço avulso | Corrigir o montador |
| `400 currency_mismatch` | Itens com moedas diferentes | Usar `brl` em todos |
| `400 subscription_installments_not_supported` | Parcelamento em plano mensal ou mais curto, com item medido, ou cobrado por fatura | Importar sem `payment_settings` |
| `400 installment_count_exceeds_maximum` | Número de parcelas acima do teto da organização ou do período | Usar o teto informado na mensagem |
| `404 resource_missing` | `customer`, `price` ou `discount` de outro ambiente, ou preço arquivado | Conferir o de-para e o ambiente |

**Verificação logo após criar,** na resposta do `POST`:

| Campo da resposta | Valor esperado |
| --- | --- |
| `id` | Começa com `sub_` |
| `status` | `active` |
| `latest_invoice` | `null`. Qualquer outro valor significa que uma fatura foi criada: pare a carga |
| `current_period_start` | Igual a `backdate_start_date` |
| `current_period_end` e `next_billing_at` | Iguais a `billing_cycle_anchor` |
| `collection_method` | `send_invoice` sem cartão, `charge_automatically` com cartão |
| `items.data[].unit_amount` vezes `items.data[].quantity`, somados | Igual ao valor do ciclo na Vindi, em centavos |
| `metadata.source_id` | ID da assinatura na Vindi |

## 13. Agendamento para ciclos contados

Para assinatura da Vindi com `billing_cycles` preenchido (número fechado de períodos).

- **Endpoint:** `POST /v1/subscription-schedules`.
- **Chave:** `mig-vindi-schedule-<id>`.
- **Conta:** ciclos restantes = `billing_cycles` menos `current_period.cycle`. Se o resultado for zero, a assinatura termina no período atual: importe com `cancel_at` igual à âncora e não crie agendamento.

```json
{
  "subscription": "sub_ai6C2jrVwuXADkpJ",
  "start_date": "2026-12-20T03:00:00Z",
  "end_behavior": "cancel",
  "phases": [{ "iterations": 3 }]
}
```

`start_date` é o `current_period_end` exato da assinatura importada. `iterations` é o número de cobranças que faltam. Com `end_behavior` igual a `cancel`, a assinatura encerra depois da última. Agendamento sobre assinatura importada não tem exemplo na documentação (pendência P-12): valide em modo de teste, com uma assinatura de cada plano, antes de usar em produção.

## 14. Laço da carga: simulação, execução e retomada

A carga roda em três modos, nesta ordem: simulação (não chama a API), modo de teste (`ch_test_*`) e produção (`ch_live_*`, por coorte, com confirmação do usuário).

```typescript
const EXECUTAR = process.argv.includes("--executar"); // sem a opção, só simula
const LOTE = process.env.MIGRATION_BATCH ?? "2026-12-14-coorte-1";
const RITMO_POR_MINUTO = 110; // Sugestão inicial, ajuste com o usuário.
const UM_DIA_MS = 24 * 60 * 60 * 1000;

async function importar(objeto: string, registros: any[], caminho: string, montar: (r: any) => unknown) {
  for (const registro of registros) {
    const chave = `mig-vindi-${objeto}-${registro.id}`;
    const linha = dePara.buscar(objeto, registro.id);

    if (linha && ["importado", "virado", "ignorado"].includes(linha.status)) continue;
    if (linha?.status === "pendente" && Date.now() - Date.parse(linha.importado_em) > UM_DIA_MS) {
      // A chave de idempotência expirou. Só uma pessoa decide, depois de conferir na Chargefy.
      console.log(`CONFERIR ${objeto} ${registro.id}: pendente há mais de 24 horas`);
      continue;
    }

    let corpo: unknown;
    try {
      corpo = montar(registro);
    } catch (e) {
      if (!(e instanceof Decisao)) throw e;
      dePara.gravar(objeto, registro.id, "", "ignorado", LOTE, e.message);
      continue;
    }
    if (!EXECUTAR) {
      console.log(`SIMULACAO ${chave}`); // não imprima o corpo: tem dado pessoal
      continue;
    }

    dePara.gravar(objeto, registro.id, "", "pendente", LOTE, "");
    try {
      const criado = await chargefy<{ id: string }>("POST", caminho, { corpo, chaveIdempotencia: chave });
      dePara.gravar(objeto, registro.id, criado.id, "importado", LOTE, "");
    } catch (e) {
      if (!(e instanceof ErroChargefy) || [401, 403].includes(e.status)) throw e;
      dePara.gravar(objeto, registro.id, "", "erro", LOTE, `${e.status} ${e.code}`);
    }
    await espera(60_000 / RITMO_POR_MINUTO);
  }
}
```

Peças usadas pelo laço: `chargefy` e `ErroChargefy` estão na seção 6. `Decisao` é a classe de erro das seções 8 a 12. `dePara` lê e grava `migracao/de-para-ids.csv`, com `buscar`, `gravar` e `exigir`. `espera` é `(ms: number) => new Promise((r) => setTimeout(r, ms))`. Para `subscription`, cada registro passado ao `montar` é a assinatura relida na Vindi (seção 12), não a linha da exportação.

O que o laço garante:

- **Simulação por padrão.** Sem `--executar`, nada é criado. A simulação mostra quantos registros seriam criados, ignorados e por quê.
- **Uma linha antes da chamada.** A linha `pendente` é gravada antes do `POST`. Se o processo cair, a retomada sabe que a chamada pode ter acontecido.
- **Mesma chave, mesmo corpo.** A repetição dentro de 24 horas devolve o objeto já criado.
- **Erro não para a carga.** Erro de dado marca a linha e segue. Erro de credencial para tudo.

### Retomada

| Situação da linha | O que fazer |
| --- | --- |
| `importado`, `virado` ou `ignorado` | Pular |
| `erro` | Corrigir a causa em `observacao`, apagar a linha e rodar de novo |
| `pendente` com menos de 24 horas | Rodar de novo. A mesma chave devolve o objeto já criado ou cria agora |
| `pendente` com mais de 24 horas | Não repetir às cegas. Conferir na Chargefy se o objeto existe, pela tabela abaixo, e só então gravar `importado` ou repetir |

Como conferir se um objeto já existe, quando a chave expirou:

| Objeto | Consulta | Como reconhecer |
| --- | --- | --- |
| Cliente | `GET /v1/customers?document=<documento>` ou `GET /v1/customers?email=<email>` | `metadata.source_id` igual ao ID da Vindi |
| Produto | `GET /v1/products?query=<nome>` | `metadata.source_id` igual ao ID da Vindi |
| Preço | `GET /v1/prices?product_id=<prod>` | `metadata.source_id` igual ao ID do `plan_item` |
| Assinatura | `GET /v1/subscriptions?customer=<cus>` | `metadata.source_id` igual ao ID da assinatura na Vindi |

## 15. Verificação da carga

Depois de cada carga, preencha o relatório de verificação da coorte com estes números:

| Conferência | Origem (exportação da Vindi) | Chargefy | Critério |
| --- | --- | --- | --- |
| Clientes | Linhas de clientes a importar | Linhas `importado` de `customer` no de-para | Iguais, descontados os `ignorado` |
| Assinaturas | Assinaturas ativas da coorte | Linhas `importado` de `subscription` | Iguais, descontados os `ignorado` |
| Valor mensal da coorte | Soma de preço vezes quantidade na Vindi, em centavos | Soma de `unit_amount` vezes `quantity` nas assinaturas criadas | Diferença zero |
| Próxima cobrança | `next_billing_at` de cada assinatura, em UTC | `next_billing_at` de cada assinatura | Iguais em todas |
| Faturas criadas | Zero | Assinaturas com `latest_invoice` diferente de nulo | Zero |
| Erros | Zero | Linhas `erro` | Zero, ou cada uma com decisão registrada |

Leia as assinaturas criadas com `GET /v1/subscriptions`, filtrando por `created_at[gte]` com o início da carga, e compare por `metadata.source_id`. Consultas têm cota própria de 120 por minuto. Cada página traz até 100 registros.

Amostra manual: abra 20 assinaturas no Dashboard (Sugestão inicial, ajuste com o usuário) e compare cliente, valor, período e próxima cobrança com o painel da Vindi.

## 16. Desfazer uma carga

Nada foi cobrado, então desfazer é cancelar o que foi criado.

| Objeto | Como desfazer | Efeito |
| --- | --- | --- |
| Assinatura | `DELETE /v1/subscriptions/{id}` | Fica `canceled` e emite `subscription.canceled`. O registro continua existindo |
| Agendamento | `POST /v1/subscription-schedules/{id}/cancel` | Cancela o agendamento |
| Cliente | `DELETE /v1/customers/{id}` | Sai das listagens e emite `customer.deleted` |
| Preço | `POST /v1/prices/{id}` com `is_active` falso | Sai de novas vendas |
| Produto | `POST /v1/products/{id}` com `is_active` falso | Sai de novas vendas |

Use a chave `mig-vindi-undo-<objeto>-<id>` no `DELETE` e grave `revertido` no de-para. Em modo de teste, desfazer é opcional: os dados de teste não se misturam com produção.

Para importar de novo um objeto desfeito, acrescente o número da tentativa à chave: `mig-vindi-subscription-553117-r2`. Com a chave original, a Chargefy repete por 24 horas a resposta da primeira chamada, com o cabeçalho `Idempotent-Replayed: true`. Essa resposta é a assinatura que acabou de ser cancelada. Com a chave original e um corpo diferente, a resposta é `400 idempotency_key_reused`. Grave a linha nova no de-para e anote `r2` em `observacao`.

Antes de desfazer em produção, desligue no handler os efeitos de `subscription.canceled` para objetos com `metadata.migrated_from` igual a `vindi`, ou o cliente perde o acesso.

## 17. Pendências deste arquivo

- P-02: `canceled_at` na criação da assinatura não consta no contrato.
- P-03: valor mínimo de `unit_amount`.
- P-12: agendamento sobre assinatura importada.
- P-18: ciclos restantes de um desconto com `cycles`.
- P-22: `collection_method` e `days_until_due` enviados junto com os campos de importação.
