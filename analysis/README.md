# C-4 데이터 분석

## H9 — FIRMS 관측 집계 (1단계)

안동을 포함하는 사각 범위의 [FIRMS VIIRS 입력 CSV](data/firms_andong_20250322-0331.csv)를 읽어 [분·센서별 탐지 레코드 수](out/h9_firms_detections.csv)를 만든다. 저장소 루트에서 실행:

```sh
python3 analysis/h9_firms.py --output analysis/out/h9_firms_detections.csv
python3 -m unittest discover -s analysis -p 'test_h9_firms.py' -v
```

- `acq_date` 및 `acq_time`(UTC `HHMM`)을 해석한 뒤 `+09:00`으로 변환한다. 예: `2025-03-22 1643 UTC` → `2025-03-23 01:43 KST`.
- 한 행은 `acq_date`·`acq_time`·`satellite`·`instrument`가 같은 탐지 레코드의 묶음이다. 분이 다르면 별도 행으로 둔다. **14행은 고유 위성 통과 14회를 뜻하지 않는다.** 인접 분은 같은 통과일 수 있다.
- 입력 탐지 레코드 1,607건이 모두 집계됐다. 탐지 레코드가 없는 분·날짜는 자료 없음으로 두며, 탐지가 없었다거나 화재가 없었다고 단정하지 않는다. 원본 범위는 안동시 경계와 일치하지 않으며 탐지 수는 산불 규모나 원인을 나타내지 않는다.

## 다음 단계

팀이 보유한 재난문자 원본으로 발송 시각과 대피 분류를 확인한 뒤 H9의 대피 문자 수 시계열을 결합한다. 원본 재난문자 CSV는 Git에 넣지 않는다. H6·H7·E1과 H9 최종 그래프는 [C-4 이슈](https://github.com/swaihack/sowhere/issues/3)에서 추적한다.
