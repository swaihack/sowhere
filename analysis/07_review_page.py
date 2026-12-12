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
# 추출 코드를 고칠 때 본 문자. 표본에서 뺀다.
DEVELOPMENT = {'231457', '231614', '231623', '231629', '231633', '231363'}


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


def score(path: Path) -> None:
    answers = {a['msg_id']: a for a in json.loads(path.read_text(encoding='utf-8'))}
    expected = [a['msg_id'] for a in sample(read_alerts())]
    done = [key for key in expected if key in answers]
    if not done:
        raise SystemExit('검수한 문자가 없습니다.')
    rows = {key: {'msg_id': key, 'reviewer_action': '|'.join(dict.fromkeys(i['action'] for i in answers[key]['instructions'])),
                  'reviewer_is_correction': str(answers[key]['isCorrection']).lower(),
                  'reviewer_instructions_json': json.dumps(answers[key]['instructions'], ensure_ascii=False)} for key in done}
    with (ROOT / 'data/extracted.jsonl').open(encoding='utf-8') as source:
        extracted = e1.unique_records((json.loads(line) for line in source), 'msg_id')
    text = e1.report(*e1.score(rows, extracted, done))
    first = next(iter(extracted.values()))
    text += (f'\n## 방법\n\n- 대피·집결·정정 단어가 있는 문자에서 무작위 {SIZE}건(시드 {SEED})을 뽑고, 사람이 AI 답을 보지 않고 {len(done)}건의 정답을 썼다.\n'
             f'- 프롬프트를 고칠 때 본 문자 {len(DEVELOPMENT)}건은 뺐다. 다만 "면 없이 리만 쓴 문자"를 허용하는 규칙은 전체 추출의 실패 원인을 보고 고쳤다.\n'
             f'- 서비스와 같은 프롬프트(`{first["prompt"]}`), 모델(`{first["model"]}`), 검증 코드로 1건씩 추출했다.\n')
    (ROOT / 'out/e1.md').write_text(text, encoding='utf-8')
    (ROOT / 'data/review_answers.json').write_text(json.dumps([answers[k] for k in done], ensure_ascii=False, indent=1), encoding='utf-8')
    print(text)


if __name__ == '__main__':
    if sys.argv[1:] == ['page']:
        page()
    elif len(sys.argv) == 3 and sys.argv[1] == 'score':
        score(Path(sys.argv[2]))
    else:
        raise SystemExit(__doc__)
