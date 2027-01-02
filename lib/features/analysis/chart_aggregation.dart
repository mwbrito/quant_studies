import 'dart:math' as math;

import '../../domain/models/market_data.dart';
import 'analysis_data.dart';

enum ChartResolution {
  original('Original'),
  hour('1h'),
  fourHours('4h'),
  day('1D'),
  week('1 semana'),
  month('1 mês');

  const ChartResolution(this.label);
  final String label;

  int get approximateMs => switch (this) {
    original => 0,
    hour => const Duration(hours: 1).inMilliseconds,
    fourHours => const Duration(hours: 4).inMilliseconds,
    day => Duration.millisecondsPerDay,
    week => const Duration(days: 7).inMilliseconds,
    month => const Duration(days: 30).inMilliseconds,
  };

  static ChartResolution choose(int baseMs, int visibleMs, double width) {
    final target = math.max(1, (width / 5).floor());
    if (visibleMs / baseMs <= target) return original;
    for (final resolution in values.skip(1)) {
      if (resolution.approximateMs <= baseMs) continue;
      if (visibleMs / resolution.approximateMs <= target) return resolution;
    }
    return month;
  }

  int startOf(int timeMs, int baseMs) {
    if (this == original) return timeMs - timeMs % baseMs;
    final time = DateTime.fromMillisecondsSinceEpoch(timeMs, isUtc: true);
    if (this == month) {
      return DateTime.utc(time.year, time.month).millisecondsSinceEpoch;
    }
    if (this == week) {
      return DateTime.utc(
        time.year,
        time.month,
        time.day - time.weekday + 1,
      ).millisecondsSinceEpoch;
    }
    return timeMs - timeMs % approximateMs;
  }

  int endOf(int startMs, int baseMs) {
    if (this == original) return startMs + baseMs;
    if (this != month) return startMs + approximateMs;
    final time = DateTime.fromMillisecondsSinceEpoch(startMs, isUtc: true);
    return DateTime.utc(time.year, time.month + 1).millisecondsSinceEpoch;
  }
}

class ChartGroup {
  const ChartGroup({
    required this.startMs,
    required this.endMs,
    required this.firstIndex,
    required this.lastIndex,
    required this.candle,
    required this.provisional,
  });
  final int startMs;
  final int endMs;
  final int firstIndex;
  final int lastIndex;
  final Candle? candle;
  final bool provisional;
}

List<ChartGroup> aggregateChart(
  AnalysisData data,
  ChartResolution resolution, {
  int? openTimeMs,
  int startIndex = 0,
}) {
  final candles = data.candles;
  final groups = <ChartGroup>[];
  var first = startIndex;
  while (first < candles.length) {
    final start = resolution.startOf(candles[first].openTimeMs, data.step);
    final end = resolution.endOf(start, data.step);
    var last = first;
    while (last + 1 < candles.length && candles[last + 1].openTimeMs < end) {
      last++;
    }
    var contiguous = candles[first].openTimeMs == start;
    var high = candles[first].high;
    var low = candles[first].low;
    var volume = 0.0;
    double? quote = 0;
    for (var i = first; i <= last; i++) {
      final item = candles[i];
      if (item.openTimeMs != start + (i - first) * data.step) {
        contiguous = false;
      }
      high = math.max(high, item.high);
      low = math.min(low, item.low);
      volume += item.volumeBase;
      if (quote != null && item.quoteVolume != null) {
        quote += item.quoteVolume!;
      } else {
        quote = null;
      }
    }
    final provisional =
        openTimeMs != null && candles[last].openTimeMs == openTimeMs;
    final complete =
        contiguous &&
        (candles[last].openTimeMs + data.step == end || provisional);
    groups.add(
      ChartGroup(
        startMs: start,
        endMs: end,
        firstIndex: first,
        lastIndex: last,
        provisional: provisional && complete,
        candle: complete
            ? Candle(
                openTimeMs: start,
                open: candles[first].open,
                high: high,
                low: low,
                close: candles[last].close,
                volumeBase: volume,
                quoteVolume: quote,
                closeTimeMs: end - 1,
              )
            : null,
      ),
    );
    first = last + 1;
  }
  return groups;
}

ChartGroup? groupAt(List<ChartGroup> groups, int timeMs) {
  final index = groupIndexAt(groups, timeMs);
  return index < 0 ? null : groups[index];
}

int groupIndexAt(List<ChartGroup> groups, int timeMs) {
  var left = 0;
  var right = groups.length;
  while (left < right) {
    final middle = (left + right) ~/ 2;
    if (groups[middle].startMs <= timeMs) {
      left = middle + 1;
    } else {
      right = middle;
    }
  }
  if (left == 0) return -1;
  final group = groups[left - 1];
  return timeMs < group.endMs ? left - 1 : -1;
}

int firstGroupEndingAfter(List<ChartGroup> groups, int timeMs) {
  var left = 0;
  var right = groups.length;
  while (left < right) {
    final middle = (left + right) ~/ 2;
    if (groups[middle].endMs <= timeMs) {
      left = middle + 1;
    } else {
      right = middle;
    }
  }
  return left;
}
