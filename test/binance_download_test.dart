import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/download/binance_download.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'download saves synthetic ZIPs, reports missing days and is idempotent',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final db = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final repository = MarketDataRepository(db);
      final requested = <String>[];
      var fail = false;
      server.listen((request) async {
        requested.add(request.uri.path);
        if (fail) {
          request.response.statusCode = 500;
        } else if (request.uri.path.contains('2024-01-01')) {
          final csv = utf8.encode(
            '1704067200000,10,12,9,11,2,1704153599999,21,1,0,0,0\n',
          );
          final archive = Archive()
            ..addFile(
              ArchiveFile('BTCUSDT-1d-2024-01-01.csv', csv.length, csv),
            );
          request.response.add(ZipEncoder().encode(archive));
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      final base = Uri.parse('http://127.0.0.1:${server.port}');
      Future<({int inserted, int duplicates, int rejected, int missing})>
      run() => BinanceDownload(repository, baseUri: base).run(
        symbol: 'BTCUSDT',
        interval: CandleInterval.oneDay,
        days: 2,
        now: DateTime.utc(2024, 1, 3),
        onProgress: (_, _) {},
      );
      try {
        final first = await run();
        expect(first.inserted, 1);
        expect(first.missing, 1);
        expect(requested.first, contains('/1d/BTCUSDT-1d-2024-01-01.zip'));
        expect((await run()).duplicates, 1);
        fail = true;
        await expectLater(run(), throwsA(isA<HttpException>()));
        expect((await repository.getStorageSummary()).candleCount, 1);
      } finally {
        await server.close(force: true);
        await db.close();
      }
    },
  );
}
