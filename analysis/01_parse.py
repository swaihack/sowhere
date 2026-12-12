"""Reproduce the five-county KST cohort from the original public CSV."""
import argparse
import csv
from datetime import datetime, timedelta, timezone
from pathlib import Path
import re

FIELDS = ('msg_id', 'issued_at', 'received_region', 'body', 'official_level', 'disaster_type')
SOURCE = ('일련번호', '재난문자생성일시', '수신지역명', '메시지 내용', '긴급단계 명', '재해구분 명')
REGION = re.compile(r'(?<![가-힣])(?:안동시|의성군|청송군|영양군|영덕군)(?![가-힣])')
KST = timezone(timedelta(hours=9))


def cohort(source):
    data = csv.DictReader(source, strict=True)
    if not set(SOURCE) <= set(data.fieldnames or []):
        raise ValueError('missing source columns')
    seen, result = set(), []
    total = window = 0
    for row in data:
        total += 1
        if None in row or None in row.values():
            raise ValueError(f'malformed row {data.line_num}')
        key, stamp, region, body, level, disaster = (row[k] for k in SOURCE)
        # Skip other years before parsing timestamps with legacy formatting.
        if not stamp.startswith('2025-03'):
            continue
        ts = datetime.fromisoformat(stamp).replace(tzinfo=KST)
        if ts.day < 22:
            continue
        window += 1
        if not REGION.search(region):
            continue
        if not key.isdecimal() or key in seen or not body.strip():
            raise ValueError(f'bad ID, duplicate, or missing body at line {data.line_num}')
        seen.add(key)
        result.append((key, ts.isoformat(' '), region, body, level, disaster))
    if not result:
        raise ValueError('no matching messages')
    print(f'source={total} window={window} cohort={len(result)}')
    return sorted(result, key=lambda row: (row[1], int(row[0])))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    with args.input.open(encoding='utf-8-sig', newline='') as source:
        records = cohort(source)
    with args.output.open('x', encoding='utf-8', newline='') as out:
        writer = csv.writer(out, lineterminator='\n')
        writer.writerow(FIELDS)
        writer.writerows(records)
