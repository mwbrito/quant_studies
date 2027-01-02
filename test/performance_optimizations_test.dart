import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/import/csv_candle_parser.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/analytics/market_diagnostics.dart';
import 'package:crypto_indicator_lab/domain/indicators/indicator_engine.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_data.dart';
import 'package:crypto_indicator_lab/features/analysis/market_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  test(
    'trend-only engine matches every full-engine point across gaps and cutoff',
    () {
      final start = DateTime.utc(2024).millisecondsSinceEpoch;
      final rows = [
        for (var i = 0; i < 300; i++)
          if (i != 100)
            Candle(
              openTimeMs: start + i * 3600000,
              open: 100,
              high: 102,
              low: 99,
              close: 101 + (i % 2) * 0.5,
              volumeBase: 1,
            ),
      ];
      final cutoff = DateTime.fromMillisecondsSinceEpoch(
        start + 250 * 3600000,
        isUtc: true,
      );
      const engine = IndicatorEngine();
      final full = engine.calculate(
        rows,
        interval: CandleInterval.oneHour,
        cutoffUtc: cutoff,
      );
      final trend = engine.calculateTrend(
        rows,
        interval: CandleInterval.oneHour,
        cutoffUtc: cutoff,
      );
      expect(trend.length, full.length);
      for (var i = 0; i < full.length; i++) {
        expect(trend[i].ema20, full[i].ema20);
        expect(trend[i].sma50, full[i].sma50);
      }
    },
  );
  test('incremental closed segment matches full calculation and rejects shifted windows', () {
    final start = DateTime.utc(2024).millisecondsSinceEpoch;
    Candle candle(int i) => Candle(
      openTimeMs: start + i * 3600000,
      open: 100 + i.toDouble(),
      high: 102 + i.toDouble(),
      low: 99 + i.toDouble(),
      close: 101 + i.toDouble(),
      volumeBase: 1,
    );
    final series = MarketSeries(
      key: const SeriesKey(
        symbol: 'SYNTH',
        interval: CandleInterval.oneHour,
        sourceId: 'test',
      ),
      sourceLabel: 'Teste',
      origin: DataOrigin.synthetic,
      importedAtUtc: DateTime.utc(2024),
    );
    final rows = [
      for (var i = 0; i < 200; i++)
        if (i != 100) candle(i),
    ];
    final prior = AnalysisData.fromCandles(
      series,
      rows,
      cutoffUtc: DateTime.utc(2025),
    );
    final extended = [...rows, candle(200)];
    final incremental = prior.appendClosedSegment(
      extended,
      cutoffUtc: DateTime.utc(2025),
    )!;
    final full = AnalysisData.fromCandles(
      series,
      extended,
      cutoffUtc: DateTime.utc(2025),
    );
    for (var i = 0; i < extended.length; i++) {
      expect(incremental.points[i].ema5, full.points[i].ema5);
      expect(incremental.points[i].ema10, full.points[i].ema10);
      expect(incremental.points[i].ema20, full.points[i].ema20);
      expect(incremental.points[i].sma50, full.points[i].sma50);
      expect(incremental.points[i].sma200, full.points[i].sma200);
      expect(incremental.points[i].rsi, full.points[i].rsi);
      expect(incremental.points[i].macd, full.points[i].macd);
      expect(incremental.points[i].vwap, full.points[i].vwap);
      expect(incremental.points[i].atr, full.points[i].atr);
      expect(incremental.points[i].adx, full.points[i].adx);
      expect(incremental.points[i].bollinger, full.points[i].bollinger);
      expect(incremental.points[i].keltner, full.points[i].keltner);
    }
    expect(
      prior.appendClosedSegment(
        extended.sublist(1),
        cutoffUtc: DateTime.utc(2025),
      ),
      isNull,
    );
  });
  test(
    'trend summaries match full calculation and cache invalidates on insert',
    () async {
      final database = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(database.close);
      final store = MarketDataRepository(database);
      final start = DateTime.utc(2024).millisecondsSinceEpoch;
      Candle candle(int i) => Candle(
        openTimeMs: start + i * 3600000,
        open: 100 + i.toDouble(),
        high: 102 + i.toDouble(),
        low: 99 + i.toDouble(),
        close: 101 + i.toDouble(),
        volumeBase: 1,
      );
      final candles = [
        for (var i = 0; i < 300; i++)
          if (i != 100) candle(i),
      ];
      final series = MarketSeries(
        key: const SeriesKey(
          symbol: 'SYNTH',
          interval: CandleInterval.oneHour,
          sourceId: 'test',
        ),
        sourceLabel: 'Teste',
        origin: DataOrigin.synthetic,
        importedAtUtc: DateTime.utc(2024),
      );
      CsvParseResult parsed(List<Candle> input) => CsvParseResult(
        candles: input,
        sourceFormat: 'Teste',
        timestampUnit: CsvTimestampUnit.milliseconds,
        dataRows: input.length,
        rejectedRows: 0,
        duplicatesInFile: 0,
        gapCount: 0,
        errors: const [],
      );
      await store.commitImport(
        await store.previewImport(series, parsed(candles)),
      );
      final first = (await MarketSnapshot.load(
        store,
        {},
        CandleInterval.oneHour,
      )).single;
      final full = AnalysisData.fromCandles(
        first.selected,
        candles,
        cutoffUtc: DateTime.now().toUtc(),
      );
      expect(first.trend, diagnose(full.candles.last.close, full.points).trend);
      expect(first.data!.points.last.ema20, full.points.last.ema20);
      expect(first.data!.points.last.sma50, full.points.last.sma50);
      expect(first.data!.candles.length, lessThan(candles.length));
      final cached = (await MarketSnapshot.load(
        store,
        {},
        CandleInterval.oneHour,
      )).single;
      expect(identical(first.data, cached.data), isTrue);
      final recent = await store.getRecentCandles(series.key, 2);
      expect(recent.map((c) => c.openTimeMs), [
        candle(298).openTimeMs,
        candle(299).openTimeMs,
      ]);
      await store.commitImport(
        await store.previewImport(series, parsed([candle(300)])),
      );
      final updated = (await MarketSnapshot.load(
        store,
        {},
        CandleInterval.oneHour,
      )).single;
      expect(identical(updated.data, cached.data), isFalse);
      expect(updated.data!.candles.last.openTimeMs, candle(300).openTimeMs);
      final conflict = Candle(
        openTimeMs: candle(300).openTimeMs,
        open: 1,
        high: 3,
        low: 1,
        close: 2,
        volumeBase: 1,
      );
      await store.saveLiveCandles(series, [conflict]);
      expect(
        (await store.getRecentCandles(series.key, 1)).single.close,
        candle(300).close,
      );
      expect(
        (await store.getImportRuns(updated.selected.id!)).first.rejectedCount,
        1,
      );
    },
  );
}
