# Arquitetura técnica

## Stack e princípios

Flutter stable + Dart, Android SDK/Gradle, SQLite local, Git, testes com flutter_test. Preferir implementação pura em Dart para os indicadores, sem dependência de Flutter ou banco. Validar contra referência independente em Python/Jupyter (pode usar arrays, NumPy/Pandas e cálculos explícitos; não incluir Python no APK). Biblioteca de chart a decidir após pequena prova de conceito: exigir licença adequada, suporte a candles/volume, overlays/painéis, zoom/pan, cursor e desempenho offline. Avaliar pacotes mantidos ou CustomPainter simples; não escolher SDK proprietário sem consentimento. Estado inicialmente simples (ChangeNotifier/ValueNotifier ou solução equivalente), sem dependências desnecessárias.

## Estrutura sugerida após M0

```
lib/
  main.dart
  app/                 # tema, navegação, composição
  domain/
    models/            # Candle, SeriesKey, IndicatorSeries, MarketSnapshot
    indicators/        # funções puras
    analytics/         # diagnóstico, disponibilidade e variação
  data/
    db/                # migrações e repositório SQLite
    import/            # CSV, validação, proveniência
    demo/              # gerador determinístico de OHLCV artificial
  features/
    home/
    market/
    analysis/
    indicators/
    local_data/
  shared/              # componentes e funções de formatação
test/                  # unit / widget
integration_test/      # fluxo principal, se ambiente suportar
tools/                 # fixtures e verificação Python opcionais, fora do APK
design/                # material de referência, não asset do aplicativo
reference/             # HTML de referência, fora do APK
```

Separação: UI -> view/controller -> repos/analytics -> funções de domínio. Banco local é fonte de verdade. Motor calcula séries em ordem; sem estado global que misture token, intervalo ou origem. Carregar apenas janela visível + histórico necessário (EMA/SMA200 têm warm-up; para exatidão EMA usar histórico completo da série/segmento ou checkpoint validado). Calcular em lote, fora do frame de render quando necessário, usando isolate somente se medições indicarem gargalo. Cache opcional por seriesKey, versão de dados, parâmetros e algoritmo; invalidar ao importar ou excluir.

## Modelo de dados

- `SeriesKey`: symbol (uppercase), interval, source_id. Separar dados sintéticos e importados; sem cruzar provedores silenciosamente.
- `Series`: id, symbol, interval, source label, original URL/opcional, provenance/import time, license note, demo flag.
- `Candle`: series_id, open_time_ms UTC (int), open, high, low, close, volume_base, quote_volume nullable, close_time_ms nullable; números finitos, preços positivos; volume >= 0; volume de cotação >= 0 se presente. Chave UNIQUE(series_id,open_time_ms).
- `ImportRun`: arquivo, SHA-256 se viável, série, timestamp UTC, contadores e cobertura; metadados de proveniência.
- `Favorite`: símbolo/série preferida, timestamp; persistência.
- `Settings`: último intervalo e ativo selecionado.

Índice por (series_id, open_time_ms). Transações em lotes com rollback se houver falha de commit. Migrações versionadas; sem apagar banco do usuário ao atualizar. Nenhuma credencial; sem exportar dados reais por padrão.

## Contrato CSV

Formato canônico com cabeçalho: `open_time,open,high,low,close,volume,quote_volume` (quote_volume opcional; se não informado, fallback aproximado do VWAP identificado).

Import Binance Vision Spot kline: CSV sem cabeçalho com 12 colunas (timestamp abertura, open, high, low, close, volume base, timestamp fechamento, volume cotação, número trades, taker buy base, taker buy quote, ignore). Usar somente campos necessários. Alguns arquivos têm timestamp em microssegundos (Spot a partir de janeiro de 2025); detectar unidade pelo comprimento/intervalo plausível, normalizar para ms, rejeitar unidades ambíguas ou misturadas, preservar UTC. Histórico fechado: só incluir candles cujo encerramento é conhecido e anterior ao cutoff. Para CSV sem close_time, derivar fechamento como open_time + duração, com semântica intervalar [open, close); não presumir que candle atual está completo.

Validar delimitação CSV, header opcional, precisão, ordem temporal, alinhamento UTC, OHLC (low <= min(open,close) e high >= max(open,close)), valores finitos/positivos, volume >=0. Gaps não são preenchidos artificialmente; marcar e reiniciar séries de cálculo a partir de novo segmento contíguo. Ordenar entradas para inserção, rejeitar ou informar linhas inválidas. Duplicata idêntica ignora; conflito para mesma chave apresenta aviso, não sobrescreve silenciosamente. Prévia antes do commit; política proposta: importar linhas válidas apenas após confirmação explícita, conflitos ficam intactos. Se erro estrutural, abortar. Datas de corte e série exibidas sempre. Não importar ZIP no MVP (o usuário descompacta).

Timeframes explícitos 15m/1h/4h/1D; MVP importa cada intervalo individualmente, sem resampling obrigatório. Se futuro resampling: open primeiro, high max, low min, close último, somar volumes somente para baldes completos; testá-lo separadamente.

## Demo

Gerador determinístico sem fonte externa; pelo menos 300 candles por série/timeframe inicial, idealmente 500, com tendências ascendentes/descendentes, lateralidade e gaps em fixtures de teste; volume base e volume quote coerentes. OHLC consistente. Nenhuma cotação histórica real. Rotular demo em toda UI e manter separada do histórico importado. Não usar os números dos mockups como constantes da interface.

## Offline e distribuição

Aplicativo não necessita backend, serviços em nuvem, cadastro, API keys ou cliente de exchange. Sem API de mercado no MVP. Fontes futuras só após avaliação de autorização e custos; importar arquivo autorizado por cada usuário não é uma exceção a termos comerciais. Não incluir arquivo real em assets, no git ou na distribuição.

Build inicial: `flutter build apk --debug`. Para distribuição estável, configurar keystore de release com segurança, senha por secret local e backup seguro; não commitar keystore/credenciais. Verificar compatibilidade com o dispositivo e instalação de atualização. Android Studio/SDK e Flutter local são necessários; o Codex não deve afirmar que gerou APK se não conseguiu compilar.

## Qualidade

- Testes de domínio determinísticos e comparação numérica com Python independente (tolerância documentada).
- Testes de importação: milissegundos/microssegundos, 12 colunas, header canônico, gap, repetição, OHLC inválido, volume zero, conflito, rollback.
- Testes de widget: estados vazio/erro, tab switching, ativo selecionado, demo rotulada, resultado após importação.
- Device smoke test em celular real, modo avião, persistência/restart, gráficos com toque e rolagem.
- `dart format`, `flutter analyze`, `flutter test` e build APK; registrar resultados reais. Testar orçamento/latência em dispositivo antes de prometer desempenho.
