import 'package:crypto_indicator_lab/data/demo/demo_data_generator.dart';
import 'package:crypto_indicator_lab/data/import/csv_candle_parser.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the four tabs and switches between placeholder sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      CryptoIndicatorLabApp(repository: _FakeMarketDataStore()),
    );

    expect(find.text('Crypto Indicator Lab'), findsOneWidget);
    expect(find.text('Início'), findsNWidgets(2));
    expect(find.text('Mercado'), findsOneWidget);
    expect(find.text('Indicadores'), findsOneWidget);
    expect(find.text('Dados'), findsOneWidget);

    await tester.tap(find.text('Indicadores'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Estrutura inicial do aplicativo. Esta seção será '
        'implementada em uma etapa futura do roadmap.',
      ),
      findsOneWidget,
    );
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
}

class _FakeMarketDataStore implements MarketDataStore {
  bool _demoLoaded = false;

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
  Future<List<Candle>> getCandles(int seriesId) async => const [];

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
