import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/download/quick_options.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeCatalog extends BinanceCatalog {
  int calls = 0;
  bool fail = false;
  Completer<List<String>>? pending;
  @override
  Future<List<String>> ranking() async {
    calls++;
    if (fail) throw const SocketException('offline');
    return pending?.future ?? ['NEWUSDT'];
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  test('migration from version 2 preserves existing rows', () async {
    final directory = await Directory.systemTemp.createTemp('quick_migration_');
    final path = '${directory.path}/market.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await db.execute('CREATE TABLE series (symbol TEXT NOT NULL)');
          await db.insert('series', {'symbol': 'PRESERVED'});
        },
      ),
    );
    await old.close();
    final local = LocalDatabase(factory: databaseFactoryFfi, path: path);
    final migrated = await local.database;
    expect((await migrated.query('series')).single['symbol'], 'PRESERVED');
    expect(await migrated.getVersion(), 3);
    expect(await migrated.query('quick_options'), isEmpty);
    await local.close();
    await directory.delete(recursive: true);
  });

  test(
    'saved options load before refresh, expire at seven days and recover',
    () async {
      final db = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final catalog = FakeCatalog();
      var now = DateTime.utc(2026, 1, 1);
      final first = QuickOptions(db, catalog: catalog, now: () => now);
      expect(first.value, QuickOptions.defaults);
      await first.initialize();
      expect(first.value, ['NEWUSDT']);
      now = now.add(const Duration(days: 6, hours: 23));
      final second = QuickOptions(db, catalog: catalog, now: () => now);
      await second.initialize();
      expect(second.value, ['NEWUSDT']);
      expect(catalog.calls, 1);
      now = now.add(const Duration(hours: 1));
      catalog.fail = true;
      final offline = QuickOptions(db, catalog: catalog, now: () => now);
      await offline.initialize();
      expect(offline.value, ['NEWUSDT']);
      catalog.fail = false;
      catalog.pending = Completer<List<String>>();
      final retry = QuickOptions(db, catalog: catalog, now: () => now);
      final running = retry.initialize();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(retry.value, ['NEWUSDT']);
      catalog.pending!.complete(['OTHERUSDT']);
      await running;
      expect(retry.value, ['OTHERUSDT']);
      await db.close();
    },
  );

  test('ranking filters, sorts and limits, and validates symbols', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final symbols = [
      for (var i = 0; i < 12; i++)
        {
          'symbol': 'COIN${i}USDT',
          'quoteAsset': 'USDT',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
      {
        'symbol': 'BADUSDT',
        'quoteAsset': 'USDT',
        'status': 'BREAK',
        'isSpotTradingAllowed': true,
      },
      {
        'symbol': 'COINETH',
        'quoteAsset': 'ETH',
        'status': 'TRADING',
        'isSpotTradingAllowed': true,
      },
    ];
    server.listen((request) async {
      final symbol = request.uri.queryParameters['symbol'];
      if (request.uri.path.endsWith('ticker/24hr')) {
        request.response.write(
          jsonEncode([
            for (var i = 0; i < 12; i++)
              {'symbol': 'COIN${i}USDT', 'quoteVolume': '$i'},
            {'symbol': 'BADUSDT', 'quoteVolume': '1000'},
          ]),
        );
      } else if (symbol == null) {
        request.response.write(jsonEncode({'symbols': symbols}));
      } else {
        final found = symbols
            .where((item) => item['symbol'] == symbol)
            .toList();
        if (found.isEmpty) {
          request.response.statusCode = 400;
        } else {
          request.response.write(jsonEncode({'symbols': found}));
        }
      }
      await request.response.close();
    });
    final catalog = BinanceCatalog(
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    expect(await catalog.ranking(), [
      for (var i = 11; i >= 2; i--) 'COIN${i}USDT',
    ]);
    expect(await catalog.validate(' coin1 '), 'COIN1USDT');
    expect(await catalog.validate('coineth'), 'COINETH');
    await expectLater(catalog.validate('badusdt'), throwsFormatException);
    await expectLater(catalog.validate('unknown'), throwsFormatException);
    await server.close(force: true);
  });
}
