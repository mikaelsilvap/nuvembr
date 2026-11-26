-- =====================================================================
-- 20_intermediate.sql  |  Engine: DuckDB 1.5
-- Camada INTERMEDIATE: aplica as regras de negócio. Materializamos
-- como TABLE porque o consumo tem 91 mil linhas e é reutilizado.
-- =====================================================================

-- Consumo deduplicado.
-- Anomalia: o lote L20260514-02 recarregou 14/05 inteiro (298 linhas
-- idênticas ao lote -01). Regra: por data × conta × produto × região,
-- fica a carga mais recente (carregado_em desc; lote_id desc desempata).
CREATE OR REPLACE TABLE int_consumo_dedup AS
SELECT
    *,
    quantidade_base * preco_unitario AS receita_medida
FROM stg_consumo_diario
QUALIFY row_number() OVER (
    PARTITION BY data, conta_id, produto, regiao
    ORDER BY carregado_em DESC, lote_id DESC
) = 1;

-- Vínculo conta → cliente.
-- 6 contas sem cliente_id manual: recuperamos pelo CNPJ normalizado e
-- registramos de onde veio o vínculo (para o time comercial corrigir).
CREATE OR REPLACE TABLE int_conta_cliente AS
SELECT
    b.conta_id,
    COALESCE(b.cliente_id_manual, c.cliente_id)       AS cliente_id,
    CASE WHEN b.cliente_id_manual IS NOT NULL THEN 'manual'
         WHEN c.cliente_id IS NOT NULL        THEN 'cnpj'
         ELSE 'sem_vinculo' END                       AS origem_vinculo,
    b.cnpj_raiz,
    b.data_criacao
FROM stg_billing_contas b
LEFT JOIN stg_crm_clientes c ON c.cnpj_raiz = b.cnpj_raiz;

-- Faturas válidas: 1 por conta × competência (canceladas fora).
CREATE OR REPLACE TABLE int_faturas_validas AS
SELECT * FROM stg_faturas WHERE is_valida;

-- Créditos SLA com evidência: o ticket citado é de Indisponibilidade?
-- (Em 14 de 14 casos NÃO é: vira alerta para Suporte + Financeiro.)
CREATE OR REPLACE TABLE int_creditos AS
SELECT
    cr.*,
    t.categoria                                         AS ticket_categoria,
    cr.tipo = 'SLA' AND COALESCE(t.categoria, '') <> 'Indisponibilidade'
                                                        AS flag_sla_sem_evidencia
FROM stg_creditos cr
LEFT JOIN stg_tickets t ON t.ticket_id = cr.ticket_ref;
