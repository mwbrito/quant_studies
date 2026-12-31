import 'package:crypto_indicator_lab/domain/analytics/market_diagnostics.dart';
import 'package:crypto_indicator_lab/domain/indicators/indicator_values.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:flutter_test/flutter_test.dart';

IndicatorPoint point(
  double? atr, {
  double? ema,
  double? sma,
  double? rsi,
  Vwap? vwap,
}) => IndicatorPoint(
  openTimeMs: 0,
  ema20: ema,
  sma50: sma,
  rsi: rsi,
  vwap: vwap,
  atr: atr == null ? null : (value: atr, percent: atr),
);

Candle candle(int hour, double price) => Candle(
  openTimeMs: hour * Duration.millisecondsPerHour,
  open: price,
  high: price,
  low: price,
  close: price,
  volumeBase: 1,
);

void main() {
  test('trend, momentum and VWAP reference use independent evidence', () {
    final rising = diagnose(105, [
      point(
        null,
        ema: 100,
        sma: 90,
        rsi: 75,
        vwap: (value: 105.0000001, approximate: true),
      ),
    ]);
    expect(rising.trend, Trend.up);
    expect(rising.momentum, Momentum.positive);
    expect(rising.reference, PriceReference.equal);
    expect(rising.volatility, isNull);
    final falling = diagnose(85, [
      point(
        null,
        ema: 90,
        sma: 100,
        rsi: 30,
        vwap: (value: 91, approximate: false),
      ),
    ]);
    expect(falling.trend, Trend.down);
    expect(falling.momentum, Momentum.negative);
    expect(falling.reference, PriceReference.below);
    expect(
      diagnose(101, [point(null, ema: 100, sma: 105, rsi: 50)]).trend,
      Trend.sideways,
    );
    expect(diagnose(100, [point(null)]).trend, Trend.unknown);
  });

  test('volatility excludes current candle and uses 100 prior valid ATR%', () {
    final history = [for (var i = 1; i <= 100; i++) point(i.toDouble())];
    final below = diagnose(100, [...history, point(null), point(25)]);
    expect(below.percentile, 25);
    expect(below.volatility, Volatility.low);
    final above = diagnose(100, [...history, point(75)]);
    expect(above.percentile, 75);
    expect(above.volatility, Volatility.high);
    expect(diagnose(100, [...history.skip(1), point(80)]).volatility, isNull);
    expect(
      diagnose(100, List.filled(101, point(3))).volatility,
      Volatility.moderate,
    );
  });

  test('24h change needs the exact timestamp and a valid reference price', () {
    expect(
      change24Hours([candle(0, 100), candle(23, 50), candle(24, 110)]),
      closeTo(10, 1e-10),
    );
    expect(change24Hours([candle(1, 100), candle(24, 110)]), isNull);
    expect(change24Hours([candle(0, 0), candle(24, 100)]), isNull);
    expect(
      change24Hours([candle(0, 100), candle(24, 90)]),
      closeTo(-10, 1e-10),
    );
  });
}
