"""Compute C-4 H1/H2 and join reviewed evacuation texts to FIRMS observation minutes."""
from __future__ import annotations

import argparse
from bisect import bisect_right
from collections import Counter
import csv
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import re
from typing import Iterator, TextIO
import unicodedata

from h9_firms import COLUMNS as FIRMS_FIELDS, KST

ROOT = Path(__file__).resolve().parent
REVIEW_FIELDS = (
    "msg_id", "issued_at", "received_region", "body", "official_level", "disaster_type",
    "reviewer_action", "reviewer_is_correction", "reviewer_instructions_json", "reviewer_notes",
)
ACTIONS = ("EVACUATE", "GATHER", "STAY_INDOOR", "AVOID_ROAD", "LIFT", "INFO")
EVACUATION = {"EVACUATE", "GATHER"}
MODES = ("명령", "권고", "안내")
INSTRUCTION_FIELDS = {"targets", "targetGroups", "action", "mode", "destinationName", "destinationVague", "evidence"}
TARGET_FIELDS = {"sigungu", "eupmyeon", "ri", "riNumbered"}
CITY_COUNTY = re.compile(r"(?:[가-힣]+(?:도|특별시|광역시|특별자치시) )?(?P<local>[가-힣]+[시군])")
PROVINCE_LEVEL_CITY = ("특별시", "광역시", "특별자치시")
JOIN_FIELDS = (
    "acquired_at_utc", "acquired_at_kst", "detection_count", "sensor_count",
    "interval_end_utc", "interval_end_kst", "interval_minutes", "evacuation_messages",
)


@dataclass(frozen=True)
class Instruction:
    action: str
    narrow_sigungu: frozenset[str]
    destination_name: str | None


@dataclass(frozen=True)
class Review:
    issued_at: datetime
    broad_recipients: tuple[str, ...]
    evacuation: tuple[Instruction, ...]


@dataclass(frozen=True)
class Metrics:
    evacuation_total: int
    h1_total: int
    h1_narrow: int
    h1_by_region: dict[str, tuple[int, int]]  # (narrow messages, broad-recipient messages)
    h2_unspecified: int
    h2_mixed: int


@dataclass(frozen=True)
class Minute:
    utc: datetime
    detection_count: int
    sensor_count: int


@dataclass(frozen=True)
class Join:
    observations: tuple[Minute, ...]
    interval_counts: tuple[int, ...]
    before_first: int
    at_or_after_last: int


def rows(source: TextIO, required: tuple[str, ...]) -> Iterator[tuple[int, dict[str, str]]]:
    reader = csv.DictReader(source, strict=True)
    header = reader.fieldnames or []
    if len(set(header)) != len(header):
        raise ValueError("duplicate CSV columns")
    if missing := set(required).difference(header):
        raise ValueError(f"missing CSV columns: {', '.join(sorted(missing))}")
    for row in reader:
        if None in row or any(value is None for value in row.values()):
            raise ValueError(f"line {reader.line_num}: wrong number of CSV columns")
        yield reader.line_num, row


def timestamp(raw: str, field: str) -> datetime:
    raw = raw.strip()
    if raw.endswith("Z"):
        raw = raw[:-1] + "+00:00"
    try:
        value = datetime.fromisoformat(raw)
    except ValueError:
        raise ValueError(f"{field} must be an ISO 8601 timestamp with a UTC offset") from None
    if value.utcoffset() is None:
        raise ValueError(f"{field} must include a UTC offset")
    return value


def region_name(value: str) -> str:
    return " ".join(unicodedata.normalize("NFC", value).split())


def city_county_recipients(value: str) -> tuple[str, ...]:
    # The export stores comma-separated recipients, including subordinate 읍/면/동/구.
    recipients = set()
    for part in value.split(","):
        name = region_name(part).removesuffix(" 전체")
        if CITY_COUNTY.fullmatch(name) and not name.endswith(PROVINCE_LEVEL_CITY):
            recipients.add(name)
    return tuple(sorted(recipients))


def text(value: object, field: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{field} must be a nonblank string")
    return value


def optional_text(value: object, field: str) -> str | None:
    return None if value is None else text(value, field)


def json_object(items: list[tuple[str, object]]) -> dict[str, object]:
    obj = dict(items)
    if len(obj) != len(items):
        raise ValueError("reviewer_instructions_json contains a duplicate object key")
    return obj


def invalid_json_constant(_constant: str) -> None:
    raise ValueError("reviewer_instructions_json contains a non-JSON constant")


def instructions(raw: str, body: str) -> tuple[Instruction, ...]:
    try:
        data = json.loads(raw, object_pairs_hook=json_object, parse_constant=invalid_json_constant)
    except (json.JSONDecodeError, RecursionError):
        raise ValueError("reviewer_instructions_json is not valid JSON") from None
    if not isinstance(data, list) or not data:
        raise ValueError("reviewer_instructions_json must be a nonempty array")

    parsed = []
    for index, record in enumerate(data):
        label = f"instructions[{index}]"
        if not isinstance(record, dict) or record.keys() != INSTRUCTION_FIELDS:
            raise ValueError(f"{label} must contain exactly the documented instruction fields")
        if record["action"] not in ACTIONS or record["mode"] not in MODES:
            raise ValueError(f"{label} has an unknown action or mode")
        if text(record["evidence"], f"{label}.evidence") not in body:
            raise ValueError(f"{label}.evidence must be copied from the message body")
        destination = optional_text(record["destinationName"], f"{label}.destinationName")
        vague = record["destinationVague"]
        if type(vague) is not bool:
            raise ValueError(f"{label}.destinationVague must be a boolean")
        if destination is not None and (vague or destination not in body):
            raise ValueError(f"{label}.destinationName must be null if vague, otherwise copied from the message body")
        groups = record["targetGroups"]
        if not isinstance(groups, list) or any(not isinstance(group, str) or not group.strip() for group in groups):
            raise ValueError(f"{label}.targetGroups must be an array of nonblank strings")
        if not isinstance(record["targets"], list):
            raise ValueError(f"{label}.targets must be an array")

        narrow = set()
        for target_index, target in enumerate(record["targets"]):
            target_label = f"{label}.targets[{target_index}]"
            if not isinstance(target, dict) or target.keys() != TARGET_FIELDS:
                raise ValueError(f"{target_label} must contain exactly the documented target fields")
            sigungu = region_name(text(target["sigungu"], f"{target_label}.sigungu"))
            eupmyeon = optional_text(target["eupmyeon"], f"{target_label}.eupmyeon")
            ri = optional_text(target["ri"], f"{target_label}.ri")
            numbered = target["riNumbered"]
            if type(numbered) is not bool or (numbered and ri is None):
                raise ValueError(f"{target_label}.riNumbered must be boolean and requires a ri when true")
            if ri is not None and re.search(r"\d+리$", ri.strip()):
                raise ValueError(f"{target_label}.ri must omit administrative village numbering")
            if (eupmyeon and eupmyeon.strip().endswith(("읍", "면"))) or (ri and ri.strip().endswith("리")):
                narrow.add(sigungu)
        parsed.append(Instruction(record["action"], frozenset(narrow), destination))
    return tuple(parsed)


def read_reviews(source: TextIO) -> list[Review]:
    reviews = []
    seen = set()
    incomplete: Counter[str] = Counter()
    for line, row in rows(source, REVIEW_FIELDS):
        try:
            msg_id = text(row["msg_id"], "msg_id").strip()
            if msg_id in seen:
                raise ValueError("duplicate msg_id")
            seen.add(msg_id)
            issued_at = timestamp(row["issued_at"], "issued_at").astimezone(timezone.utc)
            recipients = city_county_recipients(text(row["received_region"], "received_region"))
            body = text(row["body"], "body")
            raw_action = row["reviewer_action"].strip()
            if not raw_action:
                incomplete["missing reviewer_action"] += 1
                continue
            actions = [action.strip() for action in raw_action.split("|")]
            if any(action not in ACTIONS for action in actions) or len(set(actions)) != len(actions):
                raise ValueError("reviewer_action must contain distinct allowed actions separated by |")
            correction = row["reviewer_is_correction"].strip()
            if correction not in ("", "true", "false"):
                raise ValueError("reviewer_is_correction must be true or false when entered")
            raw_detail = row["reviewer_instructions_json"].strip()
            detailed = bool(EVACUATION.intersection(actions) or correction == "true" or raw_detail)
            if detailed and (not correction or not raw_detail):
                incomplete["missing correction flag or detailed instructions"] += 1
                continue
            detail = instructions(raw_detail, body) if detailed else ()
            if detailed and set(actions) != {item.action for item in detail}:
                raise ValueError("reviewer_action and detailed instruction actions must agree")
            reviews.append(Review(issued_at, recipients, tuple(item for item in detail if item.action in EVACUATION)))
        except (ValueError, OverflowError) as error:
            raise ValueError(f"review line {line}: {error}") from error

    if incomplete:
        summary = "; ".join(f"{count} {reason}" for reason, count in incomplete.items())
        raise ValueError(f"human review incomplete ({summary}); no metrics or join were written")
    if not reviews:
        raise ValueError("review CSV has no messages")
    return reviews


def measure(reviews: list[Review]) -> Metrics:
    broad: Counter[str] = Counter()
    narrowed: Counter[str] = Counter()
    evacuation_total = h1_total = h1_narrow = h2_unspecified = h2_mixed = 0
    for review in reviews:
        if not review.evacuation:
            continue
        evacuation_total += 1
        named = sum(item.destination_name is not None for item in review.evacuation)
        h2_unspecified += named == 0
        h2_mixed += 0 < named < len(review.evacuation)

        if not review.broad_recipients:
            continue
        h1_total += 1
        broad.update(review.broad_recipients)
        target_names = set().union(*(item.narrow_sigungu for item in review.evacuation))
        matching = set()
        for target_name in target_names:
            # The reviewed sigungu is usually bare; accept a full name when present.
            candidates = [region for region in review.broad_recipients if target_name in (region, region.split()[-1])]
            if len(candidates) > 1:
                raise ValueError("ambiguous reviewed sigungu: use a province-qualified name for same-name recipients")
            matching.update(candidates)
        narrowed.update(matching)
        h1_narrow += bool(matching)

    by_region = {region: (narrowed[region], broad[region]) for region in sorted(broad)}
    return Metrics(evacuation_total, h1_total, h1_narrow, by_region, h2_unspecified, h2_mixed)


def read_firms(source: TextIO) -> tuple[Minute, ...]:
    sensor_rows = set()
    detections: Counter[datetime] = Counter()
    sensors: Counter[datetime] = Counter()
    for line, row in rows(source, FIRMS_FIELDS):
        try:
            utc = timestamp(row["acquired_at_utc"], "acquired_at_utc")
            kst = timestamp(row["acquired_at_kst"], "acquired_at_kst")
            if utc.utcoffset() != timedelta(0) or kst.utcoffset() != timedelta(hours=9) or utc != kst:
                raise ValueError("UTC and KST columns must represent the same instant with +00:00 and +09:00 offsets")
            if utc.second or utc.microsecond:
                raise ValueError("FIRMS observations must be aligned to a minute")
            key = (utc, text(row["satellite"], "satellite").strip(), text(row["instrument"], "instrument").strip())
            if key in sensor_rows:
                raise ValueError("duplicate minute/satellite/instrument group")
            raw_count = row["detection_count"].strip()
            if not raw_count.isascii() or not raw_count.isdecimal() or (count := int(raw_count)) < 1:
                raise ValueError("detection_count must be a positive integer")
            sensor_rows.add(key)
            detections[utc] += count
            sensors[utc] += 1
        except (ValueError, OverflowError) as error:
            raise ValueError(f"FIRMS line {line}: {error}") from error
    if len(detections) < 2:
        raise ValueError("H9 requires at least two distinct FIRMS observation minutes")
    return tuple(Minute(utc, detections[utc], sensors[utc]) for utc in sorted(detections))


def join_h9(reviews: list[Review], observations: tuple[Minute, ...]) -> Join:
    boundaries = [minute.utc for minute in observations]
    counts = [0] * (len(boundaries) - 1)
    before = after = 0
    for review in reviews:
        if not review.evacuation:
            continue
        index = bisect_right(boundaries, review.issued_at) - 1
        if index < 0:
            before += 1
        elif index == len(counts):
            after += 1
        else:
            counts[index] += 1
    return Join(observations, tuple(counts), before, after)


def minute_text(instant: datetime, tz: timezone = timezone.utc) -> str:
    return instant.astimezone(tz).isoformat(timespec="minutes")


def write_h9(output: TextIO, join: Join) -> None:
    writer = csv.writer(output, lineterminator="\n")
    writer.writerow(JOIN_FIELDS)
    for index, minute in enumerate(join.observations):
        if index < len(join.interval_counts):
            end = join.observations[index + 1].utc
            elapsed = (end - minute.utc) // timedelta(minutes=1)
            interval = (minute_text(end), minute_text(end, KST), elapsed, join.interval_counts[index])
        else:
            # Retain the last detection observation without inventing a following interval.
            interval = ("", "", "", "")
        writer.writerow((minute_text(minute.utc), minute_text(minute.utc, KST),
                         minute.detection_count, minute.sensor_count, *interval))


def ratio(numerator: int, denominator: int) -> str:
    return f"{numerator}/{denominator} ({numerator / denominator:.1%})" if denominator else "0/0 (산출 불가)"


def markdown(review_count: int, metrics: Metrics, join: Join, ai: bool = False) -> str:
    first, last = join.observations[0], join.observations[-1]
    lines = [
        "# C-4 · 재난문자와 FIRMS 관측",
        "",
        ("> **AI 추출 결과로 계산한 값이다. 사람 검수를 거치지 않았다.** 아래의 \"검수\"는 AI 추출로 바꿔 읽는다. 추출 정확도는 `e1.md`에서 따로 잰다.\n\n"
         f"AI 추출 {review_count}건." if ai else f"사람 검수 완료 {review_count}건.") + f" `EVACUATE` 또는 `GATHER`로 검수된 문자 {metrics.evacuation_total}건(문자당 한 번).",
        "",
        "## H1 · 시·군 전체 수신 문자 중 읍·면·리로 대상을 좁힌 비율",
        "",
        f"**{ratio(metrics.h1_narrow, metrics.h1_total)}**",
        "",
        "쉼표로 나뉜 수신지역 중 시·군 전체 표기가 하나 이상 있는 대피·집결 문자가 분모다. 읍·면·동·구 등으로 이미 좁힌 수신지역과 광역 단위는 포함하지 않는다.",
        "해당 시·군을 대상으로 한 대피·집결 지시 중 검수된 읍·면·리가 하나 이상 있으면 분자에 넣는다. 전체는 문자당 한 번, 지자체별은 해당 시·군마다 한 번이므로 지역 합계는 전체와 다를 수 있다.",
        "",
        "| 시·군 | 좁힌 문자 / 시·군 전체 수신 대피·집결 문자 |",
        "|---|---:|",
    ]
    lines.extend(f"| {region} | {ratio(*counts)} |" for region, counts in metrics.h1_by_region.items())
    lines.extend([
        "",
        "## H2 · 특정된 대피·집결지가 없는 문자 비율",
        "",
        f"**{ratio(metrics.h2_unspecified, metrics.evacuation_total)}**",
        "",
        "대피·집결 지시의 `destinationName`이 모두 `null`(생략 또는 모호함)인 문자만 분자에 넣는다. 다른 행동의 목적지는 사용하지 않는다.",
        f"특정된 목적지와 미지정 목적지가 함께 있는 문자 **{metrics.h2_mixed}건**은 분모에만 포함했다.",
        "",
        "## H9 · FIRMS 관측 분 사이의 대피·집결 문자",
        "",
        f"KST 관측 범위: {minute_text(first.utc, KST)} ~ {minute_text(last.utc, KST)}.",
        f"서로 다른 관측 분 {len(join.observations)}개, 구간 {len(join.interval_counts)}개. 탐지 레코드 {sum(item.detection_count for item in join.observations)}건.",
        "센서가 같은 분에 관측한 경우 그 분의 탐지 수를 합산한다. 인접 분을 합치지 않으며, 관측 분을 고유 위성 통과로 해석하지 않는다.",
        "문자 발송 시각은 분 단위로 반올림하지 않고 다음 관측 분 전까지(`시작 ≤ 발송 < 끝`) 한 구간에만 배정한다. 마지막 관측 분의 다음 구간은 정의하지 않는다.",
        "",
        f"- 구간 내: **{sum(join.interval_counts)}건**",
        f"- 첫 관측 분 전 제외: **{join.before_first}건**",
        f"- 마지막 관측 분과 같거나 이후 제외: **{join.at_or_after_last}건**",
        "",
        "시간만 결합했다. FIRMS 사각 범위와 문자 수신지역은 일치하지 않으며, 구간 길이도 다르다. 탐지 수는 산불 규모나 원인을 뜻하지 않으며, 미관측 시간에 탐지 또는 산불이 없었다고 볼 수 없다.",
        "",
        "## 별도 또는 보류",
        "",
        "- H4 별도: 원본에 발신 기관 열이 없어 본문 끝 서명(`[안동시]`)을 발신 기관으로 썼다. `h4.md` 참고.",
        "- H6 별도: 기존 H6 키워드 집계를 사용한다.",
        "- H7 보류: ASOS 시간별 풍속 자료(안동 136·의성 278·청송 276·영덕 277)가 제공되지 않았다.",
        "- E1 및 최종 그래프는 이 도구에서 산출하지 않는다.",
        "",
    ])
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review", type=Path, default=ROOT / "data/review.csv", help="completed human review CSV")
    parser.add_argument("--firms", type=Path, default=ROOT / "out/h9_firms_detections.csv", help="CSV from h9_firms.py")
    parser.add_argument("--ai", action="store_true", help="the input is AI extraction, not human review")
    parser.add_argument("--output", type=Path, required=True, help="new metrics Markdown path")
    parser.add_argument("--h9-output", type=Path, help="optional new H9 join CSV path")
    args = parser.parse_args()
    try:
        outputs = [args.output] + ([args.h9_output] if args.h9_output is not None else [])
        inputs = {args.review.resolve(), args.firms.resolve()}
        destinations = {path.resolve() for path in outputs}
        if destinations & inputs or len(destinations) != len(outputs):
            raise ValueError("input and output paths must all be distinct")
        for path in outputs:
            if path.exists() or path.is_symlink():
                raise FileExistsError(f"output already exists: {path}")
        with args.review.open(encoding="utf-8-sig", newline="") as source:
            reviews = read_reviews(source)
        metrics = measure(reviews)
        with args.firms.open(encoding="utf-8-sig", newline="") as source:
            join = join_h9(reviews, read_firms(source))
        with args.output.open("x", encoding="utf-8", newline="") as output:
            output.write(markdown(len(reviews), metrics, join, args.ai))
        if args.h9_output is not None:
            with args.h9_output.open("x", encoding="utf-8", newline="") as output:
                write_h9(output, join)
    except (OSError, csv.Error, ValueError) as error:
        parser.exit(1, f"C-4 metrics: {error}\n")


if __name__ == "__main__":
    main()
