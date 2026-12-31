import 'package:material_ui/material_ui.dart';

import '../../domain/analytics/market_diagnostics.dart';
import 'analysis_data.dart';

class DiagnosisCard extends StatelessWidget {
  const DiagnosisCard({required this.data, super.key});

  final AnalysisData data;

  @override
  Widget build(BuildContext context) {
    final close = data.candles.last.close;
    final diagnosis = diagnose(close, data.points);
    final point = diagnosis.point;
    final rsi = point.rsi;
    final rsiBand = rsi != null && rsi > 70
        ? ' · Sobrecompra'
        : rsi != null && rsi < 30
        ? ' · Sobrevenda'
        : '';
    final volatility = diagnosis.percentile;
    final vwap = point.vwap;
    final referenceLabel = vwap?.approximate == true ? 'VWAP aprox.' : 'VWAP';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _axis(
              context,
              'Tendência',
              diagnosis.trend.label,
              'Close ${formatValue(close)} · EMA 20 ${formatValue(point.ema20)}'
                  ' · SMA 50 ${formatValue(point.sma50)}'
                  '\nForça (ADX 14) ${formatValue(point.adx?.value)}',
            ),
            _axis(
              context,
              'Momentum',
              '${diagnosis.momentum?.label ?? 'Indeterminado'}$rsiBand',
              'RSI 14 ${formatValue(rsi)} · MACD ${formatValue(point.macd?.line)}',
            ),
            _axis(
              context,
              'Volatilidade',
              diagnosis.volatility?.label ?? 'Indeterminada',
              'ATR% ${formatValue(point.atr?.percent)}'
                  '\n${volatility == null ? 'Comparação requer 100 ATR% anteriores válidos.' : 'Percentil $volatility em relação aos 100 ATR% anteriores.'}',
            ),
            _axis(
              context,
              'Referência',
              diagnosis.reference == null
                  ? 'N/D'
                  : '${diagnosis.reference!.label} do $referenceLabel',
              data.step == Duration.millisecondsPerDay
                  ? 'VWAP de sessão disponível apenas nos intervalos intradiários.'
                  : 'Close ${formatValue(close)} · $referenceLabel ${formatValue(vwap?.value)}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _axis(
    BuildContext context,
    String name,
    String label,
    String detail,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$name · $label', style: Theme.of(context).textTheme.titleSmall),
        Text(detail),
      ],
    ),
  );
}
