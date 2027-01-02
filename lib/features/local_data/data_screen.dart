import 'dart:convert';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/import/csv_candle_parser.dart';
import '../../data/download/quick_options.dart';
import '../../data/repositories/market_data_repository.dart';
import '../../domain/models/market_data.dart';
import 'download_screen.dart';

typedef PickedCsv = ({String name, Future<List<int>> Function() readBytes});

CsvParseResult _parseCsvBytes(List<int> bytes, CandleInterval interval) =>
    const CsvCandleParser().parse(
      utf8.decode(bytes, allowMalformed: false),
      interval: interval,
    );

Future<CsvParseResult> _parseCsvInIsolate(
  List<int> bytes,
  CandleInterval interval,
) => Isolate.run(() => _parseCsvBytes(bytes, interval));

Future<PickedCsv?> _pickLocalFile() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['csv'],
  );
  return file == null ? null : (name: file.name, readBytes: file.readAsBytes);
}

class DataScreen extends StatefulWidget {
  const DataScreen({
    required this.repository,
    this.pickCsv = _pickLocalFile,
    this.quickOptions,
    super.key,
  });

  final MarketDataStore repository;
  final QuickOptions? quickOptions;
  final Future<PickedCsv?> Function() pickCsv;

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  StorageSummary? _storage;
  List<SeriesSummary> _series = const [];
  String? _error;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final values = await Future.wait([
        widget.repository.getStorageSummary(),
        widget.repository.getSeriesSummaries(),
      ]);
      if (!mounted) return;
      setState(() {
        _storage = values[0] as StorageSummary;
        _series = values[1] as List<SeriesSummary>;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível ler o banco local: $error';
        _loading = false;
      });
    }
  }

  Future<void> _loadDemo() async {
    setState(() => _busy = true);
    try {
      final inserted = await widget.repository.loadDemoData();
      await _reload();
      if (!mounted) return;
      _message(
        inserted == 0
            ? 'A demonstração sintética já está carregada.'
            : '$inserted candles sintéticos adicionados.',
      );
    } catch (error) {
      if (mounted) _message('Falha ao carregar a demonstração: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCsv() async {
    setState(() => _busy = true);
    try {
      final file = await widget.pickCsv();
      if (!mounted || file == null) return;
      final options = await _askImportMetadata();
      if (!mounted || options == null) return;
      final bytes = await file.readBytes();
      final interval = options.interval;
      final parsed = bytes.length >= 65536
          ? await _parseCsvInIsolate(bytes, interval)
          : _parseCsvBytes(bytes, interval);
      final sourceId = 'csv:${file.name.trim().toLowerCase()}';
      final series = MarketSeries(
        key: SeriesKey(
          symbol: options.symbol,
          interval: options.interval,
          sourceId: sourceId,
        ),
        sourceLabel: file.name,
        origin: DataOrigin.csv,
        importedAtUtc: DateTime.now().toUtc(),
        provenance: 'Arquivo local escolhido pelo usuário: ${file.name}',
      );
      final preview = await widget.repository.previewImport(series, parsed);
      if (mounted) await _showPreview(preview);
    } on FormatException catch (error) {
      _message('CSV não reconhecido: ${error.message}');
    } catch (error) {
      _message('Falha ao preparar a prévia: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_ImportMetadata?> _askImportMetadata() async {
    var symbolInput = 'BTCUSDT';
    String? symbolError;
    var interval = CandleInterval.oneHour;
    return showDialog<_ImportMetadata>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Identificar a série'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informe o símbolo e o timeframe do arquivo. Esses dados '
                'não serão inferidos do nome.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: symbolInput,
                textCapitalization: TextCapitalization.characters,
                onChanged: (value) {
                  symbolInput = value;
                  if (symbolError != null) {
                    setDialogState(() => symbolError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Símbolo (ex.: BTCUSDT)',
                  errorText: symbolError,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<CandleInterval>(
                initialValue: interval,
                decoration: const InputDecoration(labelText: 'Timeframe'),
                items: [
                  for (final item in CandleInterval.standard)
                    DropdownMenuItem(value: item, child: Text(item.label)),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => interval = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final symbol = symbolInput.trim().toUpperCase();
                if (!RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(symbol)) {
                  setDialogState(
                    () => symbolError = 'Use de 4 a 20 letras ou números.',
                  );
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  _ImportMetadata(symbol: symbol, interval: interval),
                );
              },
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPreview(ImportPreview preview) async {
    final shouldImport = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Prévia da importação'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${preview.series.key.symbol} • '
                  '${preview.series.key.interval.label}',
                ),
                Text('Origem: ${preview.series.sourceLabel}'),
                Text('Formato: ${preview.sourceFormat}'),
                Text('Linhas: ${preview.dataRows}'),
                Text('Aceitas: ${preview.acceptedCount}'),
                Text('Duplicadas: ${preview.duplicateCount}'),
                Text('Rejeitadas/conflitos: ${preview.rejectedCount}'),
                Text('Lacunas encontradas: ${preview.gapCount}'),
                Text(
                  'Primeiro candle: ${_formatTime(preview.firstOpenTimeMs)}',
                ),
                Text('Último candle: ${_formatTime(preview.lastOpenTimeMs)}'),
                if (preview.errors.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Linhas com erro:'),
                  for (final error in preview.errors.take(8)) Text('• $error'),
                  if (preview.errors.length > 8)
                    Text('… e mais ${preview.errors.length - 8} erros.'),
                ],
                if (preview.gapCount > 0)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Os intervalos ausentes continuarão visíveis como lacunas.',
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: preview.acceptedCount == 0
                ? null
                : () => Navigator.pop(dialogContext, true),
            child: Text('Importar ${preview.acceptedCount}'),
          ),
        ],
      ),
    );
    if (shouldImport != true || !mounted) return;
    try {
      final result = await widget.repository.commitImport(preview);
      await _reload();
      if (mounted) {
        _message(
          'Importados: ${result.inserted}; duplicados: ${result.duplicates}; '
          'conflitos preservados: ${result.conflicts}.',
        );
      }
    } catch (error) {
      if (mounted) {
        _message('Importação cancelada sem alterar os dados: $error');
      }
    }
  }

  Future<void> _deleteSeries(SeriesSummary summary) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir série?'),
        content: Text(
          'Excluir ${summary.series.key.symbol} ${summary.series.key.interval.label} '
          'e seus ${summary.candleCount} candles locais?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true || summary.series.id == null) return;
    await _remove(() => widget.repository.deleteSeries(summary.series.id!));
  }

  Future<void> _deleteDemo() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover demonstração?'),
        content: const Text(
          'Todas as séries sintéticas serão removidas. Arquivos importados '
          'permanecem intactos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remover demonstração'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    await _remove(widget.repository.deleteAllDemoData);
  }

  Future<void> _remove(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _reload();
    } catch (error) {
      _message('Falha ao remover dados: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatTime(int? milliseconds) {
    if (milliseconds == null) return '—';
    final date = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$year-$month-$day $hour:$minute UTC';
  }

  @override
  Widget build(BuildContext context) {
    final summary = _storage;
    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _reload,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      'Dados locais',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text('Histórico armazenado neste dispositivo'),
                    const SizedBox(height: 20),
                    if (_error != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(_error!),
                        ),
                      ),
                    if (summary != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Armazenamento',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${summary.seriesCount} séries',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              Text('${summary.candleCount} candles'),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DownloadScreen(
                                    repository: widget.repository,
                                    quickOptions: widget.quickOptions,
                                  ),
                                ),
                              );
                              if (mounted) await _reload();
                            },
                      icon: const Icon(Icons.download),
                      label: const Text('Baixar histórico'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _pickCsv,
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('Importar arquivo CSV'),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _busy ? null : _loadDemo,
                      icon: const Icon(Icons.science_outlined),
                      label: const Text('Carregar demonstração sintética'),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Séries disponíveis',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    if (_series.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            'Nenhuma série local. Importe um CSV ou carregue '
                            'a demonstração sintética.',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                      ),
                    for (final item in _series) _seriesCard(item),
                    if (_series.any(
                      (item) => item.series.origin == DataOrigin.synthetic,
                    )) ...[
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _busy ? null : _deleteDemo,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remover toda a demonstração'),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _seriesCard(SeriesSummary summary) {
    final series = summary.series;
    final isDemo = series.origin == DataOrigin.synthetic;
    return Card(
      child: ListTile(
        title: Text('${series.key.symbol} • ${series.key.interval.label}'),
        subtitle: Text(
          '${isDemo ? 'Demonstração sintética' : series.sourceLabel}\n'
          '${summary.candleCount} candles • '
          '${_formatTime(summary.firstOpenTimeMs)} – '
          '${_formatTime(summary.lastOpenTimeMs)}\n'
          'Importação registrada: '
          '${_formatTime(series.importedAtUtc.millisecondsSinceEpoch)}',
        ),
        trailing: IconButton(
          tooltip:
              'Excluir série ${series.key.symbol} ${series.key.interval.label}',
          onPressed: _busy ? null : () => _deleteSeries(summary),
          icon: const Icon(Icons.delete_outline),
        ),
      ),
    );
  }
}

class _ImportMetadata {
  const _ImportMetadata({required this.symbol, required this.interval});

  final String symbol;
  final CandleInterval interval;
}
