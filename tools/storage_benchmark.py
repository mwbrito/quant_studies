"""Synthetic local benchmark; creates data only in a temporary directory."""
import os
import sqlite3
import statistics
import tempfile
import time

import pyarrow as pa
import pyarrow.parquet as pq


def measure(fn, repeats=15):
    durations = []
    for _ in range(repeats):
        start = time.perf_counter()
        fn()
        durations.append((time.perf_counter() - start) * 1000)
    return round(statistics.median(durations), 2)


def main():
    count = 35040
    rows = [(i * 900000, 100 + i * .001, 101 + i * .001,
             99 + i * .001, 100.5 + i * .001, 10 + i % 7)
            for i in range(count)]
    columns = ('t', 'o', 'h', 'l', 'c', 'v')
    table = pa.Table.from_pylist([dict(zip(columns, row)) for row in rows])
    with tempfile.TemporaryDirectory() as directory:
        database = os.path.join(directory, 'candles.db')
        parquet = os.path.join(directory, 'candles.parquet')
        db = sqlite3.connect(database)
        db.execute('CREATE TABLE candles(t INTEGER PRIMARY KEY,o REAL,h REAL,l REAL,c REAL,v REAL)')
        start = time.perf_counter()
        db.executemany('INSERT INTO candles VALUES(?,?,?,?,?,?)', rows)
        db.commit()
        sqlite_write = time.perf_counter() - start
        start = time.perf_counter()
        pq.write_table(table, parquet, compression='zstd')
        parquet_write = time.perf_counter() - start
        threshold = rows[-500][0]
        sqlite_read = measure(lambda: db.execute(
            'SELECT * FROM candles WHERE t >= ? ORDER BY t', (threshold,)).fetchall())
        parquet_read = measure(lambda: pq.read_table(
            parquet, filters=[('t', '>=', threshold)]))
        sqlite_full = measure(lambda: db.execute('SELECT * FROM candles').fetchall())
        parquet_full = measure(lambda: pq.read_table(parquet).to_pylist())
        sqlite_bytes = os.path.getsize(database)
        parquet_bytes = os.path.getsize(parquet)
        extra = [(row[0] + count * 900000, *row[1:]) for row in rows[:96]]
        start = time.perf_counter()
        db.executemany('INSERT INTO candles VALUES(?,?,?,?,?,?)', extra)
        db.commit()
        sqlite_append = (time.perf_counter() - start) * 1000
        extra_table = pa.Table.from_pylist([dict(zip(columns, row)) for row in extra])
        start = time.perf_counter()
        combined = pa.concat_tables([pq.read_table(parquet), extra_table])
        pq.write_table(combined, parquet, compression='zstd')
        parquet_append = (time.perf_counter() - start) * 1000
        print(f'candles={count}; sqlite_bytes={sqlite_bytes}; '
              f'parquet_bytes={parquet_bytes}')
        print(f'initial_write_s sqlite={sqlite_write:.3f} parquet={parquet_write:.3f}')
        print(f'last_500_median_ms sqlite={sqlite_read} parquet={parquet_read}')
        print(f'full_read_as_rows_median_ms sqlite={sqlite_full} parquet={parquet_full}')
        print(f'append_96_ms sqlite={sqlite_append:.2f} parquet_rewrite={parquet_append:.2f}')
        db.close()


if __name__ == '__main__':
    main()
