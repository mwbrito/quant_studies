import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/import/csv_candle_parser.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('synthetic local analysis and repeated import benchmark', () async {
    sqfliteFfiInit();
    final db = LocalDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final store = MarketDataRepository(db);
    final start = DateTime.utc(2024).millisecondsSinceEpoch;
    final rows = [
      for (var i = 0; i < 10000; i++)
        Candle(
          openTimeMs: start + i * 3600000,
          open: 100,
          high: 102,
          low: 99,
          close: 101,
          volumeBase: 5,
        ),
    ];
    final series = MarketSeries(
      key: const SeriesKey(
        symbol: 'SYNTH',
        interval: CandleInterval.oneHour,
        sourceId: 'benchmark',
      ),
      sourceLabel: 'Sintético',
      origin: DataOrigin.synthetic,
      importedAtUtc: DateTime.utc(2024),
    );
    CsvParseResult parsed(List<Candle> input) => CsvParseResult(
      candles: input,
      sourceFormat: 'Sintético',
      timestampUnit: CsvTimestampUnit.milliseconds,
      dataRows: input.length,
      rejectedRows: 0,
      duplicatesInFile: 0,
      gapCount: 0,
      errors: const [],
    );
    await store.commitImport(await store.previewImport(series, parsed(rows)));
    final saved = (await store.getSeriesSummaries()).single.series;
    final timer = Stopwatch()..start();
    await AnalysisData.load(store, saved, cutoffUtc: DateTime.utc(2030));
    final analysis = timer.elapsedMilliseconds;
    timer.reset();
    final compact = await AnalysisData.load(
      store,
      saved,
      cutoffUtc: DateTime.utc(2030),
      trendOnly: true,
    );
    final market = timer.elapsedMilliseconds;
    timer.reset();
    await store.previewImport(series, parsed(rows.sublist(rows.length - 1)));
    final preview = timer.elapsedMilliseconds;
    timer.reset();
    await store.getSeriesSummaries();
    final summary = timer.elapsedMilliseconds;
    final csv = StringBuffer('open_time,open,high,low,close,volume\n');
    for (final row in rows) {
      csv.writeln('${row.openTimeMs},100,102,99,101,5');
    }
    timer.reset();
    const CsvCandleParser().parse(
      csv.toString(),
      interval: CandleInterval.oneHour,
      cutoffUtc: DateTime.utc(2030),
    );
    final parse = timer.elapsedMilliseconds;
    // Measurements are indicative, not performance assertions.
    // ignore: avoid_print
    print(
      'benchmark sintético 10000 candles: análise=${analysis}ms mercado=${market}ms candles_mercado=${compact.candles.length} prévia_1=${preview}ms resumo=${summary}ms csv=${parse}ms',
    );
    await db.close();
  });
}
