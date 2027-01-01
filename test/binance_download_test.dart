import 'dart:async';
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
    'monthly threshold, partial selection, calendar boundaries and progress',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final db = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final repository = MarketDataRepository(db);
      final requested = <String>[];
      server.listen((request) async {
        final path = request.uri.path;
        requested.add(path);
        final name = path.split('/').last.replaceAll('.zip', '');
        final match = RegExp(r'(\d{4})-(\d{2})(?:-(\d{2}))?$')
            .firstMatch(name)!;
        final year = int.parse(match[1]!);
        final month = int.parse(match[2]!);
        final day = int.tryParse(match[3] ?? '');
        final dates = day == null
            ? List.generate(
                DateTime.utc(
                  year,
                  month + 1,
                ).difference(DateTime.utc(year, month)).inDays,
                (i) => DateTime.utc(year, month, i + 1),
              )
            : [DateTime.utc(year, month, day)];
        final csv = utf8.encode(
          dates
              .map((date) {
                final open = date.millisecondsSinceEpoch;
                return '$open,10,12,9,11,2,${open + 86399999},21,1,0,0,0';
              })
              .join('\n'),
        );
        request.response.add(
          ZipEncoder().encode(
            Archive()..addFile(ArchiveFile('$name.csv', csv.length, csv)),
          ),
        );
        await request.response.close();
      });
      Future<void> check(DateTime end, int days, int monthly, int daily) async {
        requested.clear();
        final progress = <int>[];
        final result =
            await BinanceDownload(
              repository,
              baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
            ).run(
              symbol: 'BTCUSDT',
              interval: CandleInterval.oneDay,
              days: days,
              now: end,
              onProgress: (done, total) {
                expect(total, days);
                progress.add(done);
              },
            );
        expect(result.inserted + result.duplicates, days);
        expect(requested.where((p) => p.contains('/monthly/')).length, monthly);
        expect(requested.where((p) => p.contains('/daily/')).length, daily);
        expect(progress.last, days);
        expect(progress, orderedEquals([...progress]..sort()));
      }

      try {
        await check(DateTime.utc(2023, 2, 16), 15, 0, 15);
        await check(DateTime.utc(2023, 2, 17), 16, 1, 0);
        await check(DateTime.utc(2023, 3, 1), 28, 1, 0);
        await check(DateTime.utc(2024, 3, 1), 29, 1, 0);
        await check(DateTime.utc(2024, 5, 1), 30, 1, 0);
        await check(DateTime.utc(2024, 2, 1), 31, 1, 0);
        await check(DateTime.utc(2024, 1, 10), 30, 1, 9);
      } finally {
        await server.close(force: true);
        await db.close();
      }
    },
  );

  test(
    'monthly 404 falls back with four concurrent requests and missing days',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final db = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      var active = 0;
      var maximum = 0;
      var monthly = 0;
      server.listen((request) async {
        if (request.uri.path.contains('/monthly/')) {
          monthly++;
          request.response.statusCode = 404;
        } else {
          active++;
          if (active > maximum) maximum = active;
          await Future<void>.delayed(const Duration(milliseconds: 25));
          if (request.uri.path.contains('2024-01-01')) {
            final csv = utf8.encode(
              '1704067200000,10,12,9,11,2,1704153599999,21,1,0,0,0\n',
            );
            request.response.add(
              ZipEncoder().encode(
                Archive()..addFile(
                  ArchiveFile('BTCUSDT-1d-2024-01-01.csv', csv.length, csv),
                ),
              ),
            );
          } else {
            request.response.statusCode = 404;
          }
          active--;
        }
        await request.response.close();
      });
      final progress = <int>[];
      try {
        final result =
            await BinanceDownload(
              MarketDataRepository(db),
              baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
            ).run(
              symbol: 'BTCUSDT',
              interval: CandleInterval.oneDay,
              days: 16,
              now: DateTime.utc(2024, 1, 17),
              onProgress: (done, _) => progress.add(done),
            );
        expect(monthly, 1);
        expect(maximum, 4);
        expect(result.inserted, 1);
        expect(result.missing, 15);
        expect(progress, List.generate(16, (i) => i + 1));
      } finally {
        await server.close(force: true);
        await db.close();
      }
    },
  );

  test('cancellation interrupts requests before saving', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final db = LocalDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final repository = MarketDataRepository(db);
    final received = Completer<void>();
    server.listen((request) {
      if (!received.isCompleted) received.complete();
    });
    final task = BinanceDownload(
      repository,
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    try {
      final run = task.run(
        symbol: 'BTCUSDT',
        interval: CandleInterval.oneDay,
        days: 15,
        now: DateTime.utc(2024, 1, 16),
        onProgress: (_, _) {},
      );
      await received.future;
      task.cancel();
      await expectLater(run, throwsA(isA<DownloadCancelled>()));
      expect((await repository.getStorageSummary()).candleCount, 0);
    } finally {
      await server.close(force: true);
      await db.close();
    }
  });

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
