import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'analysis_data.dart';

class MarketSparkline extends CustomPainter {
  MarketSparkline(this.data, this.color);

  final AnalysisData data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final last = data.candles.length - 1;
    final firstSlot = math.max(0, data.slot(last) - 31);
    final first = data.lowerBound(firstSlot);
    final span = math.max(1, data.slot(last) - firstSlot);
    var min = double.infinity;
    var max = 0.0;
    for (var i = first; i <= last; i++) {
      min = math.min(min, data.candles[i].close);
      max = math.max(max, data.candles[i].close);
    }
    final ink = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    Offset? prior;
    for (var i = first; i <= last; i++) {
      final close = data.candles[i].close;
      final ratio = max == min ? 0.5 : (close - min) / (max - min);
      final point = Offset(
        2 + (size.width - 4) * (data.slot(i) - firstSlot) / span,
        2 + (size.height - 4) * (1 - ratio),
      );
      if (prior != null && data.slot(i) - data.slot(i - 1) == 1) {
        canvas.drawLine(prior, point, ink);
      } else {
        canvas.drawCircle(point, 1.4, ink);
      }
      prior = point;
    }
  }

  @override
  bool shouldRepaint(MarketSparkline oldDelegate) =>
      data != oldDelegate.data || color != oldDelegate.color;
}
