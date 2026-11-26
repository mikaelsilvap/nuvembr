"""Pipeline completo NuvemBR: ingestão → etapa 2 → etapa 3 → exportação.
Para (código de saída 1) se alguma verificação INVARIANTE falhar, antes de
o Power BI ler dados errados. Os checkpoints com valores fixos (C1, C4, C5…)
continuam impressos pelos runners para conferência humana.

Uso (na raiz do projeto, com o .venv ativo):
    python scripts/run_all.py
"""
import sys
sys.stdout.reconfigure(encoding="utf-8")  # Windows: evita erro ao imprimir acentos e símbolos
import subprocess, sys, duckdb

PASSOS = ["scripts/ingest.py", "scripts/run_etapa2.py", "scripts/run_etapa3.py"]

for passo in PASSOS:
    print(f"\n=== {passo}", flush=True)
    r = subprocess.run([sys.executable, passo])
    if r.returncode != 0:
        sys.exit(f"FALHOU em {passo}. Nada foi exportado depois deste passo.")

# Regras que valem para QUALQUER carga de dados (não dependem dos números).
VERIFICACOES = {
    "C2  sem duplicados no grão do consumo":
        "SELECT COUNT(*) FROM (SELECT data, conta_id, produto, regiao FROM int_consumo_dedup GROUP BY ALL HAVING COUNT(*) > 1)",
    "C3  toda conta tem cliente":
        "SELECT COUNT(*) FROM int_conta_cliente WHERE origem_vinculo = 'sem_vinculo'",
    "C11 nenhum ticket resolvido antes de abrir":
        "SELECT COUNT(*) FROM stg_tickets WHERE resolvido_em_utc < aberto_em_utc",
    "C12 todo fato encontrou a versão do cliente (SCD2)":
        """SELECT (SELECT COUNT(*) FROM fct_consumo_diario WHERE sk_cliente IS NULL)
                + (SELECT COUNT(*) FROM fct_fatura WHERE sk_cliente IS NULL)
                + (SELECT COUNT(*) FROM fct_credito WHERE sk_cliente IS NULL)
                + (SELECT COUNT(*) FROM fct_ticket WHERE sk_cliente IS NULL)""",
    "C13 o join com o SCD2 não duplicou consumo":
        "SELECT (SELECT COUNT(*) FROM fct_consumo_diario) - (SELECT COUNT(*) FROM int_consumo_dedup)",
    "C14 marts somam igual à reconciliação (diferença em R$)":
        """SELECT ROUND(ABS((SELECT SUM(receita_medida) FROM mart_kpis_mensal)
                          - (SELECT SUM(receita_medida) FROM mart_receita_segmento_produto)))""",
}

con = duckdb.connect("data/nuvembr.duckdb", read_only=True)
falhas = 0
print("\n=== Verificações invariantes (esperado: 0 em todas)")
for nome, sql in VERIFICACOES.items():
    valor = con.sql(sql).fetchall()[0][0]
    ok = valor == 0
    falhas += not ok
    print(f"{'OK   ' if ok else 'FALHA'} {nome}: {valor}")

if falhas:
    sys.exit(f"\n{falhas} verificação(ões) falharam. NÃO atualize o Power BI.")
print("\nTudo certo. Pode clicar em Atualizar no Power BI.")
