import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_data.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_chart.dart';
import 'package:crypto_indicator_lab/features/analysis/chart_aggregation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Candle candle(DateTime time, int i, {double? quote = 10}) => Candle(
  openTimeMs: time.millisecondsSinceEpoch,
  open: 10 + i.toDouble(),
  high: 12 + i.toDouble(),
  low: 9 + i.toDouble(),
  close: 11 + i.toDouble(),
  volumeBase: i + 1.0,
  quoteVolume: quote,
);

AnalysisData data(List<Candle> candles, CandleInterval interval) =>
    AnalysisData.fromCandles(
      MarketSeries(
        key: SeriesKey(
          symbol: 'TESTUSDT',
          interval: interval,
          sourceId: 'synthetic',
        ),
        sourceLabel: 'Teste',
        origin: DataOrigin.synthetic,
        importedAtUtc: DateTime.utc(2026),
      ),
      candles,
      cutoffUtc: DateTime.utc(2030),
    );

void main() {
  testWidgets('live grouped candle is identified as provisional', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 850);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final start = DateTime.utc(2026, 1, 1);
    final rows = [
      for (var i = 0; i < 110; i++) candle(start.add(Duration(minutes: i)), i),
    ];
    final open = candle(start.add(const Duration(minutes: 110)), 110);
    final chart = data(rows, CandleInterval.oneMinute).withOpenCandle(open);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnalysisChart(data: chart, openTimeMs: open.openTimeMs),
          ),
        ),
      ),
    );
    final allHistory = find.byTooltip('Ver todo o histórico');
    await tester.ensureVisible(allHistory);
    await tester.pumpAndSettle();
    await tester.tap(allHistory);
    await tester.pumpAndSettle();
    expect(find.textContaining('Candle em formação'), findsOneWidget);
    expect(find.textContaining('provisório'), findsOneWidget);
    expect(find.textContaining('Indicadores 1m'), findsOneWidget);
  });

  test('aggregates OHLCV without modifying original candles or indicators', () {
    final start = DateTime.utc(2026, 1, 1);
    final rows = [
      for (var i = 0; i < 4; i++)
        candle(
          start.add(Duration(minutes: 15 * i)),
          i,
          quote: i == 2 ? null : 10,
        ),
    ];
    final original = data(rows, CandleInterval.fifteenMinutes);
    final before = original.points.last;
    final group = aggregateChart(original, ChartResolution.hour).single;
    expect(group.candle!.open, 10);
    expect(group.candle!.high, 15);
    expect(group.candle!.low, 9);
    expect(group.candle!.close, 14);
    expect(group.candle!.volumeBase, 10);
    expect(group.candle!.quoteVolume, isNull);
    expect(original.candles, rows);
    expect(identical(original.points.last, before), isTrue);
  });

  test('rejects gaps and partial boundaries, while allowing a contiguous live group', () {
    final start = DateTime.utc(2026, 1, 1);
    final complete = [
      for (var i = 0; i < 4; i++)
        candle(start.add(Duration(minutes: 15 * i)), i),
    ];
    expect(
      aggregateChart(
        data([
          complete[0],
          complete[2],
          complete[3],
        ], CandleInterval.fifteenMinutes),
        ChartResolution.hour,
      ).single.candle,
      isNull,
    );
    expect(
      aggregateChart(
        data(complete.sublist(1), CandleInterval.fifteenMinutes),
        ChartResolution.hour,
      ).single.candle,
      isNull,
    );
    expect(
      aggregateChart(
        data(complete.sublist(0, 3), CandleInterval.fifteenMinutes),
        ChartResolution.hour,
      ).single.candle,
      isNull,
    );
    final live = aggregateChart(
      data(complete.sublist(0, 3), CandleInterval.fifteenMinutes),
      ChartResolution.hour,
      openTimeMs: complete[2].openTimeMs,
    ).single;
    expect(live.candle, isNotNull);
    expect(live.provisional, isTrue);
  });

  test('uses UTC calendar months and Monday weeks', () {
    final feb = DateTime.utc(2024, 2, 1);
    final march = DateTime.utc(2024, 3, 1);
    final monthly = [
      for (var i = 0; i < 29; i++) candle(feb.add(Duration(days: i)), i),
    ];
    final result = aggregateChart(
      data(monthly, CandleInterval.oneDay),
      ChartResolution.month,
    ).single;
    expect(result.startMs, feb.millisecondsSinceEpoch);
    expect(result.endMs, march.millisecondsSinceEpoch);
    expect(result.candle, isNotNull);
    final wednesday = DateTime.utc(2026, 1, 7).millisecondsSinceEpoch;
    expect(
      ChartResolution.week.startOf(wednesday, Duration.millisecondsPerDay),
      DateTime.utc(2026, 1, 5).millisecondsSinceEpoch,
    );
  });

  test('selects larger resolutions for wider spans and preserves gaps', () {
    const base = Duration.millisecondsPerHour;
    expect(
      ChartResolution.choose(base, 20 * base, 300),
      ChartResolution.original,
    );
    expect(
      ChartResolution.choose(base, 200 * base, 300),
      ChartResolution.fourHours,
    );
    expect(
      ChartResolution.choose(base, 20000 * base, 300),
      ChartResolution.month,
    );
    final start = DateTime.utc(2026);
    final rows = [
      candle(start, 0),
      candle(start.add(const Duration(hours: 2)), 1),
    ];
    final groups = aggregateChart(
      data(rows, CandleInterval.oneHour),
      ChartResolution.original,
    );
    expect(
      groupAt(
        groups,
        start.add(const Duration(hours: 1)).millisecondsSinceEpoch,
      ),
      isNull,
    );
  });
}
