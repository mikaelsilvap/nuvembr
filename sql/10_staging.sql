-- =====================================================================
-- 10_staging.sql  |  Engine: DuckDB 1.5
-- Camada STAGING: 1 view por tabela raw_*, mesmo grão da origem.
-- Aqui só tipamos, padronizamos e CALCULAMOS FLAGS. Nada é descartado:
-- filtros e regras de negócio ficam na camada intermediate.
-- =====================================================================

-- CRM: já está limpo (cnpj_raiz único, sem nulos). Só tipagem.
CREATE OR REPLACE VIEW stg_crm_clientes AS
SELECT
    trim(CAST(cliente_id AS VARCHAR))            AS cliente_id,
    trim(CAST(razao_social AS VARCHAR))          AS razao_social,
    trim(CAST(cnpj_raiz AS VARCHAR))             AS cnpj_raiz,
    trim(CAST(segmento AS VARCHAR))              AS segmento_atual,
    trim(CAST(canal AS VARCHAR))                 AS canal,
    trim(CAST(uf AS VARCHAR))                    AS uf,
    CAST(data_inicio AS DATE)   AS data_inicio
FROM raw_crm_clientes;

-- Histórico de segmento (base do SCD2).
-- valido_ate NULL = vigente; trocamos por 9999-12-31 para simplificar
-- o join "data BETWEEN valido_de AND valido_ate".
CREATE OR REPLACE VIEW stg_crm_segmento_historico AS
SELECT
    trim(CAST(cliente_id AS VARCHAR))                                    AS cliente_id,
    trim(CAST(segmento AS VARCHAR))                                      AS segmento,
    CAST(valido_de AS DATE)                             AS valido_de,
    COALESCE(CAST(valido_ate AS DATE), DATE '9999-12-31') AS valido_ate,
    valido_ate IS NULL                                  AS is_vigente
FROM raw_crm_segmento_historico;

-- Contas: o CNPJ vem às vezes com pontos ("75.742.256").
-- Normalizamos para só dígitos, para permitir o fallback por CNPJ.
CREATE OR REPLACE VIEW stg_billing_contas AS
SELECT
    trim(CAST(conta_id AS VARCHAR))                                       AS conta_id,
    NULLIF(trim(CAST(cliente_id AS VARCHAR)), '')                         AS cliente_id_manual,
    regexp_replace(CAST(cnpj_raiz AS VARCHAR), '[^0-9]', '', 'g') AS cnpj_raiz,
    CAST(data_criacao AS DATE)                           AS data_criacao
FROM raw_billing_contas;

-- Consumo: convertemos tudo para a UNIDADE-BASE do produto.
-- Anomalia: OBJECT_STORAGE vem em 'TB-dia' a partir de 01/07/2026,
-- mas o preço continua por GB-dia. Fator 1024: é o único com o qual
-- a medição bate centavo a centavo com o faturamento (ver 40_checks.sql).
CREATE OR REPLACE VIEW stg_consumo_diario AS
SELECT
    CAST(data AS DATE)                    AS data,
    trim(CAST(conta_id AS VARCHAR))                        AS conta_id,
    trim(CAST(produto AS VARCHAR))                         AS produto,
    trim(CAST(regiao AS VARCHAR))                          AS regiao,
    CAST(quantidade AS DECIMAL(18,4))     AS quantidade_origem,
    unidade                               AS unidade_origem,
    CASE WHEN unidade = 'TB-dia' THEN 'GB-dia' ELSE unidade END AS unidade_base,
    CAST(quantidade AS DECIMAL(18,4))
      * CASE WHEN unidade = 'TB-dia' THEN 1024 ELSE 1 END       AS quantidade_base,
    unidade = 'TB-dia'                    AS flag_unidade_convertida,
    CAST(preco_unitario AS DECIMAL(12,6)) AS preco_unitario,
    lote_id,
    CAST(carregado_em AS TIMESTAMP)       AS carregado_em
FROM raw_consumo_diario;

-- Faturas: recalculamos o líquido (bruto − créditos) e guardamos o
-- valor original. Anomalia: 11 faturas de ago/2026 SOMARAM o crédito.
CREATE OR REPLACE VIEW stg_faturas AS
SELECT
    fatura_id,
    conta_id,
    competencia,
    CAST(valor_bruto    AS DECIMAL(14,2))                  AS valor_bruto,
    CAST(valor_creditos AS DECIMAL(14,2))                  AS valor_creditos,
    CAST(valor_liquido  AS DECIMAL(14,2))                  AS valor_liquido_origem,
    CAST(valor_bruto AS DECIMAL(14,2))
      - CAST(valor_creditos AS DECIMAL(14,2))              AS valor_liquido,
    abs(CAST(valor_bruto AS DECIMAL(14,2)) - CAST(valor_creditos AS DECIMAL(14,2))
        - CAST(valor_liquido AS DECIMAL(14,2))) > 0.01     AS flag_liquido_divergente,
    status,
    status <> 'CANCELADA'                                  AS is_valida,
    CAST(data_emissao AS DATE)                             AS data_emissao,
    NULLIF(CAST(fatura_substituta_id AS VARCHAR), '')                       AS fatura_substituta_id
FROM raw_faturas;

-- Créditos: extraímos o ticket citado na descrição (só os de SLA citam).
CREATE OR REPLACE VIEW stg_creditos AS
SELECT
    credito_id,
    conta_id,
    competencia,
    tipo,
    CAST(valor AS DECIMAL(14,2))                         AS valor,
    descricao,
    NULLIF(regexp_extract(descricao, 'TK-\d+'), '')      AS ticket_ref
FROM raw_creditos;

-- Tickets: aberto_em vem em UTC ("...Z"); resolvido_em vem SEM fuso.
-- Premissa: resolvido_em está em horário de Brasília (UTC−3, sem
-- horário de verão desde 2019). Lendo os dois como iguais, 47 tickets
-- "resolvem antes de abrir". Padronizamos tudo em UTC.
CREATE OR REPLACE VIEW stg_tickets AS
SELECT
    ticket_id,
    conta_id,
    -- timezone('UTC', ...) devolve o horário UTC sem fuso, funcione o
    -- CSV ter sido carregado como texto ou como TIMESTAMPTZ.
    timezone('UTC', CAST(aberto_em AS TIMESTAMPTZ))                  AS aberto_em_utc,
    CAST(resolvido_em AS TIMESTAMP) + INTERVAL 3 HOUR                AS resolvido_em_utc,
    severidade,
    categoria
FROM raw_tickets;
