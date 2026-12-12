# API 명세서 (전체)

> 이 문서는 서버 인터페이스의 **정본**이다. 담당자별 문서(`API_BE-A.md`, `API_BE-B.md`, `API_BE-C.md`)와 내용이 다르면 이 문서를 따르고 사람에게 알린다.
> 데이터 모델(§2)과 요청·응답 형태 변경은 위험도 9 (사람 승인 필요).

---

## 0. 공통 규칙

| 항목 | 규칙 |
|---|---|
| Base URL | 앱: `https://<ngrok 고정 도메인>` / 맥북: `http://localhost:3000` |
| 형식 | 요청·응답 모두 `application/json; charset=utf-8` |
| 시각 | ISO 8601 문자열, 서버 시각 (예: `2026-12-13T01:23:45.000Z`) |
| 좌표 | 위도 `lat`, 경도 `lng` (WGS84). 배열 형태는 `[lat, lng]` |
| ngrok 헤더 | 앱의 모든 요청에 `ngrok-skip-browser-warning: true` |
| CORS | 모든 출처 허용 (`Access-Control-Allow-Origin: *`) |
| 인증 | `POST /api/control` 만 `x-control-token` 헤더 필요. 나머지는 없음 |
| 오류 응답 | HTTP 상태 코드 + `ApiError` 본문 (§2) |

**오류 코드**
| HTTP | code | 상황 |
|---|---|---|
| 400 | `BAD_REQUEST` | 필수 값 누락, 형식 오류 |
| 401 | `UNAUTHORIZED` | 제어 토큰 불일치 |
| 409 | `CONFLICT` | 시작 전 `NEXT`, 마지막 단계에서 `NEXT` |
| 500 | `INTERNAL` | 처리 중 예외 |

외부 API(Kakao, Cerebras, FCM) 오류는 대체 처리(§7, §8) 후 200으로 응답한다. 외부 오류를 그대로 클라이언트에 전달하지 않는다.

---

## 1. 엔드포인트 요약

| # | 메서드 | 경로 | 용도 | 담당 | 호출자 |
|---|---|---|---|---|---|
| 1 | GET | `/api/scenario` | 현재 시나리오 상태 조회 | BE-A | 앱, 제어 페이지 |
| 2 | POST | `/api/control` | 시나리오 시작·다음 단계·초기화 | BE-A | 제어 페이지 |
| 3 | POST | `/api/devices` | FCM 토큰 등록 | BE-B | 앱 |
| 4 | POST | `/api/judge` | 위치 기준 카드 배지 판정 | BE-B | 앱 |
| 5 | POST | `/api/chat` | AI 상담 | BE-C | 앱 |
| S1 | Socket.IO | `scenario:update` (서버→클라이언트) | 상태 변경 실시간 전달 | BE-A | 앱, 제어 페이지 |
| P1 | FCM | 알림 푸시 | 단계 발령 알림 | BE-B | (서버→기기) |
| - | GET | `/control.html` | 제어 페이지 (정적 파일) | BE-A | 맥북 브라우저 |

---

## 2. 데이터 모델 (`server/src/contracts.ts`)

```ts
// server/src/contracts.ts
// 정본: docs/API_SPEC.md §2. 변경은 위험도 9 (사람 승인 필요).

export type OfficialLevel = "위급재난" | "긴급재난" | "안전안내";
export type Action = "EVACUATE" | "GATHER" | "STAY_INDOOR" | "AVOID_ROAD" | "LIFT" | "INFO";
export type Mode = "명령" | "권고" | "안내";
export type Verdict = "TARGET" | "MAYBE" | "UNKNOWN" | "NOT_TARGET";
export type Badge = "NOW" | "CHECK" | "INFO" | "NOT_MINE" | "PAST";
export type ScenarioId = "wildfire" | "flood";
export type LatLngTuple = [number, number]; // [lat, lng]

export const BADGE_ORDER: Badge[] = ["NOW", "CHECK", "INFO", "NOT_MINE", "PAST"];
export const ACTIONABLE: Action[] = ["EVACUATE", "GATHER", "STAY_INDOOR", "AVOID_ROAD"];

// ---------- 시나리오 정의 (data/scenarios/*.json 과 동일 구조) ----------

export interface Region {
  sigungu: string;          // "안동시"
  eupmyeon: string | null;  // "도산면"
  ri: string | null;        // "동부리"
}

export interface Place {
  id: string;               // "S1"
  name: string;             // "도산면 행정복지센터"
  address: string;
  lat: number;
  lng: number;
  note: string | null;      // 예: "본관 2층 이상으로 이동"
}

export interface Preset {
  id: string;               // "venue" | "seowon"
  name: string;
  lat: number;
  lng: number;
  region: Region;
}

export interface Target {
  sigungu: string;          // "안동시"
  eupmyeon: string | null;  // null = 시·군 전체
  ri: string | null;        // 법정리 이름(번호 제외). null = 읍·면 전체
  riNumbered: boolean;      // 원문이 "하화1리"처럼 번호 붙은 행정리면 true
}

export interface Route {
  id: string;               // "R1"
  presetId: string;         // 출발 기준 위치
  travelMode: "CAR" | "WALK";
  distanceM: number;
  durationMin: number;
  polyline: LatLngTuple[];
}

export interface RoadControl {
  id: string;               // "RC1"
  name: string;             // "월천길 일부 구간"
  type: "전면" | "부분";
  polyline: LatLngTuple[];
}

export interface Instruction {
  id: string;               // "W3-1"
  targets: Target[];
  targetGroups: string[];   // ["주민", "방문객"]
  action: Action;
  mode: Mode;
  destination: Place | null;
  destinationVague: boolean; // "안전한 곳으로"처럼 집결지가 특정되지 않으면 true
  routes: Route[];
  roadControl: RoadControl | null;
  evidence: string;         // 원문의 부분 문자열
}

export interface Alert {
  id: string;               // "W3"
  sender: string;           // "안동시"
  officialLevel: OfficialLevel;
  disasterType: string;     // "산불" | "호우" ...
  text: string;             // 원문 (앞에 "[시연]" 포함)
  isVirtual: boolean;       // 시나리오 문자는 항상 true
  isCorrection: boolean;
  supersedes: string[];     // 이 문자가 무효화하는 Instruction id 목록
  instructions: Instruction[];
  summaryFallback: string;  // AI 요약 실패 시 사용할 요약
}

export interface Stage {
  id: string;               // Alert id와 동일 ("W3")
  label: string;            // 제어 페이지 표시용
  push: boolean;
  alert: Alert;
}

export interface Scenario {
  id: ScenarioId;
  title: string;
  disasterType: string;
  presets: Preset[];
  stages: Stage[];
}

// ---------- 런타임 상태 ----------

export interface InstructionView extends Instruction {
  status: "ACTIVE" | "SUPERSEDED";
  supersededByAlertId: string | null;
}

export interface AlertView extends Omit<Alert, "instructions"> {
  instructions: InstructionView[];
  status: "ACTIVE" | "PARTIAL" | "PAST";
  issuedAt: string;         // 단계 발령 시각 (서버 시각, ISO)
  summary: string;
  summarySource: "AI" | "FALLBACK";
}

export interface ScenarioState {
  version: number;          // 상태가 바뀔 때마다 +1 (서버 시작 시 0)
  scenarioId: ScenarioId | null;
  scenarioTitle: string | null;
  stageIndex: number;       // -1 = 시작 전
  totalStages: number;      // 시작 전이면 0
  nextStageLabel: string | null;
  alerts: AlertView[];      // 발령된 문자, 최신 발령이 앞
  presets: Preset[];        // 시작 전이면 []
  available: { id: ScenarioId; title: string; stageLabels: string[] }[];
  stats: { sockets: number; devices: number };
  updatedAt: string;
}

// ---------- API 요청·응답 ----------

export interface DeviceRegisterRequest {
  token: string;
  platform: "android" | "ios";
  deviceName?: string;
}
export interface DeviceRegisterResponse { ok: true; devices: number }

export interface JudgeRequest {
  lat?: number;
  lng?: number;
  usePreset?: string;       // "venue" | "seowon". 있으면 lat/lng 무시
}
export interface JudgeCard {
  alertId: string;
  badge: Badge;
  verdict: Verdict;         // 대표 지시의 판정 (지시가 없으면 NOT_TARGET)
  instructionId: string | null;
  reason: string;           // 화면 표시용 한 줄
  routePresetId: string | null;
}
export interface JudgeResponse {
  stateVersion: number;
  region: Region & { source: "KAKAO" | "PRESET" | "NONE" };
  basePresetId: string | null;
  cards: JudgeCard[];       // BADGE_ORDER 순, 같은 배지 안에서 issuedAt 최신순
  primaryAlertId: string | null;
}

export interface ChatMessage { role: "user" | "assistant"; content: string }
export interface ChatRequest {
  messages: ChatMessage[];  // 1~10개, 마지막은 role "user"
  context?: {
    region?: Region;
    cards?: { alertId: string; badge: Badge; instructionId: string | null }[];
  };
}
export interface ChatResponse {
  reply: string;
  source: "AI" | "FALLBACK";
  referencedAlertIds: string[];
}

export type ControlAction = "START" | "NEXT" | "RESET";
export interface ControlRequest { action: ControlAction; scenarioId?: ScenarioId }
export interface ControlResponse {
  state: ScenarioState;
  push: { sent: number; failed: number } | null; // 푸시를 보내지 않은 경우 null
}

export interface ApiError {
  error: { code: "BAD_REQUEST" | "UNAUTHORIZED" | "CONFLICT" | "INTERNAL"; message: string };
}
```

---

## 3. REST API 상세

### 3-1. `GET /api/scenario` (BE-A)
현재 시나리오 상태를 반환한다.

- 요청: 없음
- 응답 200: `ScenarioState`

예시 (W4 발령 후, 일부 생략)
```json
{
  "version": 12,
  "scenarioId": "wildfire",
  "scenarioTitle": "도산면 산불",
  "stageIndex": 3,
  "totalStages": 5,
  "nextStageLabel": "대피명령 해제",
  "alerts": [
    {
      "id": "W4",
      "sender": "안동시",
      "officialLevel": "긴급재난",
      "disasterType": "산불",
      "text": "[시연] (대피장소 변경) 산불이 도산면 행정복지센터 방향으로 번지고 있습니다. ...",
      "isVirtual": true,
      "isCorrection": true,
      "supersedes": ["W3-1"],
      "instructions": [
        {
          "id": "W4-1",
          "targets": [{ "sigungu": "안동시", "eupmyeon": "도산면", "ri": "동부리", "riNumbered": false }],
          "targetGroups": ["주민", "방문객"],
          "action": "EVACUATE",
          "mode": "명령",
          "destination": { "id": "S2", "name": "안동체육관", "address": "...", "lat": 0, "lng": 0, "note": null },
          "destinationVague": false,
          "routes": [{ "id": "R3", "presetId": "venue", "travelMode": "CAR", "distanceM": 0, "durationMin": 0, "polyline": [] }],
          "roadControl": null,
          "evidence": "도산면 동부리 주민과 방문객은 대피장소를 안동체육관으로 변경합니다",
          "status": "ACTIVE",
          "supersededByAlertId": null
        }
      ],
      "status": "ACTIVE",
      "issuedAt": "2026-12-13T01:23:45.000Z",
      "summary": "산불이 도산면 행정복지센터 쪽으로 번지고 있어요. 동부리에 계신 분은 안동체육관으로 대피하세요.",
      "summarySource": "AI",
      "summaryFallback": "..."
    }
  ],
  "presets": [
    { "id": "venue", "name": "안동국제컨벤션센터 (행사장)", "lat": 0, "lng": 0,
      "region": { "sigungu": "안동시", "eupmyeon": "도산면", "ri": "동부리" } }
  ],
  "available": [
    { "id": "wildfire", "title": "도산면 산불", "stageLabels": ["예안면 산불 발생 (행사장 비대상)", "..."] },
    { "id": "flood", "title": "도산면 호우·침수", "stageLabels": ["안동 호우경보 (전체 참고)", "..."] }
  ],
  "stats": { "sockets": 4, "devices": 3 },
  "updatedAt": "2026-12-13T01:23:45.000Z"
}
```

### 3-2. `POST /api/control` (BE-A)
시나리오를 시작·진행·초기화한다.

- 헤더: `x-control-token: <CONTROL_TOKEN>`
- 요청: `ControlRequest`

| action | scenarioId | 동작 |
|---|---|---|
| `START` | 필수 | 상태 초기화 후 해당 시나리오의 1단계 발령 |
| `NEXT` | 무시 | 다음 단계 발령 |
| `RESET` | 무시 | 상태 초기화 (`stageIndex = -1`, `alerts = []`) |

- 단계 발령 처리 순서: (1) supersedes 적용 (2) AlertView 생성(요약 포함) (3) `version += 1` (4) `scenario:update` 전송 (5) `push = true` 면 FCM 발송 후 결과 기록
- 응답 200: `ControlResponse` (`RESET` 의 `push` 는 `null`)
- 오류: 401 토큰 불일치 / 400 `START` 인데 `scenarioId` 없음·잘못됨 / 409 시작 전 `NEXT`, 마지막 단계에서 `NEXT`

```json
// 요청
{ "action": "START", "scenarioId": "wildfire" }
// 응답
{ "state": { "version": 1, "scenarioId": "wildfire", "stageIndex": 0, "...": "..." }, "push": { "sent": 3, "failed": 0 } }
```

### 3-3. `POST /api/devices` (BE-B)
FCM 토큰을 등록한다. 같은 토큰은 덮어쓴다 (멱등).

- 요청: `DeviceRegisterRequest`
- 응답 200: `DeviceRegisterResponse`
- 오류: 400 `token` 이 빈 문자열이거나 `platform` 이 허용값이 아님

```json
// 요청
{ "token": "fcm-token-...", "platform": "ios", "deviceName": "은수 iPhone" }
// 응답
{ "ok": true, "devices": 3 }
```

### 3-4. `POST /api/judge` (BE-B)
사용자 위치 기준으로 현재 발령된 모든 문자의 배지를 판정한다. 판정 규칙은 §6.

- 요청: `JudgeRequest` (`usePreset` 또는 `lat`·`lng` 중 하나 필수)
- 응답 200: `JudgeResponse`
- 시나리오 시작 전: `cards = []`, `primaryAlertId = null` (region은 정상 판정)
- 오류: 400 `usePreset` 이 현재 시나리오에 없는 id이거나, `lat`·`lng` 가 없거나 숫자가 아님

```json
// 요청
{ "lat": 36.71, "lng": 128.83 }
// 응답 (W4 발령 후, venue 근처)
{
  "stateVersion": 12,
  "region": { "sigungu": "안동시", "eupmyeon": "도산면", "ri": "동부리", "source": "KAKAO" },
  "basePresetId": "venue",
  "cards": [
    { "alertId": "W4", "badge": "NOW", "verdict": "TARGET", "instructionId": "W4-1",
      "reason": "도산면 동부리 대상 · 현재 위치 도산면 동부리", "routePresetId": "venue" },
    { "alertId": "W3", "badge": "NOT_MINE", "verdict": "NOT_TARGET", "instructionId": null,
      "reason": "도산면 토계리 대상 · 현재 위치 도산면 동부리", "routePresetId": null },
    { "alertId": "W1", "badge": "NOT_MINE", "verdict": "NOT_TARGET", "instructionId": null,
      "reason": "예안면 대상 · 현재 위치 도산면 동부리", "routePresetId": null },
    { "alertId": "W2", "badge": "PAST", "verdict": "TARGET", "instructionId": "W2-1",
      "reason": "W3 문자로 바뀐 이전 안내", "routePresetId": null }
  ],
  "primaryAlertId": "W4"
}
```
(좌표 값은 예시이며 실제 값은 시나리오 데이터 기준)

### 3-5. `POST /api/chat` (BE-C)
현재 시나리오 정보 안에서 답하는 AI 상담.

- 요청: `ChatRequest`
- 응답 200: `ChatResponse` (Cerebras 오류·타임아웃 시 `source = "FALLBACK"`)
- 시나리오 시작 전: `reply = "현재 발령된 재난문자가 없습니다."`, `source = "FALLBACK"`
- 오류: 400 `messages` 가 비었거나 10개 초과이거나 마지막이 `user` 가 아님, `content` 가 500자 초과

```json
// 요청
{
  "messages": [{ "role": "user", "content": "그래서 이게 무슨 일인 거야?" }],
  "context": {
    "region": { "sigungu": "안동시", "eupmyeon": "도산면", "ri": "동부리" },
    "cards": [{ "alertId": "W4", "badge": "NOW", "instructionId": "W4-1" }]
  }
}
// 응답
{
  "reply": "도산면 일대로 산불이 번지고 있어요. 동부리에 계신 분은 대피장소가 안동체육관으로 바뀌었으니 그쪽으로 대피하세요.",
  "source": "AI",
  "referencedAlertIds": ["W4"]
}
```

---

## 4. Socket.IO (BE-A)

| 항목 | 값 |
|---|---|
| 경로 | `/socket.io` (기본값), 서버 포트 3000 |
| 전송 | WebSocket 우선, 폴링 허용 |
| 인증 | 없음 |

| 이벤트 | 방향 | 페이로드 | 시점 |
|---|---|---|---|
| `scenario:update` | 서버 → 클라이언트 | `ScenarioState` | ① 연결 직후 1회 ② 상태 변경(START/NEXT/RESET)마다 전체 전송 |

클라이언트 → 서버 이벤트는 없다. 앱은 `scenario:update` 수신 시 `version` 이 이전보다 크면 `POST /api/judge` 를 다시 호출한다 (500ms 디바운스).

---

## 5. 푸시 페이로드 (FCM, BE-B)

단계 발령 시 등록된 모든 토큰에 `sendEachForMulticast` 로 발송한다.

| 필드 | 값 |
|---|---|
| `notification.title` | `[시연][{officialLevel}] {sender}` 예: `[시연][긴급재난] 안동시` |
| `notification.body` | `alert.text` 에서 앞의 `[시연] ` 을 뺀 문자열, 100자 초과 시 100자 + `…` |
| `data.type` | `"ALERT"` |
| `data.scenarioId` | `"wildfire"` 등 |
| `data.alertId` | `"W4"` 등 |
| `data.version` | 상태 version 문자열 |
| `android.priority` | `"high"` |
| `android.notification.channelId` | `"emergency_alerts"` |
| `android.notification.sound` | `"default"` |
| `apns.headers["apns-priority"]` | `"10"` |
| `apns.payload.aps.sound` | `"default"` |
| `apns.payload.aps["interruption-level"]` | `"time-sensitive"` |

- `data` 의 모든 값은 문자열이다.
- 발송 실패 오류가 `messaging/registration-token-not-registered` 또는 `messaging/invalid-registration-token` 이면 해당 토큰을 삭제한다.

---

## 6. 판정·배지 규칙 (정본)

### 6-1. 행정구역 확인
1. `usePreset` 이 있으면: `region = preset.region`, `source = "PRESET"`, `basePresetId = usePreset`. Kakao 호출 안 함.
2. `lat`·`lng` 가 있으면:
   - `basePresetId` = 3,000m 이내에서 가장 가까운 Preset id (haversine), 없으면 `null`
   - Kakao `coord2regioncode` 호출 (타임아웃 3초) → 법정동(`region_type = "B"`) 결과로 `sigungu = region_2depth_name`, `eupmyeon = region_3depth_name`, `ri = region_4depth_name`(빈 문자열이면 `null`), `source = "KAKAO"`
   - 실패 시: `basePresetId` 가 있으면 그 Preset 행정구역(`source = "PRESET"`), 없으면 모든 값 `null`·`source = "NONE"`
3. 시나리오 시작 전이면 Preset 목록은 두 시나리오 공통 Preset(`venue`, `seowon`)을 사용한다.

### 6-2. 지시 판정 (`verdictOf(instruction, region)`)
`targets` 각각에 대해 아래 표로 판정하고 가장 높은 것을 쓴다 (`TARGET` > `MAYBE` > `UNKNOWN` > `NOT_TARGET`).

| # | 조건 | 판정 |
|---|---|---|
| 1 | `region.source = "NONE"` | `UNKNOWN` |
| 2 | `region.sigungu` 가 `target.sigungu` 로 시작하지 않음 | `NOT_TARGET` |
| 3 | `target.eupmyeon = null` | `TARGET` |
| 4 | `region.eupmyeon ≠ target.eupmyeon` | `NOT_TARGET` |
| 5 | `target.ri = null` | `TARGET` |
| 6 | `region.ri = null` | `UNKNOWN` |
| 7 | `region.ri = target.ri` && `riNumbered = false` | `TARGET` |
| 8 | `region.ri = target.ri` && `riNumbered = true` | `MAYBE` |
| 9 | 그 외 | `NOT_TARGET` |

### 6-3. 문자 배지 (`badgeOf(alertView, region)`)
`status = "ACTIVE"` 인 지시만 대상으로 한다.

| 순서 | 조건 | 배지 | 대표 지시 |
|---|---|---|---|
| 1 | `alert.status = "PAST"` | `PAST` | `supersedes` 로 무효된 첫 지시 (없으면 첫 지시) |
| 2 | `TARGET` && action ∈ `ACTIONABLE` 인 지시 존재 | `NOW` | 그중 첫 지시 |
| 3 | (`MAYBE` 또는 `UNKNOWN`) && action ∈ `ACTIONABLE` 인 지시 존재 | `CHECK` | 그중 첫 지시 |
| 4 | (`TARGET`·`MAYBE`·`UNKNOWN`) && action ∈ {`INFO`, `LIFT`} 인 지시 존재 | `INFO` | 그중 첫 지시 |
| 5 | 그 외 | `NOT_MINE` | `null` |

- `JudgeCard.verdict` = 대표 지시의 판정 (대표 지시가 없으면 `NOT_TARGET`)
- `JudgeCard.routePresetId` = 배지가 `NOW` 또는 `CHECK` 이고, 대표 지시의 `routes` 중 `presetId = basePresetId` 인 경로가 있으면 `basePresetId`, 아니면 `null`
- 정렬: `BADGE_ORDER` 순 → 같은 배지 안에서 `issuedAt` 최신순
- `primaryAlertId`: 첫 카드 배지가 `NOW` 또는 `CHECK` 면 그 `alertId`, 아니면 `null`

### 6-4. `reason` 문구 템플릿
`{대상}` = 대표 지시(없으면 상태가 ACTIVE인 첫 지시, 그것도 없으면 첫 지시)의 targets를 "읍면 리" 형태로 `, ` 연결 (eupmyeon null이면 `{sigungu} 전체`, ri null이면 `{eupmyeon}`).
`{현재}` = `{region.eupmyeon} {region.ri}` (null 항목 생략, 모두 null이면 `위치 확인 불가`).

| 배지 | 템플릿 |
|---|---|
| `NOW` | `{대상} 대상 · 현재 위치 {현재}` |
| `CHECK` (MAYBE) | `{대상} 대상 · 현재 위치 {현재} · 행정리 확인 필요` |
| `CHECK` (UNKNOWN) | `{대상} 대상 · 현재 위치를 리 단위로 확인할 수 없음` |
| `INFO` | `{대상} 안내 · 현재 위치 {현재}` |
| `NOT_MINE` | `{대상} 대상 · 현재 위치 {현재}` |
| `PAST` | `{supersededByAlertId} 문자로 바뀐 이전 안내` |

---

## 7. AI 처리 규칙 (BE-C)

| 항목 | 요약 | 상담 |
|---|---|---|
| 호출 시점 | 서버 시작 시 전체 Alert 사전 생성 (백그라운드) | `POST /api/chat` 요청마다 |
| 모델 | 환경 변수 `CEREBRAS_MODEL` | 동일 |
| 엔드포인트 | `POST https://api.cerebras.ai/v1/chat/completions` (OpenAI 호환) | 동일 |
| 호출 간격 | 순차 호출, 호출 사이 13초 대기 (분당 5회 한도 대비) | 429 응답 시 12초 후 1회 재시도 |
| 타임아웃 | 10초 | 10초 |
| 검증 | 지시의 집결지 이름이 요약에 그대로 포함되어야 함 | 없음 (프롬프트 규칙) |
| 실패 시 | `summaryFallback` | 대표 카드 요약 + "자세한 내용은 문자 원문을 확인하세요." |
| 저장 | 메모리 + `server/data/summary-cache.json` (서버 재시작 시 파일에서 먼저 로드) | 저장 안 함 |

프롬프트 원문은 `API_BE-C.md` §3.

---

## 8. 외부 API 사용

### 8-1. Kakao Local: 좌표 → 행정구역 (BE-B)
```
GET https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x={lng}&y={lat}
Authorization: KakaoAK {KAKAO_REST_API_KEY}
```
- `x` 가 경도(lng), `y` 가 위도(lat)다.
- 응답 `documents` 중 `region_type = "B"`(법정동) 항목 사용.

### 8-2. Kakao Mobility 길찾기: 경로 사전 작성용 (BE-A, 서버 런타임에서 호출하지 않음)
```
GET https://apis-navi.kakaomobility.com/v1/directions?origin={lng},{lat}&destination={lng},{lat}
Authorization: KakaoAK {KAKAO_REST_API_KEY}
```
- `routes[0].summary.distance`(m), `routes[0].summary.duration`(초), `routes[0].sections[].roads[].vertexes`(`[x1, y1, x2, y2, ...]`, x=lng)
- ❓ 사용 가능 여부는 1회 호출로 확인 (PROJECT_PLAN §16). 불가 시 수동 작성.

### 8-3. Cerebras (BE-C)
```
POST https://api.cerebras.ai/v1/chat/completions
Authorization: Bearer {CEREBRAS_API_KEY}
{ "model": "{CEREBRAS_MODEL}", "messages": [...], "temperature": 0.2, "max_tokens": 300 }
```
- `openai` npm 패키지 사용 시 `baseURL: "https://api.cerebras.ai/v1"`.

### 8-4. FCM (BE-B)
- `firebase-admin` 의 `messaging().sendEachForMulticast()`.
- 서비스 계정 키: `FIREBASE_SERVICE_ACCOUNT_PATH`.

---

## 9. 내부 모듈 인터페이스

각 모듈은 자기 디렉터리의 `index.ts` 에서 아래 함수를 export 한다. A-0 골격 단계에서 BE-A가 **스텁**(같은 시그니처, 고정 값 반환)을 만들고, 이후 각 소유자가 구현으로 교체한다. 시그니처 변경은 위험도 9.

```ts
// server/src/modules/scenario/index.ts  (BE-A)
export function getState(): ScenarioState;
export function getScenarios(): Scenario[];
export async function control(req: ControlRequest): Promise<ControlResponse>; // 오류 시 ControlError throw
export class ControlError extends Error { constructor(public code: "BAD_REQUEST" | "CONFLICT", message: string) }

// server/src/modules/push/index.ts  (BE-B)
export function registerDevice(req: DeviceRegisterRequest): number;       // 등록 후 기기 수
export function countDevices(): number;
export async function sendAlertPush(alert: AlertView, scenarioId: ScenarioId, version: number): Promise<{ sent: number; failed: number }>;

// server/src/modules/judge/index.ts  (BE-B)
export async function judge(req: JudgeRequest, state: ScenarioState): Promise<JudgeResponse>;

// server/src/modules/ai/index.ts  (BE-C)
export function getSummary(alert: Alert): { text: string; source: "AI" | "FALLBACK" }; // 동기, 캐시 조회
export async function prewarmSummaries(scenarios: Scenario[]): Promise<void>;          // 서버 시작 시 1회
export async function chat(req: ChatRequest, state: ScenarioState): Promise<ChatResponse>;
```

**스텁 동작 (A-0)**
| 함수 | 스텁 반환 |
|---|---|
| `registerDevice` | 1 |
| `countDevices` | 0 |
| `sendAlertPush` | `{ sent: 0, failed: 0 }` |
| `judge` | `{ stateVersion: state.version, region: {sigungu:"안동시", eupmyeon:"도산면", ri:"동부리", source:"PRESET"}, basePresetId: "venue", cards: [], primaryAlertId: null }` |
| `getSummary` | `{ text: alert.summaryFallback, source: "FALLBACK" }` |
| `prewarmSummaries` | 즉시 resolve |
| `chat` | `{ reply: "(스텁) AI 상담 준비 중", source: "FALLBACK", referencedAlertIds: [] }` |

**싱글턴 규칙**: Next.js 개발 모드에서 Route Handler와 `server.ts` 가 서로 다른 모듈 인스턴스를 가질 수 있으므로, 상태·Socket.IO 인스턴스·기기 목록·요약 캐시는 `globalThis` 에 담당자별 키로 보관한다.
| 키 | 내용 | 담당 |
|---|---|---|
| `globalThis.__sowhere_io` | Socket.IO `Server` | BE-A |
| `globalThis.__sowhere_scenario` | 시나리오 상태 | BE-A |
| `globalThis.__sowhere_push` | 기기 Map, firebase-admin 앱 | BE-B |
| `globalThis.__sowhere_ai` | 요약 캐시 Map | BE-C |

---

## 10. 변경 절차
1. 변경이 필요한 사람이 사람 개발자에게 변경안(필드·이유·영향 담당자)을 알린다.
2. 승인 후 BE-A가 `contracts.ts` 와 이 문서를 같은 커밋으로 수정한다 (`[A] contracts: ...`).
3. 전원에게 공지하고, 각자 `git pull --rebase` 후 빌드 확인.
