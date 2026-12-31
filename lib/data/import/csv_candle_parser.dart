import '../../domain/models/market_data.dart';

enum CsvTimestampUnit { milliseconds, microseconds, iso8601 }

class CsvParseResult {
  const CsvParseResult({
    required this.candles,
    required this.sourceFormat,
    required this.timestampUnit,
    required this.dataRows,
    required this.rejectedRows,
    required this.duplicatesInFile,
    required this.gapCount,
    required this.errors,
  });

  final List<Candle> candles;
  final String sourceFormat;
  final CsvTimestampUnit timestampUnit;
  final int dataRows;
  final int rejectedRows;
  final int duplicatesInFile;
  final int gapCount;
  final List<String> errors;
}

class CsvCandleParser {
  const CsvCandleParser();

  static const _canonicalFields = {
    'open_time',
    'open',
    'high',
    'low',
    'close',
    'volume',
  };

  CsvParseResult parse(
    String csv, {
    required CandleInterval interval,
    DateTime? cutoffUtc,
  }) {
    final normalizedCsv = csv.startsWith('\uFEFF') ? csv.substring(1) : csv;
    final lines = normalizedCsv
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) throw const FormatException('O arquivo CSV está vazio.');

    final first = _readRow(lines.first, 1);
    final firstField = first.first.trim().toLowerCase();
    final hasHeader = int.tryParse(firstField) == null;
    // ISO timestamps and quoted values are not numeric headers.
    final canonicalHeader = hasHeader && firstField == 'open_time';
    if (hasHeader && !canonicalHeader) {
      throw const FormatException(
        'Cabeçalho não reconhecido. Use o formato canônico ou klines Spot.',
      );
    }

    late final List<String> header;
    late final int dataStart;
    late final String sourceFormat;
    if (canonicalHeader && first.length == 12) {
      header = const [
        'open_time',
        'open',
        'high',
        'low',
        'close',
        'volume',
        'close_time',
        'quote_volume',
        'trades',
        'taker_base',
        'taker_quote',
        'ignore',
      ];
      if (first[1].trim().toLowerCase() != 'open' ||
          first[6].trim().toLowerCase() != 'close_time') {
        throw const FormatException('Cabeçalho Spot não reconhecido.');
      }
      dataStart = 1;
      sourceFormat = 'Klines Spot (12 colunas)';
    } else if (canonicalHeader) {
      header = first.map((field) => field.trim().toLowerCase()).toList();
      final names = header.toSet();
      if (!names.containsAll(_canonicalFields) ||
          header.length != names.length ||
          names.any(
            (name) =>
                !_canonicalFields.contains(name) && name != 'quote_volume',
          )) {
        throw const FormatException(
          'O cabeçalho canônico deve conter open_time, open, high, low, '
          'close, volume e, opcionalmente, quote_volume.',
        );
      }
      dataStart = 1;
      sourceFormat = 'CSV canônico';
    } else {
      if (first.length != 12) {
        throw const FormatException(
          'CSV sem cabeçalho precisa ter 12 colunas de klines Spot.',
        );
      }
      header = const [
        'open_time',
        'open',
        'high',
        'low',
        'close',
        'volume',
        'close_time',
        'quote_volume',
        'trades',
        'taker_base',
        'taker_quote',
        'ignore',
      ];
      dataStart = 0;
      sourceFormat = 'Klines Spot (12 colunas)';
    }

    final effectiveCutoff = (cutoffUtc ?? DateTime.now().toUtc())
        .toUtc()
        .millisecondsSinceEpoch;
    final durationMs = interval.duration.inMilliseconds;
    final candlesByTime = <int, Candle>{};
    final errors = <String>[];
    var rejectedRows = 0;
    var duplicatesInFile = 0;
    var timestampUnit = CsvTimestampUnit.milliseconds;
    var unitWasSet = false;

    for (var lineIndex = dataStart; lineIndex < lines.length; lineIndex++) {
      final lineNumber = lineIndex + 1;
      try {
        final fields = _readRow(lines[lineIndex], lineNumber);
        final expectedColumns = header.length;
        if (fields.length != expectedColumns) {
          throw const FormatException('Quantidade de colunas incorreta.');
        }
        final values = <String, String>{};
        for (var i = 0; i < header.length; i++) {
          values[header[i]] = fields[i].trim();
        }

        final parsedTime = _parseTimestamp(values['open_time']!);
        if (unitWasSet && timestampUnit != parsedTime.unit) {
          throw const FormatException(
            'Unidade de timestamp misturada ou ambígua no arquivo.',
          );
        }
        timestampUnit = parsedTime.unit;
        unitWasSet = true;
        final openTime = parsedTime.milliseconds;
        if (openTime % durationMs != 0) {
          throw const FormatException(
            'Timestamp de abertura desalinhado ao timeframe em UTC.',
          );
        }

        final parsedCloseTime = values.containsKey('close_time')
            ? _parseTimestamp(values['close_time']!)
            : null;
        if (parsedCloseTime != null &&
            parsedCloseTime.unit != parsedTime.unit) {
          throw const FormatException(
            'Abertura e fechamento usam unidades de timestamp diferentes.',
          );
        }
        final closeTime =
            parsedCloseTime?.milliseconds ?? openTime + durationMs;
        if (closeTime <= openTime) {
          throw const FormatException('Timestamp de fechamento inválido.');
        }
        if (closeTime < openTime + durationMs - 1 ||
            closeTime > openTime + durationMs) {
          throw const FormatException(
            'Timestamp de fechamento não corresponde ao timeframe informado.',
          );
        }
        if (closeTime > effectiveCutoff) {
          throw const FormatException('Candle ainda não está fechado.');
        }

        final candle = Candle(
          openTimeMs: openTime,
          open: _parseNumber(values['open']!, 'open'),
          high: _parseNumber(values['high']!, 'high'),
          low: _parseNumber(values['low']!, 'low'),
          close: _parseNumber(values['close']!, 'close'),
          volumeBase: _parseNumber(
            values['volume']!,
            'volume',
            allowZero: true,
          ),
          quoteVolume:
              values.containsKey('quote_volume') &&
                  values['quote_volume']!.isNotEmpty
              ? _parseNumber(
                  values['quote_volume']!,
                  'quote_volume',
                  allowZero: true,
                )
              : null,
          closeTimeMs: closeTime,
        );
        if (candle.low > candle.open ||
            candle.low > candle.close ||
            candle.high < candle.open ||
            candle.high < candle.close ||
            candle.low > candle.high) {
          throw const FormatException(
            'Valores OHLC não formam um candle válido.',
          );
        }

        final previous = candlesByTime[candle.openTimeMs];
        if (previous == null) {
          candlesByTime[candle.openTimeMs] = candle;
        } else if (previous.sameValues(candle)) {
          duplicatesInFile++;
        } else {
          throw const FormatException(
            'Duas linhas diferentes usam o mesmo timestamp de abertura.',
          );
        }
      } on FormatException catch (error) {
        rejectedRows++;
        errors.add('Linha $lineNumber: ${error.message}');
      }
    }

    final candles = candlesByTime.values.toList()
      ..sort((a, b) => a.openTimeMs.compareTo(b.openTimeMs));
    var gaps = 0;
    for (var i = 1; i < candles.length; i++) {
      final distance = candles[i].openTimeMs - candles[i - 1].openTimeMs;
      if (distance > durationMs && distance % durationMs == 0) {
        gaps += distance ~/ durationMs - 1;
      }
    }
    return CsvParseResult(
      candles: List.unmodifiable(candles),
      sourceFormat: sourceFormat,
      timestampUnit: unitWasSet ? timestampUnit : CsvTimestampUnit.milliseconds,
      dataRows: lines.length - dataStart,
      rejectedRows: rejectedRows,
      duplicatesInFile: duplicatesInFile,
      gapCount: gaps,
      errors: List.unmodifiable(errors),
    );
  }

  List<String> _readRow(String line, int lineNumber) {
    final fields = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == ',' && !inQuotes) {
        fields.add(field.toString());
        field.clear();
      } else {
        field.write(char);
      }
    }
    if (inQuotes) {
      throw FormatException('Aspas não fechadas na linha $lineNumber.');
    }
    fields.add(field.toString());
    return fields;
  }

  ({int milliseconds, CsvTimestampUnit unit}) _parseTimestamp(String raw) {
    final numeric = int.tryParse(raw);
    if (numeric != null) {
      final digits = raw.startsWith('-') ? raw.length - 1 : raw.length;
      if (digits == 13) {
        return (milliseconds: numeric, unit: CsvTimestampUnit.milliseconds);
      }
      if (digits == 16) {
        return (
          milliseconds: numeric ~/ 1000,
          unit: CsvTimestampUnit.microseconds,
        );
      }
      throw const FormatException(
        'Timestamp numérico deve estar em milissegundos (13 dígitos) ou '
        'microssegundos (16 dígitos).',
      );
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed == null ||
        !RegExp(
          r'(?:Z|[+-]\d{2}:?\d{2})$',
          caseSensitive: false,
        ).hasMatch(raw.trim())) {
      throw const FormatException('Timestamp não reconhecido.');
    }
    return (
      milliseconds: parsed.toUtc().millisecondsSinceEpoch,
      unit: CsvTimestampUnit.iso8601,
    );
  }

  double _parseNumber(String raw, String field, {bool allowZero = false}) {
    final value = double.tryParse(raw);
    if (value == null ||
        !value.isFinite ||
        value < 0 ||
        (!allowZero && value == 0)) {
      throw FormatException('$field deve ser um número finito válido.');
    }
    return value;
  }
}
