# BE-C 구현 명세: AI 요약 · AI 상담 · 데이터 분석

> 정본은 `API_SPEC.md`. 이 문서는 BE-C가 구현할 범위만 모은 것이다.
> 담당 파일: `server/src/modules/ai/**`, `server/src/app/api/chat/route.ts`, `server/data/summary-cache.json`(생성물, git 제외), `analysis/**`
> 시작 조건: A-0 골격이 main에 있음 (그 전에는 Cerebras 키 확인, 프롬프트 작성, 분석 트랙).

---

## 1. 구현 목록

| # | 대상 | 종류 | 작업 패키지 |
|---|---|---|---|
| 1 | Cerebras 연결, `getSummary()`, `prewarmSummaries()` | 내부 모듈 | C-1 |
| 2 | `POST /api/chat` | REST | C-1 |
| 3 | 데이터 분석 H1·H2·H4·H6·H7 + 실험 E1 | 분석 트랙 | C-2 |

---

## 2. Cerebras 연결

```ts
// server/src/modules/ai/cerebras.ts
import OpenAI from "openai";
export const client = new OpenAI({ apiKey: process.env.CEREBRAS_API_KEY, baseURL: "https://api.cerebras.ai/v1" });

export async function complete(messages: OpenAI.ChatCompletionMessageParam[], maxTokens = 300): Promise<string> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 10_000);
  try {
    const res = await client.chat.completions.create(
      { model: process.env.CEREBRAS_MODEL!, messages, temperature: 0.2, max_tokens: maxTokens },
      { signal: ctrl.signal },
    );
    return res.choices[0]?.message?.content?.trim() ?? "";
  } finally { clearTimeout(timer); }
}
```
- 모델 ID: Cerebras 콘솔 또는 `GET https://api.cerebras.ai/v1/models` 결과에서 선택해 `CEREBRAS_MODEL` 에 넣는다. 한국어 응답이 자연스러운 모델을 2~3개 비교해 고른다.
- 호출 한도: 무료 체험 등급은 분당 약 5회로 알려져 있다. 콘솔에서 실제 값을 확인한다.
- 429 응답: 12초 대기 후 1회 재시도, 그래도 실패하면 대체 처리.
- 사고형 모델이 답변 앞에 생각 과정을 붙이면 최종 답만 남기도록 후처리한다(모델 문서 확인).
- 분석 트랙(C-2)의 일괄 호출은 서버와 다른 팀원 계정의 키를 쓰거나, 서버 요약 사전 생성이 끝난 뒤 실행한다.

---

## 3. AI 요약

### 3-1. `prewarmSummaries(scenarios)`
```
1. server/data/summary-cache.json 이 있으면 읽어 캐시에 넣는다 (key = alert.id, value = { text, source:"AI", hash })
   hash = alert.text 의 sha1 → text가 바뀐 항목은 다시 생성
2. 캐시에 없는 Alert만 순서대로 요약 생성 (호출 사이 13초 대기)
3. 검증 통과 시 캐시·파일 저장, 실패 시 저장하지 않음 (getSummary가 fallback 반환)
4. 진행 로그: [ai] prewarm 3/9 W3 ok / [ai] prewarm done 9/9
```
- 서버 시작을 막지 않는다 (백그라운드).
- 9개 Alert(W1~W5, F1~F4) 기준 약 2분.

### 3-2. `getSummary(alert)`
- 캐시에 있으면 `{ text, source: "AI" }`, 없으면 `{ text: alert.summaryFallback, source: "FALLBACK" }`
- 동기 함수. Cerebras를 직접 호출하지 않는다.

### 3-3. 요약 프롬프트
```
[system]
너는 재난문자를 쉬운 한국어로 요약하는 도우미다.
규칙:
1. 아래 [문자]와 [지시]에 있는 정보만 사용한다. 새로운 장소, 경로, 시간, 원인을 만들지 않는다.
2. 2문장 이내, 120자 이내로 쓴다.
3. 1문장: 무슨 일이 일어났는지. 2문장: 누가 어디로 무엇을 해야 하는지.
4. 집결지 이름은 [지시]에 적힌 표기를 글자 그대로 쓴다.
5. 집결지가 없으면 "집결지는 아직 정해지지 않았어요"라고 쓴다.
6. 해요체로 쓴다. 요약문만 출력한다.

[user]
[문자]
{alert.text}

[지시]
{각 instruction 한 줄씩: "- 대상: {대상 지역} / 대상자: {targetGroups} / 행동: {action 한글} / 방식: {mode} / 집결지: {destination.name 또는 '없음'}{note가 있으면 ' (' + note + ')'}"}
```
action 한글: EVACUATE=대피, GATHER=집결, STAY_INDOOR=실내 대기, AVOID_ROAD=통행 금지, LIFT=대피 해제, INFO=안내

### 3-4. 검증
- 지시 중 `destination` 이 있는 것들의 `destination.name` 이 모두 요약에 포함되어야 한다.
- 120자 초과, 빈 문자열이면 실패.
- 실패 시 1회 재생성, 그래도 실패하면 캐시에 넣지 않는다.

---

## 4. `POST /api/chat`

### 4-1. 처리
```
1. 입력 검사 (API_SPEC §3-5) → 400
2. state = getState(); 시작 전이면 FALLBACK 응답
3. 근거 자료 생성 (§4-2)
4. messages = [system(근거 포함), ...req.messages(최근 10개)]
5. complete(messages, 300)
6. referencedAlertIds = req.context.cards 중 badge가 NOW·CHECK 인 alertId 목록
   (context가 없거나 해당 카드가 없으면 최신 alert id 1개)
7. 오류·타임아웃·빈 답변 → FALLBACK:
   primary = context.cards 중 첫 NOW/CHECK 카드의 alert (없으면 최신 alert)
   reply = `${getSummary(primary).text} 자세한 내용은 문자 원문을 확인하세요.`
```

### 4-2. 상담 프롬프트
```
[system]
너는 재난 대피 안내 앱 "그래서, 어디로?"의 상담 도우미다. 지금은 시연용 가상 상황이다.
규칙:
1. 아래 [현재 상황]에 있는 정보만 근거로 답한다.
2. 집결지, 경로, 시간, 거리를 새로 만들거나 바꾸지 않는다. 집결지 이름은 표기 그대로 쓴다.
3. "이전 안내"로 표시된 지시는 더 이상 유효하지 않다고 분명히 말한다.
4. 사용자의 판정 결과가 "내 대상 아님"이면 그렇게 알려 주되, 문자를 계속 확인하라고 덧붙인다.
5. [현재 상황]으로 답할 수 없는 질문(다른 지역, 의료 판단, 실시간 도로 상황 등)에는
   "공식 재난문자와 119 안내를 확인하세요"라고 답한다.
6. 한국어 해요체, 4문장 이내.

[현재 상황]
시나리오: {scenarioTitle} (단계 {stageIndex+1}/{totalStages})
사용자 위치: {context.region 의 "시군 읍면 리" 또는 "확인 불가"}
문자 목록 (최신순):
{alerts 각각:
"- [{alert.id}] {issuedAt 시:분} {officialLevel} {sender} / 상태: {ACTIVE|일부 변경|이전 안내} / 사용자 판정: {context.cards 의 badge 한글 또는 '정보 없음'}
  원문: {text}
  지시: {instruction 각각 "· {대상} / {행동} / 집결지: {이름|없음} / 상태: {유효|이전 안내(→{supersededByAlertId})} / 경로: {distanceM/1000 km, durationMin 분 | 없음} / 통제: {roadControl.name | 없음}"}"}
```
배지 한글: NOW=지금 할 일, CHECK=확인 필요, INFO=참고, NOT_MINE=내 대상 아님, PAST=이전 안내

### 4-3. 예상 질문과 기대 답변 (W4 발령 후, venue)
| 질문 | 기대 답변 요지 |
|---|---|
| 그래서 이게 무슨 일이야? | 도산면 쪽으로 산불이 번지는 중, 동부리는 대피장소가 안동체육관으로 바뀜 |
| 어디로 가야 해? | 안동체육관 (이전 안내였던 도산면 행정복지센터는 유효하지 않음) |
| 얼마나 걸려? | 경로 R3의 거리·시간 그대로 |
| 차로 가도 돼? | 경로가 차량 기준(CAR)이라는 사실만. 실시간 도로 상황은 공식 안내 확인 |
| 대구는 괜찮아? | 공식 재난문자와 119 안내를 확인하세요 |

---

## 5. 테스트 명령
```bash
curl -s https://api.cerebras.ai/v1/models -H "Authorization: Bearer $CEREBRAS_API_KEY" | jq '.data[].id'
curl -s -X POST localhost:3000/api/chat -H 'content-type: application/json' \
  -d '{"messages":[{"role":"user","content":"그래서 이게 무슨 일인 거야?"}],"context":{"region":{"sigungu":"안동시","eupmyeon":"도산면","ri":"동부리"},"cards":[{"alertId":"W4","badge":"NOW","instructionId":"W4-1"}]}}' | jq
cat data/summary-cache.json | jq 'to_entries[] | {k: .key, t: .value.text}'
```

## 6. 완료 기준 (C-1)
- [ ] 서버 시작 후 3분 안에 9개 요약 중 7개 이상 `source = AI`
- [ ] 모든 AI 요약에 해당 집결지 이름 포함
- [ ] §4-3 질문 5개가 기대 요지대로 응답 (다른 집결지를 만들어 내지 않음)
- [ ] `CEREBRAS_API_KEY` 를 틀린 값으로 바꿔도 `/api/chat` 200 (`FALLBACK`)

---

## 7. C-2 데이터 분석 트랙 (`analysis/`)

정본: PROJECT_PLAN §11. 서버 코드와 독립적으로 진행한다.

### 7-1. 구조
```
analysis/
├─ requirements.txt        pandas, matplotlib, openai, requests
├─ data/                   필터 결과 CSV(285건), 검수표 CSV (원본 23MB CSV는 커밋 금지)
├─ 01_parse.py             원본 재파싱·필터 → data/filtered.csv, 행 수 로그
├─ 02_extract.py           Cerebras 지시 추출 → data/extracted.jsonl
├─ 03_review_sheet.py      검수표 생성 → data/review.csv (사람이 채움)
├─ 04_metrics.py           H1·H2·H4·H6·H7 계산 → out/*.png, out/metrics.md
└─ out/
```

### 7-2. 지시 추출 출력 형식 (`extracted.jsonl` 한 줄 = 문자 1건)
```json
{"msg_id":"...","is_correction":false,"correction_evidence":null,
 "instructions":[{"targets":[{"sigungu":"의성군","eupmyeon":"안평면","ri_raw":"하령리","ri_legal":"하령리","village_raw":null,"all_residents":false}],
   "target_groups":["주민","등산객"],"action":"EVACUATE","mode":"명령",
   "destination":{"name":"의성실내체육관","evidence":"의성실내체육관으로 대피"},
   "destination_vague":false,"road_control":null,
   "evidence":"안평면 하령리, 구하령마을 주민과 등산객은 의성실내체육관으로 대피"}]}
```
- 10건씩 묶어 호출, 호출 사이 13초 대기
- 긴급단계·재해구분은 추출하지 않고 CSV 원본 값을 붙인다
- 자동 검증: `destination.name`, `evidence` 가 원문 부분 문자열인지 확인, 실패 건은 검수 우선 표시

### 7-3. 추출 프롬프트 규칙
1. 지시 1개 = (대상 묶음, 행동, 목적지). 목적지가 다르면 지시를 나눈다.
2. 원문에 있는 말만 옮기고, 목적지 이름은 원문 글자 그대로 복사한다.
3. "안전한 곳"처럼 구체적이지 않으면 `destination = null`, `destination_vague = true`.
4. 번호 붙은 리(하화1리)는 `ri_raw` 에 그대로, `ri_legal` 에 번호를 뺀 이름.
5. "○○마을"은 `village_raw`. "전주민", "주민분들"처럼 읍·면 전체면 `all_residents = true`.
6. "대피명령" 등은 `mode = 명령`, "~바랍니다", "자제"는 `권고`.
7. "해제", "귀가"는 `action = LIFT`. "정정", "변경", "취소", "재안내"가 있으면 `is_correction = true`.
8. JSON 배열만 출력한다.

### 7-4. 지표 계산 기준
| id | 계산 |
|---|---|
| H1 | 수신지역명이 시·군 단위인 대피 관련 문자(action ∈ EVACUATE·GATHER) 중, 지시 대상에 읍·면 또는 리가 있는 비율. 지자체(발신 시·군)별 막대그래프 |
| H2 | 대피 관련 문자 중 `destination_vague = true` 비율 |
| H4 | 같은 발신 기관, 24시간 이내, 대상 겹침(PROJECT_PLAN §6-4가 아닌 아래 규칙)인 지시 쌍 중 목적지가 바뀌었거나 `is_correction = true` 인 쌍의 수와 시간 간격(분) 분포. 겹침 규칙: 두 대상 모두 리가 있으면 리까지 일치, 한쪽이 읍·면 전체면 읍·면 일치, 자연마을뿐이면 정정 명시일 때만 |
| H6 | 본문에 "등산객", "관광객", "방문객" 포함 문자 수 |
| H7 | 기상청 ASOS 시간자료(공공데이터포털 15057210, 안동 136·의성 278·청송 276·영덕 277)를 문자 발송 시각(정시 내림)에 결합. 풍속 7m/s 이상/미만 시간대별 시간당 대피 문자 수, 연속 대피 문자 간격(분), 정정 수 비교. 상관 관계로만 기술 |

### 7-5. 실험 E1 (AI 추출 정확도)
- 검수 대상: 대피·집결·정정 문자 전수 + 나머지 문자는 행동 분류만
- 비교 항목: 지시 개수, 지시별 행동·방식·대상 읍면·리·목적지, 정정 여부
- 결과: 항목별 일치율 표 + 틀린 유형 목록 → `out/e1.md`

### 7-6. 완료 기준 (C-2)
- [ ] 285건 재확인 (다르면 실제 건수와 원인 기록)
- [ ] H1·H2·H4·H6·H7 그래프 PNG와 수치 요약 `out/metrics.md`
- [ ] E1 결과 `out/e1.md`
- [ ] 포스터 05·07칸에 들어갈 문장 초안 3~5줄을 FE에게 전달
