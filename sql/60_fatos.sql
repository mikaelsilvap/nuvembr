-- =====================================================================
-- 60_fatos.sql  |  Engine: DuckDB 1.5
-- Fatos com chaves para as dimensões. Regra do SCD2:
--   * consumo e tickets: segmento vigente NA DATA do evento;
--   * faturas, créditos, reconciliação (grão mensal): segmento vigente
--     no ÚLTIMO DIA da competência (premissa: a fatura reflete o
--     contrato no fechamento do mês).
-- =====================================================================

-- Consumo: grão dia × conta × produto × região (já deduplicado).
CREATE OR REPLACE TABLE fct_consumo_diario AS
SELECT
    i.data,
    i.conta_id,
    dc.sk_cliente,
    i.produto,
    i.regiao,
    i.quantidade_base,
    i.preco_unitario,
    i.receita_medida,
    i.flag_unidade_convertida,
    i.lote_id
FROM int_consumo_dedup i
JOIN dim_conta ct USING (conta_id)
LEFT JOIN dim_cliente dc
       ON dc.cliente_id = ct.cliente_id
      AND i.data BETWEEN dc.valido_de AND dc.valido_ate;

-- Faturas: 1 linha por fatura (canceladas ficam, com is_valida = false).
CREATE OR REPLACE TABLE fct_fatura AS
SELECT
    f.fatura_id,
    f.conta_id,
    dc.sk_cliente,
    f.competencia,
    f.data_emissao,
    f.status,
    f.is_valida,
    f.valor_bruto,
    f.valor_creditos,
    f.valor_liquido,
    f.valor_liquido_origem,
    f.flag_liquido_divergente,
    f.fatura_substituta_id
FROM stg_faturas f
JOIN dim_conta ct USING (conta_id)
LEFT JOIN dim_cliente dc
       ON dc.cliente_id = ct.cliente_id
      AND last_day(CAST(f.competencia || '-01' AS DATE)) BETWEEN dc.valido_de AND dc.valido_ate;

-- Créditos: 1 linha por crédito concedido.
CREATE OR REPLACE TABLE fct_credito AS
SELECT
    cr.credito_id,
    cr.conta_id,
    dc.sk_cliente,
    cr.competencia,
    cr.tipo,
    cr.valor,
    cr.ticket_ref,
    cr.flag_sla_sem_evidencia
FROM int_creditos cr
JOIN dim_conta ct USING (conta_id)
LEFT JOIN dim_cliente dc
       ON dc.cliente_id = ct.cliente_id
      AND last_day(CAST(cr.competencia || '-01' AS DATE)) BETWEEN dc.valido_de AND dc.valido_ate;

-- Tickets: 1 linha por chamado. Data de abertura em horário de Brasília
-- (UTC−3) para casar com dim_data; tempo de resolução em horas.
-- Anomalia: 48 tickets foram abertos ANTES da criação da conta (e do
-- cliente no CRM). Não há vigência de segmento nessa data, então usamos
-- a primeira vigência do cliente e marcamos flag_antes_da_conta.
CREATE OR REPLACE TABLE fct_ticket AS
WITH t AS (
    SELECT *, CAST(aberto_em_utc - INTERVAL 3 HOUR AS DATE) AS data_abertura
    FROM stg_tickets
),
primeira_vigencia AS (
    SELECT cliente_id, arg_min(sk_cliente, valido_de) AS sk_primeiro
    FROM dim_cliente GROUP BY 1
)
SELECT
    t.ticket_id,
    t.conta_id,
    COALESCE(dc.sk_cliente, pv.sk_primeiro)                   AS sk_cliente,
    t.data_abertura,
    t.aberto_em_utc,
    t.resolvido_em_utc,
    ROUND(date_diff('minute', t.aberto_em_utc, t.resolvido_em_utc) / 60.0, 2) AS horas_resolucao,
    t.severidade,
    t.categoria,
    t.data_abertura < ct.data_criacao                         AS flag_antes_da_conta
FROM t
JOIN dim_conta ct USING (conta_id)
LEFT JOIN dim_cliente dc
       ON dc.cliente_id = ct.cliente_id
      AND t.data_abertura BETWEEN dc.valido_de AND dc.valido_ate
LEFT JOIN primeira_vigencia pv ON pv.cliente_id = ct.cliente_id;

-- Reconciliação (etapa 2) ganha a chave do cliente no fechamento do mês.
CREATE OR REPLACE TABLE fct_reconciliacao AS
SELECT r.*, dc.sk_cliente
FROM fct_reconciliacao_mensal r
LEFT JOIN dim_cliente dc
       ON dc.cliente_id = r.cliente_id
      AND last_day(CAST(r.competencia || '-01' AS DATE)) BETWEEN dc.valido_de AND dc.valido_ate;
