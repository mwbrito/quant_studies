import 'package:material_ui/material_ui.dart';

import '../../data/download/live_candles.dart';
import '../../data/download/quick_options.dart';
import '../../data/repositories/market_data_repository.dart';
import '../../domain/models/market_data.dart';
import 'analysis_chart.dart';
import 'analysis_data.dart';
import 'diagnosis_card.dart';

class LiveAnalysis extends StatefulWidget {
  const LiveAnalysis({
    required this.store,
    required this.symbol,
    required this.onClose,
    super.key,
  });
  final MarketDataStore store;
  final String symbol;
  final VoidCallback onClose;

  @override
  State<LiveAnalysis> createState() => _LiveAnalysisState();
}

class _LiveAnalysisState extends State<LiveAnalysis>
    with WidgetsBindingObserver {
  LiveCandles? _session;
  AnalysisData? _closed;
  Candle? _open;
  DateTime? _updated;
  String _status = 'Carregando candles de 1 minuto…';
  bool _running = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    _session?.stop();
    final generation = ++_generation;
    final session = LiveCandles(widget.store);
    _session = session;
    setState(() {
      _running = true;
      _status = 'Carregando candles de 1 minuto…';
      _open = null;
      _updated = null;
    });
    try {
      await BinanceCatalog().validate(widget.symbol, appendUsdt: false);
      if (!mounted || generation != _generation) return;
      await session.start(
        symbol: widget.symbol,
        onUpdate: (history, open, updated) {
          if (!mounted || generation != _generation) return;
          // Stream updates reuse the same list; indicators change only on a close.
          if (!identical(history, _history)) {
            _history = history;
            final series = MarketSeries(
              key: SeriesKey(
                symbol: widget.symbol,
                interval: CandleInterval.oneMinute,
                sourceId: LiveCandles.sourceId,
              ),
              sourceLabel: 'Binance Spot · API',
              origin: DataOrigin.csv,
              importedAtUtc: DateTime.now().toUtc(),
            );
            final cutoff = DateTime.now().toUtc();
            _closed =
                _closed?.appendClosedSegment(history, cutoffUtc: cutoff) ??
                AnalysisData.fromCandles(series, history, cutoffUtc: cutoff);
          }
          setState(() {
            _open = open;
            _updated = updated ?? _updated;
            _status = updated == null
                ? 'Conectado · aguardando atualização'
                : 'Ao vivo · Binance Spot';
          });
        },
        onDisconnected: (error) {
          if (!mounted || generation != _generation) return;
          setState(() {
            _running = false;
            _status = error == null ? 'Desconectado' : 'Desconectado · $error';
          });
        },
      );
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _running = false;
          _status = 'Não foi possível conectar: $error';
        });
      }
    }
  }

  List<Candle>? _history;

  void _stop() {
    _generation++;
    _session?.stop();
    _session = null;
    if (mounted) {
      setState(() {
        _running = false;
        _status = 'Desconectado';
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _running) _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _session?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final closed = _closed;
    final open = _open;
    final chart = closed != null && open != null
        ? closed.withOpenCandle(open)
        : closed;
    final current =
        open?.close ??
        (closed?.candles.isNotEmpty == true
            ? closed!.candles.last.close
            : null);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: widget.onClose,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Histórico local'),
            ),
            OutlinedButton.icon(
              onPressed: _running ? _stop : _start,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'Desligar ao vivo' : 'Ativar ao vivo'),
            ),
          ],
        ),
        Text(
          'Binance Spot · 1 minuto',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(_status),
        if (_updated != null)
          Text(
            'Última atualização · ${formatUtc(_updated!.millisecondsSinceEpoch)}',
          ),
        if (current != null)
          Text(
            formatValue(current),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        if (!_running && current != null)
          const Text('Último valor recebido · pode estar desatualizado'),
        if (_running && closed == null)
          const Center(child: CircularProgressIndicator()),
        if (chart != null && chart.candles.isNotEmpty) ...[
          if (open != null)
            const Text(
              'Último candle em formação · indicadores usam candles fechados',
            ),
          AnalysisChart(
            data: chart,
            openTimeMs: open?.openTimeMs,
            onOpenGuide: _stop,
          ),
          Text(
            'Panorama técnico · candles fechados',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (closed != null && closed.candles.isNotEmpty)
            DiagnosisCard(data: closed),
        ],
      ],
    );
  }
}
