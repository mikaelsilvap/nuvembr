-- =====================================================================
-- 70_marts.sql  |  Engine: DuckDB 1.5
-- Camada de consumo: tabelas prontas para o Power BI. Toda métrica é
-- calculada AQUI; no Power BI as medidas são só SUM/DIVIDE.
-- =====================================================================

-- Atividade mensal por conta: base para novos, churn e NRR.
-- Conta "ativa" no mês = teve receita medida no mês.
-- O consumo é DIÁRIO: fevereiro (28 dias) fatura ~10% menos que março
-- (31 dias) com o mesmo uso. Por isso comparações entre meses usam a
-- receita MÉDIA DIÁRIA (receita ÷ dias do mês).
CREATE OR REPLACE TABLE int_conta_mes AS
SELECT
    f.conta_id,
    strftime(f.data, '%Y-%m')         AS competencia,
    day(last_day(MIN(f.data)))        AS dias_mes,
    SUM(f.receita_medida)             AS receita,
    SUM(f.receita_medida) / day(last_day(MIN(f.data))) AS receita_diaria,
    MAX(f.data)                       AS ultimo_dia_uso
FROM fct_consumo_diario f
GROUP BY ALL;

-- 1) KPIs mensais da empresa (1 linha por competência).
CREATE OR REPLACE TABLE mart_kpis_mensal AS
WITH limites AS (
    SELECT conta_id,
           MIN(competencia) AS primeira_comp,
           MAX(competencia) AS ultima_comp
    FROM int_conta_mes GROUP BY 1
),
base AS (
    SELECT
        r.competencia,
        SUM(r.receita_medida)                                   AS receita_medida,
        SUM(r.faturado_bruto)                                   AS faturado_bruto,
        SUM(r.creditos_aplicados)                               AS creditos_aplicados,
        SUM(r.creditos_promo)                                   AS creditos_promo,
        SUM(r.creditos_sla)                                     AS creditos_sla,
        SUM(r.creditos_comercial)                               AS creditos_comercial,
        SUM(r.faturado_liquido)                                 AS faturado_liquido,
        SUM(r.gap_medido_faturado)                              AS receita_nao_faturada,
        SUM(r.receita_medida) FILTER (WHERE ct.coorte_conta = 'Base 2025') AS receita_base_2025,
        SUM(r.receita_medida) FILTER (WHERE ct.coorte_conta = 'Nova 2026') AS receita_novas_2026,
        COUNT(*) FILTER (WHERE r.receita_medida > 0)            AS contas_ativas
    FROM fct_reconciliacao r
    JOIN dim_conta ct USING (conta_id)
    GROUP BY 1
),
serie AS (
    SELECT MIN(competencia) AS comp_ini, MAX(competencia) AS comp_fim FROM int_conta_mes
),
movimento AS (
    -- Contas que entram (1º mês de uso, exceto o 1º mês da série) e que
    -- saem (último mês de uso antes do último mês da série). Os limites
    -- vêm dos dados, então a regra continua certa com meses novos.
    SELECT c.competencia,
           COUNT(*) FILTER (WHERE c.competencia = l.primeira_comp AND c.competencia > s.comp_ini) AS contas_novas,
           COUNT(*) FILTER (WHERE c.competencia = l.ultima_comp  AND c.competencia < s.comp_fim) AS contas_churn
    FROM int_conta_mes c JOIN limites l USING (conta_id) CROSS JOIN serie s
    GROUP BY 1
)
SELECT
    b.*,
    day(last_day(CAST(b.competencia || '-01' AS DATE)))                     AS dias_mes,
    ROUND(b.receita_medida / day(last_day(CAST(b.competencia || '-01' AS DATE))), 2) AS receita_media_diaria,
    m.contas_novas,
    m.contas_churn,
    -- MoM "cru" (como o painel antigo mostraria) e MoM por dia (o correto)
    ROUND(b.receita_medida / LAG(b.receita_medida) OVER (ORDER BY b.competencia) - 1, 4) AS crescimento_mom,
    ROUND((b.receita_medida / day(last_day(CAST(b.competencia || '-01' AS DATE))))
        / LAG(b.receita_medida / day(last_day(CAST(b.competencia || '-01' AS DATE)))) OVER (ORDER BY b.competencia) - 1, 4)
                                                                            AS crescimento_mom_diario,
    ROUND((b.creditos_promo + b.creditos_sla + b.creditos_comercial) / b.faturado_bruto, 4) AS creditos_pct_bruto
FROM base b
LEFT JOIN movimento m USING (competencia)
ORDER BY b.competencia;

-- 2) Receita por segmento (segmento vigente na data do consumo, SCD2)
--    e por categoria de produto.
CREATE OR REPLACE TABLE mart_receita_segmento_produto AS
SELECT
    strftime(f.data, '%Y-%m')        AS competencia,
    dc.segmento,
    p.categoria,
    f.produto,
    SUM(f.receita_medida)            AS receita_medida,
    COUNT(DISTINCT f.conta_id)       AS contas_ativas
FROM fct_consumo_diario f
JOIN dim_cliente dc USING (sk_cliente)
JOIN dim_produto p USING (produto)
GROUP BY ALL;

-- 3) Net Revenue Retention trimestral por segmento.
--    NRR(M) = receita DIÁRIA em M das contas ativas em M−3
--             ÷ receita DIÁRIA delas em M−3 (neutraliza dias do mês).
--    Contas que saíram entram com 0 (churn derruba o NRR); contas novas
--    depois de M−3 ficam de fora (não são "base existente").
--    Segmento: o vigente no fim de M−3 (o da base de partida).
--    Premissa: só há 10 meses de dados, então NRR de 12 meses não fecha.
CREATE OR REPLACE TABLE mart_nrr_trimestral AS
WITH meses AS (
    -- a partir do 4º mês da série (precisa de M−3 dentro dos dados)
    SELECT DISTINCT competencia FROM int_conta_mes
    WHERE competencia >= strftime((SELECT MIN(CAST(competencia || '-01' AS DATE)) FROM int_conta_mes) + INTERVAL 3 MONTH, '%Y-%m')
),
pares AS (
    SELECT m.competencia,
           strftime(CAST(m.competencia || '-01' AS DATE) - INTERVAL 3 MONTH, '%Y-%m') AS comp_base
    FROM meses m
)
SELECT
    p.competencia,
    p.comp_base,
    dc.segmento,
    COUNT(*)                                   AS contas_base,
    COUNT(a.conta_id)                          AS contas_retidas,
    SUM(b.receita)                             AS receita_base,
    SUM(COALESCE(a.receita, 0))                AS receita_atual,
    ROUND(SUM(COALESCE(a.receita_diaria, 0)) / SUM(b.receita_diaria), 4) AS nrr
FROM pares p
JOIN int_conta_mes b ON b.competencia = p.comp_base
JOIN dim_conta ct     ON ct.conta_id = b.conta_id
JOIN dim_cliente dc   ON dc.cliente_id = ct.cliente_id
                     AND last_day(CAST(p.comp_base || '-01' AS DATE)) BETWEEN dc.valido_de AND dc.valido_ate
LEFT JOIN int_conta_mes a ON a.conta_id = b.conta_id AND a.competencia = p.competencia
GROUP BY ALL
ORDER BY 1, 3;

-- 4) Contas que deixaram de consumir (churn): receita perdida.
--    Run-rate = receita do último mês completo antes da saída.
CREATE OR REPLACE TABLE mart_churn AS
WITH ult AS (
    SELECT conta_id, MAX(competencia) AS ultima_comp, MAX(ultimo_dia_uso) AS ultimo_dia_uso
    FROM int_conta_mes GROUP BY 1
)
SELECT
    u.conta_id,
    ct.cliente_id,
    dc.razao_social,
    dc.segmento,
    u.ultimo_dia_uso,
    u.ultima_comp,
    ROUND(cm.receita, 2) AS receita_mensal_antes_saida
FROM ult u
JOIN dim_conta ct USING (conta_id)
JOIN dim_cliente dc ON dc.cliente_id = ct.cliente_id
                   AND u.ultimo_dia_uso BETWEEN dc.valido_de AND dc.valido_ate
LEFT JOIN int_conta_mes cm
       ON cm.conta_id = u.conta_id
      AND cm.competencia = strftime(CAST(u.ultima_comp || '-01' AS DATE) - INTERVAL 1 MONTH, '%Y-%m')
WHERE u.ultimo_dia_uso < (SELECT MAX(data) FROM fct_consumo_diario)
ORDER BY u.ultimo_dia_uso;

-- 5) Vazamento: conta × mês com receita medida que não foi faturada.
CREATE OR REPLACE TABLE mart_vazamento AS
SELECT
    r.conta_id,
    ct.cliente_id,
    dc.razao_social,
    dc.segmento,
    r.competencia,
    r.receita_medida,
    r.faturado_bruto,
    r.gap_medido_faturado AS receita_nao_faturada
FROM fct_reconciliacao r
JOIN dim_conta ct USING (conta_id)
LEFT JOIN dim_cliente dc USING (sk_cliente)
WHERE abs(r.gap_medido_faturado) > 1
ORDER BY r.conta_id, r.competencia;
