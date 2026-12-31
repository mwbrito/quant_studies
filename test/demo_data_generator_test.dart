import 'package:crypto_indicator_lab/data/demo/demo_data_generator.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const generator = DemoDataGenerator();

  test('generates all initial symbols and intervals deterministically', () {
    final firstPass = generator.generateAll();
    final secondPass = generator.generateAll();

    expect(firstPass, hasLength(12));
    for (var index = 0; index < firstPass.length; index++) {
      final series = firstPass[index];
      final repeated = secondPass[index];
      expect(series.series.origin, DataOrigin.synthetic);
      expect(series.candles, hasLength(DemoDataGenerator.candleCount));
      expect(
        series.candles.map((candle) => candle.close),
        repeated.candles.map((candle) => candle.close),
      );
      for (final candle in series.candles) {
        expect(candle.low, lessThanOrEqualTo(candle.open));
        expect(candle.low, lessThanOrEqualTo(candle.close));
        expect(candle.high, greaterThanOrEqualTo(candle.open));
        expect(candle.high, greaterThanOrEqualTo(candle.close));
        expect(candle.volumeBase, greaterThanOrEqualTo(0));
      }
    }
  });

  test('does not use the mockup prices and uses aligned UTC timestamps', () {
    final data = generator.generate(
      symbol: 'BTCUSDT',
      basePrice: 84000,
      interval: CandleInterval.oneHour,
    );
    expect(data.candles.last.openTimeMs % 3600000, 0);
    expect(
      data.candles.last.closeTimeMs,
      DateTime.utc(2026, 12, 31).millisecondsSinceEpoch,
    );
    expect(data.candles.last.close, isNot(67420.80));
  });
}
