# C-4 데이터 분석

## 지금 상태 (12월 13일)

| 항목 | 상태 |
|---|---|
| H6 방문자 표현 | 완료. 본문 글자 기준 |
| H1 · H2 · H9 | **AI 추출 기준**으로 산출(`out/metrics.md`). 사람 검수 전 |
| H4 | 본문에 "정정"·"장소 변경"을 밝힌 문자만 집계(`out/h4.md`) |
| E1 정확도 | 완료. 사람 검수 40건, 할 일 95.0%, 모든 항목 일치 52.5% (`out/e1.md`) |
| H7 | ASOS 자료 없음 |

전체를 다시 만드는 순서(필요한 패키지: `pillow`):

```sh
(cd server && CEREBRAS_RPM=200 npx tsx ../analysis/02_extract.ts ../analysis/data/filtered.csv ../analysis/data/extracted.jsonl)
python3 analysis/05_ai_labels.py
python3 analysis/04_metrics.py --ai --review analysis/data/ai_labels.csv --output analysis/out/metrics.md --h9-output analysis/out/h9_join.csv
python3 analysis/06_corrections.py
python3 analysis/charts.py --ai --review analysis/data/ai_labels.csv --only h1 h2 h6 h9 --overwrite
python3 analysis/07_review_page.py page                  # 검수 화면
python3 analysis/07_review_page.py score answers.json    # 검수 결과로 out/e1.md 생성
```

`data/ai_labels.csv`는 AI 결과라서 사람 검수표 `data/review.csv`와 섞지 않는다.

## H9 — FIRMS 관측 집계 (1단계)

안동을 포함하는 사각 범위의 [FIRMS VIIRS 입력 CSV](data/firms_andong_20250322-0331.csv)를 읽어 [분·센서별 탐지 레코드 수](out/h9_firms_detections.csv)를 만든다. 저장소 루트에서 실행:

```sh
python3 analysis/h9_firms.py --output analysis/out/h9_firms_detections.csv
python3 -m unittest discover -s analysis -p 'test_h9_firms.py' -v
```

- `acq_date` 및 `acq_time`(UTC `HHMM`)을 해석한 뒤 `+09:00`으로 변환한다. 예: `2025-03-22 1643 UTC` → `2025-03-23 01:43 KST`.
- 한 행은 `acq_date`·`acq_time`·`satellite`·`instrument`가 같은 탐지 레코드의 묶음이다. 분이 다르면 별도 행으로 둔다. **14행은 고유 위성 통과 14회를 뜻하지 않는다.** 인접 분은 같은 통과일 수 있다.
- 입력 탐지 레코드 1,607건이 모두 집계됐다. 탐지 레코드가 없는 분·날짜는 자료 없음으로 두며, 탐지가 없었다거나 화재가 없었다고 단정하지 않는다. 원본 범위는 안동시 경계와 일치하지 않으며 탐지 수는 산불 규모나 원인을 나타내지 않는다.

## H6 · E1 사람 검수표

필터링한 재난문자에서 세 단어(등산객·관광객·방문객)를 본문 기준으로 집계한다. E1 검수표는 AI 판정 없이 빈 검수 칸으로 생성한다. 저장소 루트에서 실행:

```sh
python3 analysis/03_review_sheet.py --review analysis/data/review.csv --h6 analysis/out/h6.md
python3 -m unittest discover -s analysis -v
```

- 285건 모두 `reviewer_action`에 행동을 기록한다: `EVACUATE`, `GATHER`, `STAY_INDOOR`, `AVOID_ROAD`, `LIFT`, `INFO`. 여러 행동이면 `|`로 구분한다.
- 대피·집결·정정 문자는 전수 상세 검수한다. `reviewer_is_correction`에 `true` 또는 `false`를 입력하고, `reviewer_instructions_json`에 [추출 명세](../docs/API_BE-C.md#3-2-프롬프트)의 지시 형식을 따르는 배열을 작성한다. 나머지는 행동만 분류한다. 판단이 어려운 경우에는 `reviewer_notes`에 근거를 기록하고 검수 상태를 확정하지 않는다.
- 사람이 먼저 라벨을 작성한다. 프롬프트 수정에 사용한 문자는 이후 정확도 평가 표본에서 제외한다. 기존 검수표는 생성기가 덮어쓰지 않는다.

### E1 평가 실행

검수 완료 후, 프롬프트 수정에 쓰지 않은 평가 표본 ID를 한 줄에 하나씩 `holdout.txt`에 적는다. AI 추출 결과는 `{"msg_id":"…","extraction":{"isCorrection":false,"instructions":[…]}}` 형식의 JSONL로 동결한다. 모델이 답하지 못한 표본도 `"extraction":null`로 남긴다. 기존 보고서는 덮어쓰지 않는다.

```sh
python3 analysis/e1.py --review analysis/data/review.csv --extracted analysis/data/extracted.jsonl \
  --holdout analysis/data/holdout.txt --output analysis/out/e1.md
```

## H1 · H2 · H7 · H9 실행

사람 검수가 완료된 뒤 실행한다. H1의 시·군 전체 수신 기준과 H2의 혼합 목적지 처리, H9의 관측 분 사이 집계 기준은 보고서에 표시된다. H9는 관측 분을 고유 위성 통과 횟수로 간주하지 않는다.

```sh
python3 analysis/04_metrics.py --output analysis/out/metrics.md --h9-output analysis/out/h9_join.csv
python3 analysis/h7_asos.py --review analysis/data/review.csv --asos analysis/data/asos_hourly.csv \
  --output analysis/out/h7.md
```

H7은 안동 136·의성 278·청송 276·영덕 277의 ASOS 시간자료를 `stnId,tm,ws`(관측소 ID, 한국 시각, 풍속 m/s) CSV로 준비해야 한다. 같은 시·군으로 발송된 문자를 해당 관측소의 발송 시각대와 결합한다. 관측소나 풍속이 없는 행은 별도로 집계한다.

원본에 발신 기관 열이 없어 H4는 본문 끝 서명(`[안동시]`)을 발신 기관으로 쓴다. 목적지 표기가 다른 모든 쌍을 세면 "길안초등학교"와 "길안초"도 변경으로 잡혀 부풀려지므로, 문자가 스스로 밝힌 정정·변경만 센다. 원본 재난문자 CSV는 Git에 넣지 않는다. 실측 지표와 최종 그래프는 [C-4 이슈](https://github.com/swaihack/sowhere/issues/3)에서 추적한다.
