# Motor de indicadores — convenções propostas para MVP

## Entrada e saída

Série cronológica de candles fechados de uma única origem, símbolo e intervalo. C = close, H = high, L = low, V = volume base, Q = volume quote. Cada função retorna um valor (ou conjunto de valores) por candle, alinhado à entrada. Resultado indisponível = null/estado explícito, nunca zero artificial. Cálculo causal, somente dados até t. Usar double; rejeitar NaN/Infinity; períodos positivos inteiros e suficientes; aplicar warm-up por segmento contíguo após gap. Para dias UTC em cripto 24/7, candle 1D alinhado a 00:00 UTC.

Parâmetros abaixo são decisões técnicas propostas, adotadas para reprodução e testes e passíveis de validação com o usuário.

## 1. Médias móveis — direção

SMA(n)[t] = soma dos últimos n closes / n. Primeiro valor após n candles.
EMA(n): alpha = 2/(n+1), seed = SMA(n) no t=n-1; EMA_t = alpha*C_t + (1-alpha)*EMA_{t-1}.
Default: EMA5, EMA10, EMA20, SMA50, SMA200. Na análise exibir EMA20 e SMA50 por padrão; opcional visualizar as demais.
Lê posição relativa, inclinação e suporte/resistência dinâmicos. Não prevê candle futuro.

## 2. RSI — momentum

RSI(14) com suavização de Wilder. Para t>=1: gain=max(C_t-C_{t-1},0), loss=max(C_{t-1}-C_t,0).
Seed após n variações: médias simples de gains e losses; recursão RMA_t=(RMA_{t-1}*(n-1)+x_t)/n.
RS = avgGain/avgLoss; RSI=100-100/(1+RS).
Se loss=0 e gain>0 -> 100; gain=0 e loss>0 -> 0; ambos=0 -> 50 (convenção explícita). Primeiro valor após n+1 candles.
Referências >70 sobrecompra tradicional, <30 sobrevenda, >50 viés de momentum positivo, <50 negativo; >70 não é venda, <30 não é compra.

## 3. MACD — momentum + tendência

EMA12 - EMA26 = linha MACD; EMA9 da sequência de MACD válidos = sinal; histograma = MACD - sinal.
Mesma semente SMA definida na seção 1. MACD válido após 26 candles; sinal/hist após 34. Comparar sinal/linha zero/expansão do histograma. Indicador reativo.

## 4. Bandas de Bollinger — volatilidade + extensão

SMA20 central. Desvio-padrão populacional na janela (sqrt(soma((C_i-SMA)^2)/n)).
Bandas = SMA ± 2*desvio. Primeiro valor após 20 candles.
Largura relativa = (superior-inferior)/SMA, desde que denominador >0.
% B = (close-inferior)/(superior-inferior); se largura zero, indisponível.
Expansão/contração caracterizam volatilidade relativa; toque não implica reversão.

## 5. ATR — volatilidade

True Range t>=1 = max(H-L, abs(H-prevClose), abs(L-prevClose)). TR do primeiro candle = H-L.
ATR(14) = RMA Wilder de TR (seed SMA dos primeiros 14 TR). Primeiro valor após 14 candles.
ATR% = 100*ATR/close.
Mede magnitude e não direção. Normalizar ao comparar ativos. Não usar ATR% fixo sem referência para definir alta/baixa volatilidade.

## 6. ADX — força da tendência

Wilder n=14. t>=1: up=H_t-H_prev; down=L_prev-L_t.
+DM = up se up>down e up>0, senão 0; -DM = down se down>up e down>0, senão 0 (empate=0).
TR t>=1 como ATR. Inicializar RMA de TR,+DM,-DM com n primeiras variações e seguir recorrência Wilder.
+DI=100*RMA(+DM)/RMA(TR); -DI=100*RMA(-DM)/RMA(TR). Se TR suavizado=0, ambos DI=0.
DX=100*abs(+DI - -DI)/(+DI + -DI); se soma=0, DX=0.
ADX = RMA(DX,n) iniciado com média dos primeiros n DX válidos (primeiro índice 2n-1, 28 candles para n=14). ADX <20 tendência fraca, 20–25 em formação, >25 mais forte. Não determina direção.

## 7. VWAP — referência de preço

Para cada sessão diária UTC (00:00–23:59:59.999), VWAP(t)=soma(Q)/soma(V) dos candles fechados da sessão até t quando Q real está disponível (média de preço por unidade base).
Se Q faltar em um candle já observado na sessão, usar a aproximação soma(((H+L+C)/3)*V)/soma(V) com todos os candles desde a abertura e rotular "VWAP aprox.". O primeiro Q ausente muda o método a partir daquele candle. Os resultados anteriores preservam o método disponível no momento do cálculo.
Em denominador zero = indisponível. Não misturar aproximação exata/parcial silenciosamente. Se sessão incompleta (início ausente ou gap intrassessão), VWAP = indisponível até sessão íntegra; sem preencher dados faltantes.
MVP: usar VWAP diário UTC nos intervalos intraday. Para 1D, VWAP intraday não fornece comparação útil; mostrar N/A e explicar. Acima/abaixo do benchmark não é sinal de entrada.

## 8. Keltner Channels — tendência + volatilidade

EMA20 central (seed como seção 1) ± 2*ATR14 Wilder da seção 5. Primeiro valor quando ambas séries válidas. Canal superior/inferior, posição e largura. Diferença para Bollinger: dispersão por ATR em vez de desvio-padrão. Rompimento isolado não prova estratégia lucrativa.

## Diagnóstico descritivo (regras iniciais, não testadas como sinal preditivo)

Evitar score de compra/venda ou votos somando indicadores correlacionados. Quatro eixos separados:
- Tendência: Alta se EMA20>SMA50 e close>EMA20, Baixa se EMA20<SMA50 e close<EMA20, caso contrário Lateral. ADX mostra força em separado, não vota direção. Se dados insuficientes, Indeterminada.
- Momentum: RSI>50 Positivo; RSI<50 Negativo; RSI=50 Neutro. Acrescentar tag >70 ou <30 quando pertinente. MACD pode contextualizar sem voto extra.
- Volatilidade: ATR% atual contra distribuição ATR% dos 100 candles válidos *anteriores*, excluindo o atual. Percentil empírico = 100 * count(v<=atual)/100. <=25 Baixa; >=75 Elevada; demais Moderada. Se histórico menor, Indeterminada. Explicar janela e comparação; se todos iguais, usar Moderada por convenção. Exibir ATR% junto; bandas contextualizam.
- Referência: comparação do último close ao VWAP disponível (acima, abaixo, igual por tolerância numérica e N/A). Para 1D, N/A em vez de emular VWAP.

Variação 24h: 100*(close_t/close_{t-24h}-1), quando candle de referência alinhado existe no mesmo dataset. Mostrar N/A se ausência ou preço inválido. Não confundir com variação do último candle.

## Testes mínimos

1. Série constante (RSI=50, ATR=0 se H=L=C, ADX=0, MACD=0 após warm-up, bandas colapsadas).
2. Série crescente/decrescente (RSI extremos após warm-up, directionality consistente; ADX não depende do sinal).
3. SMA3 para closes [1,2,3,4,5] = [null,null,2,3,4]; EMA3 usa seed 2 e produz [null,null,2,3,4].
4. VWAP com V=[2,3], Q=[20,36] = [10,11.2]; reinício diário; volume zero; início de sessão ausente; fallback típico.
5. TR incluindo gap de preço entre candles; gap temporal reinicia warm-up.
6. Prefix invariance: indicadores do prefixo são iguais aos do prefixo correspondente da série completa.
7. Comparações multi-timeframe e fonte isolada; resultados null corretos em séries curtas e dados incompletos.
8. Comparação golden contra cálculo Python independente com tolerância absoluta/relativa documentada (ex. 1e-8 em condições normais), validar seeds e índices em cada indicador; evitar testes de implementação contra ela própria.
