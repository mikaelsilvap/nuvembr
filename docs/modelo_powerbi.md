# Modelo do Power BI — relacionamentos e medidas

O Power BI recebe os fatos de detalhe (já corrigidos no SQL) e as dimensões, e as
dimensões filtram todos os visuais. Os marts ficam só para NRR e churn, que dependem de
comparar períodos. As regras de negócio continuam no SQL; o DAX só soma e divide.

## 1. Tabelas importadas
Todas lidas de `export/*.parquet` por uma função Power Query
`fnParquet = (nome as text) => Parquet.Document(File.Contents(PastaExport & "\" & nome & ".parquet"))`,
com o parâmetro `PastaExport` apontando para a pasta `export`.

| Parquet | Nome no Power BI |
|---|---|
| dim_competencia | dCompetencia |
| dim_data | dData |
| dim_segmento | dSegmento |
| dim_produto | dProduto |
| dim_cliente | dCliente |
| dim_conta | dConta |
| fct_consumo_diario | fConsumo |
| fct_fatura | fFatura |
| fct_credito | fCredito |
| fct_ticket | fTicket |
| fct_reconciliacao | fReconciliacao |
| mart_nrr_trimestral | mReceitaTrim |
| mart_churn | mContas |

## 2. Relacionamentos (todos 1:*, filtro em direção única)

| # | De (lado 1) | Para (lado *) |
|---|---|---|
| 1 | dCompetencia[competencia] | dData[competencia] |
| 2 | dCompetencia[competencia] | fFatura[competencia] |
| 3 | dCompetencia[competencia] | fCredito[competencia] |
| 4 | dCompetencia[competencia] | fReconciliacao[competencia] |
| 5 | dCompetencia[competencia] | mReceitaTrim[competencia] |
| 6 | dCompetencia[competencia] | mContas[ultima_comp] |
| 7 | dData[data] | fConsumo[data] |
| 8 | dData[data] | fTicket[data_abertura] |
| 9 | dCliente[sk_cliente] | fConsumo, fFatura, fCredito, fTicket, fReconciliacao [sk_cliente] |
| 10 | dConta[conta_id] | fConsumo, fFatura, fCredito, fTicket, fReconciliacao, mContas [conta_id] |
| 11 | dProduto[produto] | fConsumo[produto] |
| 12 | dSegmento[segmento] | dCliente[segmento] |
| 13 | dSegmento[segmento] | mReceitaTrim[segmento] |
| 14 | dSegmento[segmento] | mContas[segmento] |

Por que não há muitos-para-muitos: dCliente é ligado por sk_cliente (uma
linha por VERSÃO do cliente, chave única), não por cliente_id. O segmento
filtra via dSegmento → dCliente → fatos, então cada consumo cai no
segmento que o cliente tinha NAQUELE dia (SCD2 funcionando no painel).

Use SEMPRE colunas de dimensão em eixos, legendas e segmentações:
dCompetencia[competencia], dSegmento[segmento], dProduto[categoria],
dConta[coorte_conta]. Ordene dCompetencia[competencia] em ordem crescente.

## 3. Medidas

    Receita = SUM ( fConsumo[receita_medida] )
    Dias = COUNTROWS ( dData )
    Receita/dia = DIVIDE ( [Receita], [Dias] )
    Receita/dia base 2025 = CALCULATE ( [Receita/dia], dConta[coorte_conta] = "Base 2025" )
    Receita/dia novas 2026 = CALCULATE ( [Receita/dia], dConta[coorte_conta] = "Nova 2026" )

    Receita/dia mês final =
        VAR ult = MAX ( dCompetencia[competencia] )
        RETURN CALCULATE ( [Receita/dia], dCompetencia[competencia] = ult )
    Receita/dia 1º mês =
        VAR pri = CALCULATE ( MIN ( dCompetencia[competencia] ), REMOVEFILTERS ( dCompetencia ) )
        RETURN CALCULATE ( [Receita/dia], REMOVEFILTERS ( dCompetencia ), dCompetencia[competencia] = pri )
    Múltiplo vs 1º mês = DIVIDE ( [Receita/dia mês final], [Receita/dia 1º mês] )

    Faturado bruto = CALCULATE ( SUM ( fFatura[valor_bruto] ), fFatura[is_valida] = TRUE () )
    Faturado líquido = CALCULATE ( SUM ( fFatura[valor_liquido] ), fFatura[is_valida] = TRUE () )
    Créditos promo % = DIVIDE ( CALCULATE ( SUM ( fCredito[valor] ), fCredito[tipo] = "PROMOCIONAL" ), [Faturado bruto] )
    Créditos SLA % = DIVIDE ( CALCULATE ( SUM ( fCredito[valor] ), fCredito[tipo] = "SLA" ), [Faturado bruto] )
    Créditos comercial % = DIVIDE ( CALCULATE ( SUM ( fCredito[valor] ), fCredito[tipo] = "COMERCIAL" ), [Faturado bruto] )

    Receita não faturada =
        CALCULATE ( SUM ( fReconciliacao[gap_medido_faturado] ), fReconciliacao[gap_medido_faturado] > 1 )

    NRR = AVERAGE ( mReceitaTrim[nrr] )      -- 1 linha por mês × segmento: é o valor exato
    NRR faixa =
        VAR ult = MAX ( mReceitaTrim[competencia] )
        VAR mn = CALCULATE ( MIN ( mReceitaTrim[nrr] ), mReceitaTrim[competencia] = ult )
        VAR mx = CALCULATE ( MAX ( mReceitaTrim[nrr] ), mReceitaTrim[competencia] = ult )
        RETURN IF ( mn = mx, FORMAT ( mn, "0%" ), FORMAT ( mn, "0%" ) & "–" & FORMAT ( mx, "0%" ) )
    Contas churn = COUNTROWS ( mContas )
    Receita churn/mês = SUM ( mContas[receita_mensal_antes_saida] )

    Tickets = COUNTROWS ( fTicket )
    Horas médias de resolução = AVERAGE ( fTicket[horas_resolucao] )

## 4. Valores para conferir (calculados com os mesmos Parquets)

| Medida, filtro | Esperado |
|---|---|
| Receita, sem filtro | 16.724.847 |
| Receita/dia, 2026-10 | 82.101 |
| Receita/dia base 2025, 2026-10 | 69.383 |
| Receita/dia 2026-10 por segmento | Enterprise 51.000 · Mid 23.884 · SMB 7.218 |
| Receita/dia 2026-10 por categoria | Computação 47.055 · Armazenamento 20.974 · Rede 14.072 |
| Múltiplo vs 1º mês, 2026-10 | 2,0 |
| Faturado bruto / líquido, sem filtro | 16.622.076 / 16.516.893 |
| Créditos 2026-08 | Promocional 0,68% · Comercial 0,46% (total ~1,1%) |
| Receita não faturada, sem filtro | 102.771 |
| NRR 2026-10 | Enterprise 150% · Mid 148% · SMB 145% |
| Contas churn / receita churn | 9 / 201.904 |
| Tickets / horas médias | 371 / 20,6 h |

## 5. O que passa a funcionar
- Segmentação de mês, segmento, categoria e coorte filtra TODOS os visuais.
- Clicar num mês, segmento ou produto em qualquer gráfico filtra os outros.
- Exceção honesta: NRR e churn vêm de marts e respondem a mês e segmento,
  mas não a produto (NRR é da conta inteira, não de um produto).
