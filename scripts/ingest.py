"""Etapa 1: carrega os 7 CSVs de dados/ em tabelas raw_* no DuckDB.
Tudo entra como TEXTO (all_varchar): a origem fica intacta e a tipagem
acontece depois, em SQL (sql/10_staging.sql), onde é explícita e auditável.
Uso (na raiz do projeto): python scripts/ingest.py"""
import sys
sys.stdout.reconfigure(encoding="utf-8")  # Windows: evita erro ao imprimir acentos e símbolos
import pathlib, duckdb

TABELAS = ["billing_contas", "consumo_diario", "creditos", "crm_clientes",
           "crm_segmento_historico", "faturas", "tickets"]
pathlib.Path("data").mkdir(exist_ok=True)
con = duckdb.connect("data/nuvembr.duckdb")
for t in TABELAS:
    arq = pathlib.Path("dados") / f"{t}.csv"
    if not arq.exists():
        raise SystemExit(f"Arquivo não encontrado: {arq}")
    con.execute(f"CREATE OR REPLACE TABLE raw_{t} AS "
                f"SELECT * FROM read_csv('{arq.as_posix()}', all_varchar = true, header = true)")
    n = con.sql(f"SELECT COUNT(*) FROM raw_{t}").fetchall()[0][0]
    print(f"OK  raw_{t:<24} {n:>7} linhas")
