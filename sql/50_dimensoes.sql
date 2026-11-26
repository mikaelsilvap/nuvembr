-- =====================================================================
-- 50_dimensoes.sql  |  Engine: DuckDB 1.5  |  Depende da etapa 2
-- Dimensões conformadas do star schema.
-- =====================================================================

-- dim_data: 1 linha por dia do período coberto pelo consumo.
-- O intervalo vem dos próprios dados (MIN/MAX), então novos meses entram
-- sozinhos a cada atualização.
CREATE OR REPLACE TABLE dim_data AS
SELECT
    CAST(d AS DATE)                       AS data,
    year(d)                               AS ano,
    month(d)                              AS mes,
    strftime(d, '%Y-%m')                  AS competencia,
    'T' || quarter(d)                     AS trimestre,
    isodow(d)                             AS dia_semana,     -- 1 = segunda
    CAST(d AS DATE) = last_day(d)         AS is_fim_mes
FROM (SELECT MIN(data) AS d0, MAX(data) AS d1 FROM int_consumo_dedup) lim,
     generate_series(lim.d0, lim.d1, INTERVAL 1 DAY) t(d);

-- dim_produto: catálogo derivado da medição (1 preço por produto no período).
-- A categoria agrupa os produtos para a visão da diretoria.
CREATE OR REPLACE TABLE dim_produto AS
SELECT DISTINCT
    produto,
    unidade_base,
    preco_unitario,
    CASE WHEN produto IN ('VM_COMPUTE', 'KUBERNETES', 'DATABASE') THEN 'Computação'
         WHEN produto IN ('BLOCK_STORAGE', 'OBJECT_STORAGE')       THEN 'Armazenamento'
         ELSE 'Rede' END                  AS categoria
FROM int_consumo_dedup;

-- dim_cliente: SCD TIPO 2 sobre o segmento.
-- Uma linha por cliente × vigência. sk_cliente é a chave substituta que
-- os fatos usam: assim a receita de março fica no segmento de março.
-- Os atributos que NÃO mudam no tempo (razão social, canal, UF) vêm do
-- cadastro atual (tratados como tipo 1).
CREATE OR REPLACE TABLE dim_cliente AS
SELECT
    h.cliente_id || '|' || strftime(h.valido_de, '%Y%m%d') AS sk_cliente,
    h.cliente_id,
    c.razao_social,
    h.segmento,
    c.canal,
    c.uf,
    c.data_inicio,
    h.valido_de,
    h.valido_ate,
    h.is_vigente
FROM stg_crm_segmento_historico h
JOIN stg_crm_clientes c USING (cliente_id);

-- dim_conta: conta de faturamento + cliente resolvido (manual ou CNPJ).
-- coorte_conta separa a base que já existia antes do início da série
-- (contas de 2025) das contas novas criadas durante a série (2026).
-- Os nomes 'Base 2025' / 'Nova 2026' ficam fixos porque o Power BI usa.
CREATE OR REPLACE TABLE dim_conta AS
SELECT
    cc.conta_id,
    cc.cliente_id,
    cc.origem_vinculo,
    cc.cnpj_raiz,
    cc.data_criacao,
    CASE WHEN cc.data_criacao < (SELECT MIN(data) FROM int_consumo_dedup) THEN 'Base 2025'
         ELSE 'Nova 2026' END                         AS coorte_conta,
    c.segmento_atual
FROM int_conta_cliente cc
LEFT JOIN stg_crm_clientes c USING (cliente_id);
