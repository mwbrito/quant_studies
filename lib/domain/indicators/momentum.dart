import 'dart:math' as math;

import '../models/market_data.dart';
import 'indicator_math.dart';
import 'indicator_values.dart';

List<double?> relativeStrength(List<double> closes) {
  final changes = [
    for (var i = 1; i < closes.length; i++) closes[i] - closes[i - 1],
  ];
  final gains = wilder([
    for (final change in changes) math.max(change, 0.0),
  ], 14);
  final losses = wilder([
    for (final change in changes) math.max(-change, 0.0),
  ], 14);
  return [
    null,
    for (var i = 0; i < changes.length; i++)
      if (gains[i] case final double gain)
        losses[i] == 0
            ? (gain == 0 ? 50.0 : 100.0)
            : 100 - 100 / (1 + gain / losses[i]!)
      else
        null,
  ];
}

List<Macd?> movingAverageConvergence(List<double> closes) {
  final fast = ema(closes, 12);
  final slow = ema(closes, 26);
  const start = 25;
  final lines = [
    for (var i = start; i < closes.length; i++) fast[i]! - slow[i]!,
  ];
  final signals = ema(lines, 9);
  return [
    for (var i = 0; i < closes.length; i++)
      if (i < start)
        null
      else
        (
          line: lines[i - start],
          signal: signals[i - start],
          histogram: _histogram(lines[i - start], signals[i - start]),
        ),
  ];
}

double? _histogram(double line, double? signal) {
  if (signal == null) return null;
  final difference = line - signal;
  return difference.isFinite ? difference : null;
}

List<double> trueRanges(List<Candle> candles) => [
  for (var i = 0; i < candles.length; i++)
    if (i == 0)
      candles[i].high - candles[i].low
    else
      math.max(
        candles[i].high - candles[i].low,
        math.max(
          (candles[i].high - candles[i - 1].close).abs(),
          (candles[i].low - candles[i - 1].close).abs(),
        ),
      ),
];

List<Adx?> directionalIndex(List<Candle> candles, List<double> ranges) {
  final plus = <double>[];
  final minus = <double>[];
  for (var i = 1; i < candles.length; i++) {
    final up = candles[i].high - candles[i - 1].high;
    final down = candles[i - 1].low - candles[i].low;
    plus.add(up > down && up > 0 ? up : 0);
    minus.add(down > up && down > 0 ? down : 0);
  }
  final smoothedPlus = wilder(plus, 14);
  final smoothedMinus = wilder(minus, 14);
  final smoothedRanges = wilder(ranges.sublist(1), 14);
  final positive = <double>[];
  final negative = <double>[];
  final dx = <double>[];
  const start = 14;
  for (var i = start - 1; i < smoothedRanges.length; i++) {
    final range = smoothedRanges[i]!;
    final p = range == 0 ? 0.0 : 100 * (smoothedPlus[i]! / range);
    final n = range == 0 ? 0.0 : 100 * (smoothedMinus[i]! / range);
    positive.add(p);
    negative.add(n);
    dx.add(p + n == 0 ? 0 : 100 * ((p - n).abs() / (p + n)));
  }
  final smoothedDx = wilder(dx, 14);
  return [
    for (var i = 0; i < candles.length; i++)
      if (i < start)
        null
      else
        (
          plusDi: positive[i - start],
          minusDi: negative[i - start],
          dx: dx[i - start],
          value: smoothedDx[i - start],
        ),
  ];
}
