-- =====================================================================
-- 30_reconciliacao.sql  |  Engine: DuckDB 1.5
-- Reconciliação MEDIDO → FATURADO → CRÉDITOS → LÍQUIDO.
-- Grão: conta × competência (a fatura não abre por produto; a análise
-- por produto fica em 40_checks.sql para explicar o gap).
-- =====================================================================

CREATE OR REPLACE TABLE fct_reconciliacao_mensal AS
WITH medido AS (
    SELECT conta_id,
           strftime(data, '%Y-%m')  AS competencia,
           SUM(receita_medida)      AS receita_medida
    FROM int_consumo_dedup
    GROUP BY ALL
),
creditos AS (
    SELECT conta_id, competencia,
           SUM(valor)                                       AS creditos_concedidos,
           SUM(valor) FILTER (WHERE tipo = 'PROMOCIONAL')   AS creditos_promo,
           SUM(valor) FILTER (WHERE tipo = 'SLA')           AS creditos_sla,
           SUM(valor) FILTER (WHERE tipo = 'COMERCIAL')     AS creditos_comercial
    FROM int_creditos
    GROUP BY ALL
)
SELECT
    COALESCE(m.conta_id, f.conta_id)                        AS conta_id,
    COALESCE(m.competencia, f.competencia)                  AS competencia,
    cc.cliente_id,
    cc.origem_vinculo,
    ROUND(COALESCE(m.receita_medida, 0), 2)                 AS receita_medida,
    COALESCE(f.valor_bruto, 0)                              AS faturado_bruto,
    COALESCE(cr.creditos_concedidos, 0)                     AS creditos_concedidos,
    COALESCE(f.valor_creditos, 0)                           AS creditos_aplicados,
    COALESCE(cr.creditos_promo, 0)                          AS creditos_promo,
    COALESCE(cr.creditos_sla, 0)                            AS creditos_sla,
    COALESCE(cr.creditos_comercial, 0)                      AS creditos_comercial,
    COALESCE(f.valor_liquido, 0)                            AS faturado_liquido,
    COALESCE(f.valor_liquido_origem, 0)                     AS faturado_liquido_origem,
    -- Vazamento: o que foi medido e não entrou na fatura (positivo = perda)
    ROUND(COALESCE(m.receita_medida, 0) - COALESCE(f.valor_bruto, 0), 2) AS gap_medido_faturado,
    f.fatura_id IS NULL                                     AS flag_sem_fatura,
    COALESCE(f.flag_liquido_divergente, FALSE)              AS flag_liquido_divergente
FROM medido m
FULL JOIN int_faturas_validas f
       ON f.conta_id = m.conta_id AND f.competencia = m.competencia
LEFT JOIN creditos cr
       ON cr.conta_id = COALESCE(m.conta_id, f.conta_id)
      AND cr.competencia = COALESCE(m.competencia, f.competencia)
LEFT JOIN int_conta_cliente cc
       ON cc.conta_id = COALESCE(m.conta_id, f.conta_id);
