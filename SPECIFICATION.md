# Especificação funcional — MVP v0.1

## Objetivo e limites

O usuário deve conseguir importar OHLCV autorizado, consultar candles e 8 famílias de indicadores, entender o contexto técnico de um criptoativo, e utilizar o app sem internet. A análise é descritiva, não recomenda compra/venda. O MVP não contém execução de ordens, login, IA, previsão, alertas automáticos, streaming, dados em tempo real, backtesting, Market Replay, scanner avançado, estratégias customizadas, pagamento nem integração com exchange.

**Universo inicial:** spot BTCUSDT, ETHUSDT e SOLUSDT. Outros símbolos podem ser aceitos por importação, sem catálogo remoto. **Intervalos:** 15m, 1h, 4h, 1D. Não inventar cobertura que não exista. Um intervalo sem dados deve ficar desabilitado ou apresentar estado vazio útil. O usuário pode importar diversos arquivos em momentos diferentes; só utilizar os efetivamente disponíveis.

## Navegação

```text
Início ── favoritos / panorama ──► Análise do ativo
Mercado ── lista / busca ─────────► Análise do ativo
Indicadores ── item ──────────────► Detalhe didático (modal/página simples)
Dados ── importar / revisar ──────► Seletor de arquivo e resumo da importação
```

Quatro abas principais persistentes. Tela de análise acessível via Início/Mercado, navegação de retorno consistente, preservação do timeframe e favoritações. A tela didática é uma rota simples reutilizável, não mais uma aba.

## F01 — Início (design/01-home.png)

- Topo: identificação do app; indicar se os dados são simulados ou importados e a data/hora do último candle fechado (UTC, com formato legível).
- Pequeno resumo de BTC e ETH quando disponíveis; preço último fechamento e variação de 24h somente se houver candle de referência. Não chamar de preço em tempo real.
- Panorama técnico do ativo favorito selecionado: direção, momentum, volatilidade e referência; clique abre análise.
- Mini gráfico coerente com candles reais do dataset local selecionado.
- Favoritos persistidos; ativar ativo através da linha.
- Estado inicial: botão para importar CSV ou carregar demonstração sintética, sem depender de internet.

Aceite: mudança do dataset/ref. temporal propaga para todos os widgets; nenhuma cotação hardcoded; sem base nenhum valor inventado. O usuário pode selecionar outro favorito para panorama ou acessar mercado.

## F02 — Mercado (design/02-market.png)

- Lista de ativos carregados, busca case-insensitive por símbolo, filtro Todos/Favoritos e seletor 15m/1h/4h/1D.
- Cada linha: par negociado, último close, variação 24h, sparkline, classificação descritiva da tendência.
- Contagem de classes (Alta, Lateral, Baixa; mostrar indeterminados separadamente quando existirem).
- Se abrir ativo sem histórico para intervalo, mostrar instrução para escolher intervalo disponível.
- Filtros aplicados à lista e contagens de modo consistente; indicar a referência temporal local de cada série.

Aceite: consulta funciona em modo avião, filtros refletem dados, troca de timeframe não inventa valores, tocar linha abre análise, e favorito fica salvo após reinício.

## F03 — Análise do ativo (design/03-asset-analysis.png)

- Identificação, favorito, preço de referência, timestamp, indicação do dado. Se apenas histórico antigo, mostrar isto explicitamente.
- Seletor de timeframe; candle chart com OHLC, volume, escala de tempo/preço, zoom e pan, inspeção do candle tocado (OHLCV e valores disponíveis).
- Overlay configurável: SMA/EMA, Bollinger, VWAP ou Keltner. Em uma primeira iteração, alternar grupo ativo; não sobrepor todos por padrão. EMA20/50 no mockup deve ser padronizado conforme INDICATORS.md: EMA20 e SMA50 como default.
- Painéis abaixo: RSI, MACD, ATR, ADX; permitir alternar/expandir um painel para evitar poluição. Acesso às 8 famílias do motor.
- Quatro categorias do diagnóstico, calculadas com regras documentadas. Mostrar os valores que justificam a classificação e quando não é possível calcular.
- Acesso a descrição didática do indicador e parâmetros utilizados. Defaults fixos no MVP para reduzir complexidade; edição livre é opcional posterior.

Aceite: todos os indicadores provêm da mesma série e mesmo cutoff; o gráfico nunca usa informação futura; troca de intervalo atualiza tudo; tela responde a gaps e warm-up com indisponibilidade explícita.

## F04 — Indicadores (design/04-indicators.png)

Catálogo offline organizado por finalidade:
- Tendência: médias móveis e ADX.
- Momentum: RSI e MACD (MACD também informa tendência).
- Volatilidade: ATR, Bollinger e Keltner.
- Referência de preço: VWAP (médias também são referência).

Busca por nome/acrônimo. Cada item abre um detalhe reutilizável com nome, finalidade, fórmula resumida, parâmetros do MVP, leitura, limitações e gráfico sintético ou exemplo do ativo. Rotular exemplos sintéticos. Alertas: sobrecompra não significa venda, ADX/ATR não dão direção, tocar uma banda não significa reversão, MACD é reativo, VWAP é contexto.

Aceite: as 8 famílias aparecem e os valores/limites coincidem com INDICATORS.md. Não usar o JavaScript do guia HTML como implementação financeira.

## F05 — Dados (design/05-local-data.png)

- Resumo de armazenamento local, contagem de ativos/candles; não exibir limite fictício de 100 MB do mockup.
- Importar CSV via seletor nativo. Aceitar arquivo descompactado de klines Spot ou CSV canônico; solicitar símbolo e timeframe se não forem identificados de forma confiável.
- Prévia: origem, período, linhas, primeiras/últimas datas, erros. Confirmação do usuário antes de efetivar importação.
- Validação de schema, preço/volume, timestamps, duplicatas, gaps; apresentar resumo de aceitas/duplicadas/rejeitadas.
- Mostrar séries carregadas, contagem, cobertura e última importação. Excluir uma série com confirmação, sem remover outras.
- Diferenciar dados sintéticos e importados: não misturar na mesma série. Oferecer carregar/remover exemplo sintético.
- Atribuição e proveniência em informações de cada série; política de não redistribuir dados de terceiros sem autorização.

Aceite: importação válida persiste, repetição é idempotente; erro não corrompe histórico; operação em modo avião; excluir dados exige confirmação.

## Requisitos transversais

- Todos os dados históricos explicitamente datados; 24h significa intervalo de 24 horas e não variação de candle selecionado.
- UX: tema escuro consistente, contraste, tamanho de texto escalável, estados carregando/vazio/erro e navegação Android voltar. Sem UI de negociação.
- Datas UTC no cálculo, exibição PT-BR com timezone explicitado.
- Exceções de dados não viram zero, verde ou sinal falso.
- Sem acesso à câmera, contatos ou localização; somente arquivos escolhidos e armazenamento interno.
- Sem chamadas de rede em execução normal; dependências de compilação podem precisar de rede.
- Não distribuir bases reais ou derivados específicos no APK. Todos os números usados para demonstração são sintéticos.
- Os mockups não são dados nem especificação de cálculo. Divergências entre mockups (preços, símbolos, labels, datas) serão resolvidas pela base única e pelos requisitos aqui.
