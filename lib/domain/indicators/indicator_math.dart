import 'dart:math' as math;

List<double?> sma(List<double> values, int period) {
  if (period < 1) throw RangeError.range(period, 1, null, 'period');
  return [
    for (var i = 0; i < values.length; i++)
      if (i + 1 < period) null else mean(values, i + 1 - period, i + 1),
  ];
}

double mean(List<double> values, int start, int end) {
  var average = 0.0;
  for (var i = start; i < end; i++) {
    average = _blend(average, values[i], 1 / (i - start + 1));
  }
  return average;
}

List<double?> smooth(List<double> values, int period, double alpha) {
  if (period < 1) throw RangeError.range(period, 1, null, 'period');
  final output = List<double?>.filled(values.length, null);
  if (values.length < period) return output;
  var current = mean(values, 0, period);
  output[period - 1] = current;
  for (var i = period; i < values.length; i++) {
    current = _blend(current, values[i], alpha);
    output[i] = current;
  }
  return output;
}

double _blend(double first, double second, double weight) {
  final difference = second - first;
  return difference.isFinite
      ? first + weight * difference
      : first * (1 - weight) + second * weight;
}

List<double?> ema(List<double> values, int period) =>
    smooth(values, period, 2 / (period + 1));

List<double?> wilder(List<double> values, int period) =>
    smooth(values, period, 1 / period);

double deviation(List<double> values, int end, int period, double center) {
  // Scale deviations before squaring so large finite prices can be used.
  var scale = 0.0;
  for (var i = end - period; i < end; i++) {
    scale = math.max(scale, (values[i] - center).abs());
  }
  if (scale == 0) return 0;
  var sum = 0.0;
  for (var i = end - period; i < end; i++) {
    final normalized = (values[i] - center) / scale;
    sum += normalized * normalized;
  }
  return scale * math.sqrt(sum / period);
}
