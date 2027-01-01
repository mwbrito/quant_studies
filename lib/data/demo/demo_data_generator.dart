import '../../domain/models/market_data.dart';

class GeneratedSeries {
  const GeneratedSeries({required this.series, required this.candles});

  final MarketSeries series;
  final List<Candle> candles;
}

class DemoDataGenerator {
  const DemoDataGenerator();

  static const candleCount = 500;
  static const _symbols = <String, double>{
    'BTCUSDT': 84000,
    'ETHUSDT': 3100,
    'SOLUSDT': 190,
  };
  static final _anchorUtc = DateTime.utc(2026, 12, 31);

  List<GeneratedSeries> generateAll() => [
    for (final entry in _symbols.entries)
      for (final interval in CandleInterval.standard)
        generate(symbol: entry.key, basePrice: entry.value, interval: interval),
  ];

  GeneratedSeries generate({
    required String symbol,
    required double basePrice,
    required CandleInterval interval,
  }) {
    final normalizedSymbol = symbol.trim().toUpperCase();
    var random = _seedFor(normalizedSymbol, interval);
    double nextRandom() {
      random = (random * 1664525 + 1013904223) & 0x7fffffff;
      return random / 0x7fffffff;
    }

    final durationMs = interval.duration.inMilliseconds;
    final finalOpenTime = _anchorUtc.millisecondsSinceEpoch - durationMs;
    final firstOpenTime = finalOpenTime - (candleCount - 1) * durationMs;
    var previousClose = basePrice;
    final candles = <Candle>[];
    for (var index = 0; index < candleCount; index++) {
      final wave = index / 42;
      final regime = (index ~/ 125) % 3;
      final drift = switch (regime) {
        0 => 0.00035,
        1 => -0.00018,
        _ => 0.00004,
      };
      final noise = (nextRandom() - 0.5) * 0.012;
      final close = previousClose * (1 + drift + 0.0011 * _sin(wave) + noise);
      final open = previousClose;
      final high = (open > close ? open : close) * (1 + nextRandom() * 0.006);
      final low = (open < close ? open : close) * (1 - nextRandom() * 0.006);
      final volume = 12 + nextRandom() * 240;
      candles.add(
        Candle(
          openTimeMs: firstOpenTime + index * durationMs,
          open: open,
          high: high,
          low: low,
          close: close,
          volumeBase: volume,
          quoteVolume: volume * close,
          closeTimeMs: firstOpenTime + (index + 1) * durationMs,
        ),
      );
      previousClose = close;
    }

    return GeneratedSeries(
      series: MarketSeries(
        key: SeriesKey(
          symbol: normalizedSymbol,
          interval: interval,
          sourceId: 'synthetic-v1',
        ),
        sourceLabel: 'Demonstração sintética',
        origin: DataOrigin.synthetic,
        importedAtUtc: DateTime.now().toUtc(),
        provenance: 'Gerador determinístico local; sem fonte externa.',
      ),
      candles: List.unmodifiable(candles),
    );
  }

  int _seedFor(String symbol, CandleInterval interval) {
    var seed = 2166136261;
    for (final codeUnit in '$symbol-${interval.label}'.codeUnits) {
      seed = ((seed ^ codeUnit) * 16777619) & 0x7fffffff;
    }
    return seed == 0 ? 1 : seed;
  }

  double _sin(double value) {
    // Small smooth deterministic wave without depending on random sources.
    return (value % 6.283185307179586) < 3.141592653589793
        ? (value % 6.283185307179586) / 3.141592653589793 - 1
        : 3 - (value % 6.283185307179586) / 3.141592653589793;
  }
}
