"""AI 추출 결과를 지표 계산용 표로 바꾼다. 사람 검수표(review.csv)와 섞이지 않게 따로 저장한다."""
from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
FIELDS = ('msg_id', 'issued_at', 'received_region', 'body', 'official_level', 'disaster_type',
          'reviewer_action', 'reviewer_is_correction', 'reviewer_instructions_json', 'reviewer_notes')
SIGNATURE = re.compile(r'\[([^\[\]]+)\]\s*$')


def sender(body: str) -> str | None:
    """본문 끝 서명. '의성군청', '안동시 재난안전대책본부'는 같은 시·군으로 본다."""
    found = SIGNATURE.search(body.strip())
    if not found:
        return None
    name = ' '.join(found[1].split())
    local = re.match(r'(안동시|의성군|청송군|영양군|영덕군)', name)
    return local[1] if local else name


def convert(alerts: list[dict], extractions: dict) -> tuple[list[dict], list[tuple[str, str]], int]:
    rows, senders, failed = [], [], 0
    for alert in alerts:
        key, found = alert['msg_id'], extractions[alert['msg_id']]
        if found is None:
            failed += 1
            continue
        actions = dict.fromkeys(item['action'] for item in found['instructions'])
        rows.append({**{k: alert[k] for k in FIELDS[:6]}, 'reviewer_action': '|'.join(actions),
                     'reviewer_is_correction': str(found['isCorrection']).lower(),
                     'reviewer_instructions_json': json.dumps(found['instructions'], ensure_ascii=False),
                     'reviewer_notes': 'AI 추출 (사람 검수 아님)'})
        senders.append((key, sender(alert['body']) or f'서명 없음 {key}'))
    return rows, senders, failed


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, default=ROOT / 'data/filtered.csv')
    parser.add_argument('--extracted', type=Path, default=ROOT / 'data/extracted.jsonl')
    parser.add_argument('--output', type=Path, default=ROOT / 'data/ai_labels.csv')
    parser.add_argument('--senders', type=Path, default=ROOT / 'data/senders.csv')
    args = parser.parse_args()
    with args.input.open(encoding='utf-8-sig', newline='') as source:
        alerts = list(csv.DictReader(source))
    with args.extracted.open(encoding='utf-8') as source:
        extractions = {item['msg_id']: item['extraction'] for item in map(json.loads, source)}
    rows, senders, failed = convert(alerts, extractions)
    with args.output.open('w', encoding='utf-8-sig', newline='') as out:
        writer = csv.DictWriter(out, FIELDS, lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)
    with args.senders.open('w', encoding='utf-8', newline='') as out:
        csv.writer(out, lineterminator='\n').writerows([('msg_id', 'sender'), *senders])
    print(f'AI 추출 {len(rows)}건, 실패로 제외 {failed}건')


if __name__ == '__main__':
    main()
