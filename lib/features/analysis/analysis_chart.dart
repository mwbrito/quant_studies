import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/models/market_data.dart';
import '../indicators/indicator_catalog.dart';
import '../indicators/indicator_guide_screen.dart';
import 'analysis_chart_painter.dart';
import 'analysis_data.dart';
import 'chart_aggregation.dart';
import 'chart_indicators.dart';

class AnalysisChart extends StatefulWidget {
  const AnalysisChart({
    required this.data,
    this.openTimeMs,
    this.onOpenGuide,
    super.key,
  });
  final AnalysisData data;
  final int? openTimeMs;
  final VoidCallback? onOpenGuide;

  @override
  State<AnalysisChart> createState() => _AnalysisChartState();
}

class _AnalysisChartState extends State<AnalysisChart> {
  AnalysisData get _data => widget.data;
  int get _slots => _data.slot(_data.candles.length - 1) + 1;
  int get _minimum => math.min(8, _slots);
  int get _maximum => _slots;
  late int _count = math.min(48, _slots);
  late int _start = _slots - _count;
  int? _selected;
  var _overlay = PriceOverlay.averages;
  var _panel = IndicatorPanel.rsi;
  var _gestureCount = 0;
  var _gestureAnchor = 0.0;
  var _gapSelected = false;
  AnalysisData? _cachedData;
  ChartResolution? _cachedResolution;
  int? _cachedOpenTime;
  List<ChartGroup>? _cachedGroups;

  List<ChartGroup> _groupsFor(ChartResolution resolution) {
    if (!identical(_cachedData, _data) ||
        _cachedResolution != resolution ||
        _cachedOpenTime != widget.openTimeMs) {
      final prior = _cachedData;
      final oldGroups = _cachedGroups;
      final canUpdateLast =
          prior != null &&
          _data.closedBase != null &&
          identical(prior.closedBase, _data.closedBase) &&
          _cachedResolution == resolution &&
          _cachedOpenTime == widget.openTimeMs &&
          oldGroups != null &&
          oldGroups.isNotEmpty;
      final groups = canUpdateLast
          ? [
              ...oldGroups.take(oldGroups.length - 1),
              ...aggregateChart(
                _data,
                resolution,
                openTimeMs: widget.openTimeMs,
                startIndex: oldGroups.last.firstIndex,
              ),
            ]
          : aggregateChart(_data, resolution, openTimeMs: widget.openTimeMs);
      _cachedData = _data;
      _cachedResolution = resolution;
      _cachedOpenTime = widget.openTimeMs;
      _cachedGroups = groups;
    }
    return _cachedGroups!;
  }

  @override
  void didUpdateWidget(covariant AnalysisChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSlots = oldWidget.data.slot(oldWidget.data.candles.length - 1) + 1;
    final followEnd = _start + _count >= oldSlots;
    _count = _count.clamp(_minimum, _maximum);
    _start = followEnd ? _slots - _count : _start.clamp(0, _slots - _count);
    if (_selected != null && _selected! >= _data.candles.length) {
      _selected = null;
    }
  }

  void _move(int start, int count) {
    setState(() {
      _count = count.clamp(_minimum, _maximum);
      _start = start.clamp(0, _slots - _count);
      _gapSelected = false;
      final selected = _selected;
      if (selected != null &&
          (_data.slot(selected) < _start ||
              _data.slot(selected) >= _start + _count)) {
        _selected = null;
      }
    });
  }

  void _zoom(double factor) {
    final count = (_count * factor).round().clamp(_minimum, _maximum);
    _move(_start + ((_count - count) / 2).round(), count);
  }

  void _inspectAdjacent(int delta, List<ChartGroup> groups) {
    final current = _selected ?? _data.candles.length - 1;
    final currentGroup = groupAt(groups, _data.candles[current].openTimeMs);
    if (currentGroup == null) return;
    final groupIndex = groupIndexAt(groups, _data.candles[current].openTimeMs);
    final next = groupIndex + delta;
    if (next < 0 || next >= groups.length) return;
    final index = groups[next].lastIndex;
    final slot = _data.slot(index);
    if (slot < _start || slot >= _start + _count) {
      _move(slot - _count ~/ 2, _count);
    }
    setState(() {
      _gapSelected = false;
      _selected = index;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildChart(context, constraints.maxWidth),
  );

  Widget _buildChart(BuildContext context, double availableWidth) {
    final index = _selected ?? _data.candles.length - 1;
    final width = math.max(
      1.0,
      availableWidth - 16 - AnalysisChartPainter.axisWidth,
    );
    final resolution = ChartResolution.choose(
      _data.step,
      _count * _data.step,
      width,
    );
    final groups = _groupsFor(resolution);
    final currentGroup = groupAt(groups, _data.candles[index].openTimeMs)!;
    final currentGroupIndex = groupIndexAt(
      groups,
      _data.candles[index].openTimeMs,
    );
    final overlayLines = _overlay.lines;
    final panelLines = _panel.lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          children: [
            for (final overlay in PriceOverlay.values)
              ChoiceChip(
                label: Text(overlay.label),
                selected: overlay == _overlay,
                onSelected: (_) => setState(() => _overlay = overlay),
              ),
          ],
        ),
        Text(
          'Dados: ${_data.series.key.interval.label} · Candles exibidos: ${resolution == ChartResolution.original ? _data.series.key.interval.label : resolution.label} · Indicadores: ${_data.series.key.interval.label}',
        ),
        Wrap(
          spacing: 12,
          children: [
            _legend(
              overlayLines,
              _overlay == PriceOverlay.vwap ? ['VWAP aprox.'] : const [],
            ),
            Text(
              _overlay == PriceOverlay.vwap &&
                      _data.series.key.interval == CandleInterval.oneDay
                  ? 'VWAP N/D no intervalo diário'
                  : 'Escala de tempo em UTC',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final panel in IndicatorPanel.values)
              ChoiceChip(
                label: Text(panel.label),
                selected: panel == _panel,
                onSelected: (_) => setState(() => _panel = panel),
              ),
          ],
        ),
        _legend(
          panelLines,
          _panel == IndicatorPanel.macd ? ['Histograma'] : const [],
        ),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = math.max(
                  1.0,
                  constraints.maxWidth - AnalysisChartPainter.axisWidth,
                );
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final x = details.localPosition.dx;
                    if (x < 0 || x >= width) return;
                    final slot = _start + (x / width * _count).floor();
                    final time =
                        _data.candles.first.openTimeMs + slot * _data.step;
                    final group = groupAt(groups, time);
                    setState(() {
                      _gapSelected = group == null;
                      _selected = group?.lastIndex;
                    });
                  },
                  onScaleStart: (details) {
                    _gestureCount = _count;
                    _gestureAnchor =
                        _start + details.localFocalPoint.dx / width * _count;
                  },
                  onScaleUpdate: (details) {
                    if (details.scale <= 0) return;
                    final count = (_gestureCount / details.scale).round().clamp(
                      _minimum,
                      _maximum,
                    );
                    final start =
                        _gestureAnchor -
                        details.localFocalPoint.dx / width * count;
                    _move(start.round(), count);
                  },
                  child: CustomPaint(
                    key: const ValueKey('analysis-chart'),
                    size: Size(
                      constraints.maxWidth,
                      AnalysisChartPainter.height,
                    ),
                    painter: AnalysisChartPainter(
                      data: _data,
                      start: _start,
                      count: _count,
                      selected: _selected,
                      overlay: _overlay,
                      panel: _panel,
                      scheme: Theme.of(context).colorScheme,
                      groups: groups,
                      openTimeMs: widget.openTimeMs,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            IconButton(
              tooltip: 'Período anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: _start > 0
                  ? () => _move(_start - _count ~/ 2, _count)
                  : null,
            ),
            IconButton(
              tooltip: 'Reduzir zoom',
              icon: const Icon(Icons.zoom_out),
              onPressed: _count < _maximum ? () => _zoom(1.5) : null,
            ),
            IconButton(
              tooltip: 'Ampliar zoom',
              icon: const Icon(Icons.zoom_in),
              onPressed: _count > _minimum ? () => _zoom(0.67) : null,
            ),
            IconButton(
              tooltip: 'Período seguinte',
              icon: const Icon(Icons.chevron_right),
              onPressed: _start + _count < _slots
                  ? () => _move(_start + _count ~/ 2, _count)
                  : null,
            ),
            IconButton(
              tooltip: 'Voltar ao fim',
              icon: const Icon(Icons.last_page),
              onPressed: () => _move(_slots - _count, _count),
            ),
            IconButton(
              tooltip: 'Ver todo o histórico',
              icon: const Icon(Icons.fit_screen),
              onPressed: () => _move(0, _slots),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.chevron_left),
              label: const Text('Candle anterior'),
              onPressed: currentGroupIndex > 0
                  ? () => _inspectAdjacent(-1, groups)
                  : null,
            ),
            TextButton.icon(
              icon: const Icon(Icons.chevron_right),
              label: const Text('Candle seguinte'),
              onPressed: currentGroupIndex < groups.length - 1
                  ? () => _inspectAdjacent(1, groups)
                  : null,
            ),
          ],
        ),
        if (_gapSelected)
          const Text('Nenhum candle neste horário.')
        else
          _inspection(currentGroup, overlayLines, panelLines),
        TextButton.icon(
          onPressed: _openGuide,
          icon: const Icon(Icons.info_outline),
          label: const Text('Como ler os indicadores'),
        ),
      ],
    );
  }

  Future<void> _openGuide() async {
    widget.onOpenGuide?.call();
    final id = await showDialog<IndicatorId>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Indicadores do gráfico'),
        children: [
          for (final guide in [_overlay.guide, _panel.guide])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, guide),
              child: Text(indicatorCatalog[guide]!.name),
            ),
        ],
      ),
    );
    if (id != null && mounted) await openIndicatorGuide(context, id);
  }

  Widget _legend(List<ChartLine> lines, List<String> extras) => Wrap(
    spacing: 10,
    runSpacing: 4,
    children: [
      for (final line in lines)
        Text(line.label, style: TextStyle(color: line.color)),
      for (final extra in extras)
        Text(extra, style: const TextStyle(color: chartGold)),
    ],
  );

  Widget _inspection(
    ChartGroup group,
    List<ChartLine> overlayLines,
    List<ChartLine> panelLines,
  ) {
    final candle = group.candle;
    if (candle == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Período incompleto ou com lacunas · ${formatUtc(group.startMs)} – ${formatUtc(group.endMs)} · candle indisponível.',
          ),
        ),
      );
    }
    final pointIndex = group.provisional
        ? group.lastIndex - 1
        : group.lastIndex;
    final point = pointIndex >= group.firstIndex
        ? _data.points[pointIndex]
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${group.provisional
                  ? 'Candle em formação'
                  : _selected == null
                  ? 'Último candle'
                  : 'Candle selecionado'}'
              ' · ${formatUtc(candle.openTimeMs)}',
            ),
            if (group.endMs - group.startMs > _data.step)
              Text(
                'Período até ${formatUtc(group.endMs)} · ${group.provisional ? 'provisório' : 'completo'}',
              ),
            const SizedBox(height: 6),
            if (point != null)
              Text(
                'Indicadores ${_data.series.key.interval.label} · ${formatUtc(point.openTimeMs)}',
              ),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text('Abertura ${formatValue(candle.open)}'),
                Text('Máxima ${formatValue(candle.high)}'),
                Text('Mínima ${formatValue(candle.low)}'),
                Text('Fechamento ${formatValue(candle.close)}'),
                Text('Volume ${formatValue(candle.volumeBase)}'),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (final line in [...overlayLines, ...panelLines])
                  Text(
                    '${line.label == 'VWAP' && point?.vwap?.approximate == true ? 'VWAP aprox.' : line.label} ${formatValue(point == null ? null : line.value(point))}',
                  ),
                if (_panel == IndicatorPanel.macd)
                  Text('Histograma ${formatValue(point?.macd?.histogram)}'),
                if (_panel == IndicatorPanel.atr)
                  Text('ATR% ${formatValue(point?.atr?.percent)}'),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'N/D indica dados insuficientes ou cálculo indisponível.',
            ),
          ],
        ),
      ),
    );
  }
}
