import '../models/market_data.dart';
import 'indicator_math.dart';
import 'indicator_values.dart';
import 'momentum.dart';
import 'session_vwap.dart';

export 'indicator_values.dart';

class IndicatorEngine {
  const IndicatorEngine();

  /// Calculate the trend fields with the same segment, cutoff and seeds as calculate.
  List<IndicatorPoint> calculateTrend(
    List<Candle> candles, {
    required CandleInterval interval,
    required DateTime cutoffUtc,
  }) {
    final step = interval.duration.inMilliseconds;
    final result = <IndicatorPoint>[];
    final segment = <Candle>[];
    int? previousOpen;
    void flush() {
      if (segment.isEmpty) return;
      final closes = [for (final candle in segment) candle.close];
      final fast = ema(closes, 20);
      final slow = sma(closes, 50);
      for (var i = 0; i < segment.length; i++) {
        result.add(
          IndicatorPoint(
            openTimeMs: segment[i].openTimeMs,
            ema20: fast[i],
            sma50: slow[i],
          ),
        );
      }
      segment.clear();
    }

    for (final candle in candles) {
      final open = candle.openTimeMs;
      if (open % step != 0 || (previousOpen != null && open <= previousOpen)) {
        throw ArgumentError('Candles must be aligned and strictly ordered.');
      }
      if (previousOpen != null && open - previousOpen != step) flush();
      previousOpen = open;
      if (open + step > cutoffUtc.millisecondsSinceEpoch) {
        flush();
        result.add(IndicatorPoint(openTimeMs: open));
      } else {
        _validate(candle, open + step);
        segment.add(candle);
      }
    }
    flush();
    return List.unmodifiable(result);
  }

  /// Calculates one chronological series from a single source.
  /// Candles outside the cutoff retain their index with unavailable values.
  List<IndicatorPoint> calculate(
    List<Candle> candles, {
    required CandleInterval interval,
    required DateTime cutoffUtc,
  }) {
    final step = interval.duration.inMilliseconds;
    final cutoff = cutoffUtc.millisecondsSinceEpoch;
    final points = <IndicatorPoint>[];
    final segment = <Candle>[];
    int? previousOpen;

    void flush() {
      if (segment.isEmpty) return;
      points.addAll(_calculateSegment(segment, interval));
      segment.clear();
    }

    for (final candle in candles) {
      final open = candle.openTimeMs;
      if (open % step != 0 || (previousOpen != null && open <= previousOpen)) {
        throw ArgumentError('Candles must be aligned and strictly ordered.');
      }
      if (previousOpen != null && open - previousOpen != step) flush();
      previousOpen = open;
      final end = open + step;
      if (end > cutoff) {
        flush();
        points.add(IndicatorPoint(openTimeMs: open));
        continue;
      }
      _validate(candle, end);
      segment.add(candle);
    }
    flush();
    return List.unmodifiable(points);
  }

  void _validate(Candle candle, int end) {
    final closeTime = candle.closeTimeMs;
    if (closeTime != null && closeTime != end && closeTime != end - 1) {
      throw ArgumentError('Candle close time does not match its interval.');
    }
    final prices = [candle.open, candle.high, candle.low, candle.close];
    final volumes = [candle.volumeBase, ?candle.quoteVolume];
    if (prices.any((price) => !price.isFinite || price <= 0) ||
        volumes.any((volume) => !volume.isFinite || volume < 0) ||
        candle.low > candle.open ||
        candle.low > candle.close ||
        candle.high < candle.open ||
        candle.high < candle.close) {
      throw ArgumentError('Invalid OHLCV at ${candle.openTimeMs}.');
    }
  }

  Iterable<IndicatorPoint> _calculateSegment(
    List<Candle> candles,
    CandleInterval interval,
  ) sync* {
    final closes = [for (final candle in candles) candle.close];
    final ema5 = ema(closes, 5);
    final ema10 = ema(closes, 10);
    final ema20 = ema(closes, 20);
    final sma50 = sma(closes, 50);
    final sma200 = sma(closes, 200);
    final rsi = relativeStrength(closes);
    final macd = movingAverageConvergence(closes);
    final sma20 = sma(closes, 20);
    final ranges = trueRanges(candles);
    final atr = wilder(ranges, 14);
    final adx = directionalIndex(candles, ranges);
    final vwap = SessionVwap();
    for (var i = 0; i < candles.length; i++) {
      final close = closes[i];
      final atrValue = atr[i];
      final center = sma20[i];
      yield IndicatorPoint(
        openTimeMs: candles[i].openTimeMs,
        ema5: ema5[i],
        ema10: ema10[i],
        ema20: ema20[i],
        sma50: sma50[i],
        sma200: sma200[i],
        rsi: rsi[i],
        macd: macd[i],
        bollinger: center == null
            ? null
            : _bollinger(center, deviation(closes, i + 1, 20, center), close),
        atr: atrValue == null
            ? null
            : (value: atrValue, percent: _finite((atrValue / close) * 100)),
        adx: adx[i],
        vwap: vwap.add(candles[i], interval),
        keltner: _keltner(ema20[i], atrValue, close),
      );
    }
  }
}

double? _finite(double value) => value.isFinite ? value : null;

Bollinger? _bollinger(double middle, double deviation, double close) {
  final upper = middle + 2 * deviation;
  final lower = middle - 2 * deviation;
  if (!upper.isFinite || !lower.isFinite) return null;
  final width = upper - lower;
  return (
    middle: middle,
    upper: upper,
    lower: lower,
    relativeWidth: _finite(width / middle),
    percentB: width == 0 ? null : _finite((close - lower) / width),
  );
}

Keltner? _keltner(double? middle, double? atr, double close) {
  if (middle == null || atr == null) return null;
  final upper = middle + 2 * atr;
  final lower = middle - 2 * atr;
  if (!upper.isFinite || !lower.isFinite) return null;
  final width = upper - lower;
  return (
    middle: middle,
    upper: upper,
    lower: lower,
    width: _finite(width),
    position: width == 0 ? null : _finite((close - lower) / width),
  );
}
