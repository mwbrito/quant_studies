import 'package:sqflite/sqflite.dart' as sqflite;

class LocalDatabase {
  LocalDatabase({required this.factory, required this.path});

  final sqflite.DatabaseFactory factory;
  final String path;
  sqflite.Database? _instance;
  Future<sqflite.Database>? _opening;

  Future<sqflite.Database> get database {
    final existing = _instance;
    if (existing != null) return Future.value(existing);
    return _opening ??= _open();
  }

  Future<sqflite.Database> _open() async {
    final opened = await factory.openDatabase(
      path,
      options: sqflite.OpenDatabaseOptions(
        version: 3,
        onUpgrade: (database, oldVersion, _) async {
          if (oldVersion < 2) await _createPreferences(database);
          if (oldVersion < 3) await _createQuickOptions(database);
        },
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE series (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              symbol TEXT NOT NULL,
              interval TEXT NOT NULL,
              source_id TEXT NOT NULL,
              source_label TEXT NOT NULL,
              origin TEXT NOT NULL CHECK (origin IN ('synthetic', 'csv')),
              provenance TEXT,
              imported_at_utc INTEGER NOT NULL,
              UNIQUE (symbol, interval, source_id)
            )
          ''');
          await database.execute('''
            CREATE TABLE candles (
              series_id INTEGER NOT NULL,
              open_time_ms INTEGER NOT NULL,
              open REAL NOT NULL CHECK (open > 0),
              high REAL NOT NULL CHECK (high > 0),
              low REAL NOT NULL CHECK (low > 0),
              close REAL NOT NULL CHECK (close > 0),
              volume_base REAL NOT NULL CHECK (volume_base >= 0),
              quote_volume REAL CHECK (quote_volume IS NULL OR quote_volume >= 0),
              close_time_ms INTEGER,
              PRIMARY KEY (series_id, open_time_ms),
              FOREIGN KEY (series_id) REFERENCES series(id) ON DELETE CASCADE,
              CHECK (low <= open AND low <= close),
              CHECK (high >= open AND high >= close),
              CHECK (low <= high)
            )
          ''');
          await database.execute(
            'CREATE INDEX candles_open_time_idx '
            'ON candles (series_id, open_time_ms)',
          );
          await database.execute('''
            CREATE TABLE import_runs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              series_id INTEGER NOT NULL,
              file_name TEXT NOT NULL,
              imported_at_utc INTEGER NOT NULL,
              rows_total INTEGER NOT NULL,
              inserted_count INTEGER NOT NULL,
              duplicate_count INTEGER NOT NULL,
              rejected_count INTEGER NOT NULL,
              gap_count INTEGER NOT NULL,
              first_open_time_ms INTEGER,
              last_open_time_ms INTEGER,
              FOREIGN KEY (series_id) REFERENCES series(id) ON DELETE CASCADE
            )
          ''');
          await _createPreferences(database);
          await _createQuickOptions(database);
        },
      ),
    );
    _instance = opened;
    return opened;
  }

  Future<void> _createPreferences(sqflite.Database database) async {
    await database.execute('''
      CREATE TABLE favorites (
        symbol TEXT NOT NULL,
        origin TEXT NOT NULL,
        PRIMARY KEY (symbol, origin)
      )
    ''');
    await database.execute('''
      CREATE TABLE market_preferences (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        interval TEXT NOT NULL DEFAULT '1h',
        favorites_only INTEGER NOT NULL DEFAULT 0,
        panorama_symbol TEXT,
        panorama_origin TEXT
      )
    ''');
    await database.insert('market_preferences', {'id': 1});
  }

  Future<void> _createQuickOptions(sqflite.Database database) async {
    await database.execute(
      'CREATE TABLE quick_options (id INTEGER PRIMARY KEY CHECK (id = 1), symbols TEXT NOT NULL, updated_at_utc INTEGER NOT NULL)',
    );
  }

  static Future<LocalDatabase> openMobile() async {
    final directory = await sqflite.getDatabasesPath();
    return LocalDatabase(
      factory: sqflite.databaseFactory,
      path:
          '${directory.endsWith('/') ? directory : '$directory/'}'
          'crypto_indicator_lab.db',
    );
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    final database = _instance;
    _instance = null;
    if (database != null) {
      await database.close();
    } else if (opening != null) {
      await (await opening).close();
    }
  }
}
