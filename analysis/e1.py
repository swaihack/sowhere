"""Score frozen AI extractions against explicitly selected human-reviewed alerts."""
from __future__ import annotations

import argparse
from collections import Counter
import csv
import json
from pathlib import Path

ACTIONS = {"EVACUATE", "GATHER", "STAY_INDOOR", "AVOID_ROAD", "LIFT", "INFO"}
MODES = {"명령", "권고", "안내"}
EVACUATION = {"EVACUATE", "GATHER"}
REVIEW_FIELDS = {"msg_id", "reviewer_action", "reviewer_is_correction", "reviewer_instructions_json"}
DETAIL_FIELDS = ("mode", "targets", "destination")
LABELS = {
    "action": "행동", "count": "지시 개수", "mode": "방식", "targets": "대상 읍·면·리",
    "destination": "목적지", "correction": "정정 여부", "full": "상세 항목 전체 일치",
}


def unique_records(items, key):
    out = {}
    for record in items:
        if not isinstance(record, dict) or not isinstance(record.get(key), str) or not record[key].strip():
            raise ValueError(f"missing {key}")
        row_id = record[key].strip()
        if row_id in out:
            raise ValueError(f"duplicate {key}: {row_id}")
        out[row_id] = record
    return out


def action_set(value: str) -> set[str]:
    labels = {part.strip() for part in value.split("|")}
    if not labels <= ACTIONS:
        raise ValueError("missing or unknown reviewer_action")
    return labels


def target_tuple(target):
    if not isinstance(target, dict):
        raise ValueError("invalid target")
    city, town, village, numbered = (target.get(k) for k in ("sigungu", "eupmyeon", "ri", "riNumbered"))
    if not isinstance(city, str) or not city.strip() or type(numbered) is not bool or (numbered and not village):
        raise ValueError("invalid administrative target")
    if any(v is not None and (not isinstance(v, str) or not v.strip()) for v in (town, village)) or (village and not town):
        raise ValueError("invalid administrative target hierarchy")
    return city.strip(), (town or "").strip(), (village or "").strip(), numbered


def instructions(value) -> list[tuple]:
    if not isinstance(value, list) or not value:
        raise ValueError("detailed extraction requires a nonempty instruction array")
    out = []
    for item in value:
        if not isinstance(item, dict):
            raise ValueError("invalid instruction")
        action, mode, targets = (item.get(k) for k in ("action", "mode", "targets"))
        if not isinstance(action, str) or action not in ACTIONS or not isinstance(mode, str) or mode not in MODES or not isinstance(targets, list):
            raise ValueError("invalid action, mode or targets")
        if not {"destinationName", "destinationVague"} <= item.keys():
            raise ValueError("missing destination fields")
        name, vague = item["destinationName"], item["destinationVague"]
        if type(vague) is not bool or (name is not None and (not isinstance(name, str) or not name.strip() or vague)):
            raise ValueError("invalid destination")
        out.append((action, mode, tuple(sorted(map(target_tuple, targets))), (name.strip() if name else None, vague)))
    return out


def reviewed(row) -> tuple[set[str], bool | None, list[tuple] | None]:
    actions = action_set(row["reviewer_action"])
    flag = row["reviewer_is_correction"].strip().lower()
    if flag not in ("", "true", "false"):
        raise ValueError("reviewer_is_correction must be true or false")
    correction = None if not flag else flag == "true"
    raw = row["reviewer_instructions_json"].strip()
    if not (actions & EVACUATION or correction or raw):
        return actions, correction, None
    if correction is None or not raw:
        raise ValueError("detailed review needs correction flag and instruction JSON")
    details = instructions(json.loads(raw))
    if {i[0] for i in details} != actions:
        raise ValueError("reviewer_action differs from reviewed instruction JSON")
    return actions, correction, details


def score(review_rows: dict, predictions: dict, holdout: list[str]) -> tuple[Counter, Counter, Counter]:
    correct, totals, errors = Counter(), Counter(), Counter()
    if not holdout or len(set(holdout)) != len(holdout):
        raise ValueError("holdout IDs must be nonempty and unique")
    for msg_id in holdout:
        if msg_id not in review_rows or msg_id not in predictions:
            raise ValueError(f"holdout ID {msg_id} missing in review CSV or AI JSONL")
        try:
            actions, correction, gold = reviewed(review_rows[msg_id])
        except (ValueError, TypeError) as error:
            raise ValueError(f"human review {msg_id}: {error}") from error
        fields = ["action", *(('count', *DETAIL_FIELDS, 'correction', 'full') if gold is not None else ())]
        totals.update(fields)
        ai = predictions[msg_id].get("extraction")
        try:
            if not isinstance(ai, dict) or type(ai.get("isCorrection")) is not bool:
                raise ValueError("no usable AI extraction")
            found = instructions(ai.get("instructions"))
        except (ValueError, TypeError):
            errors["미생성·형식 오류"] += 1
            continue
        outcomes = {"action": {i[0] for i in found} == actions}
        if gold is not None:
            outcomes.update(count=len(found) == len(gold), correction=ai["isCorrection"] == correction)
            for idx, key in enumerate(DETAIL_FIELDS, 1):
                outcomes[key] = Counter((i[0], i[idx]) for i in found) == Counter((i[0], i[idx]) for i in gold)
            outcomes["full"] = Counter(found) == Counter(gold) and outcomes["correction"]
        correct.update(field for field, ok in outcomes.items() if ok)
        errors.update(LABELS[field] for field, ok in outcomes.items() if not ok and field != "full")
    return correct, totals, errors


def report(correct: Counter, totals: Counter, errors: Counter) -> str:
    lines = ["# E1 · AI 추출 평가", "", "지정한 평가 표본만 사용했다. 결과를 만들지 못했거나 형식이 잘못된 문자도 분모에 포함한다.",
             "상세 항목은 행동별로 묶고, 전체 일치는 지시 안에서 각 필드의 연결도 비교한다.", "", "| 항목 | 일치/대상 | 일치율 |", "|---|---:|---:|"]
    for field, title in LABELS.items():
        n = totals[field]
        lines.append(f"| {title} | {correct[field]}/{n} | {correct[field] / n:.1%} |" if n else f"| {title} | 0/0 | — |")
    lines.extend(("", "## 오류 유형 (한 문자에 여러 유형 가능)", ""))
    lines.extend([f"- {name}: {n}건" for name, n in errors.most_common()] or ["- 없음"])
    return "\n".join(lines) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("review", "extracted", "holdout", "output"):
        parser.add_argument(f"--{arg}", type=Path, required=True)
    args = parser.parse_args()
    try:
        with args.review.open(encoding="utf-8-sig", newline="") as handle:
            reader = csv.DictReader(handle, strict=True)
            if not REVIEW_FIELDS <= set(reader.fieldnames or ()):
                raise ValueError("review CSV missing required columns")
            rows = list(reader)
            if any(None in row or None in row.values() for row in rows):
                raise ValueError("malformed review CSV row")
        with args.extracted.open(encoding="utf-8-sig") as handle:
            predictions = unique_records((json.loads(line) for line in handle if line.strip()), "msg_id")
        ids = [line.strip() for line in args.holdout.read_text(encoding="utf-8-sig").splitlines() if line.strip()]
        result = score(unique_records(rows, "msg_id"), predictions, ids)
        with args.output.open("x", encoding="utf-8", newline="") as handle:
            handle.write(report(*result))
    except (OSError, ValueError, TypeError, csv.Error) as error:
        parser.exit(1, f"E1: {error}\n")


if __name__ == "__main__":
    main()
