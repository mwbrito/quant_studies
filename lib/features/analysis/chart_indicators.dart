import 'package:material_ui/material_ui.dart';

import '../../domain/indicators/indicator_values.dart';
import '../indicators/indicator_catalog.dart';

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
  averages('Médias', IndicatorId.averages),
  bollinger('Bollinger', IndicatorId.bollinger),
  vwap('VWAP', IndicatorId.vwap),
  keltner('Keltner', IndicatorId.keltner);

  const PriceOverlay(this.label, this.guide);
  final String label;
  final IndicatorId guide;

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
  rsi('RSI', IndicatorId.rsi),
  macd('MACD', IndicatorId.macd),
  atr('ATR', IndicatorId.atr),
  adx('ADX', IndicatorId.adx);

  const IndicatorPanel(this.label, this.guide);
  final String label;
  final IndicatorId guide;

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
