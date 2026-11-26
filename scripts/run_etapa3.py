"""Executa a etapa 3 (dimensões, fatos, marts, checkpoints, exportação).
Pré-requisito: etapa 2 já rodada no mesmo banco.
Uso (na raiz do projeto, com o .venv ativo): python scripts/run_etapa3.py"""
import sys
sys.stdout.reconfigure(encoding="utf-8")  # Windows: evita erro ao imprimir acentos e símbolos
import pathlib, re, duckdb

DB = "data/nuvembr.duckdb"
SQL = pathlib.Path("sql")
pathlib.Path("export").mkdir(exist_ok=True)
con = duckdb.connect(DB)

for f in ["50_dimensoes.sql", "60_fatos.sql", "70_marts.sql"]:
    con.execute((SQL / f).read_text(encoding="utf-8"))
    print(f"OK  {f}")

texto = (SQL / "80_checks.sql").read_text(encoding="utf-8")
for bloco in re.split(r"\n(?=-- C\d+[a-z]?\.)", texto)[1:]:
    comentarios = [l for l in bloco.splitlines() if l.startswith("--")]
    print("\n" + "\n".join(comentarios))
    print(con.sql(bloco.strip().rstrip(";")).fetchdf().to_string(index=False))

con.execute((SQL / "90_export.sql").read_text(encoding="utf-8"))
print("\nOK  90_export.sql ->", sorted(p.name for p in pathlib.Path("export").glob("*.parquet")))
