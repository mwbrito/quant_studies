import 'package:material_ui/material_ui.dart';

import '../../data/repositories/market_data_repository.dart';
import '../../domain/models/market_data.dart';
import 'analysis_chart.dart';
import 'analysis_data.dart';
import 'diagnosis_card.dart';
import 'live_analysis.dart';

class AssetAnalysisScreen extends StatefulWidget {
  const AssetAnalysisScreen({
    required this.store,
    required this.series,
    required this.initial,
    required this.onSeriesChanged,
    required this.favorite,
    required this.onToggleFavorite,
    this.unavailableInterval,
    this.initialData,
    super.key,
  });

  final MarketDataStore store;
  final List<MarketSeries> series;
  final MarketSeries initial;
  final ValueChanged<MarketSeries> onSeriesChanged;
  final bool favorite;
  final Future<void> Function(bool) onToggleFavorite;
  final CandleInterval? unavailableInterval;
  final AnalysisData? initialData;

  @override
  State<AssetAnalysisScreen> createState() => _AssetAnalysisScreenState();
}

class _AssetAnalysisScreenState extends State<AssetAnalysisScreen> {
  late MarketSeries _series = widget.initial;
  late Future<AnalysisData> _load = widget.initialData == null
      ? AnalysisData.load(widget.store, _series)
      : Future.value(widget.initialData!);
  late bool _favorite = widget.favorite;
  late CandleInterval? _unavailable = widget.unavailableInterval;
  bool _savingFavorite = false;
  bool _live = false;

  Future<void> _toggleFavorite() async {
    setState(() => _savingFavorite = true);
    try {
      await widget.onToggleFavorite(!_favorite);
      if (mounted) setState(() => _favorite = !_favorite);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível salvar o favorito.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  void _select(MarketSeries series) {
    setState(() {
      _live = false;
      _series = series;
      _unavailable = null;
      _load = AnalysisData.load(widget.store, series);
    });
    widget.onSeriesChanged(series);
  }

  void _selectInterval(CandleInterval interval) {
    if (_series.key.interval == interval) return;
    final choices = widget.series.where(
      (series) => series.key.interval == interval,
    );
    final sameSource = choices.where(
      (item) => item.key.sourceId == _series.key.sourceId,
    );
    _select(sameSource.firstOrNull ?? choices.first);
  }

  @override
  Widget build(BuildContext context) {
    final interval = _series.key.interval;
    final sources = widget.series.where(
      (series) => series.key.interval == interval,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_series.key.symbol),
        actions: [
          IconButton(
            tooltip: _favorite
                ? 'Remover dos favoritos'
                : 'Adicionar aos favoritos',
            onPressed: _savingFavorite ? null : _toggleFavorite,
            icon: Icon(_favorite ? Icons.star : Icons.star_border),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _live
            ? LiveAnalysis(
                store: widget.store,
                symbol: _series.key.symbol,
                onClose: () => setState(() => _live = false),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Text(
                    _series.origin == DataOrigin.synthetic
                        ? 'Spot · Demonstração sintética'
                        : 'Spot · Dados importados',
                  ),
                  const SizedBox(height: 8),
                  if ([
                    'BTCUSDT',
                    'ETHUSDT',
                    'SOLUSDT',
                  ].contains(_series.key.symbol))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() => _live = true),
                        icon: const Icon(Icons.show_chart),
                        label: const Text('Ao vivo · 1m'),
                      ),
                    ),
                  if (_unavailable case final requested?)
                    Text(
                      'Sem dados em ${requested.label}. Escolha um intervalo disponível.',
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final option in CandleInterval.values)
                        ChoiceChip(
                          label: Text(option.label),
                          selected: option == interval,
                          tooltip:
                              widget.series.any(
                                (item) => item.key.interval == option,
                              )
                              ? null
                              : 'Sem dados neste intervalo',
                          onSelected:
                              widget.series.any(
                                (item) => item.key.interval == option,
                              )
                              ? (_) => _selectInterval(option)
                              : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (sources.length > 1)
                    DropdownButtonFormField<int>(
                      key: ValueKey(_series.id),
                      initialValue: _series.id,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Fonte local',
                      ),
                      items: [
                        for (final source in sources)
                          DropdownMenuItem(
                            value: source.id,
                            child: Text(
                              source.sourceLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null && id != _series.id) {
                          _select(
                            sources.firstWhere((source) => source.id == id),
                          );
                        }
                      },
                    )
                  else
                    Text('Fonte local: ${_series.sourceLabel}'),
                  const SizedBox(height: 12),
                  FutureBuilder<AnalysisData>(
                    future: _load,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Column(
                          children: [
                            const Text(
                              'Não foi possível carregar a série local.',
                            ),
                            TextButton(
                              onPressed: () => _select(_series),
                              child: const Text('Tentar novamente'),
                            ),
                          ],
                        );
                      }
                      final data = snapshot.requireData;
                      if (data.candles.isEmpty) {
                        return const Text(
                          'Nenhum candle fechado disponível neste intervalo.',
                        );
                      }
                      final last = data.candles.last;
                      final end = last.openTimeMs + data.step;
                      final old =
                          data.cutoff.millisecondsSinceEpoch - end >=
                          data.step * 2;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            formatValue(last.close),
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          Text(
                            '${old ? 'Histórico antigo · ' : ''}Último fechamento '
                            '· ${formatUtc(end)}',
                          ),
                          Text(
                            'Corte da análise · ${formatUtc(data.cutoff.millisecondsSinceEpoch)}',
                          ),
                          const SizedBox(height: 12),
                          AnalysisChart(key: ObjectKey(data), data: data),
                          Text(
                            'Panorama técnico',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          DiagnosisCard(data: data),
                        ],
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }
}
