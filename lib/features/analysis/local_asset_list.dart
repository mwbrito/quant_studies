import 'package:material_ui/material_ui.dart';

import '../../data/repositories/market_data_repository.dart';
import '../../domain/models/market_data.dart';
import 'asset_analysis_screen.dart';

typedef AssetGroup = ({String symbol, DataOrigin origin});

class LocalAssetList extends StatefulWidget {
  const LocalAssetList({
    required this.store,
    required this.title,
    required this.preferences,
    required this.openData,
    super.key,
  });

  final MarketDataStore store;
  final String title;
  final Map<AssetGroup, int> preferences;
  final VoidCallback openData;

  @override
  State<LocalAssetList> createState() => _LocalAssetListState();
}

class _LocalAssetListState extends State<LocalAssetList> {
  late Future<List<SeriesSummary>> _load = widget.store.getSeriesSummaries();

  void _refresh() => setState(() => _load = widget.store.getSeriesSummaries());

  void _open(AssetGroup group, List<MarketSeries> series) {
    final previousId = widget.preferences[group];
    final initial =
        series.where((item) => item.id == previousId).firstOrNull ??
        series
            .where((item) => item.key.interval == CandleInterval.oneHour)
            .firstOrNull ??
        series.first;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => AssetAnalysisScreen(
          store: widget.store,
          series: series,
          initial: initial,
          onSeriesChanged: (item) => widget.preferences[group] = item.id!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SeriesSummary>>(
      future: _load,
      builder: (context, snapshot) {
        final groups = <AssetGroup, List<MarketSeries>>{};
        for (final summary in snapshot.data ?? const <SeriesSummary>[]) {
          final series = summary.series;
          if (series.id == null) continue;
          final key = (symbol: series.key.symbol, origin: series.origin);
          (groups[key] ??= []).add(series);
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            if (snapshot.connectionState != ConnectionState.done)
              const Center(child: CircularProgressIndicator())
            else if (snapshot.hasError) ...[
              const Text('Não foi possível consultar os ativos locais.'),
              TextButton(
                onPressed: _refresh,
                child: const Text('Tentar novamente'),
              ),
            ] else if (groups.isEmpty) ...[
              const Text(
                'Carregue a demonstração ou importe um CSV para analisar um ativo.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: widget.openData,
                  child: const Text('Abrir Dados'),
                ),
              ),
            ] else ...[
              const Text('Ativos com histórico local'),
              for (final entry in groups.entries)
                Card(
                  child: ListTile(
                    title: Text(entry.key.symbol),
                    subtitle: Text(
                      entry.key.origin == DataOrigin.synthetic
                          ? 'Demonstração sintética'
                          : 'Dados importados',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(entry.key, entry.value),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}
