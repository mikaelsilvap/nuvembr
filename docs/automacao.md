# Automação do pipeline

**Como roda hoje:** `python scripts/run_all.py` executa ingestão → etapa 2 → etapa 3 →
exportação, em um comando. Se alguma verificação invariante falhar (duplicado no grão,
conta sem cliente, fato sem versão de cliente, totais divergentes entre camadas), o script
para com erro **antes** de o Power BI ler dados errados.

**Agendamento:** `.github/workflows/pipeline_diario.yml` roda o mesmo comando todo dia às
06:00 (Brasília) no GitHub Actions e guarda os Parquets e o relatório de checkpoints como
artefatos. Uma falha gera alerta no próprio GitHub.

**Em produção (próximo passo):**
1. Fontes: extrações diárias de billing, CRM, medição e suporte em vez dos CSVs.
2. Orquestração: Airflow/Composer (ou o agendador da empresa), uma tarefa por camada.
3. Transformação: os mesmos SQL migrados para dbt, com os checkpoints virando testes
   (`unique`, `not_null`, `relationships` e testes de reconciliação).
4. Armazenamento: Parquets/tabelas no warehouse ou storage em nuvem.
5. Power BI Service: atualização agendada depois do pipeline; sem gateway, porque a fonte
   deixa de ser uma pasta local.
6. Alerta: se a reconciliação medido × faturado passar de uma tolerância, avisar Billing.
