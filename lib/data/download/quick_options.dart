import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../db/local_database.dart';

class BinanceCatalog {
  BinanceCatalog({Uri? baseUri})
    : baseUri = baseUri ?? Uri.https('data-api.binance.vision');
  final Uri baseUri;

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    final uri = baseUri.resolve(path).replace(queryParameters: query);
    try {
      final response = await (await client.getUrl(uri))
          .close()
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      return jsonDecode(
        await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 20)),
      );
    } finally {
      client.close(force: true);
    }
  }

  bool _spot(dynamic item) =>
      item is Map &&
      item['status'] == 'TRADING' &&
      item['isSpotTradingAllowed'] == true;

  Future<String> validate(String input, {bool appendUsdt = true}) async {
    var symbol = input.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{2,30}$').hasMatch(symbol)) {
      throw const FormatException('Informe um ativo ou par válido.');
    }
    try {
      dynamic data;
      try {
        data = await _get('/api/v3/exchangeInfo', {'symbol': symbol});
      } on HttpException catch (error) {
        if (error.message != 'HTTP 400' ||
            !appendUsdt ||
            symbol.endsWith('USDT')) {
          rethrow;
        }
        symbol += 'USDT';
        data = await _get('/api/v3/exchangeInfo', {'symbol': symbol});
      }
      final symbols = data is Map ? data['symbols'] : null;
      if (symbols is! List ||
          symbols.length != 1 ||
          symbols.first['symbol'] != symbol ||
          !_spot(symbols.first)) {
        throw const FormatException(
          'Par inexistente, inativo ou indisponível para Spot.',
        );
      }
    } on HttpException catch (error) {
      if (error.message == 'HTTP 400') {
        throw const FormatException(
          'Par inexistente, inativo ou indisponível para Spot.',
        );
      }
      throw const FormatException(
        'Não foi possível validar o par. Verifique a conexão e tente novamente.',
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'Não foi possível validar o par. Verifique a conexão e tente novamente.',
      );
    }
    return symbol;
  }

  Future<List<String>> ranking() async {
    final results = await Future.wait([
      _get('/api/v3/exchangeInfo'),
      _get('/api/v3/ticker/24hr'),
    ]);
    final info = results[0];
    final tickers = results[1];
    if (info is! Map || info['symbols'] is! List || tickers is! List) {
      throw const FormatException('Catálogo inválido.');
    }
    final eligible = <String>{
      for (final item in info['symbols'])
        if (_spot(item) &&
            item['quoteAsset'] == 'USDT' &&
            item['symbol'] is String)
          item['symbol'] as String,
    };
    final volumes = <(String, double)>[];
    for (final item in tickers) {
      if (item is! Map ||
          item['symbol'] is! String ||
          !eligible.contains(item['symbol'])) {
        continue;
      }
      final volume = double.tryParse('${item['quoteVolume']}');
      if (volume != null && volume.isFinite && volume >= 0) {
        volumes.add((item['symbol'] as String, volume));
      }
    }
    volumes.sort((a, b) {
      final order = b.$2.compareTo(a.$2);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
    if (volumes.isEmpty) throw const FormatException('Ranking indisponível.');
    return volumes.take(10).map((item) => item.$1).toList();
  }
}

class QuickOptions extends ValueNotifier<List<String>> {
  QuickOptions(
    this.database, {
    BinanceCatalog? catalog,
    DateTime Function()? now,
  }) : catalog = catalog ?? BinanceCatalog(),
       now = now ?? DateTime.now,
       super(defaults);
  static const defaults = <String>['BTCUSDT', 'ETHUSDT', 'SOLUSDT'];
  static final ValueNotifier<List<String>> fallback = ValueNotifier(defaults);
  final LocalDatabase database;
  final BinanceCatalog catalog;
  final DateTime Function() now;

  Future<void> initialize() async {
    try {
      final db = await database.database;
      final rows = await db.query('quick_options', where: 'id = 1');
      DateTime? updated;
      if (rows.isNotEmpty) {
        final parsed = jsonDecode(rows.single['symbols'] as String);
        if (parsed is List &&
            parsed.isNotEmpty &&
            parsed.every((v) => v is String)) {
          value = List<String>.unmodifiable(parsed.cast<String>());
          updated = DateTime.fromMillisecondsSinceEpoch(
            rows.single['updated_at_utc'] as int,
            isUtc: true,
          );
        }
      }
      if (updated != null &&
          now().toUtc().difference(updated) < const Duration(days: 7)) {
        return;
      }
      final ranked = await catalog.ranking();
      await db.insert('quick_options', {
        'id': 1,
        'symbols': jsonEncode(ranked),
        'updated_at_utc': now().toUtc().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      value = List.unmodifiable(ranked);
    } catch (_) {
      // Keep the saved list and retry on the next app launch.
    }
  }
}
