import '../models/market_data.dart';
import 'indicator_values.dart';

class SessionVwap {
  static const _dayMs = Duration.millisecondsPerDay;

  int? _session;
  int? _nextOpen;
  bool _complete = false;
  bool _approximate = false;
  double _volume = 0;
  double _quote = 0;
  double _typicalAverage = 0;

  Vwap? add(Candle candle, CandleInterval interval) {
    if (interval == CandleInterval.oneDay) return null;
    final start = candle.openTimeMs - candle.openTimeMs % _dayMs;
    if (_session != start) {
      _session = start;
      _nextOpen = start;
      _complete = true;
      _approximate = false;
      _volume = _quote = _typicalAverage = 0;
    }
    _complete = _complete && candle.openTimeMs == _nextOpen;
    _nextOpen = candle.openTimeMs + interval.duration.inMilliseconds;
    if (!_complete) return null;

    _volume += candle.volumeBase;
    _quote += candle.quoteVolume ?? 0;
    _approximate = _approximate || candle.quoteVolume == null;
    if (_volume == 0 || !_volume.isFinite) return null;
    final typical =
        candle.low +
        (candle.high - candle.low) / 3 +
        (candle.close - candle.low) / 3;
    _typicalAverage +=
        (typical - _typicalAverage) * (candle.volumeBase / _volume);
    final value = _approximate ? _typicalAverage : _quote / _volume;
    return value.isFinite ? (value: value, approximate: _approximate) : null;
  }
}
