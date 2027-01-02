import 'package:sqflite/sqflite.dart';

import '../../data/db/local_database.dart';
import '../../data/demo/demo_data_generator.dart';
import '../../data/import/csv_candle_parser.dart';
import '../../domain/models/market_data.dart';
import '../../domain/models/market_preferences.dart';

class ImportPreview {
  const ImportPreview({
    required this.series,
    required this.sourceFormat,
    required this.candles,
    required this.dataRows,
    required this.duplicateCount,
    required this.rejectedCount,
    required this.gapCount,
    required this.errors,
  });

  final MarketSeries series;
  final String sourceFormat;
  final List<Candle> candles;
  final int dataRows;
  final int duplicateCount;
  final int rejectedCount;
  final int gapCount;
  final List<String> errors;

  int get acceptedCount => candles.length;
  int? get firstOpenTimeMs => candles.isEmpty ? null : candles.first.openTimeMs;
  int? get lastOpenTimeMs => candles.isEmpty ? null : candles.last.openTimeMs;
}

class ImportCommitResult {
  const ImportCommitResult({
    required this.inserted,
    required this.duplicates,
    required this.conflicts,
  });

  final int inserted;
  final int duplicates;
  final int conflicts;
}

abstract interface class MarketDataStore {
  Future<MarketPreferences> getMarketPreferences();

  Future<void> setFavorite(AssetGroup asset, bool favorite);

  Future<void> saveMarketFilters(MarketFilters filters);

  Future<void> savePanorama(AssetGroup asset);

  Future<StorageSummary> getStorageSummary();

  Future<List<SeriesSummary>> getSeriesSummaries();

  Future<List<Candle>> getCandles(int seriesId);

  Future<List<ImportRun>> getImportRuns(int seriesId);

  Future<ImportPreview> previewImport(
    MarketSeries series,
    CsvParseResult parsed,
  );

  Future<ImportCommitResult> commitImport(ImportPreview preview);

  Future<int> loadDemoData();

  Future<void> deleteSeries(int seriesId);

  Future<void> deleteAllDemoData();
}

abstract interface class RecentCandleStore {
  Future<List<Candle>> getRecentCandles(SeriesKey key, int limit);
  Future<void> saveLiveCandles(MarketSeries series, List<Candle> candles);
}

abstract interface class SeriesVersionStore {
  int seriesVersion(int id);
}

class _Versions {
  int epoch = 0;
  final values = <int, int>{};
}

class MarketDataRepository
    implements MarketDataStore, RecentCandleStore, SeriesVersionStore {
  const MarketDataRepository(this.localDatabase);

  final LocalDatabase localDatabase;
  static final _versions = Expando<_Versions>();
  _Versions get _versionState => _versions[localDatabase] ??= _Versions();
  @override
  int seriesVersion(int id) =>
      _versionState.epoch + (_versionState.values[id] ?? 0);

  @override
  Future<MarketPreferences> getMarketPreferences() async {
    final db = await localDatabase.database;
    final rows = await db.query('favorites');
    final settings = (await db.query('market_preferences')).single;
    final symbol = settings['panorama_symbol'] as String?;
    return MarketPreferences(
      favorites: {
        for (final row in rows)
          (
            symbol: row['symbol']! as String,
            origin: DataOrigin.values.byName(row['origin']! as String),
          ),
      },
      filters: (
        interval: CandleInterval.fromLabel(settings['interval']! as String)!,
        favoritesOnly: settings['favorites_only'] == 1,
      ),
      panorama: symbol == null
          ? null
          : (
              symbol: symbol,
              origin: DataOrigin.values.byName(
                settings['panorama_origin']! as String,
              ),
            ),
    );
  }

  @override
  Future<void> setFavorite(AssetGroup asset, bool favorite) async {
    final db = await localDatabase.database;
    final symbol = asset.symbol.trim().toUpperCase();
    if (favorite) {
      await db.insert('favorites', {
        'symbol': symbol,
        'origin': asset.origin.name,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await db.delete(
        'favorites',
        where: 'symbol = ? AND origin = ?',
        whereArgs: [symbol, asset.origin.name],
      );
    }
  }

  @override
  Future<void> saveMarketFilters(MarketFilters filters) async {
    final db = await localDatabase.database;
    await db.update('market_preferences', {
      'interval': filters.interval.label,
      'favorites_only': filters.favoritesOnly ? 1 : 0,
    }, where: 'id = 1');
  }

  @override
  Future<void> savePanorama(AssetGroup asset) async {
    final db = await localDatabase.database;
    await db.update('market_preferences', {
      'panorama_symbol': asset.symbol,
      'panorama_origin': asset.origin.name,
    }, where: 'id = 1');
  }

  @override
  Future<StorageSummary> getStorageSummary() async {
    final database = await localDatabase.database;
    final seriesCount =
        (await database.rawQuery('SELECT COUNT(*) FROM series'))
                .single
                .values
                .single
            as int;
    final candleCount =
        (await database.rawQuery('SELECT COUNT(*) FROM candles'))
                .single
                .values
                .single
            as int;
    return StorageSummary(seriesCount: seriesCount, candleCount: candleCount);
  }

  @override
  Future<List<SeriesSummary>> getSeriesSummaries() async {
    final database = await localDatabase.database;
    final rows = await database.rawQuery('''
      SELECT s.*, COUNT(c.open_time_ms) AS candle_count,
        MIN(c.open_time_ms) AS first_open_time_ms,
        MAX(c.open_time_ms) AS last_open_time_ms
      FROM series s
      LEFT JOIN candles c ON c.series_id = s.id
      GROUP BY s.id
      ORDER BY s.origin, s.symbol, s.interval, s.source_label
    ''');
    return rows
        .map((row) {
          final candleCount = row['candle_count']! as int;
          return SeriesSummary(
            series: _seriesFromRow(row),
            candleCount: candleCount,
            firstOpenTimeMs: row['first_open_time_ms'] as int?,
            lastOpenTimeMs: row['last_open_time_ms'] as int?,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<Candle>> getCandles(int seriesId) async {
    final database = await localDatabase.database;
    final rows = await database.query(
      'candles',
      where: 'series_id = ?',
      whereArgs: [seriesId],
      orderBy: 'open_time_ms ASC',
    );
    return rows.map(_candleFromRow).toList(growable: false);
  }

  @override
  Future<List<Candle>> getRecentCandles(SeriesKey key, int limit) async {
    if (limit <= 0) return const [];
    final database = await localDatabase.database;
    final series = await _findSeries(database, key);
    if (series == null) return const [];
    final rows = await database.query(
      'candles',
      where: 'series_id = ?',
      whereArgs: [series['id']],
      orderBy: 'open_time_ms DESC',
      limit: limit,
    );
    return rows.reversed.map(_candleFromRow).toList(growable: false);
  }

  @override
  Future<void> saveLiveCandles(
    MarketSeries series,
    List<Candle> candles,
  ) async {
    await commitImport(
      ImportPreview(
        series: series,
        sourceFormat: 'Binance Spot · API',
        candles: candles,
        dataRows: candles.length,
        duplicateCount: 0,
        rejectedCount: 0,
        gapCount: 0,
        errors: const [],
      ),
    );
  }

  @override
  Future<List<ImportRun>> getImportRuns(int seriesId) async {
    final database = await localDatabase.database;
    final rows = await database.query(
      'import_runs',
      where: 'series_id = ?',
      whereArgs: [seriesId],
      orderBy: 'imported_at_utc DESC, id DESC',
    );
    return rows
        .map(
          (row) => ImportRun(
            id: row['id']! as int,
            seriesId: row['series_id']! as int,
            fileName: row['file_name']! as String,
            importedAtUtc: DateTime.fromMillisecondsSinceEpoch(
              row['imported_at_utc']! as int,
              isUtc: true,
            ),
            rowsTotal: row['rows_total']! as int,
            insertedCount: row['inserted_count']! as int,
            duplicateCount: row['duplicate_count']! as int,
            rejectedCount: row['rejected_count']! as int,
            gapCount: row['gap_count']! as int,
            firstOpenTimeMs: row['first_open_time_ms'] as int?,
            lastOpenTimeMs: row['last_open_time_ms'] as int?,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<ImportPreview> previewImport(
    MarketSeries series,
    CsvParseResult parsed,
  ) async {
    final database = await localDatabase.database;
    final existingSeries = await _findSeries(database, series.key);
    final existing = existingSeries == null
        ? <int, Candle>{}
        : await _readCandleMap(
            database,
            existingSeries['id']! as int,
            candidates: parsed.candles,
          );
    var duplicateCount = parsed.duplicatesInFile;
    var conflictCount = 0;
    final accepted = <Candle>[];
    for (final candle in parsed.candles) {
      final previous = existing[candle.openTimeMs];
      if (previous == null) {
        accepted.add(candle);
      } else if (previous.sameValues(candle)) {
        duplicateCount++;
      } else {
        conflictCount++;
      }
    }
    return ImportPreview(
      series: series,
      sourceFormat: parsed.sourceFormat,
      candles: List.unmodifiable(accepted),
      dataRows: parsed.dataRows,
      duplicateCount: duplicateCount,
      rejectedCount: parsed.rejectedRows + conflictCount,
      gapCount: parsed.gapCount,
      errors: parsed.errors,
    );
  }

  @override
  Future<ImportCommitResult> commitImport(ImportPreview preview) async {
    final database = await localDatabase.database;
    final result = await database.transaction((transaction) async {
      final seriesId = await _getOrCreateSeries(transaction, preview.series);
      final existing = await _readCandleMap(
        transaction,
        seriesId,
        candidates: preview.candles,
      );
      var duplicates = preview.duplicateCount;
      var conflicts = 0;
      var inserted = 0;
      final batch = transaction.batch();
      for (final candle in preview.candles) {
        final previous = existing[candle.openTimeMs];
        if (previous != null) {
          if (previous.sameValues(candle)) {
            duplicates++;
          } else {
            conflicts++;
          }
          continue;
        }
        existing[candle.openTimeMs] = candle;
        batch.insert('candles', _candleToRow(seriesId, candle));
        inserted++;
      }
      await batch.commit(noResult: true);
      final importedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
      await transaction.update(
        'series',
        {'imported_at_utc': importedAt},
        where: 'id = ?',
        whereArgs: [seriesId],
      );
      await transaction.insert('import_runs', {
        'series_id': seriesId,
        'file_name': preview.series.sourceLabel,
        'imported_at_utc': importedAt,
        'rows_total': preview.dataRows,
        'inserted_count': inserted,
        'duplicate_count': duplicates,
        'rejected_count': preview.rejectedCount + conflicts,
        'gap_count': preview.gapCount,
        'first_open_time_ms': preview.firstOpenTimeMs,
        'last_open_time_ms': preview.lastOpenTimeMs,
      });
      return (
        seriesId,
        ImportCommitResult(
          inserted: inserted,
          duplicates: duplicates,
          conflicts: conflicts,
        ),
      );
    });
    if (result.$2.inserted > 0) {
      final id = result.$1;
      _versionState.values[id] = (_versionState.values[id] ?? 0) + 1;
    }
    return result.$2;
  }

  @override
  Future<int> loadDemoData() async {
    final generated = const DemoDataGenerator().generateAll();
    final database = await localDatabase.database;
    final inserted = await database.transaction((transaction) async {
      var inserted = 0;
      final batch = transaction.batch();
      for (final data in generated) {
        final seriesId = await _getOrCreateSeries(transaction, data.series);
        final existing = await _readCandleMap(transaction, seriesId);
        for (final candle in data.candles) {
          if (existing.containsKey(candle.openTimeMs)) continue;
          batch.insert('candles', _candleToRow(seriesId, candle));
          inserted++;
        }
      }
      await batch.commit(noResult: true);
      return inserted;
    });
    if (inserted > 0) _versionState.epoch++;
    return inserted;
  }

  @override
  Future<void> deleteSeries(int seriesId) async {
    final database = await localDatabase.database;
    await database.delete('series', where: 'id = ?', whereArgs: [seriesId]);
    _versionState.epoch++;
  }

  @override
  Future<void> deleteAllDemoData() async {
    final database = await localDatabase.database;
    await database.delete('series', where: "origin = 'synthetic'");
    _versionState.epoch++;
  }

  Future<int> _getOrCreateSeries(
    DatabaseExecutor database,
    MarketSeries series,
  ) async {
    final normalized = series.key.normalized();
    final existing = await _findSeries(database, normalized);
    if (existing != null) return existing['id']! as int;
    return database.insert('series', {
      'symbol': normalized.symbol,
      'interval': normalized.interval.label,
      'source_id': normalized.sourceId,
      'source_label': series.sourceLabel,
      'origin': series.origin.name,
      'provenance': series.provenance,
      'imported_at_utc': series.importedAtUtc.toUtc().millisecondsSinceEpoch,
    });
  }

  Future<Map<String, Object?>?> _findSeries(
    DatabaseExecutor database,
    SeriesKey key,
  ) async {
    final normalized = key.normalized();
    final rows = await database.query(
      'series',
      where: 'symbol = ? AND interval = ? AND source_id = ?',
      whereArgs: [
        normalized.symbol,
        normalized.interval.label,
        normalized.sourceId,
      ],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single;
  }

  Future<Map<int, Candle>> _readCandleMap(
    DatabaseExecutor database,
    int seriesId, {
    List<Candle>? candidates,
  }) async {
    if (candidates != null && candidates.isEmpty) return {};
    int? first;
    int? last;
    if (candidates != null) {
      first = candidates.first.openTimeMs;
      last = first;
      for (final candle in candidates) {
        if (candle.openTimeMs < first!) first = candle.openTimeMs;
        if (candle.openTimeMs > last!) last = candle.openTimeMs;
      }
    }
    final rows = await database.query(
      'candles',
      where: candidates == null
          ? 'series_id = ?'
          : 'series_id = ? AND open_time_ms BETWEEN ? AND ?',
      whereArgs: candidates == null ? [seriesId] : [seriesId, first, last],
    );
    return {
      for (final row in rows)
        (row['open_time_ms']! as int): _candleFromRow(row),
    };
  }

  MarketSeries _seriesFromRow(Map<String, Object?> row) => MarketSeries(
    id: row['id']! as int,
    key: SeriesKey(
      symbol: row['symbol']! as String,
      interval: CandleInterval.fromLabel(row['interval']! as String)!,
      sourceId: row['source_id']! as String,
    ),
    sourceLabel: row['source_label']! as String,
    origin: DataOrigin.values.byName(row['origin']! as String),
    importedAtUtc: DateTime.fromMillisecondsSinceEpoch(
      row['imported_at_utc']! as int,
      isUtc: true,
    ),
    provenance: row['provenance'] as String?,
  );

  Candle _candleFromRow(Map<String, Object?> row) => Candle(
    openTimeMs: row['open_time_ms']! as int,
    open: (row['open']! as num).toDouble(),
    high: (row['high']! as num).toDouble(),
    low: (row['low']! as num).toDouble(),
    close: (row['close']! as num).toDouble(),
    volumeBase: (row['volume_base']! as num).toDouble(),
    quoteVolume: (row['quote_volume'] as num?)?.toDouble(),
    closeTimeMs: row['close_time_ms'] as int?,
  );

  Map<String, Object?> _candleToRow(int seriesId, Candle candle) => {
    'series_id': seriesId,
    'open_time_ms': candle.openTimeMs,
    'open': candle.open,
    'high': candle.high,
    'low': candle.low,
    'close': candle.close,
    'volume_base': candle.volumeBase,
    'quote_volume': candle.quoteVolume,
    'close_time_ms': candle.closeTimeMs,
  };
}
