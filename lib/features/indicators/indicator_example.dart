import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/demo/demo_data_generator.dart';
import '../../domain/indicators/indicator_engine.dart';
import '../../domain/models/market_data.dart';
import '../analysis/analysis_data.dart';
import '../analysis/chart_indicators.dart';
import 'indicator_catalog.dart';

class IndicatorExample extends StatelessWidget {
  const IndicatorExample({required this.id, super.key});

  final IndicatorId id;
  static final _demo = const DemoDataGenerator().generate(
    symbol: 'EXEMPLO',
    basePrice: 100,
    interval: CandleInterval.oneHour,
  );
  static final _points = const IndicatorEngine().calculate(
    _demo.candles,
    interval: CandleInterval.oneHour,
    cutoffUtc: DateTime.fromMillisecondsSinceEpoch(
      _demo.candles.last.closeTimeMs!,
      isUtc: true,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final overlays = PriceOverlay.values.where((item) => item.guide == id);
    final overlay = overlays.firstOrNull;
    // The last 24 hourly candles form one full UTC session in the demo.
    final count = id == IndicatorId.vwap ? 24 : 48;
    final start = _points.length - count;
    final lines =
        overlay?.lines ??
        IndicatorPanel.values.firstWhere((item) => item.guide == id).lines;
    final tracks = <_Track>[
      if (overlay != null)
        (
          label: 'Fechamento',
          color: Theme.of(context).colorScheme.onSurface,
          values: [
            for (final candle in _demo.candles.skip(start)) candle.close,
          ],
        ),
      for (final line in lines)
        (
          label: line.label,
          color: line.color,
          values: [for (final point in _points.skip(start)) line.value(point)],
        ),
      if (id == IndicatorId.macd)
        (
          label: 'Histograma',
          color: chartBlue,
          values: [
            for (final point in _points.skip(start)) point.macd?.histogram,
          ],
        ),
    ];
    final guides = switch (id) {
      IndicatorId.rsi => [30.0, 50.0, 70.0],
      IndicatorId.adx => [20.0, 25.0],
      IndicatorId.macd => [0.0],
      _ => <double>[],
    };
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Exemplo sintético', style: theme.textTheme.titleMedium),
            Text('$count candles de 1h · calculado pelo motor do app'),
            const SizedBox(height: 12),
            Semantics(
              image: true,
              label:
                  'Gráfico de ${indicatorCatalog[id]!.name} com dados sintéticos. '
                  'Valores do último candle abaixo.',
              child: CustomPaint(
                key: const ValueKey('indicator-example-chart'),
                size: const Size(double.infinity, 108),
                painter: _ExamplePainter(tracks, guides, theme.colorScheme),
              ),
            ),
            const SizedBox(height: 10),
            Text('Último candle · ${formatUtc(_demo.candles.last.openTimeMs)}'),
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (final track in tracks)
                  Text(
                    '${track.label} ${formatValue(track.values.last)}',
                    style: TextStyle(color: track.color),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

typedef _Track = ({String label, Color color, List<double?> values});

class _ExamplePainter extends CustomPainter {
  const _ExamplePainter(this.tracks, this.guides, this.scheme);

  final List<_Track> tracks;
  final List<double> guides;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      ...guides,
      for (final track in tracks) ...track.values.whereType<double>(),
    ];
    if (values.isEmpty) return;
    final min = values.reduce(math.min);
    final max = values.reduce(math.max);
    const top = 8.0;
    final bottom = size.height - 8;
    final right = math.max(1.0, size.width - 54);
    double y(double value) => min == max
        ? (top + bottom) / 2
        : bottom - (value - min) / (max - min) * (bottom - top);

    final grid = Paint()..color = scheme.outlineVariant;
    for (final value in guides.isEmpty ? {min, max} : guides) {
      final row = y(value);
      canvas.drawLine(Offset(0, row), Offset(right, row), grid);
      final label = TextPainter(
        text: TextSpan(
          text: formatValue(value),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: 49);
      label.paint(canvas, Offset(right + 4, row - label.height / 2));
      label.dispose();
    }
    for (final track in tracks) {
      final path = Path();
      var connected = false;
      for (var i = 0; i < track.values.length; i++) {
        final value = track.values[i];
        if (value == null) {
          connected = false;
          continue;
        }
        final x = i / math.max(1, track.values.length - 1) * right;
        if (connected) {
          path.lineTo(x, y(value));
        } else {
          path.moveTo(x, y(value));
          connected = true;
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = track.color,
      );
    }
  }

  @override
  bool shouldRepaint(_ExamplePainter oldDelegate) => true;
}
