enum IndicatorCategory {
  trend('Tendência'),
  momentum('Momentum'),
  volatility('Volatilidade'),
  reference('Referência de preço');

  const IndicatorCategory(this.label);
  final String label;
}

enum IndicatorId { averages, adx, rsi, macd, atr, bollinger, keltner, vwap }

class IndicatorGuide {
  const IndicatorGuide({
    required this.name,
    required this.category,
    required this.aliases,
    required this.purpose,
    required this.formula,
    required this.parameters,
    required this.reading,
    required this.limitations,
  });

  final String name;
  final IndicatorCategory category;
  final String aliases;
  final String purpose;
  final String formula;
  final String parameters;
  final String reading;
  final String limitations;

  bool matches(String query) {
    final searchable = normalizeSearch('$name $aliases');
    return normalizeSearch(query)
        .split(RegExp(r'\s+'))
        .every(searchable.contains);
  }
}

String normalizeSearch(String value) {
  const accents = {
    '[áàâãä]': 'a',
    '[éèêë]': 'e',
    '[íìîï]': 'i',
    '[óòôõö]': 'o',
    '[úùûü]': 'u',
    'ç': 'c',
  };
  var result = value.trim().toLowerCase();
  for (final entry in accents.entries) {
    result = result.replaceAll(RegExp(entry.key), entry.value);
  }
  return result;
}

const indicatorCatalog = <IndicatorId, IndicatorGuide>{
  IndicatorId.averages: IndicatorGuide(
    name: 'Médias móveis',
    category: IndicatorCategory.trend,
    aliases: 'SMA EMA média móvel simples exponencial',
    purpose: 'Suavizam os fechamentos para observar direção, inclinação e referências de preço.',
    formula:
        'SMA(n) = média dos últimos n fechamentos. EMA(n) começa nessa média e '
        'atualiza o valor anterior com peso α = 2/(n + 1) para o novo fechamento.',
    parameters:
        'EMA 5, 10 e 20. SMA 50 e 200. A Análise abre com EMA 20 e SMA 50. '
        'Cada média precisa de n candles para o primeiro valor.',
    reading: 'Observe se as médias sobem ou descem e onde o fechamento está em relação a elas.',
    limitations: 'As médias reagem com atraso. Um cruzamento isolado não prevê o próximo candle.',
  ),
  IndicatorId.adx: IndicatorGuide(
    name: 'ADX',
    category: IndicatorCategory.trend,
    aliases: 'Average Directional Index índice direcional médio DI Wilder',
    purpose: 'Mede a força da tendência.',
    formula:
        'Compare a alta da máxima com a queda da mínima em relação ao candle anterior. '
        'O maior movimento positivo entra em +DM ou −DM. Em empate, ambos valem zero. '
        'Suavize +DM, −DM e o TR com Wilder. '
        '+DI e −DI são 100 × o respectivo DM suavizado ÷ TR suavizado. '
        'DX = 100 × |+DI − −DI| ÷ (+DI + −DI). ADX é o DX suavizado com Wilder.',
    parameters:
        '14 períodos. +DI e −DI a partir de 15 candles. ADX a partir de 28 candles. '
        'Se o TR suavizado é zero, ambos os DI são zero. Se a soma dos DI é zero, DX é zero.',
    reading: 'Abaixo de 20, tendência fraca. De 20 a 25, em formação. Acima de 25, mais forte.',
    limitations: 'O ADX mede força. Para contextualizar a direção, observe +DI e −DI separadamente.',
  ),
  IndicatorId.rsi: IndicatorGuide(
    name: 'RSI',
    category: IndicatorCategory.momentum,
    aliases: 'Relative Strength Index índice de força relativa IFR Wilder',
    purpose: 'Compara a força dos ganhos e das perdas recentes.',
    formula:
        'Separe ganhos e perdas entre fechamentos. Comece com médias simples e, '
        'depois, suavize com Wilder. RS = ganho médio ÷ perda média. RSI = 100 − 100/(1 + RS).',
    parameters:
        '14 períodos. Primeiro valor após 15 candles. Sem perdas, vale 100. '
        'Sem ganhos, vale 0. Quando ambos são zero, vale 50.',
    reading:
        'Acima de 50, viés positivo. Abaixo de 50, negativo. '
        'Acima de 70 indica sobrecompra e abaixo de 30 indica sobrevenda.',
    limitations: 'Sobrecompra e sobrevenda podem durar. Nenhuma das duas é uma ordem de compra ou venda.',
  ),
  IndicatorId.macd: IndicatorGuide(
    name: 'MACD',
    category: IndicatorCategory.momentum,
    aliases: 'Moving Average Convergence Divergence convergência divergência médias móveis',
    purpose: 'Mostra como a distância entre duas médias muda e contextualiza momentum e tendência.',
    formula:
        'Linha MACD = EMA 12 − EMA 26. Sinal = EMA 9 dos valores válidos do MACD. '
        'Histograma = linha MACD − sinal.',
    parameters: '12, 26 e 9 períodos. Linha após 26 candles. Sinal e histograma após 34.',
    reading:
        'Compare a linha com o sinal e com zero. A expansão do histograma mostra '
        'que a diferença entre linha e sinal está aumentando em magnitude.',
    limitations: 'O MACD reage aos fechamentos já observados. Cruzamentos podem alternar em mercados laterais.',
  ),
  IndicatorId.atr: IndicatorGuide(
    name: 'ATR',
    category: IndicatorCategory.volatility,
    aliases: 'Average True Range amplitude verdadeira média TR Wilder',
    purpose: 'Estima a magnitude típica das oscilações.',
    formula:
        'TR é o maior entre máxima − mínima, |máxima − fechamento anterior| '
        'e |mínima − fechamento anterior|. No primeiro candle, TR = máxima − mínima. '
        'ATR é o TR suavizado com Wilder. ATR% = 100 × ATR ÷ fechamento.',
    parameters: '14 períodos. Primeiro valor após 14 candles. A semente é a média dos 14 TR iniciais.',
    reading: 'ATR maior indica oscilações mais amplas. Use ATR% para comparar séries com escalas de preço diferentes.',
    limitations: 'ATR mede magnitude e não indica direção. A leitura de volatilidade depende da referência histórica.',
  ),
  IndicatorId.bollinger: IndicatorGuide(
    name: 'Bandas de Bollinger',
    category: IndicatorCategory.volatility,
    aliases: 'Bollinger Bands BB bandas desvios',
    purpose: 'Mostram dispersão dos fechamentos em torno de uma média.',
    formula:
        'Banda central = SMA 20. Bandas superior e inferior = SMA 20 ± '
        '2 desvios padrão populacionais dos fechamentos. %B = (fechamento − banda inferior) ÷ largura.',
    parameters:
        'Janela de 20 candles e multiplicador 2. Largura relativa = largura ÷ SMA 20. '
        '%B fica indisponível quando as bandas coincidem.',
    reading: 'Bandas que se afastam indicam mais dispersão. Bandas que se aproximam indicam contração.',
    limitations: 'Tocar uma banda por si só não indica reversão.',
  ),
  IndicatorId.keltner: IndicatorGuide(
    name: 'Canais de Keltner',
    category: IndicatorCategory.volatility,
    aliases: 'Keltner Channels KC canal',
    purpose:
        'Mostram uma faixa de volatilidade em torno de uma média de tendência.',
    formula:
        'Centro = EMA 20. Canal superior = EMA 20 + 2 × ATR 14. '
        'Canal inferior = EMA 20 − 2 × ATR 14.',
    parameters:
        'EMA 20, ATR de Wilder de 14 períodos, multiplicador 2. '
        'Valores disponíveis quando as duas séries estão prontas.',
    reading: 'A largura acompanha o ATR. A posição do fechamento mostra onde o preço está em relação ao canal.',
    limitations: 'Um rompimento isolado não confirma continuação ou reversão.',
  ),
  IndicatorId.vwap: IndicatorGuide(
    name: 'VWAP',
    category: IndicatorCategory.reference,
    aliases: 'Volume Weighted Average Price preço médio ponderado volume',
    purpose: 'Fornece uma referência de preço ponderada pelo volume da sessão.',
    formula:
        'VWAP = soma do volume de cotação ÷ soma do volume base, desde a abertura da sessão. '
        'Se faltar volume de cotação, o app usa a média ponderada do preço típico '
        '(máxima + mínima + fechamento) ÷ 3 e marca VWAP aprox. a partir desse candle.',
    parameters:
        'Sessão diária com reinício às 00:00 UTC. Disponível em 15m, 1h e 4h.',
    reading: 'Compare o fechamento com a referência da sessão. Veja se o valor foi calculado diretamente ou por aproximação.',
    limitations:
        'Indisponível em 1D, com volume acumulado zero ou quando falta parte da sessão. '
        'A posição em relação ao VWAP descreve contexto e não indica uma entrada.',
  ),
};
