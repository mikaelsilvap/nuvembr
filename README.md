# Case NuvemBR — Analista de Dados Sênior

Pipeline em Python + DuckDB que carrega os CSVs, corrige e reconcilia os dados,
monta um modelo estrela e exporta Parquets para o Power BI.

## Como rodar (Windows, PowerShell)
    python -m venv .venv
    .\.venv\Scripts\Activate.ps1
    pip install -r requirements.txt
    $env:PYTHONUTF8 = "1"
    python scripts\run_all.py

## Como rodar (Linux/macOS)
    python3 -m venv .venv && source .venv/bin/activate
    pip install -r requirements.txt
    python scripts/run_all.py

O `run_all.py` executa, em ordem: `ingest.py` → `run_etapa2.py` (SQL 10–40)
→ `run_etapa3.py` (SQL 50–90). Para antes de o Power BI ler dados errados se
alguma verificação invariante falhar. Resultado: 16 Parquets em `export/`.

## Estrutura
    dados/     CSVs originais (nunca alterados)
    sql/       00 DDL de referência · 10 staging · 20 intermediate · 30 reconciliação
               40 checkpoints C1–C11 · 50 dimensões · 60 fatos · 70 marts
               80 checkpoints C12–C18 · 90 exportação
    scripts/   ingest.py, run_etapa2.py, run_etapa3.py, run_all.py
    docs/      entregáveis (lista abaixo)
    export/    Parquets lidos pelo Power BI (gerados pelo pipeline)
    reports/   saída completa dos checkpoints C1–C18
    .github/   automação diária (GitHub Actions)

## Entregáveis
| Entregável | Arquivo |
|---|---|
| Relatório executivo (3 páginas) | `docs/relatorio_executivo.pdf` |
| Relatório de anomalias | `docs/relatorio_anomalias.xlsx` |
| Painel executivo (2 páginas) | `docs/painel_nuvembr.pbix` · `docs/painel_nuvembr.pdf` |
| Modelo e medidas do Power BI | `docs/modelo_powerbi.md` |
| Dicionário de dados e linhagem | `docs/dicionario_dados.md` |
| Scripts SQL comentados | `sql/` (10 a 90) |
| Evidência dos checkpoints | `reports/pipeline_completo.txt` |
| Automação | `docs/automacao.md` · `.github/workflows/pipeline_diario.yml` |
| Log de uso de IA | `docs/log_uso_ia.md` |

Para abrir o painel com atualização: no Power BI, Transformar dados → Gerenciar
parâmetros → `PastaExport` = caminho da pasta `export` deste repositório → Atualizar.

## Premissas principais
- OBJECT_STORAGE em TB-dia (desde 01/07/2026) convertido × 1024 para GB-dia:
  é o único fator que reconcilia com o faturamento (checkpoint C7).
- Lote reprocessado: vale a carga mais recente por data × conta × produto × região.
- Líquido = bruto − créditos (o valor do sistema fica em `valor_liquido_origem`).
- `resolvido_em` dos tickets em horário de Brasília (UTC−3).
- Segmento em SCD2: consumo e tickets usam o segmento da data do evento;
  faturas, créditos e reconciliação, o do último dia da competência.
- Meses são comparados pela receita média diária; NRR é trimestral (10 meses de dados).
- Churn é inferido pelo consumo (último dia de uso antes do fim da série).

## Engine
DuckDB 1.x (SQL compatível com Postgres na maior parte). Em produção, o mesmo
SQL iria para o warehouse da empresa, orquestrado diariamente.
