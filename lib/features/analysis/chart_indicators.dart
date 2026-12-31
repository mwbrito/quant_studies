import 'package:material_ui/material_ui.dart';

import '../../domain/indicators/indicator_values.dart';

const chartMint = Color(0xFF36D8B6);
const chartRed = Color(0xFFF4777C);
const chartGold = Color(0xFFF8B858);
const chartBlue = Color(0xFF8CAFFF);

typedef ChartLine = ({
  String label,
  Color color,
  double? Function(IndicatorPoint) value,
});

enum PriceOverlay {
  averages('Médias', 'EMA 20 e SMA 50 suavizam o preço dos candles fechados.'),
  bollinger(
    'Bollinger',
    'SMA 20 e bandas a dois desvios padrão populacionais.',
  ),
  vwap(
    'VWAP',
    'Média ponderada por volume na sessão UTC. A versão aproximada usa o preço típico.',
  ),
  keltner('Keltner', 'EMA 20 e bandas a dois ATR de 14 períodos.');

  const PriceOverlay(this.label, this.description);
  final String label;
  final String description;

  List<ChartLine> get lines => switch (this) {
    averages => [
      (label: 'EMA 20', color: chartMint, value: (p) => p.ema20),
      (label: 'SMA 50', color: chartGold, value: (p) => p.sma50),
    ],
    bollinger => [
      (label: 'Superior', color: chartBlue, value: (p) => p.bollinger?.upper),
      (label: 'SMA 20', color: chartGold, value: (p) => p.bollinger?.middle),
      (label: 'Inferior', color: chartBlue, value: (p) => p.bollinger?.lower),
    ],
    vwap => [(label: 'VWAP', color: chartMint, value: (p) => p.vwap?.value)],
    keltner => [
      (label: 'Superior', color: chartBlue, value: (p) => p.keltner?.upper),
      (label: 'EMA 20', color: chartGold, value: (p) => p.keltner?.middle),
      (label: 'Inferior', color: chartBlue, value: (p) => p.keltner?.lower),
    ],
  };
}

enum IndicatorPanel {
  rsi(
    'RSI',
    'RSI de 14 períodos. Os níveis 30 e 70 contextualizam o momentum.',
  ),
  macd('MACD', 'EMA 12 menos EMA 26. O sinal é a EMA 9 da linha MACD.'),
  atr('ATR', 'Amplitude verdadeira suavizada por Wilder em 14 períodos.'),
  adx(
    'ADX',
    'Força da tendência em 14 períodos. +DI e −DI dão contexto de direção.',
  );

  const IndicatorPanel(this.label, this.description);
  final String label;
  final String description;

  List<ChartLine> get lines => switch (this) {
    rsi => [(label: 'RSI 14', color: chartMint, value: (p) => p.rsi)],
    macd => [
      (label: 'MACD', color: chartMint, value: (p) => p.macd?.line),
      (label: 'Sinal', color: chartGold, value: (p) => p.macd?.signal),
    ],
    atr => [(label: 'ATR 14', color: chartMint, value: (p) => p.atr?.value)],
    adx => [
      (label: 'ADX 14', color: chartMint, value: (p) => p.adx?.value),
      (label: '+DI', color: chartBlue, value: (p) => p.adx?.plusDi),
      (label: '−DI', color: chartRed, value: (p) => p.adx?.minusDi),
    ],
  };
}
