"""E1 검수 화면과 채점. AI 답을 보지 않고 사람이 먼저 정답을 쓴다.

  python3 analysis/07_review_page.py page                     # 표본 40건을 뽑아 review.html 생성
  python3 analysis/07_review_page.py score answers.json       # 정답과 AI 추출을 비교해 out/e1.md 생성
"""
from __future__ import annotations

import csv
import json
from pathlib import Path
import random
import re
import sys

import e1

ROOT = Path(__file__).resolve().parent
SIZE, SEED = 40, 20251213
# 추출 코드를 고칠 때 본 문자. 표본에서 뺀다. (즉석 시험 6건 + 첫 전체 추출에서 실패해 규칙을 고치게 한 21건)
DEVELOPMENT = set("""231457 231614 231623 231629 231633 231363
231482 231483 231649 231669 231711 231721 231761 231772 231785 231871 231897 231901 231906 231915 231922 231931
232031 232057 232182 232254 232380""".split())


def sample(alerts: list[dict]) -> list[dict]:
    pool = [a for a in alerts if re.search('대피|집결|정정', a['body']) and a['msg_id'] not in DEVELOPMENT]
    ids = {a['msg_id'] for a in random.Random(SEED).sample(pool, SIZE)}
    return [a for a in pool if a['msg_id'] in ids]


def read_alerts() -> list[dict]:
    with (ROOT / 'data/filtered.csv').open(encoding='utf-8-sig', newline='') as source:
        return list(csv.DictReader(source))


def page() -> None:
    items = [{'id': a['msg_id'], 'at': a['issued_at'][5:16], 'body': a['body'].strip(),
              'city': (re.search(r'([가-힣]+[시군])(?=\s|,|$)', a['received_region']) or [''])[0]} for a in sample(read_alerts())]
    data = json.dumps(items, ensure_ascii=False).replace('<', '\\u003c')
    (ROOT / 'review.html').write_text((ROOT / 'review_template.html').read_text(encoding='utf-8').replace('/*DATA*/[]', data), encoding='utf-8')
    print(f'{len(items)}건 → analysis/review.html')


def comparable(extraction: dict | None) -> None:
    """화면에서 묻지 않는 시·군과, 목적지 뒤 괄호 속 주소는 양쪽 모두에서 빼고 비교한다."""
    if extraction:
        for item in extraction['instructions']:
            if item['destinationName']:
                item['destinationName'] = re.sub(r'\s*\([^)]*\)', '', item['destinationName']).strip() or item['destinationName']
            for target in item['targets']:
                target['sigungu'] = '-'


def score(path: Path) -> None:
    raw = path.read_text(encoding='utf-8')
    answers = {a['msg_id']: a for a in json.loads(raw)}
    expected = [a['msg_id'] for a in sample(read_alerts())]
    done = [key for key in expected if key in answers]
    if not done:
        raise SystemExit('검수한 문자가 없습니다.')
    with (ROOT / 'data/extracted.jsonl').open(encoding='utf-8') as source:
        extracted = e1.unique_records((json.loads(line) for line in source), 'msg_id')
    for item in (*answers.values(), *(x['extraction'] for x in extracted.values())):
        comparable(item)
    rows = {key: {'msg_id': key, 'reviewer_action': '|'.join(dict.fromkeys(i['action'] for i in answers[key]['instructions'])),
                  'reviewer_is_correction': str(answers[key]['isCorrection']).lower(),
                  'reviewer_instructions_json': json.dumps(answers[key]['instructions'], ensure_ascii=False)} for key in done}
    text = e1.report(*e1.score(rows, extracted, done))
    first = next(iter(extracted.values()))
    text += (f'\n## 방법\n\n- 대피·집결·정정 단어가 있는 문자에서 무작위 {SIZE}건(시드 {SEED})을 뽑고, 사람이 AI 답을 보지 않고 {len(done)}건의 정답을 썼다.\n'
             f'- 추출 코드를 고칠 때 본 문자 {len(DEVELOPMENT)}건은 표본에서 뺐다.\n'
             '- 대상은 읍·면·리만 비교했고 시·군은 비교하지 않았다. 목적지 뒤 괄호 속 주소는 양쪽 모두에서 빼고 비교했다.\n'
             f'- 서비스와 같은 프롬프트(`{first["prompt"]}`), 모델(`{first["model"]}`), 검증 코드로 1건씩 추출했다.\n'
             '- 채점한 AI 답은 검수 전에 저장한 것이다. 검수 뒤에 고친 지명·정정 처리는 이 점수에 반영하지 않았다.\n')
    (ROOT / 'out/e1.md').write_text(text, encoding='utf-8')
    (ROOT / 'data/review_answers.json').write_text(json.dumps([a for a in json.loads(raw) if a['msg_id'] in done], ensure_ascii=False, indent=1), encoding='utf-8')
    print(text)


if __name__ == '__main__':
    if sys.argv[1:] == ['page']:
        page()
    elif len(sys.argv) == 3 and sys.argv[1] == 'score':
        score(Path(sys.argv[2]))
    else:
        raise SystemExit(__doc__)
