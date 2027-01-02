import '../../data/repositories/market_data_repository.dart';
import '../../domain/analytics/market_diagnostics.dart';
import '../../domain/models/market_data.dart';
import '../../domain/models/market_preferences.dart';
import 'analysis_data.dart';

class _CachedAnalysis {
  const _CachedAnalysis(this.version, this.cutoffSlot, this.data);
  final int version;
  final int cutoffSlot;
  final AnalysisData data;
}

class MarketSnapshot {
  MarketSnapshot(this.asset, this.series, this.selected, this.data)
    : trend = data == null || data.candles.isEmpty
          ? Trend.unknown
          : diagnose(data.candles.last.close, data.points).trend,
      change = data == null ? null : change24Hours(data.candles);

  final AssetGroup asset;
  final List<MarketSeries> series;
  final MarketSeries selected;
  final AnalysisData? data;
  final Trend trend;
  final double? change;

  bool get hasCandles => data?.candles.isNotEmpty ?? false;
  static final _cache = Expando<Map<(int, bool), _CachedAnalysis>>();

  static Future<AnalysisData> _loadAnalysis(
    MarketDataStore store,
    MarketSeries series,
    DateTime cutoff,
    bool trendOnly,
  ) async {
    if (store is! SeriesVersionStore) {
      return AnalysisData.load(
        store,
        series,
        cutoffUtc: cutoff,
        trendOnly: trendOnly,
      );
    }
    final versionStore = store as SeriesVersionStore;
    final id = series.id!;
    final version = versionStore.seriesVersion(id);
    final slot =
        cutoff.millisecondsSinceEpoch ~/
        series.key.interval.duration.inMilliseconds;
    final entries = _cache[store] ??= {};
    final key = (id, trendOnly);
    final cached = entries[key];
    if (cached != null &&
        cached.version == version &&
        cached.cutoffSlot == slot) {
      return cached.data;
    }
    final data = await AnalysisData.load(
      store,
      series,
      cutoffUtc: cutoff,
      trendOnly: trendOnly,
    );
    if (versionStore.seriesVersion(id) == version) {
      if (entries.length >= 8 && !entries.containsKey(key)) {
        entries.remove(entries.keys.first);
      }
      entries[key] = _CachedAnalysis(version, slot, data);
    }
    return data;
  }

  static Future<List<MarketSnapshot>> load(
    MarketDataStore store,
    Map<AssetGroup, int> preferred,
    CandleInterval? interval,
  ) async {
    final cutoff = DateTime.now().toUtc();
    final grouped = <AssetGroup, List<MarketSeries>>{};
    for (final summary in await store.getSeriesSummaries()) {
      final series = summary.series;
      if (series.id == null) continue;
      final asset = (symbol: series.key.symbol, origin: series.origin);
      (grouped[asset] ??= []).add(series);
    }
    return Future.wait(
      grouped.entries.map((entry) async {
        final series = entry.value;
        final prior = series
            .where((item) => item.id == preferred[entry.key])
            .firstOrNull;
        final intervalSeries = series.where(
          (item) => item.key.interval == interval,
        );
        final selected = interval == null
            ? prior ??
                  series
                      .where(
                        (item) => item.key.interval == CandleInterval.oneHour,
                      )
                      .firstOrNull ??
                  series.first
            : intervalSeries
                      .where((item) => item.key.sourceId == prior?.key.sourceId)
                      .firstOrNull ??
                  intervalSeries.firstOrNull ??
                  prior ??
                  series.first;
        final data = interval == null || selected.key.interval == interval
            ? await _loadAnalysis(store, selected, cutoff, interval != null)
            : null;
        return MarketSnapshot(entry.key, series, selected, data);
      }),
    );
  }
}

String originLabel(DataOrigin origin) => origin == DataOrigin.synthetic
    ? 'Demonstração sintética'
    : 'Dados importados';
