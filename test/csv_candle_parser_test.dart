import 'package:crypto_indicator_lab/data/import/csv_candle_parser.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = CsvCandleParser();
  const canonical = 'open_time,open,high,low,close,volume,quote_volume';
  const firstOpen = 1704067200000;

  test('parses and sorts canonical CSV, and counts gaps and duplicates', () {
    final parsed = parser.parse(
      '$canonical\n'
      '${firstOpen + 7200000},11,13,10,12,0,0\n'
      '$firstOpen,10,12,9,11,2,21\n'
      '$firstOpen,10,12,9,11,2,21',
      interval: CandleInterval.oneHour,
      cutoffUtc: DateTime.utc(2024, 1, 1, 3),
    );

    expect(parsed.sourceFormat, 'CSV canônico');
    expect(parsed.candles.map((candle) => candle.openTimeMs), [
      firstOpen,
      firstOpen + 7200000,
    ]);
    expect(parsed.candles.first.quoteVolume, 21);
    expect(parsed.duplicatesInFile, 1);
    expect(parsed.gapCount, 1);
    expect(parsed.rejectedRows, 0);
  });

  test(
    'normalizes microsecond Spot timestamps and reads the 12-column schema',
    () {
      const micros = 1704067200000000;
      final parsed = parser.parse(
        '$micros,10,12,9,11,2,${micros + 3599999999},21,5,1,10,0',
        interval: CandleInterval.oneHour,
        cutoffUtc: DateTime.utc(2024, 1, 1, 1),
      );

      expect(parsed.sourceFormat, 'Klines Spot (12 colunas)');
      expect(parsed.timestampUnit, CsvTimestampUnit.microseconds);
      expect(parsed.candles.single.openTimeMs, firstOpen);
      expect(parsed.candles.single.closeTimeMs, firstOpen + 3599999);
    },
  );

  test('rejects invalid OHLC, open candles, and mixed timestamp units', () {
    final parsed = parser.parse(
      '$canonical\n'
      '$firstOpen,10,9,8,11,1,1\n'
      '${firstOpen + 3600000},10,12,9,11,1,1\n'
      '${(firstOpen + 7200000) * 1000},10,12,9,11,1,1',
      interval: CandleInterval.oneHour,
      cutoffUtc: DateTime.utc(2024, 1, 1, 2),
    );

    expect(parsed.candles, hasLength(1));
    expect(parsed.candles.single.openTimeMs, firstOpen + 3600000);
    expect(parsed.rejectedRows, 2);
    expect(parsed.errors, hasLength(2));
  });

  test('accepts ISO timestamps and rejects structural header errors', () {
    final parsed = parser.parse(
      '$canonical\n2024-01-01T00:00:00Z,10,12,9,11,1,',
      interval: CandleInterval.oneHour,
      cutoffUtc: DateTime.utc(2024, 1, 1, 1),
    );
    expect(parsed.timestampUnit, CsvTimestampUnit.iso8601);
    expect(parsed.candles, hasLength(1));

    expect(
      () => parser.parse(
        'timestamp,open,high,low,close,volume\n',
        interval: CandleInterval.oneHour,
      ),
      throwsFormatException,
    );
  });

  test('keeps the current incomplete candle unavailable', () {
    final parsed = parser.parse(
      '$canonical\n$firstOpen,10,12,9,11,1,11',
      interval: CandleInterval.oneHour,
      cutoffUtc: DateTime.utc(2024, 1, 1, 0, 30),
    );
    expect(parsed.candles, isEmpty);
    expect(parsed.rejectedRows, 1);
    expect(parsed.errors.single, contains('ainda não está fechado'));
  });
}
