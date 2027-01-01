import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/download/live_candles.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/features/analysis/analysis_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'paginates history, keeps the live candle provisional and saves closes',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final db = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final store = MarketDataRepository(db);
      final socketReady = Completer<WebSocket>();
      final pages = <int>[];
      var changed = false;
      final cutoff = DateTime.utc(2026, 1, 2);
      final end = cutoff.millisecondsSinceEpoch;
      server.listen((request) async {
        if (WebSocketTransformer.isUpgradeRequest(request)) {
          final socket = await WebSocketTransformer.upgrade(request);
          if (!socketReady.isCompleted) socketReady.complete(socket);
          return;
        }
        final start = int.parse(request.uri.queryParameters['startTime']!);
        final pageEnd = int.parse(request.uri.queryParameters['endTime']!) + 1;
        final count = (pageEnd - start) ~/ 60000;
        pages.add(count);
        request.response.write(
          jsonEncode(
            List.generate(count, (i) {
              final t = start + i * 60000;
              return [
                t,
                '10',
                changed ? '13' : '12',
                '9',
                '11',
                '2',
                t + 59999,
                '21',
                1,
                '0',
                '0',
                '0',
              ];
            }),
          ),
        );
        await request.response.close();
      });
      final uri = Uri.parse('http://127.0.0.1:${server.port}');
      final wsUri = Uri.parse('ws://127.0.0.1:${server.port}');
      final service = LiveCandles(store, restUri: uri, streamUri: wsUri);
      final updates =
          StreamController<(List<Candle>, Candle?, DateTime?)>.broadcast(
            sync: true,
          );
      final disconnected = Completer<void>();
      try {
        await service.start(
          symbol: 'BTCUSDT',
          now: cutoff,
          onUpdate: (history, open, time) => updates.add((history, open, time)),
          onDisconnected: (_) {
            if (!disconnected.isCompleted) disconnected.complete();
          },
        );
        expect(pages, [1000, 440]);
        expect((await store.getStorageSummary()).candleCount, 1440);
        final socket = await socketReady.future;
        String event(bool closed) => jsonEncode({
          'e': 'kline',
          's': 'BTCUSDT',
          'E': end + (closed ? 59999 : 2000),
          'k': {
            's': 'BTCUSDT',
            'i': '1m',
            't': end,
            'T': end + 59999,
            'o': '10',
            'h': '12',
            'l': '9',
            'c': '11',
            'v': '2',
            'q': '21',
            'x': closed,
          },
        });
        final openUpdate = updates.stream.first;
        socket.add(event(false));
        final open = await openUpdate.timeout(const Duration(seconds: 5));
        expect(open.$2?.openTimeMs, end);
        expect((await store.getStorageSummary()).candleCount, 1440);
        final series = MarketSeries(
          key: const SeriesKey(
            symbol: 'BTCUSDT',
            interval: CandleInterval.oneMinute,
            sourceId: 'test',
          ),
          sourceLabel: 'test',
          origin: DataOrigin.csv,
          importedAtUtc: cutoff,
        );
        final closedData = AnalysisData.fromCandles(
          series,
          open.$1,
          cutoffUtc: cutoff,
        );
        final chart = closedData.withOpenCandle(open.$2!);
        expect(chart.points.last.rsi, isNull);
        expect(closedData.candles.length, 1440);
        final closeUpdate = updates.stream.first;
        socket.add(event(true));
        final close = await closeUpdate.timeout(const Duration(seconds: 5));
        expect(close.$2, isNull);
        expect(close.$1.length, 1440);
        expect(close.$1.last.openTimeMs, end);
        expect((await store.getStorageSummary()).candleCount, 1441);
        await socket.close();
        await disconnected.future.timeout(const Duration(seconds: 5));
        changed = true;
        final repeat = LiveCandles(store, restUri: uri, streamUri: wsUri);
        await repeat.start(
          symbol: 'BTCUSDT',
          now: cutoff,
          onUpdate: (_, _, _) {},
          onDisconnected: (_) {},
        );
        expect((await store.getStorageSummary()).candleCount, 1441);
        final savedSeries = (await store.getSeriesSummaries()).single.series;
        expect((await store.getCandles(savedSeries.id!)).first.high, 12);
        repeat.stop();
      } finally {
        service.stop();
        await updates.close();
        await server.close(force: true);
        await db.close();
      }
    },
  );

  test('network failure aborts before any candles are stored', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final db = LocalDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final store = MarketDataRepository(db);
    server.listen((request) async {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        await WebSocketTransformer.upgrade(request);
      } else {
        request.response.statusCode = 500;
        await request.response.close();
      }
    });
    final service = LiveCandles(
      store,
      restUri: Uri.parse('http://127.0.0.1:${server.port}'),
      streamUri: Uri.parse('ws://127.0.0.1:${server.port}'),
    );
    try {
      await expectLater(
        service.start(
          symbol: 'BTCUSDT',
          onUpdate: (_, _, _) {},
          onDisconnected: (_) {},
        ),
        throwsA(isA<HttpException>()),
      );
      expect((await store.getStorageSummary()).candleCount, 0);
    } finally {
      service.stop();
      await server.close(force: true);
      await db.close();
    }
  });

  test(
    'stopping during history loading closes the session without saving',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final db = LocalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final store = MarketDataRepository(db);
      final requested = Completer<void>();
      server.listen((request) async {
        if (WebSocketTransformer.isUpgradeRequest(request)) {
          await WebSocketTransformer.upgrade(request);
        } else if (!requested.isCompleted) {
          requested.complete();
        }
      });
      final service = LiveCandles(
        store,
        restUri: Uri.parse('http://127.0.0.1:${server.port}'),
        streamUri: Uri.parse('ws://127.0.0.1:${server.port}'),
      );
      try {
        final running = service.start(
          symbol: 'BTCUSDT',
          onUpdate: (_, _, _) => fail('Unexpected update'),
          onDisconnected: (_) => fail('Unexpected disconnection callback'),
        );
        await requested.future.timeout(const Duration(seconds: 5));
        service.stop();
        await running.timeout(const Duration(seconds: 5));
        expect((await store.getStorageSummary()).candleCount, 0);
      } finally {
        service.stop();
        await server.close(force: true);
        await db.close();
      }
    },
  );
}
