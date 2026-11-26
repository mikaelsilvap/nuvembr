"""Executa a etapa 2 em ordem e imprime os checkpoints.
Uso (na raiz do projeto, com o .venv ativo): python scripts/run_etapa2.py"""
import sys
sys.stdout.reconfigure(encoding="utf-8")  # Windows: evita erro ao imprimir acentos e símbolos
import pathlib, re, duckdb

DB = "data/nuvembr.duckdb"
SQL = pathlib.Path("sql")
con = duckdb.connect(DB)

# 1) Constrói as camadas, em ordem
for f in ["10_staging.sql", "20_intermediate.sql", "30_reconciliacao.sql"]:
    con.execute((SQL / f).read_text(encoding="utf-8"))
    print(f"OK  {f}")

# 2) Checkpoints: cada bloco começa com "-- C<n>." e tem 1 query
texto = (SQL / "40_checks.sql").read_text(encoding="utf-8")
for bloco in re.split(r"\n(?=-- C\d+\.)", texto)[1:]:
    comentarios = [l for l in bloco.splitlines() if l.startswith("--")]
    print("\n" + "\n".join(comentarios))
    print(con.sql(bloco.strip().rstrip(";")))
