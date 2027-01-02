import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/models/market_data.dart';
import '../import/csv_candle_parser.dart';
import '../repositories/market_data_repository.dart';

/// A single, explicitly started 1-minute market-data session.
class LiveCandles {
  LiveCandles(this.store, {Uri? restUri, Uri? streamUri})
    : restUri = restUri ?? Uri.https('data-api.binance.vision'),
      streamUri = streamUri ?? Uri.parse('wss://data-stream.binance.vision');

  final MarketDataStore store;
  final Uri restUri;
  final Uri streamUri;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  bool _stopped = false;
  Future<void> _pending = Future.value();
  int _lastEvent = -1;
  int _closedThrough = -1;

  static const sourceId = 'binance-spot-api';

  Future<void> start({
    required String symbol,
    required void Function(List<Candle>, Candle?, DateTime?) onUpdate,
    required void Function(Object?) onDisconnected,
    DateTime? now,
  }) async {
    final normalized = symbol.toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{2,30}$').hasMatch(normalized)) {
      throw const FormatException('Símbolo inválido.');
    }
    final cutoff = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final end = cutoff - cutoff % 60000;
    final start = end - 1440 * 60000;
    final series = MarketSeries(
      key: SeriesKey(
        symbol: normalized,
        interval: CandleInterval.oneMinute,
        sourceId: sourceId,
      ),
      sourceLabel: 'Binance Spot · API',
      origin: DataOrigin.csv,
      importedAtUtc: DateTime.now().toUtc(),
      provenance: 'https://data-api.binance.vision/api/v3/klines',
    );
    final events = <String>[];
    var ready = false;
    List<Candle> history = [];
    Candle? open;
    DateTime? updated;

    void fail(Object? error) {
      if (_stopped) return;
      _stopped = true;
      _client.close(force: true);
      _subscription?.cancel();
      _socket?.close();
      onDisconnected(error);
    }

    Future<void> handle(String message) async {
      if (_stopped) return;
      final event = jsonDecode(message);
      if (event is! Map || event['e'] != 'kline' || event['s'] != normalized) {
        throw const FormatException('Evento de mercado inesperado.');
      }
      final k = event['k'];
      if (k is! Map ||
          k['s'] != normalized ||
          k['i'] != '1m' ||
          k['x'] is! bool ||
          event['E'] is! int) {
        throw const FormatException('Candle de mercado inválido.');
      }
      final eventTime = event['E'] as int;
      if (eventTime < _lastEvent) return;
      final candle = _parseRow([
        k['t'],
        k['o'],
        k['h'],
        k['l'],
        k['c'],
        k['v'],
        k['T'],
        k['q'],
        0,
        0,
        0,
        0,
      ]);
      if (candle.openTimeMs < _closedThrough) return;
      _lastEvent = eventTime;
      updated = DateTime.fromMillisecondsSinceEpoch(eventTime, isUtc: true);
      if (k['x'] == true) {
        if (candle.openTimeMs + 59999 > eventTime) {
          throw const FormatException(
            'Candle fechado antes do fim do intervalo.',
          );
        }
        await _save(series, [candle]);
        if (_stopped) return;
        _closedThrough = candle.openTimeMs + 60000;
        history = await _read(series);
        if (_stopped) return;
        open = null;
      } else if (candle.openTimeMs >= _closedThrough) {
        open = candle;
      }
      if (!_stopped) onUpdate(history, open, updated);
    }

    void enqueue(String message) {
      _pending = _pending.then((_) => handle(message)).catchError((
        Object error,
      ) {
        fail(error);
      });
    }

    try {
      final socket = await WebSocket.connect(
        streamUri
            .resolve('/ws/${normalized.toLowerCase()}@kline_1m')
            .toString(),
      ).timeout(const Duration(seconds: 20));
      if (_stopped) {
        await socket.close();
        return;
      }
      _socket = socket;
      _subscription = socket.listen(
        (event) {
          if (event is! String) {
            fail(const FormatException('Mensagem inesperada.'));
            return;
          }
          if (ready) {
            enqueue(event);
          } else {
            events.add(event);
          }
        },
        onError: (Object error) => fail(error),
        onDone: () => fail(null),
      );
      final candles = <Candle>[];
      for (var page = start; page < end; page += 1000 * 60000) {
        final pageEnd = page + 1000 * 60000 < end ? page + 1000 * 60000 : end;
        final uri = restUri
            .resolve('/api/v3/klines')
            .replace(
              queryParameters: {
                'symbol': normalized,
                'interval': '1m',
                'startTime': '$page',
                'endTime': '${pageEnd - 1}',
                'limit': '1000',
              },
            );
        final response = await (await _client.getUrl(uri))
            .close()
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          throw HttpException('HTTP ${response.statusCode}', uri: uri);
        }
        final body = await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 30));
        final decoded = jsonDecode(body);
        if (decoded is! List || decoded.length > 1000) {
          throw const FormatException('Resposta de candles inválida.');
        }
        for (final row in decoded) {
          if (row is! List || row.length != 12) {
            throw const FormatException('Candle inválido.');
          }
          final candle = _parseRow(row);
          if (candle.openTimeMs < page || candle.openTimeMs >= pageEnd) {
            throw const FormatException('Candle fora do período solicitado.');
          }
          candles.add(candle);
        }
      }
      if (_stopped) return;
      candles.sort((a, b) => a.openTimeMs.compareTo(b.openTimeMs));
      if (candles.isEmpty) {
        throw const FormatException('Nenhum candle disponível.');
      }
      for (var i = 1; i < candles.length; i++) {
        if (candles[i - 1].openTimeMs == candles[i].openTimeMs) {
          throw const FormatException('Candle repetido na resposta.');
        }
      }
      await _save(series, candles);
      if (_stopped) return;
      history = await _read(series);
      if (_stopped) return;
      _closedThrough = end;
      onUpdate(history, null, null);
      ready = true;
      for (final event in events) {
        enqueue(event);
      }
    } catch (_) {
      if (!_stopped) {
        stop();
        rethrow;
      }
    }
  }

  Candle _parseRow(List<dynamic> row) {
    if (row.length != 12 ||
        row.any(
          (value) =>
              value == null || value.toString().contains(RegExp(r'[,\r\n]')),
        )) {
      throw const FormatException('Candle inválido.');
    }
    final open = int.tryParse('${row[0]}');
    if (open == null) throw const FormatException('Timestamp inválido.');
    final result = const CsvCandleParser().parse(
      '${row.join(',')}\n',
      interval: CandleInterval.oneMinute,
      cutoffUtc: DateTime.fromMillisecondsSinceEpoch(open + 60000, isUtc: true),
    );
    if (result.rejectedRows != 0 || result.candles.length != 1) {
      throw const FormatException('Candle OHLCV inválido.');
    }
    return result.candles.single;
  }

  Future<void> _save(MarketSeries series, List<Candle> candles) async {
    final recentStore = store;
    if (recentStore is RecentCandleStore) {
      if (!_stopped) {
        await (recentStore as RecentCandleStore).saveLiveCandles(
          series,
          candles,
        );
      }
      return;
    }
    final parsed = CsvParseResult(
      candles: candles,
      sourceFormat: 'Binance Spot · API',
      timestampUnit: CsvTimestampUnit.milliseconds,
      dataRows: candles.length,
      rejectedRows: 0,
      duplicatesInFile: 0,
      gapCount: 0,
      errors: const [],
    );
    final preview = await store.previewImport(series, parsed);
    if (!_stopped) await store.commitImport(preview);
  }

  Future<List<Candle>> _read(MarketSeries series) async {
    final recentStore = store;
    if (recentStore is RecentCandleStore) {
      return (recentStore as RecentCandleStore).getRecentCandles(
        series.key,
        1440,
      );
    }
    final summaries = await store.getSeriesSummaries();
    final summary = summaries.firstWhere(
      (s) =>
          s.series.key.symbol == series.key.symbol &&
          s.series.key.interval == CandleInterval.oneMinute &&
          s.series.key.sourceId == sourceId,
    );
    final candles = await store.getCandles(summary.series.id!);
    return candles.length > 1440
        ? candles.sublist(candles.length - 1440)
        : candles;
  }

  void stop() {
    _stopped = true;
    _client.close(force: true);
    _subscription?.cancel();
    _socket?.close();
  }
}
