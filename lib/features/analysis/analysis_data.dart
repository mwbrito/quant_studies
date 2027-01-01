import '../../data/repositories/market_data_repository.dart';
import '../../domain/indicators/indicator_engine.dart';
import '../../domain/models/market_data.dart';

class AnalysisData {
  AnalysisData._(this.series, this.candles, this.points, this.cutoff);

  final MarketSeries series;
  final List<Candle> candles;
  final List<IndicatorPoint> points;
  final DateTime cutoff;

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
  }) async {
    final cutoff = (cutoffUtc ?? DateTime.now()).toUtc();
    final step = series.key.interval.duration.inMilliseconds;
    final rows = await store.getCandles(series.id!);
    final candles = List<Candle>.unmodifiable(
      rows.where(
        (row) => row.openTimeMs + step <= cutoff.millisecondsSinceEpoch,
      ),
    );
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
