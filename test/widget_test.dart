import 'package:crypto_indicator_lab/data/demo/demo_data_generator.dart';
import 'package:crypto_indicator_lab/data/import/csv_candle_parser.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/domain/models/market_preferences.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_chart_painter.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_data.dart';
import 'package:crypto_indicator_lab/features/indicators/indicator_catalog.dart';
import 'package:crypto_indicator_lab/features/indicators/indicator_guide_screen.dart';
import 'package:crypto_indicator_lab/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the five screens remain navigable at 200 percent text scale', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = _FakeMarketDataStore();
    await store.loadDemoData();
    await tester.pumpWidget(CryptoIndicatorLabApp(repository: store));
    await tester.pumpAndSettle();
    expect(find.text('BTCUSDT'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Mercado'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('BTCUSDT'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('BTCUSDT'));
    await tester.pumpAndSettle();
    final earlier = find.text('Candle anterior');
    await tester.scrollUntilVisible(
      earlier,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(earlier);
    await tester.pumpAndSettle();
    await tester.tap(earlier);
    await tester.pumpAndSettle();
    expect(find.textContaining('Candle selecionado'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indicadores'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'SMA');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Médias móveis'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Médias móveis'));
    await tester.pumpAndSettle();
    expect(find.text('Exemplo sintético'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dados'));
    await tester.pumpAndSettle();
    expect(find.text('Dados locais'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'analysis uses only closed candles and keeps gaps in UTC slots',
    () async {
      final start = DateTime.utc(2024).millisecondsSinceEpoch;
      const step = Duration.millisecondsPerHour;
      final store = _FakeMarketDataStore();
      await store.loadDemoData();
      final series = (await store.getSeriesSummaries())[1].series;
      store.analysisOverride = [
        for (final slot in [0, 2, 3])
          Candle(
            openTimeMs: start + slot * step,
            open: 10,
            close: 11,
            low: 9,
            high: 12,
            volumeBase: 1,
          ),
      ];
      final data = await AnalysisData.load(
        store,
        series,
        cutoffUtc: DateTime.utc(2024, 1, 1, 3, 30),
      );
      expect(data.candles, hasLength(2));
      expect(data.slot(1), 2);
      expect(data.lowerBound(1), 1);
      expect(
        data.points.map((point) => point.openTimeMs),
        data.candles.map((candle) => candle.openTimeMs),
      );
      expect(data.points.last.vwap, isNull);
    },
  );

  testWidgets('shows the four tabs and opens the indicator catalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      CryptoIndicatorLabApp(repository: _FakeMarketDataStore()),
    );

    expect(find.text('Crypto Lab'), findsOneWidget);
    expect(find.text('Início'), findsNWidgets(2));
    expect(find.text('Mercado'), findsOneWidget);
    expect(find.text('Indicadores'), findsOneWidget);
    expect(find.text('Dados'), findsOneWidget);

    await tester.tap(find.text('Indicadores'));
    await tester.pumpAndSettle();
    expect(find.text('Buscar indicador'), findsOneWidget);
    expect(find.text('Médias móveis'), findsOneWidget);
  });

  testWidgets('search accepts names without accents and financial acronyms', (
    tester,
  ) async {
    await tester.pumpWidget(
      CryptoIndicatorLabApp(repository: _FakeMarketDataStore()),
    );
    await tester.tap(find.text('Indicadores'));
    await tester.pumpAndSettle();
    final search = find.byType(TextField);
    await tester.enterText(search, 'medias moveis');
    await tester.pumpAndSettle();
    expect(find.text('Médias móveis'), findsOneWidget);
    expect(find.text('ADX'), findsNothing);
    await tester.enterText(search, 'vWaP');
    await tester.pumpAndSettle();
    expect(find.text('VWAP'), findsOneWidget);
    await tester.tap(find.text('VWAP'));
    await tester.pumpAndSettle();
    expect(find.byType(IndicatorGuideScreen), findsOneWidget);
    expect(find.text('Exemplo sintético'), findsOneWidget);
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    expect(find.text('VWAP'), findsOneWidget);
    await tester.enterText(search, 'abc123');
    await tester.pumpAndSettle();
    expect(find.textContaining('Nenhum indicador encontrado'), findsOneWidget);
  });

  testWidgets('all eight guides render a labelled synthetic chart', (
    tester,
  ) async {
    expect(indicatorCatalog.keys, containsAll(IndicatorId.values));
    for (final id in IndicatorId.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: IndicatorGuideScreen(key: ValueKey(id), id: id),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(indicatorCatalog[id]!.name), findsOneWidget);
      expect(find.text('Exemplo sintético'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('indicator-example-chart')),
        findsOneWidget,
      );
      expect(find.text('Fórmula resumida'), findsOneWidget);
      expect(find.text('Parâmetros do MVP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Data tab loads local synthetic demo from its store', (
    tester,
  ) async {
    final repository = _FakeMarketDataStore();
    await tester.pumpWidget(CryptoIndicatorLabApp(repository: repository));

    await tester.tap(find.text('Dados'));
    await tester.pumpAndSettle();
    expect(find.text('Dados locais'), findsOneWidget);
    expect(find.text('Carregar demonstração sintética'), findsOneWidget);

    await tester.tap(find.text('Carregar demonstração sintética'));
    await tester.pumpAndSettle();
    expect(find.text('12 séries'), findsOneWidget);
    expect(find.text('6000 candles'), findsOneWidget);
  });

  testWidgets(
    'opens real series data and switches interval, overlays and panels',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _FakeMarketDataStore();
      await store.loadDemoData();
      await tester.pumpWidget(CryptoIndicatorLabApp(repository: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BTCUSDT'));
      await tester.pumpAndSettle();

      final chart = find.byKey(const ValueKey('analysis-chart'));
      AnalysisChartPainter painter() =>
          tester.widget<CustomPaint>(chart).painter! as AnalysisChartPainter;

      expect(painter().data.series.id, 2);
      expect(painter().data.candles, hasLength(500));
      expect(painter().data.points.last.ema20, isNotNull);
      expect(find.textContaining('Demonstração sintética'), findsWidgets);

      await tester.tap(find.text('4h'));
      await tester.pumpAndSettle();
      expect(store.candleRequests.last, 3);
      expect(painter().data.series.key.interval, CandleInterval.fourHours);

      await tester.tap(find.text('Bollinger'));
      await tester.tap(find.text('MACD'));
      await tester.pumpAndSettle();
      expect(painter().overlay.label, 'Bollinger');
      expect(painter().panel.label, 'MACD');

      final section = tester.getTopLeft(chart);
      await tester.tapAt(section + const Offset(55, 50));
      await tester.pumpAndSettle();
      expect(painter().selected, isNotNull);
      final beforeZoom = painter().count;
      final zoom = find.byTooltip('Ampliar zoom');
      await tester.ensureVisible(zoom);
      await tester.pumpAndSettle();
      await tester.tap(zoom);
      await tester.pumpAndSettle();
      expect(painter().count, lessThan(beforeZoom));
      final beforePan = painter().start;
      await tester.tap(find.byTooltip('Período anterior'));
      await tester.pumpAndSettle();
      expect(painter().start, lessThan(beforePan));

      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      final plot = tester.getTopLeft(chart);
      final beforeDrag = painter().start;
      final drag = await tester.startGesture(plot + const Offset(60, 80));
      await drag.moveBy(const Offset(28, 0));
      await drag.moveBy(const Offset(30, 0));
      await drag.moveBy(const Offset(50, 0));
      await drag.up();
      await tester.pumpAndSettle();
      expect(painter().start, lessThan(beforeDrag));

      final beforePinch = painter().count;
      final left = await tester.startGesture(plot + const Offset(125, 90));
      final right = await tester.startGesture(plot + const Offset(165, 90));
      await left.moveBy(const Offset(-24, 0));
      await right.moveBy(const Offset(24, 0));
      await left.moveBy(const Offset(-35, 0));
      await right.moveBy(const Offset(35, 0));
      await left.moveBy(const Offset(-20, 0));
      await right.moveBy(const Offset(20, 0));
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(painter().count, lessThan(beforePinch));

      final allHistory = find.byTooltip('Ver todo o histórico');
      await tester.ensureVisible(allHistory);
      await tester.pumpAndSettle();
      await tester.tap(allHistory);
      await tester.pumpAndSettle();
      expect(painter().start, 0);
      expect(painter().count, 500);
      expect(
        find.textContaining('Dados: 4h · Candles exibidos:'),
        findsOneWidget,
      );
      expect(painter().groups.length, lessThan(500));
      expect(painter().data.series.key.interval, CandleInterval.fourHours);
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(chart) + const Offset(100, 50));
      await tester.pumpAndSettle();
      expect(painter().selected, isNotNull);

      final help = find.text('Como ler os indicadores');
      await tester.ensureVisible(help);
      await tester.pumpAndSettle();
      await tester.tap(help);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Bandas de Bollinger'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(IndicatorGuideScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(painter().panel.label, 'MACD');

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mercado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BTCUSDT'));
      await tester.pumpAndSettle();
      expect(painter().data.series.key.interval, CandleInterval.oneHour);
    },
  );

  testWidgets(
    'Market search and favorite filter share the visible trend counts',
    (tester) async {
      final store = _FakeMarketDataStore();
      await store.loadDemoData();
      await tester.pumpWidget(CryptoIndicatorLabApp(repository: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mercado'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'btcusdt');
      await tester.pumpAndSettle();
      expect(find.text('ETHUSDT'), findsNothing);
      expect(find.text('BTCUSDT'), findsOneWidget);
      await tester.tap(find.byTooltip('Adicionar aos favoritos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favoritos'));
      await tester.pumpAndSettle();
      expect(find.text('BTCUSDT'), findsOneWidget);
      expect(store.settings.filters.favoritesOnly, isTrue);
      expect(store.settings.favorites.single.symbol, 'BTCUSDT');
      await tester.tap(find.byTooltip('Remover dos favoritos'));
      await tester.pumpAndSettle();
      expect(
        find.text('Nenhum ativo com os filtros selecionados.'),
        findsOneWidget,
      );
      expect(find.text('Alta 0'), findsOneWidget);
      expect(find.text('Lateral 0'), findsOneWidget);
      expect(find.text('Baixa 0'), findsOneWidget);
    },
  );
}

class _FakeMarketDataStore implements MarketDataStore {
  bool _demoLoaded = false;
  final candleRequests = <int>[];
  List<Candle>? analysisOverride;
  MarketPreferences settings = const MarketPreferences();

  @override
  Future<MarketPreferences> getMarketPreferences() async => settings;

  @override
  Future<void> setFavorite(AssetGroup asset, bool favorite) async {
    final list = {...settings.favorites};
    if (favorite) {
      list.add(asset);
    } else {
      list.remove(asset);
    }
    settings = MarketPreferences(
      favorites: list,
      filters: settings.filters,
      panorama: settings.panorama,
    );
  }

  @override
  Future<void> saveMarketFilters(MarketFilters filters) async {
    settings = MarketPreferences(
      favorites: settings.favorites,
      filters: filters,
      panorama: settings.panorama,
    );
  }

  @override
  Future<void> savePanorama(AssetGroup asset) async {
    settings = MarketPreferences(
      favorites: settings.favorites,
      filters: settings.filters,
      panorama: asset,
    );
  }

  late final List<GeneratedSeries> _generated = const DemoDataGenerator()
      .generateAll();

  @override
  Future<StorageSummary> getStorageSummary() async => StorageSummary(
    seriesCount: _demoLoaded ? 12 : 0,
    candleCount: _demoLoaded ? 6000 : 0,
  );

  @override
  Future<List<SeriesSummary>> getSeriesSummaries() async => _demoLoaded
      ? [
          for (var i = 0; i < _generated.length; i++)
            SeriesSummary(
              series: MarketSeries(
                id: i + 1,
                key: _generated[i].series.key,
                sourceLabel: _generated[i].series.sourceLabel,
                origin: _generated[i].series.origin,
                importedAtUtc: _generated[i].series.importedAtUtc,
                provenance: _generated[i].series.provenance,
              ),
              candleCount: 500,
              firstOpenTimeMs: _generated[i].candles.first.openTimeMs,
              lastOpenTimeMs: _generated[i].candles.last.openTimeMs,
            ),
        ]
      : const [];

  @override
  Future<List<Candle>> getCandles(int seriesId) async {
    candleRequests.add(seriesId);
    return analysisOverride ?? _generated[seriesId - 1].candles;
  }

  @override
  Future<List<ImportRun>> getImportRuns(int seriesId) async => const [];

  @override
  Future<ImportPreview> previewImport(
    MarketSeries series,
    CsvParseResult parsed,
  ) async => throw UnimplementedError();

  @override
  Future<ImportCommitResult> commitImport(ImportPreview preview) async =>
      throw UnimplementedError();

  @override
  Future<int> loadDemoData() async {
    if (_demoLoaded) return 0;
    _demoLoaded = true;
    return 6000;
  }

  @override
  Future<void> deleteSeries(int seriesId) async {}

  @override
  Future<void> deleteAllDemoData() async {
    _demoLoaded = false;
  }
}
