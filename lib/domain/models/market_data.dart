enum CandleInterval {
  oneMinute('1m', Duration(minutes: 1)),
  fifteenMinutes('15m', Duration(minutes: 15)),
  oneHour('1h', Duration(hours: 1)),
  fourHours('4h', Duration(hours: 4)),
  oneDay('1D', Duration(days: 1));

  const CandleInterval(this.label, this.duration);

  final String label;
  final Duration duration;

  static CandleInterval? fromLabel(String value) {
    for (final interval in values) {
      if (interval.label.toLowerCase() == value.trim().toLowerCase()) {
        return interval;
      }
    }
    return null;
  }

  static const standard = [fifteenMinutes, oneHour, fourHours, oneDay];
}

enum DataOrigin { synthetic, csv }

class SeriesKey {
  const SeriesKey({
    required this.symbol,
    required this.interval,
    required this.sourceId,
  });

  final String symbol;
  final CandleInterval interval;
  final String sourceId;

  SeriesKey normalized() => SeriesKey(
    symbol: symbol.trim().toUpperCase(),
    interval: interval,
    sourceId: sourceId.trim(),
  );
}

class MarketSeries {
  const MarketSeries({
    this.id,
    required this.key,
    required this.sourceLabel,
    required this.origin,
    required this.importedAtUtc,
    this.provenance,
  });

  final int? id;
  final SeriesKey key;
  final String sourceLabel;
  final DataOrigin origin;
  final DateTime importedAtUtc;
  final String? provenance;
}

class Candle {
  const Candle({
    required this.openTimeMs,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volumeBase,
    this.quoteVolume,
    this.closeTimeMs,
  });

  final int openTimeMs;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volumeBase;
  final double? quoteVolume;
  final int? closeTimeMs;

  bool sameValues(Candle other) =>
      openTimeMs == other.openTimeMs &&
      open == other.open &&
      high == other.high &&
      low == other.low &&
      close == other.close &&
      volumeBase == other.volumeBase &&
      quoteVolume == other.quoteVolume &&
      closeTimeMs == other.closeTimeMs;
}

class SeriesSummary {
  const SeriesSummary({
    required this.series,
    required this.candleCount,
    required this.firstOpenTimeMs,
    required this.lastOpenTimeMs,
  });

  final MarketSeries series;
  final int candleCount;
  final int? firstOpenTimeMs;
  final int? lastOpenTimeMs;
}

class StorageSummary {
  const StorageSummary({required this.seriesCount, required this.candleCount});

  final int seriesCount;
  final int candleCount;
}

class ImportRun {
  const ImportRun({
    required this.id,
    required this.seriesId,
    required this.fileName,
    required this.importedAtUtc,
    required this.rowsTotal,
    required this.insertedCount,
    required this.duplicateCount,
    required this.rejectedCount,
    required this.gapCount,
    this.firstOpenTimeMs,
    this.lastOpenTimeMs,
  });

  final int id;
  final int seriesId;
  final String fileName;
  final DateTime importedAtUtc;
  final int rowsTotal;
  final int insertedCount;
  final int duplicateCount;
  final int rejectedCount;
  final int gapCount;
  final int? firstOpenTimeMs;
  final int? lastOpenTimeMs;
}
