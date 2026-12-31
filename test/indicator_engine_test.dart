import 'package:crypto_indicator_lab/domain/indicators/indicator_engine.dart';
import 'package:crypto_indicator_lab/domain/indicators/indicator_math.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:flutter_test/flutter_test.dart';

const engine = IndicatorEngine();
const step = Duration.millisecondsPerHour;

Candle candle(
  int hour,
  double close, {
  double? high,
  double? low,
  double volume = 1,
  double? quote,
}) => Candle(
  openTimeMs: hour * step,
  open: close,
  high: high ?? close,
  low: low ?? close,
  close: close,
  volumeBase: volume,
  quoteVolume: quote,
);

List<IndicatorPoint> calculate(
  List<Candle> candles, {
  int cutoff = 1000,
  CandleInterval interval = CandleInterval.oneHour,
}) => engine.calculate(
  candles,
  interval: interval,
  cutoffUtc: DateTime.fromMillisecondsSinceEpoch(cutoff * step, isUtc: true),
);

List<Object?> values(IndicatorPoint p) => [
  p.openTimeMs,
  p.ema5,
  p.ema10,
  p.ema20,
  p.sma50,
  p.sma200,
  p.rsi,
  p.macd,
  p.bollinger,
  p.atr,
  p.adx,
  p.vwap,
  p.keltner,
];

void main() {
  test('SMA and EMA use a full window for their first value', () {
    expect(sma([1, 2, 3, 4, 5], 3), [null, null, 2, 3, 4]);
    expect(ema([1, 2, 3, 4, 5], 3), [null, null, 2, 3, 4]);
    expect(() => ema([1], 0), throwsRangeError);
  });

  test('constant series preserves null warm-up and meaningful zeros', () {
    final points = calculate([for (var i = 0; i < 200; i++) candle(i, 10)]);
    expect(points[3].ema5, isNull);
    expect(points[4].ema5, 10);
    expect(points[8].ema10, isNull);
    expect(points[9].ema10, 10);
    expect(points[13].rsi, isNull);
    expect(points[14].rsi, 50);
    expect(points[12].atr, isNull);
    expect(points[13].atr?.value, 0);
    expect(points[13].adx, isNull);
    expect(points[14].adx?.plusDi, 0);
    expect(points[26].adx?.value, isNull);
    expect(points[27].adx?.value, 0);
    expect(points[24].macd, isNull);
    expect(points[25].macd?.line, 0);
    expect(points[32].macd?.signal, isNull);
    expect(points[33].macd?.histogram, 0);
    expect(points[18].bollinger, isNull);
    expect(points[19].bollinger?.relativeWidth, 0);
    expect(points[19].bollinger?.percentB, isNull);
    expect(points[18].keltner, isNull);
    expect(points[19].keltner?.position, isNull);
    expect(points[48].sma50, isNull);
    expect(points[49].sma50, 10);
    expect(points[198].sma200, isNull);
    expect(points[199].sma200, 10);
  });

  test('direction reverses RSI and DI while ADX measures strength', () {
    final rising = calculate([for (var i = 0; i < 28; i++) candle(i, 50.0 + i)])
        .last;
    final falling = calculate([
      for (var i = 0; i < 28; i++) candle(i, 50.0 - i),
    ]).last;
    expect(rising.rsi, 100);
    expect(falling.rsi, 0);
    expect(rising.adx?.plusDi, 100);
    expect(falling.adx?.minusDi, 100);
    expect(rising.adx?.value, falling.adx?.value);
  });

  test('ATR includes price jumps and restarts after a missing candle', () {
    final points = calculate([
      for (var i = 0; i < 13; i++) candle(i, 10),
      candle(13, 24),
      candle(15, 50),
      for (var i = 16; i <= 28; i++) candle(i, 50),
    ]);
    expect(points[13].atr?.value, 1);
    expect(points[14].openTimeMs, 15 * step);
    expect(points[14].atr, isNull);
    expect(points[14].vwap, isNull);
    expect(points.last.atr?.value, 0);
  });

  test('VWAP marks fallback, resets at UTC midnight and excludes daily', () {
    final points = calculate([
      candle(0, 8, volume: 0, quote: 0),
      candle(1, 9, volume: 2, quote: 20),
      candle(2, 11, volume: 3, quote: 36),
      candle(3, 13),
      candle(24, 30, quote: 31),
    ]);
    expect(points.first.vwap, isNull);
    expect(points[1].vwap, (value: 10.0, approximate: false));
    expect(points[2].vwap, (value: 11.2, approximate: false));
    expect(points[3].vwap?.value, closeTo(64 / 6, 1e-12));
    expect(points[3].vwap?.approximate, isTrue);
    final prefix = calculate([
      candle(0, 8, volume: 0, quote: 0),
      candle(1, 9, volume: 2, quote: 20),
      candle(2, 11, volume: 3, quote: 36),
    ]);
    expect(prefix.map(values), points.take(3).map(values));
    expect(points[4].vwap, (value: 31.0, approximate: false));
    expect(calculate([candle(2, 8)]).single.vwap, isNull);
    expect(
      calculate([candle(0, 8)], interval: CandleInterval.oneDay).single.vwap,
      isNull,
    );
  });

  test('validates inputs and leaves positions beyond cutoff unavailable', () {
    expect(calculate([]), isEmpty);
    expect(() => calculate([candle(0, double.nan)]), throwsArgumentError);
    expect(
      () => calculate([candle(0, 1, high: double.infinity)]),
      throwsArgumentError,
    );
    expect(() => calculate([candle(0, 1, volume: -1)]), throwsArgumentError);
    expect(() => calculate([candle(0, 1), candle(0, 2)]), throwsArgumentError);
    expect(
      () => calculate([candle(1, 1)], interval: CandleInterval.oneDay),
      throwsArgumentError,
    );
    final points = calculate([candle(0, 10), candle(1, 11)], cutoff: 1);
    expect(points.first.vwap?.value, 10);
    expect(values(points.last).skip(1), everyElement(isNull));
  });

  final fixture = [
    for (var i = 0; i < 216; i++)
      candle(
        i,
        _close(i),
        high: _close(i) + 2 + i % 3,
        low: _close(i) - 1 - i % 4,
        volume: 1.0 + i % 6,
        quote: _close(i) * (1 + i % 6),
      ),
  ];

  test('all eight families agree with the independent Python reference', () {
    final p = calculate(fixture).last;
    final actual = [
      p.ema5,
      p.ema10,
      p.ema20,
      p.sma50,
      p.sma200,
      p.rsi,
      p.macd!.line,
      p.macd!.signal,
      p.macd!.histogram,
      p.bollinger!.middle,
      p.bollinger!.upper,
      p.bollinger!.lower,
      p.bollinger!.relativeWidth,
      p.bollinger!.percentB,
      p.atr!.value,
      p.atr!.percent,
      p.adx!.plusDi,
      p.adx!.minusDi,
      p.adx!.dx,
      p.adx!.value,
      p.vwap!.value,
      p.keltner!.upper,
      p.keltner!.lower,
    ];
    // Generated by tools/indicator_reference.py.
    const expected = [
      144.41388149126826,
      143.42380501008992,
      142.23318819393862,
      139.14,
      124.11,
      65.40613503442897,
      1.5579828451109563,
      1.374084140056681,
      0.1838987050542753,
      141.95,
      147.39334456010272,
      136.50665543989726,
      0.07669382965977783,
      1.0557245121265877,
      6.2843572839689115,
      4.246187354033048,
      25.483853812698932,
      11.858635922872852,
      36.48717047606749,
      21.010857921457976,
      142.21190476190475,
      154.80190276187645,
      129.66447362600078,
    ];
    expect(actual, [for (final value in expected) closeTo(value, 1e-8)]);
  });

  test('all values are invariant when more candles are appended', () {
    final extended = [...fixture, candle(216, 99), candle(218, 55)];
    final full = calculate(extended).map(values).toList();
    for (final length in [1, 15, 20, 34, 50, 200, 216, 217]) {
      expect(
        calculate(extended.take(length).toList()).map(values),
        full.take(length),
      );
    }
    expect(calculate([candle(0, 10)]).single.vwap?.value, 10);
    expect(
      calculate([
        candle(0, 30),
      ], interval: CandleInterval.fourHours).single.vwap?.value,
      30,
    );
  });
}

double _close(int i) => 100 + i * 0.2 + i % 7 - i % 5;
