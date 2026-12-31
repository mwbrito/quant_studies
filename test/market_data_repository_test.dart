import 'dart:io';

import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/import/csv_candle_parser.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'loads demo idempotently and keeps each origin series isolated',
    () async {
      final database = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(database.close);
      final repository = MarketDataRepository(database);

      expect(await repository.loadDemoData(), 6000);
      expect(await repository.loadDemoData(), 0);
      final summary = await repository.getStorageSummary();
      final series = await repository.getSeriesSummaries();
      expect(summary.seriesCount, 12);
      expect(summary.candleCount, 6000);
      expect(
        series.every((item) => item.series.origin == DataOrigin.synthetic),
        isTrue,
      );
    },
  );

  test(
    'preview and commit are idempotent and preserve conflicting candles',
    () async {
      final database = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(database.close);
      final repository = MarketDataRepository(database);
      const parser = CsvCandleParser();
      const csv =
          'open_time,open,high,low,close,volume\n'
          '1704067200000,10,12,9,11,2';
      final parsed = parser.parse(
        csv,
        interval: CandleInterval.oneHour,
        cutoffUtc: DateTime.utc(2024, 1, 1, 1),
      );
      final series = MarketSeries(
        key: const SeriesKey(
          symbol: 'BTCUSDT',
          interval: CandleInterval.oneHour,
          sourceId: 'csv:fixture.csv',
        ),
        sourceLabel: 'fixture.csv',
        origin: DataOrigin.csv,
        importedAtUtc: DateTime.utc(2024, 1, 2),
      );

      final firstPreview = await repository.previewImport(series, parsed);
      expect(firstPreview.acceptedCount, 1);
      expect((await repository.commitImport(firstPreview)).inserted, 1);

      final repeatedPreview = await repository.previewImport(series, parsed);
      expect(repeatedPreview.acceptedCount, 0);
      expect(repeatedPreview.duplicateCount, 1);

      final conflictingParse = parser.parse(
        'open_time,open,high,low,close,volume\n'
        '1704067200000,10,14,9,13,2',
        interval: CandleInterval.oneHour,
        cutoffUtc: DateTime.utc(2024, 1, 1, 1),
      );
      final conflictPreview = await repository.previewImport(
        series,
        conflictingParse,
      );
      expect(conflictPreview.acceptedCount, 0);
      expect(conflictPreview.rejectedCount, 1);
      final current = await repository.getSeriesSummaries();
      final candles = await repository.getCandles(current.single.series.id!);
      expect(candles.single.close, 11);
    },
  );

  test(
    'persists committed candles after closing and reopening SQLite',
    () async {
      final directory = await Directory.systemTemp.createTemp('cil-m1-');
      final path = '${directory.path}${Platform.pathSeparator}local.db';
      final firstDatabase = LocalDatabase(
        factory: databaseFactoryFfi,
        path: path,
      );
      final repository = MarketDataRepository(firstDatabase);
      final parsed = const CsvCandleParser().parse(
        'open_time,open,high,low,close,volume,quote_volume\n'
        '1704067200000,10,12,9,11,2,22',
        interval: CandleInterval.oneHour,
        cutoffUtc: DateTime.utc(2024, 1, 1, 1),
      );
      final series = MarketSeries(
        key: const SeriesKey(
          symbol: 'ETHUSDT',
          interval: CandleInterval.oneHour,
          sourceId: 'csv:persistent.csv',
        ),
        sourceLabel: 'persistent.csv',
        origin: DataOrigin.csv,
        importedAtUtc: DateTime.utc(2024, 1, 2),
      );
      await repository.commitImport(
        await repository.previewImport(series, parsed),
      );
      final beforeClose = await repository.getSeriesSummaries();
      final runs = await repository.getImportRuns(
        beforeClose.single.series.id!,
      );
      expect(runs, hasLength(1));
      expect(runs.single.insertedCount, 1);
      expect(runs.single.fileName, 'persistent.csv');
      await firstDatabase.close();

      final reopened = MarketDataRepository(
        LocalDatabase(factory: databaseFactoryFfi, path: path),
      );
      final summaries = await reopened.getSeriesSummaries();
      expect(summaries.single.candleCount, 1);
      expect(
        await reopened.getImportRuns(summaries.single.series.id!),
        hasLength(1),
      );
      expect(
        (await reopened.getCandles(summaries.single.series.id!)).single.close,
        11,
      );
      await reopened.localDatabase.close();
      await directory.delete(recursive: true);
    },
  );
}
