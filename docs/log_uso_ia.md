# Log de uso de IA — Case NuvemBR

**Ferramenta:** Claude (Anthropic), usado como par de trabalho durante o case.
**Princípio:** a IA propôs; eu validei cada número com uma consulta própria ou um checkpoint
com resultado esperado escrito antes. Nada foi aceito sem evidência.

## Onde usei

| Etapa | Uso da IA | Como validei |
|---|---|---|
| Leitura do enunciado | Transformar as frases sobre a origem dos dados em hipóteses de erro | Cada hipótese virou uma consulta de perfilamento |
| Perfilamento | Sugestão de consultas para achar anomalias | Reexecutei as consultas no meu ambiente; 18 checkpoints com valor esperado |
| SQL (staging → marts) | Rascunho dos scripts e comentários | Li linha a linha; comparei totais entre camadas (C4, C13, C14) |
| Modelo e Power BI | Desenho do modelo estrela, relacionamentos e medidas DAX | Tabela de valores esperados conferida no Power BI |
| Documentação | Rascunho do relatório, dicionário e deste log | Revisei os textos e conferi cada número com os checkpoints |

## O que corrigi ou descartei

1. **Fator de conversão TB → GB.** A primeira análise usou 1000. Ao reconciliar com o
   faturamento, só 1024 zerava a diferença (com 1000, ~50 contas por mês ficavam com gap).
   Adotei 1024 e deixei o teste (C7) como evidência.
2. **Total do líquido.** Um rascunho do plano trazia R$ 16,54 mi como "líquido corrigido";
   era o valor do sistema. O recalculado (bruto − créditos) é R$ 16,52 mi. Corrigi.
3. **SQL frágil à tipagem.** O primeiro script quebrava quando a ingestão tipava o CNPJ como
   número. Passei todos os textos por `CAST(... AS VARCHAR)` antes de limpar.
4. **Medida de NRR no Power BI.** A primeira versão dividia receitas mensais totais e
   divergia do NRR do SQL (que usa receita diária). Identifiquei a diferença comparando os
   dois e troquei por uma medida que lê o valor já calculado.
5. **Datas fixas.** O SQL inicial tinha "outubro/2026" escrito em regras de churn e
   calendário. Troquei por limites tirados dos próprios dados, para a atualização funcionar
   com meses novos (resultados idênticos, conferidos linha a linha).
6. **Painel sem interação.** A primeira versão do Power BI lia só tabelas agregadas, sem
   relacionamentos. Questionei a abordagem e redesenhamos para um modelo estrela com os
   fatos, mantendo as regras de negócio no SQL.
7. **Relacionamento ambíguo.** O Power BI sugeriu 1:1 bidirecional entre contas e churn,
   gerando ambiguidade; ajustei para 1:* com filtro em direção única.

## O que ficou comigo

As decisões de negócio (o que é receita perdida, por que não alterar o faturado do
Kubernetes, como tratar créditos SLA sem evidência, o que reportar à diretoria) e a revisão
final de todos os números e textos.
