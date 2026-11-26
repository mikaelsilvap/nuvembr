# Dicionário de dados e linhagem — Case NuvemBR

Gerado a partir do banco `data/nuvembr.duckdb`. Tipos conforme o DuckDB.

## Linhagem

```
dados/*.csv
  └─ ingest.py ─────────────► raw_*           (cópia fiel, tudo texto)
       └─ 10_staging.sql ───► stg_*           (tipagem, CNPJ, TB→GB ×1024, líquido, fuso UTC)
            └─ 20_intermediate ► int_*        (dedupe, vínculo por CNPJ, faturas válidas, flag SLA)
                 ├─ 30_reconciliacao ► fct_reconciliacao_mensal
                 ├─ 50_dimensoes ───► dim_data, dim_produto, dim_cliente (SCD2), dim_conta
                 ├─ 60_fatos ───────► fct_consumo_diario, fct_fatura, fct_credito, fct_ticket, fct_reconciliacao
                 ├─ 70_marts ───────► mart_kpis_mensal, mart_receita_segmento_produto, mart_nrr_trimestral, mart_churn, mart_vazamento
                 └─ 90_export ──────► export/*.parquet ─► Power BI
```

Checkpoints: `40_checks.sql` (C1–C11) e `80_checks.sql` (C12–C18); verificações automáticas em `scripts/run_all.py`.

## Visão geral das tabelas

| Tabela | Tipo | Grão | Chave | Origem | Linhas |
|---|---|---|---|---|---|
| `dim_data` | Dimensão | 1 linha por dia da série | `data` | generate_series(MIN..MAX de int_consumo_dedup) | 304 |
| `dim_competencia` | Dimensão | 1 linha por mês | `competencia` | dim_data | 10 |
| `dim_segmento` | Dimensão | 1 linha por segmento | `segmento` | dim_cliente | 3 |
| `dim_produto` | Dimensão | 1 linha por produto | `produto` | int_consumo_dedup | 6 |
| `dim_cliente` | Dimensão (SCD2) | 1 linha por cliente × vigência de segmento | `sk_cliente` | crm_segmento_historico + crm_clientes | 98 |
| `dim_conta` | Dimensão | 1 linha por conta de faturamento | `conta_id` | billing_contas + crm_clientes (vínculo manual ou por CNPJ) | 93 |
| `fct_consumo_diario` | Fato | dia × conta × produto × região | `data, conta_id, produto, regiao` | consumo_diario (deduplicado, TB→GB ×1024) | 91.098 |
| `fct_fatura` | Fato | 1 linha por fatura (canceladas com is_valida = false) | `fatura_id` | faturas | 785 |
| `fct_credito` | Fato | 1 linha por crédito concedido | `credito_id` | creditos + tickets | 80 |
| `fct_ticket` | Fato | 1 linha por chamado | `ticket_id` | tickets (fuso padronizado em UTC) | 371 |
| `fct_reconciliacao` | Fato | conta × competência | `conta_id, competencia` | consumo × faturas × créditos | 780 |
| `mart_kpis_mensal` | Mart | 1 linha por competência | `competencia` | fct_reconciliacao + dim_conta | 10 |
| `mart_receita_segmento_produto` | Mart | competência × segmento × produto | `competencia, segmento, produto` | fct_consumo_diario + dim_cliente + dim_produto | 180 |
| `mart_nrr_trimestral` | Mart | competência × segmento | `competencia, segmento` | int_conta_mes | 21 |
| `mart_churn` | Mart | 1 linha por conta que parou de consumir | `conta_id` | int_conta_mes | 9 |
| `mart_vazamento` | Mart | conta × competência com gap > R$ 1 | `conta_id, competencia` | fct_reconciliacao | 19 |

## `dim_data`

Dimensão · grão: 1 linha por dia da série · chave: `data`

| Coluna | Tipo | Descrição |
|---|---|---|
| `data` | DATE | Data do consumo |
| `ano` | BIGINT |  |
| `mes` | BIGINT |  |
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `trimestre` | VARCHAR |  |
| `dia_semana` | BIGINT |  |
| `is_fim_mes` | BOOLEAN |  |

## `dim_competencia`

Dimensão · grão: 1 linha por mês · chave: `competencia`

| Coluna | Tipo | Descrição |
|---|---|---|
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `ano` | BIGINT |  |
| `mes` | BIGINT |  |
| `dias_mes` | BIGINT | Dias do mês |
| `primeiro_dia` | DATE |  |
| `ultimo_dia` | DATE |  |

## `dim_segmento`

Dimensão · grão: 1 linha por segmento · chave: `segmento`

| Coluna | Tipo | Descrição |
|---|---|---|
| `segmento` | VARCHAR | SMB, Mid ou Enterprise |
| `ordem` | INTEGER |  |

## `dim_produto`

Dimensão · grão: 1 linha por produto · chave: `produto`

| Coluna | Tipo | Descrição |
|---|---|---|
| `produto` | VARCHAR |  |
| `unidade_base` | VARCHAR | Unidade em que o preço é cobrado |
| `preco_unitario` | DECIMAL(12,6) |  |
| `categoria` | VARCHAR | Computação, Armazenamento ou Rede |

## `dim_cliente`

Dimensão (SCD2) · grão: 1 linha por cliente × vigência de segmento · chave: `sk_cliente`

| Coluna | Tipo | Descrição |
|---|---|---|
| `sk_cliente` | VARCHAR | Chave substituta da versão do cliente: cliente_id + data de início da vigência |
| `cliente_id` | VARCHAR | Identificador do cliente no CRM |
| `razao_social` | VARCHAR |  |
| `segmento` | VARCHAR | SMB, Mid ou Enterprise |
| `canal` | VARCHAR |  |
| `uf` | VARCHAR |  |
| `data_inicio` | DATE |  |
| `valido_de` | DATE | Início da vigência do segmento |
| `valido_ate` | DATE | Fim da vigência (9999-12-31 = vigente) |
| `is_vigente` | BOOLEAN | Versão atual do cliente |

## `dim_conta`

Dimensão · grão: 1 linha por conta de faturamento · chave: `conta_id`

| Coluna | Tipo | Descrição |
|---|---|---|
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `cliente_id` | VARCHAR | Identificador do cliente no CRM |
| `origem_vinculo` | VARCHAR | Como a conta foi ligada ao cliente: manual ou cnpj |
| `cnpj_raiz` | VARCHAR |  |
| `data_criacao` | DATE |  |
| `coorte_conta` | VARCHAR | Base 2025 (criada antes da série) ou Nova 2026 |
| `segmento_atual` | VARCHAR |  |

## `fct_consumo_diario`

Fato · grão: dia × conta × produto × região · chave: `data, conta_id, produto, regiao`

| Coluna | Tipo | Descrição |
|---|---|---|
| `data` | DATE | Data do consumo |
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `sk_cliente` | VARCHAR | Chave substituta da versão do cliente: cliente_id + data de início da vigência |
| `produto` | VARCHAR |  |
| `regiao` | VARCHAR |  |
| `quantidade_base` | DECIMAL(18,4) | Quantidade na unidade-base do preço (TB convertido ×1024 para GB) |
| `preco_unitario` | DECIMAL(12,6) |  |
| `receita_medida` | DECIMAL(18,10) | quantidade_base × preco_unitario |
| `flag_unidade_convertida` | BOOLEAN | Linha que veio em TB-dia e foi convertida |
| `lote_id` | VARCHAR | Lote de carga que ficou após o dedupe |

## `fct_fatura`

Fato · grão: 1 linha por fatura (canceladas com is_valida = false) · chave: `fatura_id`

| Coluna | Tipo | Descrição |
|---|---|---|
| `fatura_id` | VARCHAR |  |
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `sk_cliente` | VARCHAR | Chave substituta da versão do cliente: cliente_id + data de início da vigência |
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `data_emissao` | DATE |  |
| `status` | VARCHAR |  |
| `is_valida` | BOOLEAN | Fatura não cancelada |
| `valor_bruto` | DECIMAL(14,2) |  |
| `valor_creditos` | DECIMAL(14,2) |  |
| `valor_liquido` | DECIMAL(15,2) | Recalculado: valor_bruto − valor_creditos |
| `valor_liquido_origem` | DECIMAL(14,2) | Líquido como veio do sistema de billing |
| `flag_liquido_divergente` | BOOLEAN | Líquido do sistema ≠ bruto − créditos |
| `fatura_substituta_id` | VARCHAR |  |

## `fct_credito`

Fato · grão: 1 linha por crédito concedido · chave: `credito_id`

| Coluna | Tipo | Descrição |
|---|---|---|
| `credito_id` | VARCHAR |  |
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `sk_cliente` | VARCHAR | Chave substituta da versão do cliente: cliente_id + data de início da vigência |
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `tipo` | VARCHAR |  |
| `valor` | DECIMAL(14,2) |  |
| `ticket_ref` | VARCHAR | Ticket citado na descrição do crédito |
| `flag_sla_sem_evidencia` | BOOLEAN | Crédito SLA cujo ticket não é de Indisponibilidade |

## `fct_ticket`

Fato · grão: 1 linha por chamado · chave: `ticket_id`

| Coluna | Tipo | Descrição |
|---|---|---|
| `ticket_id` | VARCHAR |  |
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `sk_cliente` | VARCHAR | Chave substituta da versão do cliente: cliente_id + data de início da vigência |
| `data_abertura` | DATE | Data de abertura no horário de Brasília |
| `aberto_em_utc` | TIMESTAMP |  |
| `resolvido_em_utc` | TIMESTAMP |  |
| `horas_resolucao` | DOUBLE | Horas entre abertura e resolução (ambas em UTC) |
| `severidade` | VARCHAR |  |
| `categoria` | VARCHAR | Computação, Armazenamento ou Rede |
| `flag_antes_da_conta` | BOOLEAN | Ticket aberto antes da criação da conta |

## `fct_reconciliacao`

Fato · grão: conta × competência · chave: `conta_id, competencia`

| Coluna | Tipo | Descrição |
|---|---|---|
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `cliente_id` | VARCHAR | Identificador do cliente no CRM |
| `origem_vinculo` | VARCHAR | Como a conta foi ligada ao cliente: manual ou cnpj |
| `receita_medida` | DECIMAL(38,2) | quantidade_base × preco_unitario |
| `faturado_bruto` | DECIMAL(14,2) |  |
| `creditos_concedidos` | DECIMAL(38,2) | Soma da tabela de créditos |
| `creditos_aplicados` | DECIMAL(14,2) | Crédito descontado na fatura (limitado ao bruto) |
| `creditos_promo` | DECIMAL(38,2) |  |
| `creditos_sla` | DECIMAL(38,2) |  |
| `creditos_comercial` | DECIMAL(38,2) |  |
| `faturado_liquido` | DECIMAL(15,2) |  |
| `faturado_liquido_origem` | DECIMAL(14,2) |  |
| `gap_medido_faturado` | DECIMAL(38,2) | receita_medida − faturado_bruto (positivo = receita não faturada) |
| `flag_sem_fatura` | BOOLEAN |  |
| `flag_liquido_divergente` | BOOLEAN | Líquido do sistema ≠ bruto − créditos |
| `sk_cliente` | VARCHAR | Chave substituta da versão do cliente: cliente_id + data de início da vigência |

## `mart_kpis_mensal`

Mart · grão: 1 linha por competência · chave: `competencia`

| Coluna | Tipo | Descrição |
|---|---|---|
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `receita_medida` | DECIMAL(38,2) | quantidade_base × preco_unitario |
| `faturado_bruto` | DECIMAL(38,2) |  |
| `creditos_aplicados` | DECIMAL(38,2) | Crédito descontado na fatura (limitado ao bruto) |
| `creditos_promo` | DECIMAL(38,2) |  |
| `creditos_sla` | DECIMAL(38,2) |  |
| `creditos_comercial` | DECIMAL(38,2) |  |
| `faturado_liquido` | DECIMAL(38,2) |  |
| `receita_nao_faturada` | DECIMAL(38,2) | Gap medido − faturado da conta no mês |
| `receita_base_2025` | DECIMAL(38,2) | Receita das contas da coorte Base 2025 |
| `receita_novas_2026` | DECIMAL(38,2) | Receita das contas da coorte Nova 2026 |
| `contas_ativas` | BIGINT |  |
| `dias_mes` | BIGINT | Dias do mês |
| `receita_media_diaria` | DOUBLE | receita_medida ÷ dias do mês |
| `contas_novas` | BIGINT | Contas com primeiro consumo no mês |
| `contas_churn` | BIGINT | Contas com último consumo no mês (antes do fim da série) |
| `crescimento_mom` | DOUBLE | Variação da receita total sobre o mês anterior |
| `crescimento_mom_diario` | DOUBLE | Variação da receita média diária sobre o mês anterior |
| `creditos_pct_bruto` | DOUBLE | (promo + SLA + comercial) ÷ faturado bruto |

## `mart_receita_segmento_produto`

Mart · grão: competência × segmento × produto · chave: `competencia, segmento, produto`

| Coluna | Tipo | Descrição |
|---|---|---|
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `segmento` | VARCHAR | SMB, Mid ou Enterprise |
| `categoria` | VARCHAR | Computação, Armazenamento ou Rede |
| `produto` | VARCHAR |  |
| `receita_medida` | DECIMAL(38,10) | quantidade_base × preco_unitario |
| `contas_ativas` | BIGINT |  |

## `mart_nrr_trimestral`

Mart · grão: competência × segmento · chave: `competencia, segmento`

| Coluna | Tipo | Descrição |
|---|---|---|
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `comp_base` | VARCHAR | Mês de referência (M−3) |
| `segmento` | VARCHAR | SMB, Mid ou Enterprise |
| `contas_base` | BIGINT | Contas ativas no mês de referência |
| `contas_retidas` | BIGINT | Dessas, as que seguem ativas em M |
| `receita_base` | DECIMAL(38,10) |  |
| `receita_atual` | DECIMAL(38,10) |  |
| `nrr` | DOUBLE | Receita diária em M das contas ativas em M−3 ÷ receita diária delas em M−3 |

## `mart_churn`

Mart · grão: 1 linha por conta que parou de consumir · chave: `conta_id`

| Coluna | Tipo | Descrição |
|---|---|---|
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `cliente_id` | VARCHAR | Identificador do cliente no CRM |
| `razao_social` | VARCHAR |  |
| `segmento` | VARCHAR | SMB, Mid ou Enterprise |
| `ultimo_dia_uso` | DATE |  |
| `ultima_comp` | VARCHAR | Último mês com consumo |
| `receita_mensal_antes_saida` | DECIMAL(38,2) | Receita do último mês completo antes da saída |

## `mart_vazamento`

Mart · grão: conta × competência com gap > R$ 1 · chave: `conta_id, competencia`

| Coluna | Tipo | Descrição |
|---|---|---|
| `conta_id` | VARCHAR | Identificador da conta de faturamento |
| `cliente_id` | VARCHAR | Identificador do cliente no CRM |
| `razao_social` | VARCHAR |  |
| `segmento` | VARCHAR | SMB, Mid ou Enterprise |
| `competencia` | VARCHAR | Mês no formato AAAA-MM |
| `receita_medida` | DECIMAL(38,2) | quantidade_base × preco_unitario |
| `faturado_bruto` | DECIMAL(14,2) |  |
| `receita_nao_faturada` | DECIMAL(38,2) | Gap medido − faturado da conta no mês |

