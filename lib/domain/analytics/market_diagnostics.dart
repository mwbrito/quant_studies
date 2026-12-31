import 'dart:math' as math;

import '../indicators/indicator_values.dart';
import '../models/market_data.dart';

enum Trend {
  up('Alta'),
  sideways('Lateral'),
  down('Baixa'),
  unknown('Indeterminada');

  const Trend(this.label);
  final String label;
}

enum Momentum {
  positive('Positivo'),
  neutral('Neutro'),
  negative('Negativo');

  const Momentum(this.label);
  final String label;
}

enum Volatility {
  low('Baixa'),
  moderate('Moderada'),
  high('Elevada');

  const Volatility(this.label);
  final String label;
}

enum PriceReference {
  above('Acima'),
  equal('Igual'),
  below('Abaixo');

  const PriceReference(this.label);
  final String label;
}

typedef MarketDiagnosis = ({
  Trend trend,
  Momentum? momentum,
  Volatility? volatility,
  int? percentile,
  PriceReference? reference,
  IndicatorPoint point,
});

MarketDiagnosis diagnose(double close, List<IndicatorPoint> points) {
  final point = points.last;
  final ema = point.ema20;
  final sma = point.sma50;
  final rsi = point.rsi;
  final atr = point.atr?.percent;
  final vwap = point.vwap?.value;
  final trend = switch ((ema, sma)) {
    (final double fast, final double slow) when fast > slow && close > fast =>
      Trend.up,
    (final double fast, final double slow) when fast < slow && close < fast =>
      Trend.down,
    (double _, double _) => Trend.sideways,
    _ => Trend.unknown,
  };
  final prior = <double>[];
  for (var i = points.length - 2; i >= 0 && prior.length < 100; i--) {
    final value = points[i].atr?.percent;
    if (value != null) prior.add(value);
  }
  final percentile = atr != null && prior.length == 100
      ? prior.where((value) => value <= atr).length
      : null;
  final volatility = percentile == null
      ? null
      : prior.every((value) => value == atr)
      ? Volatility.moderate
      : percentile <= 25
      ? Volatility.low
      : percentile >= 75
      ? Volatility.high
      : Volatility.moderate;
  final reference = vwap == null
      ? null
      : (close - vwap).abs() <= 1e-8 * math.max(close.abs(), vwap.abs())
      ? PriceReference.equal
      : close > vwap
      ? PriceReference.above
      : PriceReference.below;
  return (
    trend: trend,
    momentum: rsi == null
        ? null
        : rsi > 50
        ? Momentum.positive
        : rsi < 50
        ? Momentum.negative
        : Momentum.neutral,
    volatility: volatility,
    percentile: percentile,
    reference: reference,
    point: point,
  );
}

double? change24Hours(List<Candle> candles) {
  if (candles.isEmpty) return null;
  final last = candles.last;
  final target = last.openTimeMs - Duration.millisecondsPerDay;
  var left = 0;
  var right = candles.length;
  while (left < right) {
    final mid = (left + right) ~/ 2;
    if (candles[mid].openTimeMs < target) {
      left = mid + 1;
    } else {
      right = mid;
    }
  }
  if (candles[left].openTimeMs != target) return null;
  final previous = candles[left].close;
  if (!previous.isFinite ||
      previous <= 0 ||
      !last.close.isFinite ||
      last.close <= 0) {
    return null;
  }
  final change = 100 * (last.close / previous - 1);
  return change.isFinite ? change : null;
}
