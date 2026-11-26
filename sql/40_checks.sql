-- =====================================================================
-- 40_checks.sql  |  Engine: DuckDB 1.5
-- Checkpoints da etapa 2. Cada query tem o resultado ESPERADO no
-- comentário. Se algum não bater, pare e investigue antes de seguir.
-- =====================================================================

-- C1. Dedupe removeu exatamente o lote reprocessado.
-- Esperado: 91.396 − 91.098 = 298 linhas removidas.
SELECT (SELECT COUNT(*) FROM stg_consumo_diario) - (SELECT COUNT(*) FROM int_consumo_dedup) AS linhas_removidas;

-- C2. Grão único no consumo deduplicado. Esperado: 0.
SELECT COUNT(*) AS duplicados FROM (
    SELECT data, conta_id, produto, regiao FROM int_consumo_dedup
    GROUP BY ALL HAVING COUNT(*) > 1);

-- C3. Todas as contas têm cliente. Esperado: 87 manual, 6 cnpj, 0 sem_vinculo.
SELECT origem_vinculo, COUNT(*) FROM int_conta_cliente GROUP BY 1 ORDER BY 1;

-- C4. Visões de receita jan–out (R$). Esperado:
--     medição ingênua ≈ 15.825.258 | medição corrigida ≈ 16.724.847
--     faturado bruto válido ≈ 16.622.076 | líquido recalculado ≈ 16.516.893
--     (o líquido do sistema soma 16.542.828; a diferença de ≈ 25.935 é o C9)
SELECT
    (SELECT ROUND(SUM(CAST(quantidade AS DOUBLE) * CAST(preco_unitario AS DOUBLE))) FROM raw_consumo_diario) AS medicao_ingenua,
    (SELECT ROUND(SUM(receita_medida))   FROM fct_reconciliacao_mensal) AS medicao_corrigida,
    (SELECT ROUND(SUM(faturado_bruto))   FROM fct_reconciliacao_mensal) AS faturado_bruto_valido,
    (SELECT ROUND(SUM(faturado_liquido)) FROM fct_reconciliacao_mensal) AS faturado_liquido;

-- C5. CHECKPOINT PRINCIPAL: gap medido − faturado.
-- Esperado: ≈ 102.770 no total, zero de jan a mai, 3–4 contas por mês de jun a out.
SELECT competencia,
       ROUND(SUM(gap_medido_faturado)) AS gap,
       COUNT(*) FILTER (WHERE abs(gap_medido_faturado) > 1) AS contas_com_gap
FROM fct_reconciliacao_mensal GROUP BY 1 ORDER BY 1;

-- C6. O gap é 100% Kubernetes? Esperado: razao = 1.000 em todas as linhas,
--     contas B-00005, B-00013, B-00059, B-00092.
WITH k8s AS (
    SELECT conta_id, strftime(data, '%Y-%m') AS competencia, SUM(receita_medida) AS receita_k8s
    FROM int_consumo_dedup WHERE produto = 'KUBERNETES' GROUP BY ALL)
SELECT r.conta_id, r.competencia, r.gap_medido_faturado, ROUND(k.receita_k8s, 2) AS receita_k8s,
       ROUND(r.gap_medido_faturado / k.receita_k8s, 3) AS razao
FROM fct_reconciliacao_mensal r JOIN k8s k USING (conta_id, competencia)
WHERE abs(r.gap_medido_faturado) > 1 ORDER BY 1, 2;

-- C7. Por que 1024 e não 1000? Com 1000, surgem dezenas de contas com
--     gap negativo pequeno em jul–out. Esperado: n_1000 ≈ 50/mês; n_1024 = 3–4.
WITH m AS (
    SELECT conta_id, strftime(data, '%Y-%m') AS competencia,
           SUM(quantidade_origem * CASE WHEN flag_unidade_convertida THEN 1000 ELSE 1 END * preco_unitario) AS med_1000,
           SUM(receita_medida) AS med_1024
    FROM int_consumo_dedup GROUP BY ALL)
SELECT competencia,
       COUNT(*) FILTER (WHERE abs(med_1000 - valor_bruto) > 1) AS n_1000,
       COUNT(*) FILTER (WHERE abs(med_1024 - valor_bruto) > 1) AS n_1024
FROM m JOIN int_faturas_validas USING (conta_id, competencia)
GROUP BY 1 ORDER BY 1;

-- C8. Créditos: tabela de créditos x crédito aplicado na fatura.
-- Esperado: 1 diferença (B-00082 jan: crédito 80,84 > bruto 73,49, limitado ao bruto).
SELECT conta_id, competencia, creditos_concedidos, creditos_aplicados, faturado_bruto
FROM fct_reconciliacao_mensal
WHERE abs(creditos_concedidos - creditos_aplicados) > 0.01;

-- C9. Líquido divergente. Esperado: 11 faturas, ago/2026, ≈ R$ 25.934,58 cobrados a mais.
SELECT COUNT(*) AS faturas, ROUND(SUM(faturado_liquido_origem - faturado_liquido), 2) AS cobrado_a_mais
FROM fct_reconciliacao_mensal WHERE flag_liquido_divergente;

-- C10. SLA sem evidência. Esperado: 14 créditos, ≈ R$ 35.698,31.
SELECT COUNT(*), SUM(valor) FROM int_creditos WHERE flag_sla_sem_evidencia;

-- C11. Fuso dos tickets corrigido. Esperado: 0 resolvidos antes de abrir.
SELECT COUNT(*) FROM stg_tickets WHERE resolvido_em_utc < aberto_em_utc;
