import 'package:material_ui/material_ui.dart';

import '../../data/repositories/market_data_repository.dart';
import '../../domain/analytics/market_diagnostics.dart';
import '../../domain/models/market_data.dart';
import '../../domain/models/market_preferences.dart';
import 'analysis_data.dart';
import 'asset_analysis_screen.dart';
import 'chart_indicators.dart';
import 'diagnosis_card.dart';
import 'market_snapshot.dart';
import 'market_sparkline.dart';

class LocalAssetList extends StatefulWidget {
  const LocalAssetList({
    required this.store,
    required this.title,
    required this.preferences,
    required this.openData,
    required this.isMarket,
    super.key,
  });

  final MarketDataStore store;
  final String title;
  final Map<AssetGroup, int> preferences;
  final VoidCallback openData;
  final bool isMarket;

  @override
  State<LocalAssetList> createState() => _LocalAssetListState();
}

class _LocalAssetListState extends State<LocalAssetList> {
  late Future<List<MarketSnapshot>> _load = _reload();
  MarketPreferences _settings = const MarketPreferences();
  String _query = '';
  final _searchController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<MarketSnapshot>> _reload() async {
    final settings = await widget.store.getMarketPreferences();
    if (mounted) _settings = settings;
    return MarketSnapshot.load(
      widget.store,
      widget.preferences,
      widget.isMarket ? settings.filters.interval : null,
    );
  }

  void _refresh() {
    final next = _reload();
    setState(() {
      _load = next;
    });
  }

  Future<void> _save(
    Future<void> Function() action, {
    bool reload = false,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
      if (!mounted) return;
      if (reload) {
        _refresh();
      } else {
        final settings = await widget.store.getMarketPreferences();
        if (mounted) setState(() => _settings = settings);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível salvar a alteração.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _open(MarketSnapshot row) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => AssetAnalysisScreen(
          store: widget.store,
          series: row.series,
          initial: row.selected,
          initialData: widget.isMarket ? null : row.data,
          unavailableInterval: row.data == null
              ? _settings.filters.interval
              : null,
          favorite: _settings.favorites.contains(row.asset),
          onToggleFavorite: (favorite) =>
              widget.store.setFavorite(row.asset, favorite),
          onSeriesChanged: (item) => widget.preferences[row.asset] = item.id!,
        ),
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MarketSnapshot>>(
      future: _load,
      builder: (context, snapshot) {
        if (widget.isMarket &&
            snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError &&
            snapshot.requireData.isNotEmpty) {
          return _marketList(snapshot.requireData);
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            if (widget.isMarket)
              _marketFilters(snapshot.connectionState != ConnectionState.done),
            if (snapshot.connectionState != ConnectionState.done)
              const Center(child: CircularProgressIndicator())
            else if (snapshot.hasError) ...[
              const Text('Não foi possível consultar os ativos locais.'),
              TextButton(
                onPressed: _refresh,
                child: const Text('Tentar novamente'),
              ),
            ] else if (snapshot.requireData.isEmpty) ...[
              const Text(
                'Carregue a demonstração ou importe um CSV para analisar um ativo.',
              ),
              Wrap(
                spacing: 10,
                children: [
                  FilledButton(
                    onPressed: widget.openData,
                    child: const Text('Abrir Dados'),
                  ),
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => _save(() async {
                            await widget.store.loadDemoData();
                          }, reload: true),
                    child: const Text('Carregar demonstração'),
                  ),
                ],
              ),
            ] else if (!widget.isMarket)
              ..._home(snapshot.requireData),
          ],
        );
      },
    );
  }

  Widget _marketFilters(bool loading) {
    final current = _settings.filters;
    final blocked = loading || _saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          decoration: const InputDecoration(
            labelText: 'Buscar ativo',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) =>
              setState(() => _query = value.trim().toUpperCase()),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final interval in CandleInterval.standard)
              ChoiceChip(
                label: Text(interval.label),
                selected: interval == current.interval,
                onSelected: blocked || interval == current.interval
                    ? null
                    : (_) => _save(
                        () => widget.store.saveMarketFilters((
                          interval: interval,
                          favoritesOnly: current.favoritesOnly,
                        )),
                        reload: true,
                      ),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final favoritesOnly in [false, true])
              ChoiceChip(
                label: Text(favoritesOnly ? 'Favoritos' : 'Todos'),
                selected: current.favoritesOnly == favoritesOnly,
                onSelected: blocked || favoritesOnly == current.favoritesOnly
                    ? null
                    : (_) => _save(
                        () => widget.store.saveMarketFilters((
                          interval: current.interval,
                          favoritesOnly: favoritesOnly,
                        )),
                      ),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _marketList(List<MarketSnapshot> rows) {
    final shown = rows
        .where(
          (row) =>
              row.asset.symbol.contains(_query) &&
              (!_settings.filters.favoritesOnly ||
                  _settings.favorites.contains(row.asset)),
        )
        .toList();
    final counts = {for (final trend in Trend.values) trend: 0};
    for (final row in shown) {
      counts.update(row.trend, (count) => count + 1);
    }
    final header = <Widget>[
      Text(widget.title, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 10),
      _marketFilters(false),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final entry in counts.entries)
                if (entry.key != Trend.unknown || entry.value > 0)
                  Text('${entry.key.label} ${entry.value}'),
            ],
          ),
        ),
      ),
      if (shown.isEmpty)
        const Text('Nenhum ativo com os filtros selecionados.'),
    ];
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: header.length + shown.length,
      itemBuilder: (context, index) => index < header.length
          ? header[index]
          : _row(shown[index - header.length]),
    );
  }

  List<Widget> _home(List<MarketSnapshot> rows) {
    final favoriteRows = rows
        .where((row) => _settings.favorites.contains(row.asset))
        .toList();
    final candidates = favoriteRows.isEmpty ? rows : favoriteRows;
    final panorama =
        candidates
            .where((row) => row.asset == _settings.panorama && row.hasCandles)
            .firstOrNull ??
        candidates.where((row) => row.hasCandles).firstOrNull;
    final highlights = rows
        .where(
          (row) =>
              row.hasCandles &&
              (row.asset.symbol == 'BTCUSDT' || row.asset.symbol == 'ETHUSDT'),
        )
        .toList();
    return [
      if (highlights.isNotEmpty)
        for (final row in highlights) _row(row),
      if (panorama != null) ...[
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Panorama técnico'),
          subtitle: Text(
            '${panorama.asset.symbol} · ${originLabel(panorama.asset.origin)}\n'
            '${panorama.selected.key.interval.label} · ${_reference(panorama.data!)}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(panorama),
        ),
        SizedBox(
          height: 62,
          child: CustomPaint(
            painter: MarketSparkline(panorama.data!, chartMint),
          ),
        ),
        DiagnosisCard(data: panorama.data!),
      ],
      const SizedBox(height: 12),
      Text('Favoritos', style: Theme.of(context).textTheme.titleLarge),
      if (favoriteRows.isEmpty)
        const Text('Marque a estrela de um ativo para acompanhá-lo aqui.'),
      for (final row in favoriteRows) _row(row, selectPanorama: true),
      if (highlights.isEmpty && favoriteRows.isEmpty)
        for (final row in rows) _row(row),
    ];
  }

  Widget _row(MarketSnapshot row, {bool selectPanorama = false}) {
    final data = row.data;
    final isFavorite = _settings.favorites.contains(row.asset);
    final color = switch (row.trend) {
      Trend.up => chartMint,
      Trend.down => chartRed,
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    final change = row.change;
    final changeText = change == null
        ? '24h N/D'
        : '24h ${change > 0 ? '+' : ''}${formatValue(change)}%';
    return Card(
      child: ListTile(
        title: Text(row.asset.symbol),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${originLabel(row.asset.origin)} · ${row.selected.sourceLabel == 'Demonstração sintética' ? row.selected.key.interval.label : row.selected.sourceLabel}',
            ),
            if (data != null && row.hasCandles) ...[
              Text('${formatValue(data.candles.last.close)} · $changeText'),
              Text(_reference(data)),
              if (widget.isMarket)
                Text(row.trend.label, style: TextStyle(color: color)),
              SizedBox(
                width: 94,
                height: 26,
                child: CustomPaint(painter: MarketSparkline(data, color)),
              ),
            ] else
              Text(
                data == null
                    ? 'Sem dados em ${_settings.filters.interval.label}'
                    : 'Sem candles fechados',
              ),
          ],
        ),
        trailing: IconButton(
          tooltip: isFavorite
              ? 'Remover dos favoritos'
              : 'Adicionar aos favoritos',
          icon: Icon(isFavorite ? Icons.star : Icons.star_border),
          onPressed: _saving
              ? null
              : () => _save(
                  () => widget.store.setFavorite(row.asset, !isFavorite),
                ),
        ),
        onTap: selectPanorama && row.hasCandles
            ? () => _save(() => widget.store.savePanorama(row.asset))
            : () => _open(row),
      ),
    );
  }

  String _reference(AnalysisData data) =>
      formatUtc(data.candles.last.openTimeMs + data.step);
}
