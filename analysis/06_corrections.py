"""H4: 문자가 스스로 정정·변경이라고 밝힌 사례와, 같은 대상에게 보낸 직전 대피 지시와의 간격."""
from __future__ import annotations

import argparse
import csv
from importlib import import_module
from pathlib import Path
import re
from statistics import median

import h4

labels = import_module('05_ai_labels')
metrics = import_module('04_metrics')
ROOT = Path(__file__).resolve().parent
EXPLICIT = re.compile(r'정정|(?:장소|집결지)\s*를?\s*변경')
EVACUATION = re.compile('대피|집결')


def explicit(alerts: list[dict]) -> list[dict]:
    return [a for a in alerts if EXPLICIT.search(a['body']) and EVACUATION.search(a['body'])]


def previous_gap(key: str, items: list[h4.Instruction]) -> tuple[float, str] | None:
    """같은 발신 기관이 24시간 안에 겹치는 대상에게 보낸 가장 가까운 앞 문자."""
    best = None
    for later in (x for x in items if x.msg_id == key):
        for first in items:
            minutes = (later.issued_at - first.issued_at).total_seconds() / 60
            if first.msg_id != key and first.sender == later.sender and 0 < minutes <= 1440 and h4.overlaps(first, later):
                if best is None or minutes < best[0]:
                    best = (minutes, first.msg_id)
    return best


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, default=ROOT / 'data/filtered.csv')
    parser.add_argument('--labels', type=Path, default=ROOT / 'data/ai_labels.csv')
    parser.add_argument('--senders', type=Path, default=ROOT / 'data/senders.csv')
    parser.add_argument('--output', type=Path, default=ROOT / 'out/h4.md')
    args = parser.parse_args()
    with args.input.open(encoding='utf-8-sig', newline='') as source:
        alerts = list(csv.DictReader(source))
    with args.senders.open(encoding='utf-8', newline='') as source:
        senders = h4.read_senders(source)
    with args.labels.open(encoding='utf-8-sig', newline='') as source:
        items = [x for x in h4.read_instructions(source, senders)]
    evacuation = {row['msg_id'] for row in csv.DictReader(args.labels.open(encoding='utf-8-sig', newline=''))
                  if {'EVACUATE', 'GATHER'} & set(row['reviewer_action'].split('|'))}
    items = [x for x in items if x.msg_id in evacuation]
    found = explicit(alerts)
    rows, gaps = [], []
    for alert in found:
        gap = previous_gap(alert['msg_id'], items)
        if gap:
            gaps.append(gap[0])
        body = ' '.join(alert['body'].split()).replace('|', '/')
        rows.append(f"| {alert['issued_at'][5:16]} | {labels.sender(alert['body'])} | {f'{gap[0]:.0f}분' if gap else '찾지 못함'} | {body} |")
    within = sum(g <= 60 for g in gaps)
    args.output.write_text('\n'.join([
        '# H4 · 대피 안내가 정정·변경된 사례', '',
        f'문자가 스스로 "정정" 또는 "대피·집결 장소 변경"이라고 밝힌 대피 문자: **{len(found)}건** (전체 {len(alerts)}건 중).', '',
        f'같은 발신 기관이 겹치는 대상에게 24시간 안에 보낸 직전 대피 문자를 찾은 것은 {len(gaps)}건이고, 간격은 중앙값 **{median(gaps):.0f}분**'
        f'(최소 {min(gaps):.0f}분, 최대 {max(gaps):.0f}분)이다. {within}건은 1시간 안에 바뀌었다.', '',
        '- 건수는 본문 글자로 셌다. 간격에 쓴 대상 지역은 AI가 추출했고 사람이 검수하지 않았다.',
        '- 발신 기관은 본문 끝 서명을 썼다. 직전 문자가 정정 대상이라는 뜻은 아니다.',
        '- 밝히지 않고 목적지만 바꾼 문자는 넣지 않았다. "길안초등학교"와 "길안초"처럼 표기만 다른 경우와 구별하기 어렵기 때문이다.', '',
        '| 발송 | 서명 | 직전 문자와 간격 | 원문 |', '|---|---|---:|---|', *rows, '']), encoding='utf-8')
    print(f'{len(found)}건, 간격 {len(gaps)}건')


if __name__ == '__main__':
    main()
