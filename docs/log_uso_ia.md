# Log de uso de IA — Case NuvemBR

Conduzi o case desde a definição das prioridades até a montagem do painel no Power BI. Usei a IA no perfilamento inicial dos dados e na elaboração das primeiras versões do SQL, do modelo e da documentação. Coube a mim decidir a direção do trabalho, aprovar ou mudar as propostas da IA e validar os resultados. Executei o pipeline no Ubuntu, repeti a execução do zero no Windows e conferi os resultados dos 18 checkpoints.

## Como dividi o trabalho

| Etapa | Contribuição da IA | Minha atuação |
|---|---|---|
| Planejamento | Levantou hipóteses de erro a partir do enunciado. | Defini as prioridades e o prazo de cada etapa. |
| Perfilamento | Escreveu consultas e quantificou o impacto inicial das anomalias. | Reproduzi as análises no meu ambiente e revisei o tratamento proposto para cada ocorrência. |
| SQL e validação | Rascunhou os scripts de staging a marts e os 18 checkpoints. | Executei os scripts nos dois sistemas e conferi cada resultado com o esperado. |
| Power BI | Propôs o modelo, os relacionamentos e as medidas DAX. | Montei o painel, configurei os relacionamentos e revisei o comportamento dos filtros e das medidas. |
| Documentação | Preparou rascunhos do relatório, do dicionário de dados e deste log. | Revisei os achados, conferi os valores citados e revisei os textos finais. |

## Decisões que tomei durante o case

1. **Mudei o modelo para permitir filtros entre os visuais.** A primeira proposta usava apenas tabelas agregadas e isoladas. Ao avaliar como a diretoria exploraria os indicadores, identifiquei que os filtros precisavam funcionar entre os visuais. Pedi o redesenho para um modelo estrela e configurei os relacionamentos no Power BI.

2. **Centralizei as regras de negócio no SQL.** Avaliei fazer os tratamentos no Power Query. Como o problema relatado pela diretoria era que cada área chegava a um número diferente, decidi manter as regras comuns no SQL. Assim, o painel e as consultas de conferência partem da mesma definição.

3. **Revisei a atualização do pipeline.** Ao perguntar como o painel incorporaria uma nova carga, identifiquei a necessidade de eliminar datas fixas nos scripts. Pedi que os limites do período fossem obtidos dos próprios dados. A execução ficou concentrada no `run_all.py`, com as verificações incluídas no fluxo.

4. **Questionei a medida de NRR.** Comparei a expressão DAX proposta com o cálculo de referência em SQL. A medida dividia totais mensais de receita e produzia um resultado diferente do cálculo diário usado no case. A partir dessa conferência, pedi a correção da medida.

5. **Validei e assumi o tratamento das ocorrências financeiras.** Revisei as propostas e concordei em tratar o Kubernetes não faturado como receita perdida, preservar o valor faturado e manter os créditos de SLA na base com uma sinalização que permite identificá-los. São decisões que sei justificar perante a diretoria.

## O que foi identificado na validação

| Conferência | O que foi encontrado e como foi tratado |
|---|---|
| Conversão de TB para GB | A análise inicial usava fator 1000. No checkpoint C7, a reconciliação com o faturamento só fechava com fator 1024. Revisei a evidência e mantive esse fator no case. |
| Receita líquida | O rascunho apresentava R$ 16,54 milhões como líquido corrigido; a própria IA identificou, ao rodar os testes, que esse era o líquido do sistema. Conferi o valor correto, **R$ 16,52 milhões**, no checkpoint C4 e no Power BI. |
| Relacionamentos no Power BI | Ao montar o modelo, corrigi um vínculo que usava `cliente_id`, repetido na base, para usar `conta_id`. Também corrigi um relacionamento que gerava a categoria “(Em branco)” e outro, 1:1 bidirecional, que criava ambiguidade nos filtros. |
| Execução do pipeline | Durante os testes, a IA encontrou uma falha de SQL quando a carga interpretava o CNPJ como número e um risco de erro na impressão de acentos no Windows, e corrigiu com `CAST` explícito e saída em UTF-8. Validei rodando o pipeline do zero no Windows. |
