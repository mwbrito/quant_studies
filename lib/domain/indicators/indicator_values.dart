typedef Macd = ({double line, double? signal, double? histogram});
typedef Bollinger = ({
  double middle,
  double upper,
  double lower,
  double? relativeWidth,
  double? percentB,
});
typedef Atr = ({double value, double? percent});
typedef Adx = ({double plusDi, double minusDi, double dx, double? value});
typedef Keltner = ({
  double middle,
  double upper,
  double lower,
  double? width,
  double? position,
});
typedef Vwap = ({double value, bool approximate});

class IndicatorPoint {
  const IndicatorPoint({
    required this.openTimeMs,
    this.ema5,
    this.ema10,
    this.ema20,
    this.sma50,
    this.sma200,
    this.rsi,
    this.macd,
    this.bollinger,
    this.atr,
    this.adx,
    this.vwap,
    this.keltner,
  });

  final int openTimeMs;
  final double? ema5;
  final double? ema10;
  final double? ema20;
  final double? sma50;
  final double? sma200;
  final double? rsi;
  final Macd? macd;
  final Bollinger? bollinger;
  final Atr? atr;
  final Adx? adx;
  final Vwap? vwap;
  final Keltner? keltner;
}
