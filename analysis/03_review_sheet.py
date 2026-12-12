"""Build a blank E1 review sheet and an H6 keyword count from filtered alerts."""
from __future__ import annotations

import argparse
from collections import Counter
import csv
from pathlib import Path

FIELDS = ("msg_id", "issued_at", "received_region", "body", "official_level", "disaster_type")
REVIEW_FIELDS = ("reviewer_action", "reviewer_is_correction", "reviewer_instructions_json", "reviewer_notes")
TERMS = ("등산객", "관광객", "방문객")
ROOT = Path(__file__).resolve().parent


def read_alerts(path: Path) -> list[dict[str, str]]:
    alerts = []
    seen = set()
    with path.open(encoding="utf-8-sig", newline="") as source:
        reader = csv.DictReader(source, strict=True)
        if not set(FIELDS).issubset(reader.fieldnames or ()):
            raise ValueError("filtered CSV is missing required columns")
        for row in reader:
            if None in row or any(value is None for value in row.values()):
                raise ValueError(f"line {reader.line_num}: malformed CSV row")
            record = {key: row[key] for key in FIELDS}
            msg_id = record["msg_id"].strip()
            if not msg_id or msg_id in seen or not record["body"].strip():
                raise ValueError(f"line {reader.line_num}: empty or duplicate ID, or missing body")
            if any(value.lstrip().startswith(("=", "+", "-", "@")) for value in record.values()):
                raise ValueError(f"line {reader.line_num}: formula-like cell must be reviewed before export")
            alerts.append(record)
            seen.add(msg_id)
    if not alerts:
        raise ValueError("filtered CSV has no alerts")
    return alerts


def h6_counts(alerts: list[dict[str, str]]) -> tuple[int, Counter[str], int]:
    terms: Counter[str] = Counter()
    total = overlaps = 0
    for alert in alerts:
        hits = {term for term in TERMS if term in alert["body"]}
        terms.update(hits)
        total += bool(hits)
        overlaps += len(hits) > 1
    return total, terms, overlaps


def write_review(path: Path, alerts: list[dict[str, str]]) -> None:
    # Refuse to overwrite: a preexisting review sheet may contain human labels.
    with path.open("x", encoding="utf-8-sig", newline="") as output:
        writer = csv.DictWriter(output, fieldnames=FIELDS + REVIEW_FIELDS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(alerts)


def h6_markdown(alerts: list[dict[str, str]]) -> str:
    total, counts, overlaps = h6_counts(alerts)
    lines = ["# H6 · 재난문자의 방문자 언급", "", f"세 단어 중 하나 이상 포함: **{total}/{len(alerts)}건**", "",
             "| 원문 표현 | 문자 수 |", "|---|---:|"]
    lines.extend(f"| {term} | {counts[term]} |" for term in TERMS)
    lines.extend(["", f"같은 단어의 반복은 1건으로 세며, 서로 다른 단어가 겹친 문자는 {overlaps}건이다.",
                  "본문의 문자열 일치만 집계했다. 실제 방문자 수나 대피 대상 판정은 아니다.", ""])
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=ROOT / "data/filtered.csv")
    parser.add_argument("--review", type=Path, required=True, help="new review CSV; existing files are protected")
    parser.add_argument("--h6", type=Path, required=True, help="new H6 summary as Markdown")
    args = parser.parse_args()
    if args.review.resolve() == args.h6.resolve():
        parser.error("review and H6 output paths must differ")
    try:
        for path in (args.review, args.h6):
            if path.exists() or path.is_symlink():
                raise FileExistsError(f"output already exists: {path}")
        alerts = read_alerts(args.input)
        write_review(args.review, alerts)
        with args.h6.open("x", encoding="utf-8", newline="") as report:
            report.write(h6_markdown(alerts))
    except (OSError, csv.Error, ValueError) as error:
        parser.exit(1, f"C-4 review: {error}\n")
    print(f"{len(alerts)} review rows; H6: {h6_counts(alerts)[0]} alerts")


if __name__ == "__main__":
    main()
