"""Aggregate NASA FIRMS thermal detections by acquisition minute and sensor for H9."""

from __future__ import annotations

import argparse
from collections import Counter
import csv
from datetime import date, datetime, time, timedelta, timezone
from pathlib import Path
from typing import NamedTuple, TextIO


KST = timezone(timedelta(hours=9), "KST")
DEFAULT_INPUT = Path(__file__).resolve().parent / "data" / "firms_andong_20250322-0331.csv"
REQUIRED = {"acq_date", "acq_time", "satellite", "instrument"}
COLUMNS = ("acquired_at_utc", "acquired_at_kst", "satellite", "instrument", "detection_count")


class Observation(NamedTuple):
    acquired_at_utc: datetime
    satellite: str
    instrument: str


def acquired_at(raw_date: str, raw_time: str) -> datetime:
    """FIRMS uses UTC, and numeric CSV exports may drop leading zeroes from HHMM."""
    calendar_date = date.fromisoformat(raw_date)
    if calendar_date.isoformat() != raw_date:
        raise ValueError("acq_date must be YYYY-MM-DD")
    if not (1 <= len(raw_time) <= 4 and raw_time.isascii() and raw_time.isdecimal()):
        raise ValueError("acq_time must contain one to four ASCII HHMM digits")
    hour, minute = divmod(int(raw_time), 100)
    return datetime.combine(calendar_date, time(hour, minute), timezone.utc)


def aggregate(source: TextIO) -> Counter[Observation]:
    reader = csv.DictReader(source, strict=True)
    header = reader.fieldnames or []
    missing = REQUIRED.difference(header)
    if missing:
        raise ValueError(f"missing columns: {', '.join(sorted(missing))}")
    if len(set(header)) != len(header):
        raise ValueError("duplicate CSV columns")

    counts: Counter[Observation] = Counter()
    for row in reader:
        try:
            if None in row or any(value is None for value in row.values()):
                raise ValueError("wrong number of columns")
            satellite, instrument = row["satellite"].strip(), row["instrument"].strip()
            if not satellite or not instrument:
                raise ValueError("satellite and instrument are required")
            instant = acquired_at(row["acq_date"].strip(), row["acq_time"].strip())
        except ValueError as error:
            raise ValueError(f"line {reader.line_num}: {error}") from error
        counts[Observation(instant, satellite, instrument)] += 1
    if not counts:
        raise ValueError("no FIRMS detection rows")
    return counts


def write_summary(target: TextIO, counts: Counter[Observation]) -> None:
    writer = csv.writer(target, lineterminator="\n")
    writer.writerow(COLUMNS)
    for obs, count in sorted(counts.items()):
        writer.writerow((
            obs.acquired_at_utc.isoformat(timespec="minutes"),
            obs.acquired_at_utc.astimezone(KST).isoformat(timespec="minutes"),
            obs.satellite, obs.instrument, count,
        ))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=DEFAULT_INPUT, help="FIRMS CSV (defaults to the tracked subset)")
    parser.add_argument("--output", type=Path, required=True, help="write the acquisition-minute CSV here")
    args = parser.parse_args()
    try:
        if args.input.resolve() == args.output.resolve() or (args.output.exists() and args.input.samefile(args.output)):
            raise ValueError("input and output must be different files")
        with args.input.open(encoding="utf-8-sig", newline="") as source:
            counts = aggregate(source)
        with args.output.open("w", encoding="utf-8", newline="") as target:
            write_summary(target, counts)
    except (OSError, csv.Error, ValueError) as error:
        parser.exit(1, f"H9 FIRMS: {error}\n")
    dates = [obs.acquired_at_utc.astimezone(KST) for obs in counts]
    print(f"{sum(counts.values())} FIRMS rows, {len(counts)} sensor/minute groups; "
          f"KST {min(dates).isoformat(timespec='minutes')} to {max(dates).isoformat(timespec='minutes')}")


if __name__ == "__main__":
    main()
