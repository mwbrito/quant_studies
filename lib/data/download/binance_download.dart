import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import '../../domain/models/market_data.dart';
import '../import/csv_candle_parser.dart';
import '../repositories/market_data_repository.dart';

class DownloadCancelled implements Exception {}

class BinanceDownload {
  BinanceDownload(this.repository, {Uri? baseUri})
    : baseUri = baseUri ?? Uri.https('data.binance.vision');

  final MarketDataStore repository;
  final Uri baseUri;
  HttpClient? _client;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  Future<({int inserted, int duplicates, int rejected, int missing})> run({
    required String symbol,
    required CandleInterval interval,
    required int days,
    required void Function(int, int) onProgress,
    DateTime? now,
  }) async {
    final date = (now ?? DateTime.now()).toUtc();
    final end = DateTime.utc(date.year, date.month, date.day);
    final start = end.subtract(Duration(days: days));
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    _client = client;
    final candles = <Candle>[];
    var missing = 0;
    var rejected = 0;
    var rows = 0;
    var fileDuplicates = 0;
    final apiInterval = interval == CandleInterval.oneDay
        ? '1d'
        : interval.label;
    try {
      for (var i = 0; i < days; i++) {
        if (_cancelled) throw DownloadCancelled();
        final day = start.add(Duration(days: i));
        final stamp =
            '${day.year.toString().padLeft(4, '0')}-'
            '${day.month.toString().padLeft(2, '0')}-'
            '${day.day.toString().padLeft(2, '0')}';
        final name = '$symbol-$apiInterval-$stamp';
        final uri = baseUri.resolve(
          '/data/spot/daily/klines/$symbol/$apiInterval/$name.zip',
        );
        final response = await (await client.getUrl(uri))
            .close()
            .timeout(const Duration(seconds: 45));
        if (response.statusCode == 404) {
          await response.drain<void>();
          missing++;
          onProgress(i + 1, days);
          continue;
        }
        if (response.statusCode != 200) {
          throw HttpException('HTTP ${response.statusCode}', uri: uri);
        }
        final bytes = <int>[];
        await for (final chunk in response.timeout(
          const Duration(seconds: 45),
        )) {
          bytes.addAll(chunk);
          if (bytes.length > 20 * 1024 * 1024) {
            throw const FormatException('Arquivo excede o limite de 20 MB.');
          }
        }
        final archive = ZipDecoder().decodeBytes(bytes, verify: true);
        final files = archive.files.where((file) => file.isFile).toList();
        if (files.length != 1 ||
            files.single.name != '$name.csv' ||
            files.single.size > 40 * 1024 * 1024) {
          throw const FormatException('Arquivo ZIP inesperado.');
        }
        final parsed = const CsvCandleParser().parse(
          utf8.decode(files.single.content as List<int>),
          interval: interval,
          cutoffUtc: end,
        );
        rows += parsed.dataRows;
        rejected += parsed.rejectedRows;
        fileDuplicates += parsed.duplicatesInFile;
        candles.addAll(
          parsed.candles.where(
            (c) =>
                c.openTimeMs >= start.millisecondsSinceEpoch &&
                c.openTimeMs < end.millisecondsSinceEpoch,
          ),
        );
        onProgress(i + 1, days);
      }
      if (_cancelled) throw DownloadCancelled();
      if (candles.isEmpty) {
        throw const FormatException('Nenhum candle disponível para o período.');
      }
      candles.sort((a, b) => a.openTimeMs.compareTo(b.openTimeMs));
      final series = MarketSeries(
        key: SeriesKey(
          symbol: symbol,
          interval: interval,
          sourceId: 'binance-vision-spot',
        ),
        sourceLabel: 'Binance Vision Spot',
        origin: DataOrigin.csv,
        importedAtUtc: DateTime.now().toUtc(),
        provenance:
            'https://data.binance.vision/data/spot/daily/klines/'
            '$symbol/$apiInterval/',
      );
      final parsed = CsvParseResult(
        candles: candles,
        sourceFormat: 'Binance Vision Spot',
        timestampUnit: CsvTimestampUnit.milliseconds,
        dataRows: rows,
        rejectedRows: rejected,
        duplicatesInFile: fileDuplicates,
        gapCount: missing,
        errors: const [],
      );
      final preview = await repository.previewImport(series, parsed);
      if (_cancelled) throw DownloadCancelled();
      final result = await repository.commitImport(preview);
      return (
        inserted: result.inserted,
        duplicates: result.duplicates,
        rejected: preview.rejectedCount + result.conflicts,
        missing: missing,
      );
    } catch (_) {
      if (_cancelled) throw DownloadCancelled();
      rethrow;
    } finally {
      client.close(force: true);
      _client = null;
    }
  }
}
