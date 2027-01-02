import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';

import '../../domain/models/market_data.dart';
import '../import/csv_candle_parser.dart';
import '../repositories/market_data_repository.dart';

class DownloadCancelled implements Exception {}

CsvParseResult _parseArchive(
  List<int> bytes,
  String name,
  CandleInterval interval,
  DateTime cutoff,
) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: true);
  final files = archive.files.where((file) => file.isFile).toList();
  if (files.length != 1 ||
      files.single.name != '$name.csv' ||
      files.single.size > 40 * 1024 * 1024) {
    throw const FormatException('Arquivo ZIP inesperado.');
  }
  return const CsvCandleParser().parse(
    utf8.decode(files.single.content as List<int>),
    interval: interval,
    cutoffUtc: cutoff,
  );
}

Future<CsvParseResult> _parseArchiveInIsolate(
  List<int> bytes,
  String name,
  CandleInterval interval,
  DateTime cutoff,
) => Isolate.run(() => _parseArchive(bytes, name, interval, cutoff));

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
      var processed = 0;
      Future<bool> fetch(DateTime day, {required bool monthly}) async {
        if (_cancelled) throw DownloadCancelled();
        final stamp =
            '${day.year.toString().padLeft(4, '0')}-'
            '${day.month.toString().padLeft(2, '0')}'
            '${monthly ? '' : '-${day.day.toString().padLeft(2, '0')}'}';
        final name = '$symbol-$apiInterval-$stamp';
        final frequency = monthly ? 'monthly' : 'daily';
        final uri = baseUri.resolve(
          '/data/spot/$frequency/klines/$symbol/$apiInterval/$name.zip',
        );
        final response = await (await client.getUrl(uri))
            .close()
            .timeout(const Duration(seconds: 45));
        if (response.statusCode == 404) {
          await response.drain<void>();
          return false;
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
        final cutoff = monthly ? DateTime.utc(day.year, day.month + 1) : end;
        final parsed = monthly || bytes.length >= 65536
            ? await _parseArchiveInIsolate(bytes, name, interval, cutoff)
            : _parseArchive(bytes, name, interval, cutoff);
        if (_cancelled) throw DownloadCancelled();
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
        return true;
      }

      void progress(int count) {
        processed += count;
        onProgress(processed, days);
      }

      for (var monthStart = start; monthStart.isBefore(end);) {
        final nextMonth = DateTime.utc(monthStart.year, monthStart.month + 1);
        final monthEnd = nextMonth.isBefore(end) ? nextMonth : end;
        final count = monthEnd.difference(monthStart).inDays;
        if (count >= 16 && await fetch(monthStart, monthly: true)) {
          progress(count);
        } else {
          var nextDay = 0;
          Future<void> worker() async {
            while (nextDay < count) {
              final day = monthStart.add(Duration(days: nextDay++));
              if (!await fetch(day, monthly: false)) missing++;
              if (_cancelled) throw DownloadCancelled();
              progress(1);
            }
          }

          try {
            await Future.wait(
              List.generate(count < 4 ? count : 4, (_) => worker()),
              eagerError: true,
            );
          } catch (_) {
            client.close(force: true);
            rethrow;
          }
        }
        monthStart = monthEnd;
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
            'https://data.binance.vision/data/spot/'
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
