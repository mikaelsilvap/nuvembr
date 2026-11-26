-- =====================================================================
-- 80_checks.sql  |  Engine: DuckDB 1.5
-- Checkpoints da etapa 3. Resultado ESPERADO no comentário de cada um.
-- =====================================================================

-- C12. Toda linha de fato encontrou o segmento vigente (SCD2 sem buraco).
-- Esperado: 0 em todas as colunas.
SELECT
    (SELECT COUNT(*) FROM fct_consumo_diario WHERE sk_cliente IS NULL) AS consumo_sem_sk,
    (SELECT COUNT(*) FROM fct_fatura         WHERE sk_cliente IS NULL) AS fatura_sem_sk,
    (SELECT COUNT(*) FROM fct_credito        WHERE sk_cliente IS NULL) AS credito_sem_sk,
    (SELECT COUNT(*) FROM fct_ticket         WHERE sk_cliente IS NULL) AS ticket_sem_sk;

-- C13. Os fatos preservam as linhas da etapa 2 (o join com o SCD2 não duplica).
-- Esperado: 91.098 | 785 | 80 | 371.
SELECT
    (SELECT COUNT(*) FROM fct_consumo_diario) AS consumo,
    (SELECT COUNT(*) FROM fct_fatura)         AS faturas,
    (SELECT COUNT(*) FROM fct_credito)        AS creditos,
    (SELECT COUNT(*) FROM fct_ticket)         AS tickets;

-- C14. Os marts somam o mesmo que a reconciliação.
-- Esperado: 16.724.847 em todas as colunas de receita, gap ≈ 102.770.
SELECT
    (SELECT ROUND(SUM(receita_medida)) FROM mart_kpis_mensal)               AS kpis,
    (SELECT ROUND(SUM(receita_medida)) FROM mart_receita_segmento_produto)  AS segmento_produto,
    (SELECT ROUND(SUM(receita_base_2025) + SUM(receita_novas_2026)) FROM mart_kpis_mensal) AS coortes,
    (SELECT ROUND(SUM(receita_nao_faturada)) FROM mart_vazamento)           AS gap;

-- C15. A mudança de segmento muda mesmo a alocação da receita.
-- Esperado: C0009 aparece como Mid até mar/abr e Enterprise a partir de abr.
SELECT strftime(f.data, '%Y-%m') AS competencia, dc.segmento, ROUND(SUM(f.receita_medida)) AS receita
FROM fct_consumo_diario f JOIN dim_cliente dc USING (sk_cliente)
WHERE dc.cliente_id = 'C0009' AND f.data BETWEEN '2026-03-01' AND '2026-05-31'
GROUP BY ALL ORDER BY 1, 2;

-- C16. Visão para a diretoria (conferir com o relatório executivo).
--      Compare crescimento_mom (cru) com crescimento_mom_diario.
SELECT competencia, ROUND(receita_medida) AS receita, ROUND(receita_media_diaria) AS receita_dia,
       crescimento_mom, crescimento_mom_diario,
       ROUND(receita_base_2025) AS base_2025, ROUND(receita_novas_2026) AS novas_2026,
       contas_ativas, contas_novas, contas_churn, creditos_pct_bruto
FROM mart_kpis_mensal ORDER BY 1;

-- C16b. Tickets abertos antes da criação da conta. Esperado: 48.
SELECT COUNT(*) AS tickets_antes_da_conta FROM fct_ticket WHERE flag_antes_da_conta;

-- C17. NRR trimestral por segmento (receita diária).
SELECT competencia, comp_base, segmento, contas_base, contas_retidas, nrr
FROM mart_nrr_trimestral ORDER BY 1, 3;

-- C18. Churn: contas que pararam de consumir.
SELECT * FROM mart_churn;
