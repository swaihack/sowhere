"""Compare reviewed evacuation alerts by KMA ASOS station-hour wind band."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import csv
from datetime import datetime, timedelta, timezone
from decimal import Decimal, InvalidOperation
from pathlib import Path
import re
from statistics import median

from e1 import action_set, EVACUATION, unique_records

KST = timezone(timedelta(hours=9))
STATIONS = {"136": "안동시", "278": "의성군", "276": "청송군", "277": "영덕군"}
REGIONS = {station: re.compile(rf"(?<![가-힣]){region}(?![가-힣])") for station, region in STATIONS.items()}
BANDS = ("7m/s 미만", "7m/s 이상")


def kst_time(value: str) -> datetime:
    stamp = datetime.fromisoformat(value.strip())
    if " " not in value.strip() and "T" not in value.strip():
        raise ValueError("timestamp lacks time of day")
    return stamp.replace(tzinfo=KST) if stamp.tzinfo is None else stamp.astimezone(KST)


def hour(stamp: datetime) -> datetime:
    return stamp.replace(minute=0, second=0, microsecond=0)


def read_csv(path: Path, expected: set[str]) -> list[dict[str, str]]:
    with path.open(encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f, strict=True)
        if not expected <= set(reader.fieldnames or ()):
            raise ValueError(f"{path.name}: missing fields: {', '.join(sorted(expected - set(reader.fieldnames or ())))}")
        rows = list(reader)
        if not rows or any(None in r or None in r.values() for r in rows):
            raise ValueError(f"{path.name}: blank or malformed data")
    return rows


def load_weather(rows: list[dict[str, str]]) -> dict[tuple[str, datetime], Decimal | None]:
    weather = {}
    for row in rows:
        station = row["stnId"].strip()
        if station not in STATIONS:
            continue
        ts = kst_time(row["tm"])
        key = station, ts
        if ts != hour(ts) or key in weather:
            raise ValueError(f"{station} {ts}: duplicated or non-hourly ASOS sample")
        raw = row["ws"].strip()
        try:
            wind = Decimal(raw) if raw not in ("", "-99", "-999") else None
        except InvalidOperation as error:
            raise ValueError(f"{station} {ts}: invalid wind reading") from error
        if wind is not None and (not wind.is_finite() or wind < 0):
            raise ValueError(f"{station} {ts}: invalid wind reading")
        weather[key] = wind
    if not weather:
        raise ValueError("no data from the selected ASOS stations")
    return weather


def compare(review: list[dict[str, str]], weather: dict, start: datetime, end: datetime):
    if start >= end or start != hour(start) or end != hour(end):
        raise ValueError("start/end must delimit a nonempty KST hour window")
    hours, alerts, corrections = Counter(), Counter(), Counter()
    intervals = defaultdict(list)
    tracked = defaultdict(list)
    no_station = no_weather = 0
    for (station, stamp), wind in weather.items():
        if wind is not None and start <= stamp < end:
            hours[station, wind >= 7] += 1
    if not hours:
        raise ValueError("no measured wind hours in analysis window")
    for msg_id, row in unique_records(review, "msg_id").items():
        ts = kst_time(row["issued_at"])
        if not start <= ts < end:
            continue
        try:
            actions = action_set(row["reviewer_action"])
        except ValueError as error:
            raise ValueError(f"unreviewed alert {msg_id}") from error
        if not actions & EVACUATION:
            continue
        flag = row["reviewer_is_correction"].strip().lower()
        if flag not in ("true", "false"):
            raise ValueError(f"evacuation alert {msg_id} needs a correction flag")
        matched = [station for station, rx in REGIONS.items() if rx.search(row["received_region"])]
        if not matched:
            no_station += 1
        for station in matched:
            tracked[station].append((ts, msg_id, flag == "true"))
    for station, events in tracked.items():
        previous = None
        for ts, _, correction in sorted(events):
            wind = weather.get((station, hour(ts)))
            if wind is None:
                no_weather += 1
            else:
                key = station, wind >= 7
                alerts[key] += 1
                corrections[key] += correction
                if previous is not None:
                    intervals[key].append((ts - previous).total_seconds() / 60)
            previous = ts
    return hours, alerts, corrections, intervals, no_station, no_weather


def markdown(result, start: datetime, end: datetime) -> str:
    hours, alerts, corrections, intervals, no_station, no_weather = result
    lines = ["# H7 · 풍속 구간과 대피 문자", "", f"한국 시각 {start:%Y-%m-%d %H:%M} 이상, {end:%Y-%m-%d %H:%M} 미만.", "",
             "| ASOS 지점 | 풍속 | 관측 시간 | 대피·집결 건 | 시간당 건수 | 발송 간격 중앙값(분) | 정정 문자 건 |",
             "|---|---|---:|---:|---:|---:|---:|"]
    for station, city in STATIONS.items():
        for high, band in enumerate(BANDS):
            key = station, bool(high)
            n = hours[key]
            rate = f"{alerts[key] / n:.3f}" if n else "—"
            gap = f"{median(intervals[key]):.1f}" if intervals[key] else "—"
            observations = f"{alerts[key]} | {rate} | {gap} | {corrections[key]}" if n else "— | — | — | —"
            lines.append(f"| {city} {station} | {band} | {n} | {observations} |")
    lines.extend(["", f"- 대응 관측소가 없는 대피·집결 문자: {no_station}건. 대응 지점에서 풍속이 없는 문자–지점 쌍: {no_weather}건.",
                  "- 수신지역별로 집계하므로 여러 지역에 발송된 문자는 서로 다른 지점에 각각 한 번 들어갈 수 있다. 지점별 수를 전국 고유 문자 수로 합산하지 않는다.",
                  "- 같은 지점의 직전 대피·집결 문자와의 간격을 뒤 문자의 발송 시간 풍속에 배정했다. 정정은 변경 쌍이 아닌 사람이 정정으로 표시한 대피·집결 문자 수다.",
                  "- 관측소 풍속과 문자 발송의 동시 변화를 비교하며, 풍속이 발송을 일으켰다는 뜻은 아니다.", ""])
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("review", "asos", "output"):
        parser.add_argument(f"--{arg}", type=Path, required=True)
    parser.add_argument("--start", default="2025-03-22 00:00")
    parser.add_argument("--end", default="2025-04-01 00:00", help="exclusive")
    args = parser.parse_args()
    try:
        start, end = kst_time(args.start), kst_time(args.end)
        weather = load_weather(read_csv(args.asos, {"stnId", "tm", "ws"}))
        review = read_csv(args.review, {"msg_id", "issued_at", "received_region", "reviewer_action", "reviewer_is_correction"})
        result = compare(review, weather, start, end)
        with args.output.open("x", encoding="utf-8", newline="") as f:
            f.write(markdown(result, start, end))
    except (OSError, ValueError, csv.Error) as error:
        parser.exit(1, f"H7: {error}\n")


if __name__ == "__main__":
    main()
