-- =====================================================================
-- 90_export.sql  |  Engine: DuckDB 1.5
-- Exporta para Parquet o que o Power BI usa (Obter dados → Parquet).
-- v2: exporta também os FATOS e duas dimensões pequenas (competência e
-- segmento), para o Power BI montar o modelo estrela com interação total.
-- As correções continuam todas no SQL: os fatos já saem deduplicados,
-- convertidos e com o líquido recalculado.
-- Rodar a partir da raiz do projeto. A pasta export/ precisa existir.
-- =====================================================================

-- Dimensão de competência (mês): 1 linha por mês da série.
CREATE OR REPLACE TABLE dim_competencia AS
SELECT
    competencia,
    MIN(ano)                     AS ano,
    MIN(mes)                     AS mes,
    COUNT(*)                     AS dias_mes,
    MIN(data)                    AS primeiro_dia,
    MAX(data)                    AS ultimo_dia
FROM dim_data
GROUP BY competencia;

-- Dimensão de segmento: 1 linha por segmento (liga dim_cliente e os marts).
CREATE OR REPLACE TABLE dim_segmento AS
SELECT DISTINCT segmento,
       CASE segmento WHEN 'SMB' THEN 1 WHEN 'Mid' THEN 2 ELSE 3 END AS ordem
FROM dim_cliente;

-- Dimensões
COPY dim_data                       TO 'export/dim_data.parquet'                       (FORMAT parquet);
COPY dim_competencia                TO 'export/dim_competencia.parquet'                (FORMAT parquet);
COPY dim_segmento                   TO 'export/dim_segmento.parquet'                   (FORMAT parquet);
COPY dim_produto                    TO 'export/dim_produto.parquet'                    (FORMAT parquet);
COPY dim_cliente                    TO 'export/dim_cliente.parquet'                    (FORMAT parquet);
COPY dim_conta                      TO 'export/dim_conta.parquet'                      (FORMAT parquet);
-- Fatos
COPY fct_consumo_diario             TO 'export/fct_consumo_diario.parquet'             (FORMAT parquet);
COPY fct_fatura                     TO 'export/fct_fatura.parquet'                     (FORMAT parquet);
COPY fct_credito                    TO 'export/fct_credito.parquet'                    (FORMAT parquet);
COPY fct_ticket                     TO 'export/fct_ticket.parquet'                     (FORMAT parquet);
COPY fct_reconciliacao              TO 'export/fct_reconciliacao.parquet'              (FORMAT parquet);
-- Marts (métricas que dependem de comparação entre períodos)
COPY mart_kpis_mensal               TO 'export/mart_kpis_mensal.parquet'               (FORMAT parquet);
COPY mart_receita_segmento_produto  TO 'export/mart_receita_segmento_produto.parquet'  (FORMAT parquet);
COPY mart_nrr_trimestral            TO 'export/mart_nrr_trimestral.parquet'            (FORMAT parquet);
COPY mart_churn                     TO 'export/mart_churn.parquet'                     (FORMAT parquet);
COPY mart_vazamento                 TO 'export/mart_vazamento.parquet'                 (FORMAT parquet);
