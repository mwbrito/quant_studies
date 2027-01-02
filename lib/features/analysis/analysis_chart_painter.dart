import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'analysis_data.dart';
import 'chart_aggregation.dart';
import 'chart_indicators.dart';

class AnalysisChartPainter extends CustomPainter {
  AnalysisChartPainter({
    required this.data,
    required this.start,
    required this.count,
    required this.selected,
    required this.overlay,
    required this.panel,
    required this.scheme,
    required this.groups,
    this.openTimeMs,
  });

  static const axisWidth = 70.0;
  static const priceHeight = 198.0;
  static const volumeHeight = 52.0;
  static const panelHeight = 102.0;
  static const panelTop = priceHeight + volumeHeight + 27;
  static const height = panelTop + panelHeight;

  final AnalysisData data;
  final int start;
  final int count;
  final int? selected;
  final PriceOverlay overlay;
  final IndicatorPanel panel;
  final ColorScheme scheme;
  final List<ChartGroup> groups;
  final int? openTimeMs;

  @override
  void paint(Canvas canvas, Size size) {
    final width = math.max(1.0, size.width - axisWidth);
    final slotWidth = width / count;
    final first = data.lowerBound(start);
    final end = data.lowerBound(start + count);
    final overlayLines = overlay.lines;
    final panelLines = panel.lines;
    final price = _Range();
    final oscillator = _Range();
    var maxVolume = 0.0;
    if (panel == IndicatorPanel.rsi || panel == IndicatorPanel.adx) {
      oscillator
        ..add(0)
        ..add(100);
    } else if (panel == IndicatorPanel.macd) {
      oscillator.add(0);
    }
    for (var i = first; i < end; i++) {
      for (final line in overlayLines) {
        price.add(line.value(data.points[i]));
      }
      for (final line in panelLines) {
        oscillator.add(line.value(data.points[i]));
      }
      if (panel == IndicatorPanel.macd) {
        oscillator.add(data.points[i].macd?.histogram);
      }
    }
    final windowStart = data.candles.first.openTimeMs + start * data.step;
    final windowEnd = windowStart + count * data.step;
    for (final group in groups) {
      if (group.endMs <= windowStart || group.startMs >= windowEnd) continue;
      final candle = group.candle;
      if (candle == null) continue;
      price
        ..add(candle.high)
        ..add(candle.low);
      maxVolume = math.max(maxVolume, candle.volumeBase);
    }

    final grid = Paint()..color = scheme.outlineVariant;
    final ink = Paint()..strokeWidth = 1.2;
    final textColor = scheme.onSurfaceVariant;
    double x(int i) => (data.slot(i) - start + 0.5) * slotWidth;
    double priceY(double value) => price.y(value, 8, priceHeight - 8);
    double panelY(double value) =>
        oscillator.y(value, panelTop + 4, height - 4);

    _grid(canvas, width, 8, priceHeight - 8, price, textColor, grid);
    _grid(canvas, width, panelTop + 4, height - 4, oscillator, textColor, grid);
    canvas.drawLine(
      const Offset(0, priceHeight),
      Offset(width, priceHeight),
      grid,
    );
    _label(
      canvas,
      'Volume',
      Offset(width + 4, priceHeight + 4),
      textColor,
      axisWidth - 5,
    );
    if (maxVolume > 0) {
      _label(
        canvas,
        formatValue(maxVolume),
        Offset(width + 4, priceHeight + 20),
        textColor,
        axisWidth - 5,
      );
    }
    final timeLabels = width < 220 ? 2 : 3;
    for (var tick = 0; tick < timeLabels; tick++) {
      final left = width * tick / timeLabels;
      final slot = start + (count * tick / timeLabels).floor();
      final epoch = data.candles.first.openTimeMs + slot * data.step;
      _label(
        canvas,
        formatUtc(epoch, compact: true),
        Offset(left, priceHeight + volumeHeight + 4),
        textColor,
        width / timeLabels - 3,
      );
    }
    if (first == end &&
        !groups.any(
          (group) => group.endMs > windowStart && group.startMs < windowEnd,
        )) {
      _label(
        canvas,
        'Sem candles neste trecho',
        Offset(8, priceHeight / 2),
        textColor,
        width - 16,
      );
      return;
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, width, height));
    for (final group in groups) {
      if (group.endMs <= windowStart || group.startMs >= windowEnd) continue;
      final left = (group.startMs - windowStart) / (count * data.step) * width;
      final right = (group.endMs - windowStart) / (count * data.step) * width;
      final center = (left + right) / 2;
      final bodyWidth = (right - left) * 0.62;
      final candle = group.candle;
      if (candle == null) {
        canvas.drawRect(
          Rect.fromLTRB(left, 0, right, priceHeight + volumeHeight),
          Paint()..color = scheme.outline.withValues(alpha: 0.15),
        );
        continue;
      }
      ink.color = candle.close >= candle.open ? chartMint : chartRed;
      if (group.provisional) {
        ink.color = ink.color.withValues(alpha: 0.5);
      }
      canvas.drawLine(
        Offset(center, priceY(candle.high)),
        Offset(center, priceY(candle.low)),
        ink,
      );
      final open = priceY(candle.open);
      final close = priceY(candle.close);
      canvas.drawRect(
        Rect.fromLTWH(
          center - bodyWidth / 2,
          math.min(open, close),
          bodyWidth,
          math.max(1, (open - close).abs()),
        ),
        ink,
      );
      if (maxVolume > 0) {
        final length = (candle.volumeBase / maxVolume) * (volumeHeight - 5);
        ink.color = ink.color.withValues(alpha: 0.6);
        canvas.drawRect(
          Rect.fromLTWH(
            center - bodyWidth / 2,
            priceHeight + volumeHeight - length,
            bodyWidth,
            length,
          ),
          ink,
        );
      }
    }
    final bodyWidth = slotWidth * 0.62;
    for (var i = first; i < end; i++) {
      final center = x(i);
      final histogram = data.points[i].macd?.histogram;
      if (panel == IndicatorPanel.macd && histogram != null) {
        final zero = panelY(0);
        final value = panelY(histogram);
        ink.color = (histogram >= 0 ? chartMint : chartRed).withValues(
          alpha: 0.45,
        );
        canvas.drawRect(
          Rect.fromLTWH(
            center - bodyWidth / 2,
            math.min(zero, value),
            bodyWidth,
            (zero - value).abs(),
          ),
          ink,
        );
      }
    }
    for (final line in overlayLines) {
      _drawLine(
        canvas,
        line,
        first,
        end,
        x,
        priceY,
        vwap: overlay == PriceOverlay.vwap,
      );
    }
    for (final line in panelLines) {
      _drawLine(canvas, line, first, end, x, panelY);
    }
    final cursor = selected;
    if (cursor != null && cursor >= first && cursor < end) {
      canvas.drawLine(
        Offset(x(cursor), 0),
        Offset(x(cursor), height),
        Paint()..color = scheme.onSurface.withValues(alpha: 0.75),
      );
      final candle =
          groupAt(groups, data.candles[cursor].openTimeMs)?.candle ??
          data.candles[cursor];
      final tooltipWidth = math.min(180.0, math.max(1.0, width - 8));
      final left = x(cursor) > width / 2 ? 4.0 : width - tooltipWidth - 4;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 4, tooltipWidth, 36),
          const Radius.circular(6),
        ),
        Paint()..color = scheme.surfaceContainerHighest,
      );
      final labelWidth = tooltipWidth - 10;
      _label(
        canvas,
        formatUtc(candle.openTimeMs, compact: true),
        Offset(left + 5, 8),
        scheme.onSurface,
        labelWidth,
      );
      _label(
        canvas,
        'Fech. ${formatValue(candle.close)} · Vol. ${formatValue(candle.volumeBase)}',
        Offset(left + 5, 23),
        scheme.onSurface,
        labelWidth,
      );
    }
    canvas.restore();
  }

  void _drawLine(
    Canvas canvas,
    ChartLine line,
    int first,
    int end,
    double Function(int) x,
    double Function(double) y, {
    bool vwap = false,
  }) {
    Offset? previous;
    final ink = Paint()
      ..strokeWidth = 1.5
      ..color = line.color;
    for (var i = first; i < end; i++) {
      final value = line.value(data.points[i]);
      if (value == null || !value.isFinite) {
        previous = null;
        continue;
      }
      final current = Offset(x(i), y(value));
      final approximation = vwap && data.points[i].vwap!.approximate;
      ink.color = approximation ? chartGold : line.color;
      final time = data.candles[i].openTimeMs;
      final sameSession =
          !vwap ||
          (i > first &&
              time ~/ Duration.millisecondsPerDay ==
                  data.candles[i - 1].openTimeMs ~/
                      Duration.millisecondsPerDay &&
              data.points[i - 1].vwap?.approximate == approximation);
      if (previous != null &&
          data.slot(i) == data.slot(i - 1) + 1 &&
          sameSession) {
        canvas.drawLine(previous, current, ink);
      } else {
        canvas.drawCircle(current, 1.5, ink);
      }
      previous = current;
    }
  }

  void _grid(
    Canvas canvas,
    double width,
    double top,
    double bottom,
    _Range range,
    Color color,
    Paint grid,
  ) {
    if (!range.available) return;
    for (var tick = 0; tick <= 2; tick++) {
      final fraction = tick / 2;
      final y = top + fraction * (bottom - top);
      canvas.drawLine(Offset(0, y), Offset(width, y), grid);
      _label(
        canvas,
        formatValue(range.valueAt(fraction)),
        Offset(width + 4, y - 6),
        color,
        axisWidth - 5,
      );
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(1.0, width));
    painter.paint(canvas, offset);
    painter.dispose();
  }

  @override
  bool shouldRepaint(AnalysisChartPainter oldDelegate) =>
      data != oldDelegate.data ||
      start != oldDelegate.start ||
      count != oldDelegate.count ||
      selected != oldDelegate.selected ||
      overlay != oldDelegate.overlay ||
      panel != oldDelegate.panel ||
      scheme != oldDelegate.scheme ||
      groups != oldDelegate.groups ||
      openTimeMs != oldDelegate.openTimeMs;
}

class _Range {
  var _min = double.infinity;
  var _max = -double.infinity;
  bool get available => _min.isFinite && _max.isFinite;

  void add(double? value) {
    if (value == null || !value.isFinite) return;
    _min = math.min(_min, value);
    _max = math.max(_max, value);
  }

  double valueAt(double fraction) => _max * (1 - fraction) + _min * fraction;

  double y(double value, double top, double bottom) {
    if (_max == _min) return (top + bottom) / 2;
    final scale = math.max(_max.abs(), _min.abs());
    final span = _max / scale - _min / scale;
    if (span == 0) return (top + bottom) / 2;
    return top + ((_max / scale - value / scale) / span) * (bottom - top);
  }
}
