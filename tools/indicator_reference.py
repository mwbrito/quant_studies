"""Independent reference for the synthetic checkpoint in the M2 Dart tests."""

from math import fsum
from statistics import mean, pstdev


def average_series(values, n, weight):
    if len(values) < n:
        return []
    result = [mean(values[:n])]
    for value in values[n:]:
        result.append(fsum((result[-1] * (1 - weight), value * weight)))
    return result


def ema(values, n):
    return average_series(values, n, 2 / (n + 1))


def wilder(values):
    return average_series(values, 14, 1 / 14)


def main():
    close = [100 + i * 0.2 + i % 7 - i % 5 for i in range(216)]
    high = [c + 2 + i % 3 for i, c in enumerate(close)]
    low = [c - 1 - i % 4 for i, c in enumerate(close)]
    volume = [1 + i % 6 for i in range(len(close))]
    changes = [b - a for a, b in zip(close, close[1:])]
    gains = wilder([max(x, 0) for x in changes])
    losses = wilder([max(-x, 0) for x in changes])
    macd = [a - b for a, b in zip(ema(close, 12)[14:], ema(close, 26))]
    signal = ema(macd, 9)[-1]
    middle = mean(close[-20:])
    spread = 2 * pstdev(close[-20:])
    tr = [high[0] - low[0]] + [
        max(h - l, abs(h - prev), abs(l - prev))
        for h, l, prev in zip(high[1:], low[1:], close)
    ]
    atr = wilder(tr)[-1]
    up = [b - a for a, b in zip(high, high[1:])]
    down = [a - b for a, b in zip(low, low[1:])]
    ranges = wilder(tr[1:])
    pos = wilder([u if u > max(d, 0) else 0 for u, d in zip(up, down)])
    neg = wilder([d if d > max(u, 0) else 0 for u, d in zip(up, down)])
    plus = [100 * p / r for p, r in zip(pos, ranges)]
    minus = [100 * n / r for n, r in zip(neg, ranges)]
    dx = [100 * abs(p - n) / (p + n) for p, n in zip(plus, minus)]
    session = slice(-24, None)
    print([
        ema(close, 5)[-1], ema(close, 10)[-1], ema(close, 20)[-1],
        mean(close[-50:]), mean(close[-200:]),
        100 - 100 / (1 + gains[-1] / losses[-1]),
        macd[-1], signal, macd[-1] - signal,
        middle, middle + spread, middle - spread,
        2 * spread / middle, (close[-1] - middle + spread) / (2 * spread),
        atr, 100 * atr / close[-1], plus[-1], minus[-1], dx[-1],
        wilder(dx)[-1],
        fsum(c * v for c, v in zip(close[session], volume[session]))
        / sum(volume[session]),
        ema(close, 20)[-1] + 2 * atr, ema(close, 20)[-1] - 2 * atr,
    ])


if __name__ == "__main__":
    main()
