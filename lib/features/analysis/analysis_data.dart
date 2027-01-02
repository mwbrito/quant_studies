import '../../data/repositories/market_data_repository.dart';
import '../../domain/indicators/indicator_engine.dart';
import '../../domain/models/market_data.dart';

class AnalysisData {
  AnalysisData._(
    this.series,
    this.candles,
    this.points,
    this.cutoff, [
    this.closedBase,
  ]);

  final MarketSeries series;
  final List<Candle> candles;
  final List<IndicatorPoint> points;
  final DateTime cutoff;
  final AnalysisData? closedBase;

  AnalysisData withOpenCandle(Candle candle) {
    if (candles.isNotEmpty && candle.openTimeMs <= candles.last.openTimeMs) {
      return this;
    }
    return AnalysisData._(
      series,
      List.unmodifiable([...candles, candle]),
      List.unmodifiable([
        ...points,
        IndicatorPoint(openTimeMs: candle.openTimeMs),
      ]),
      cutoff,
      this,
    );
  }

  /// Reuses finished segments only when the preceding history is unchanged.
  /// A continuous segment still needs a full recalculation to preserve seeds.
  AnalysisData? appendClosedSegment(
    List<Candle> history, {
    required DateTime cutoffUtc,
  }) {
    if (history.length != candles.length + 1 || candles.isEmpty) return null;
    if (cutoffUtc.toUtc().isBefore(this.cutoff) ||
        candles.last.openTimeMs + step > this.cutoff.millisecondsSinceEpoch) {
      return null;
    }
    for (var i = 0; i < candles.length; i++) {
      if (!candles[i].sameValues(history[i])) return null;
    }
    var segmentStart = history.length - 1;
    while (segmentStart > 0 &&
        history[segmentStart].openTimeMs -
                history[segmentStart - 1].openTimeMs ==
            step) {
      segmentStart--;
    }
    if (segmentStart == 0) return null;
    final cutoff = cutoffUtc.toUtc();
    final tail = const IndicatorEngine().calculate(
      history.sublist(segmentStart),
      interval: series.key.interval,
      cutoffUtc: cutoff,
    );
    return AnalysisData._(
      series,
      List.unmodifiable(history),
      List.unmodifiable([...points.take(segmentStart), ...tail]),
      cutoff,
    );
  }

  int get step => series.key.interval.duration.inMilliseconds;
  int slot(int index) =>
      (candles[index].openTimeMs - candles.first.openTimeMs) ~/ step;

  // The chart window uses time slots, including any missing intervals.
  int lowerBound(int slotNumber) {
    var left = 0;
    var right = candles.length;
    while (left < right) {
      final middle = (left + right) ~/ 2;
      if (slot(middle) < slotNumber) {
        left = middle + 1;
      } else {
        right = middle;
      }
    }
    return left;
  }

  static Future<AnalysisData> load(
    MarketDataStore store,
    MarketSeries series, {
    DateTime? cutoffUtc,
    bool trendOnly = false,
  }) async {
    final cutoff = (cutoffUtc ?? DateTime.now()).toUtc();
    final step = series.key.interval.duration.inMilliseconds;
    final rows = await store.getCandles(series.id!);
    final candles = List<Candle>.unmodifiable(
      rows.where(
        (row) => row.openTimeMs + step <= cutoff.millisecondsSinceEpoch,
      ),
    );
    if (trendOnly) {
      final points = const IndicatorEngine().calculateTrend(
        candles,
        interval: series.key.interval,
        cutoffUtc: cutoff,
      );
      final history = Duration.millisecondsPerDay > 32 * step
          ? Duration.millisecondsPerDay
          : 32 * step;
      var left = 0;
      var right = candles.length;
      if (candles.isNotEmpty) {
        final earliest = candles.last.openTimeMs - history;
        while (left < right) {
          final middle = (left + right) ~/ 2;
          if (candles[middle].openTimeMs < earliest) {
            left = middle + 1;
          } else {
            right = middle;
          }
        }
      }
      return AnalysisData._(
        series,
        List.unmodifiable(candles.sublist(left)),
        List.unmodifiable(points.sublist(left)),
        cutoff,
      );
    }
    return AnalysisData.fromCandles(series, candles, cutoffUtc: cutoff);
  }

  static AnalysisData fromCandles(
    MarketSeries series,
    List<Candle> candles, {
    required DateTime cutoffUtc,
  }) {
    final cutoff = cutoffUtc.toUtc();
    final points = const IndicatorEngine().calculate(
      candles,
      interval: series.key.interval,
      cutoffUtc: cutoff,
    );
    return AnalysisData._(series, List.unmodifiable(candles), points, cutoff);
  }
}

String formatUtc(int milliseconds, {bool compact = false}) {
  final value = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  String two(int value) => value.toString().padLeft(2, '0');
  final date = '${two(value.day)}/${two(value.month)}';
  final time = '${two(value.hour)}:${two(value.minute)}';
  return compact ? '$date $time' : '$date/${value.year} $time UTC';
}

String formatValue(double? value) {
  if (value == null) return 'N/D';
  if (value != 0 && value.abs() < 0.000001) {
    return value.toStringAsExponential(2).replaceAll('.', ',');
  }
  final digits = value.abs() < 1 ? 6 : 2;
  return value.toStringAsFixed(digits).replaceAll('.', ',');
}
