import 'package:material_ui/material_ui.dart';

import '../../data/download/binance_download.dart';
import '../../data/repositories/market_data_repository.dart';
import '../../domain/models/market_data.dart';

class DownloadScreen extends StatefulWidget {
  const DownloadScreen({required this.repository, super.key});
  final MarketDataStore repository;

  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

class _DownloadScreenState extends State<DownloadScreen> {
  String symbol = 'BTCUSDT';
  CandleInterval interval = CandleInterval.oneHour;
  int days = 90;
  int progress = 0;
  bool busy = false;
  bool saving = false;
  String? message;
  BinanceDownload? download;

  Future<void> start() async {
    final task = BinanceDownload(widget.repository);
    download = task;
    setState(() {
      busy = true;
      saving = false;
      progress = 0;
      message = null;
    });
    try {
      final result = await task.run(
        symbol: symbol,
        interval: interval,
        days: days,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              progress = done;
              saving = done == total;
            });
          }
        },
      );
      if (mounted) {
        setState(() {
          message =
              'Salvos: ${result.inserted} · Duplicados: ${result.duplicates}'
              ' · Rejeitados/conflitos: ${result.rejected}'
              ' · Dias indisponíveis: ${result.missing}';
        });
      }
    } on DownloadCancelled {
      if (mounted) setState(() => message = 'Download cancelado.');
    } catch (error) {
      if (mounted) {
        setState(() => message = 'Não foi possível baixar o histórico: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          saving = false;
        });
      }
    }
  }

  @override
  void dispose() {
    download?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Baixar histórico')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Binance Vision · Spot · arquivos públicos diários UTC'),
          const Text(
            'Dados sujeitos aos termos da Binance Vision, incluindo '
            'a licença CC BY-NC-SA 4.0 e restrições de uso.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: symbol,
            decoration: const InputDecoration(labelText: 'Criptoativo'),
            items: [
              for (final value in ['BTCUSDT', 'ETHUSDT', 'SOLUSDT'])
                DropdownMenuItem(value: value, child: Text(value)),
            ],
            onChanged: busy ? null : (value) => setState(() => symbol = value!),
          ),
          DropdownButtonFormField<CandleInterval>(
            initialValue: interval,
            decoration: const InputDecoration(labelText: 'Intervalo'),
            items: [
              for (final value in CandleInterval.values)
                DropdownMenuItem(value: value, child: Text(value.label)),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => interval = value!),
          ),
          DropdownButtonFormField<int>(
            initialValue: days,
            decoration: const InputDecoration(labelText: 'Período'),
            items: [
              for (final value in [30, 90, 365])
                DropdownMenuItem(value: value, child: Text('$value dias')),
            ],
            onChanged: busy ? null : (value) => setState(() => days = value!),
          ),
          const SizedBox(height: 20),
          if (busy) ...[
            LinearProgressIndicator(value: progress / days),
            Text(
              saving
                  ? 'Salvando no dispositivo…'
                  : 'Arquivos verificados: $progress de $days',
            ),
            if (!saving)
              TextButton(
                onPressed: () => download?.cancel(),
                child: const Text('Cancelar download'),
              ),
          ] else
            FilledButton(
              onPressed: start,
              child: const Text('Baixar e salvar'),
            ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(message!),
            ),
        ],
      ),
    ),
  );
}
