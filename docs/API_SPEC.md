# API 명세서 (전체)

> 이 문서는 서버 인터페이스의 **정본**이다. 담당자별 문서와 내용이 다르면 이 문서를 따르고 사람에게 알린다.
> 데이터 모델(§2)과 요청·응답 형태 변경은 위험도 9 (사람 승인 필요).
> 버전: v2 (2026-12-12). v1과의 차이는 `CHANGES.md`.

---

## 0. 공통 규칙

| 항목 | 규칙 |
|---|---|
| Base URL | 앱: `https://<ngrok 고정 도메인>` / 맥북: `http://localhost:3000` |
| 형식 | 요청·응답 모두 `application/json; charset=utf-8` |
| 시각 | ISO 8601 문자열, 서버 시각 |
| 좌표 | WGS84. 객체는 `lat`·`lng`, 배열은 `[lat, lng]`. Kakao는 x=경도, y=위도이므로 변환 주의 |
| ngrok 헤더 | 앱의 모든 요청에 `ngrok-skip-browser-warning: true` |
| CORS | 모든 출처 허용. 허용 메서드 `GET, POST, PATCH, OPTIONS`, 허용 헤더 `content-type, x-control-token, x-sos-key, ngrok-skip-browser-warning` |
| 제어 인증 | `/api/control`, `/api/control/sos`, `/api/extract` 는 `x-control-token` 헤더 필요 |
| SOS 인증 | `/api/sos/{id}` 는 생성 응답의 `accessKey` 를 `x-sos-key` 헤더로 전달 |
| 오류 응답 | HTTP 상태 코드 + `ApiError` 본문 (§2) |
| 데이터 출처 | 실제 데이터와 시연용 가상 데이터는 `source` 필드로 구분하고, 화면에도 구분해 표시한다 |

**오류 코드**
| HTTP | code | 상황 |
|---|---|---|
| 400 | `BAD_REQUEST` | 필수 값 누락, 형식 오류 |
| 401 | `UNAUTHORIZED` | 제어 토큰 또는 SOS 키 불일치 |
| 404 | `NOT_FOUND` | 없는 SOS id |
| 409 | `CONFLICT` | 시작 전 `NEXT`, 마지막 단계 `NEXT`, 시작 전 경로 요청, 종료된 SOS 변경 |
| 500 | `INTERNAL` | 처리 중 예외 |

외부 API(Kakao, Cerebras, FCM) 오류는 대체 처리 후 200으로 응답한다.

---

## 1. 엔드포인트 요약

| # | 메서드 | 경로 | 용도 | 담당 | 호출자 |
|---|---|---|---|---|---|
| 1 | GET | `/api/scenario` | 현재 시나리오 상태 조회 | BE-A | 앱, 제어 페이지 |
| 2 | POST | `/api/control` | 시작·다음 단계·초기화 | BE-A | 제어 페이지 |
| 3 | POST | `/api/devices` | 기기·알림 설정 등록 | BE-B | 앱 |
| 4 | POST | `/api/judge` | 배지·위험도 판정 | BE-B | 앱 |
| 5 | POST | `/api/routes` | AI 대피 경로 탐색 | BE-B | 앱 |
| 6 | POST | `/api/chat` | AI 상담 | BE-C | 앱 |
| 7 | POST | `/api/extract` | 재난문자 원문 → AI 지시 추출 | BE-C | 제어 페이지 |
| 8 | POST | `/api/sos` | SOS 생성 | BE-A | 앱 |
| 9 | GET | `/api/sos/{id}` | 내 SOS 상태 조회 | BE-A | 앱 |
| 10 | PATCH | `/api/sos/{id}` | 상태 설명 추가, 취소 | BE-A | 앱 |
| 11 | GET | `/api/control/sos` | SOS 전체 목록, 가상 기관 목록 | BE-A | 가상 관제 화면 |
| 12 | POST | `/api/control/sos` | SOS 확인·출동·종료 처리 | BE-A | 가상 관제 화면 |
| S1 | Socket.IO | `scenario:update` | 시나리오 상태 전달 (전체) | BE-A | 앱, 제어 페이지 |
| S2 | Socket.IO | `sos:update` | SOS 변경 전달 (**관제 전용 방**) | BE-A | 가상 관제 화면 |
| P1 | FCM | 알림 푸시 | 단계 발령 알림 | BE-B | (서버→기기) |
| - | GET | `/control.html` | 시나리오 제어 페이지 | BE-A | 맥북 브라우저 |
| - | GET | `/dispatch.html` | 가상 관제 화면 | BE-A | 맥북 브라우저 |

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
export type RiskLevel = "HIGH" | "MEDIUM" | "LOW";
export type TravelMode = "WALK" | "CAR";
export type Lang = "ko" | "en";
export type ScenarioId = "wildfire"; // 두 번째 재난이 정해지면 추가
export type LatLngTuple = [number, number]; // [lat, lng]
export interface LocalizedText { ko: string; en: string }

export const BADGE_ORDER: Badge[] = ["NOW", "CHECK", "INFO", "NOT_MINE", "PAST"];
export const RISK_ORDER: RiskLevel[] = ["LOW", "MEDIUM", "HIGH"];
export const ACTIONABLE: Action[] = ["EVACUATE", "GATHER", "STAY_INDOOR", "AVOID_ROAD"];

// ---------- 시나리오 정의 (data/scenarios/*.json 과 동일 구조) ----------

export interface Region {
  sigungu: string | null;   // "안동시". 위치 확인 불가면 null
  eupmyeon: string | null;  // "길안면"
  ri: string | null;        // "묵계리"
}

export interface Place {
  id: string;               // "S1"
  name: string;             // "길안중학교"
  nameEn: string;
  address: string;
  lat: number;
  lng: number;
  note: string | null;
}

// 피난처. 공식 집결지와 대안 후보를 모두 포함한다.
export interface Shelter extends Place {
  capacity: number | null;                  // 수용 가능 인원. 모르면 null
  capacitySource: "MOIS" | "SCENARIO" | null; // MOIS = 행정안전부 공공데이터
  registered: boolean;                      // 행안부 수용시설 목록에 있으면 true. 대안 후보는 true만 가능
}

export interface Preset {
  id: string;               // "manhyujeong"
  name: string;
  nameEn: string;
  lat: number;
  lng: number;
  region: Region;
}

export interface Target {
  sigungu: string;
  eupmyeon: string | null;  // null = 시·군 전체
  ri: string | null;        // 법정리 이름(번호 제외). null = 읍·면 전체
  riNumbered: boolean;      // 원문이 "하화1리"처럼 번호 붙은 행정리면 true
}

export interface RoadControl {   // 공식 문자에 적힌 통제
  id: string;
  name: string;
  type: "전면" | "부분";
  polyline: LatLngTuple[];
}

// ----- 단계별 상황 (시연용 가상 값. 실제 관측값과 섞지 않는다) -----

export interface HazardZone {
  id: string;               // "HZ-G3-1"
  kind: "FIRE";             // 두 번째 재난이 정해지면 추가
  name: LocalizedText;
  center: LatLngTuple;
  radiusM: number;          // 위험 구역 반경
  bufferM: number;          // 추가 안전거리
  source: "SCENARIO";
}

export interface RoadCondition {
  id: string;               // "RD-G4-1"
  name: LocalizedText;
  kind: "CLOSED" | "CONGESTED";
  polyline: LatLngTuple[];
  speedKmh: number | null;  // CONGESTED일 때 가상 속도
  source: "SCENARIO";
}

export interface Occupancy {
  placeId: string;
  current: number;          // 현재 인원
  source: "SCENARIO";
}

export interface Instruction {
  id: string;               // "G3-1"
  targets: Target[];
  targetGroups: string[];
  action: Action;
  mode: Mode;
  destination: Place | null;
  destinationVague: boolean;
  roadControl: RoadControl | null;
  evidence: string;         // 원문의 부분 문자열
}

export interface Alert {
  id: string;               // "G3"
  sender: string;
  recipientSigungu: string[]; // 문자가 발송된 시·군. ["안동시"]
  officialLevel: OfficialLevel;
  disasterType: string;
  text: string;             // 원문 (앞에 "[시연]" 포함)
  isVirtual: boolean;       // 시나리오 문자는 항상 true
  isCorrection: boolean;
  supersedes: string[];
  instructions: Instruction[]; // 사람이 검수한 정답. 배지 판정에 사용
  summaryFallback: LocalizedText;
}

export interface Stage {
  id: string;               // Alert id와 동일
  label: string;
  push: boolean;
  alert: Alert;
  hazards: HazardZone[];        // 이 단계의 전체 값 (이전 단계에 누적하지 않음)
  roadConditions: RoadCondition[];
  occupancies: Occupancy[];
}

// 길찾기 API 실패 시에만 쓰는 저장 경로
export interface FallbackRoute {
  id: string;               // "R1"
  presetId: string;
  placeId: string;
  mode: TravelMode;
  distanceM: number;
  durationMin: number;
  polyline: LatLngTuple[];
}

export interface Scenario {
  id: ScenarioId;
  title: string;
  disasterType: string;
  presets: Preset[];
  shelters: Shelter[];
  fallbackRoutes: FallbackRoute[];
  stages: Stage[];
}

// ---------- AI 문자 추출 ----------

export interface ExtractedInstruction {
  targets: Target[];
  targetGroups: string[];
  action: Action;
  mode: Mode;
  destinationName: string | null; // 원문 표기 그대로
  destinationVague: boolean;
  evidence: string;               // 원문의 부분 문자열
}
export interface Extraction {
  source: "AI";
  isCorrection: boolean;
  instructions: ExtractedInstruction[];
  matchesReviewed: boolean | null; // 검수 정답과 일치 여부. 정답이 없는 문자는 null
}

// ---------- 런타임 상태 ----------

export interface InstructionView extends Instruction {
  status: "ACTIVE" | "SUPERSEDED";
  supersededByAlertId: string | null;
}

export interface AlertView extends Omit<Alert, "instructions"> {
  instructions: InstructionView[];
  status: "ACTIVE" | "PARTIAL" | "PAST";
  issuedAt: string;
  summary: LocalizedText;
  summarySource: "AI" | "FALLBACK";
  extraction: Extraction | null;  // AI 추출 실패·미완료면 null
}

export interface ScenarioState {
  version: number;          // 상태가 바뀔 때마다 +1 (서버 시작 시 0)
  scenarioId: ScenarioId | null;
  scenarioTitle: string | null;
  stageIndex: number;       // -1 = 시작 전
  totalStages: number;
  nextStageLabel: string | null;
  alerts: AlertView[];      // 최신 발령이 앞
  presets: Preset[];        // 시작 전이면 []
  shelters: Shelter[];      // 시작 전이면 []
  hazards: HazardZone[];    // 현재 단계 값
  roadConditions: RoadCondition[];
  occupancies: Occupancy[];
  available: { id: ScenarioId; title: string; stageLabels: string[] }[];
  stats: { sockets: number; devices: number };
  updatedAt: string;
}

// ---------- 기기·판정 ----------

export interface LocationInput {
  lat?: number;
  lng?: number;
  usePreset?: string;       // 있으면 lat/lng 무시
}

export interface DeviceRegisterRequest extends LocationInput { // 위치는 선택
  token: string;
  platform: "android" | "ios";
  deviceName?: string;
  lang: Lang;
  riskThreshold: RiskLevel; // 이 수준 이상만 푸시. 앱 기본값 LOW(전부)
}
export interface DeviceRegisterResponse { ok: true; devices: number }

export type JudgeRequest = LocationInput;
export interface JudgeCard {
  alertId: string;
  badge: Badge;
  riskLevel: RiskLevel;     // §6-5. 공식 긴급단계와 별개
  verdict: Verdict;
  instructionId: string | null;
  reason: LocalizedText;
}
export interface JudgeResponse {
  stateVersion: number;
  region: Region & { source: "KAKAO" | "PRESET" | "NONE" };
  basePresetId: string | null;
  cards: JudgeCard[];
  primaryAlertId: string | null;
}

// ---------- AI 대피 내비게이션 ----------

export interface RouteRequest extends LocationInput {
  mode: TravelMode;
  retry?: boolean;          // "다시 찾기"면 true. AI 선택 캐시를 쓰지 않음
}
export interface CongestedPart {
  polyline: LatLngTuple[];
  speedKmh: number | null;
  source: "KAKAO" | "SCENARIO";
}
export interface NavRoute {
  id: string;               // "C1"
  mode: TravelMode;
  placeId: string;
  distanceM: number;
  durationMin: number;      // 혼잡 지연 포함
  polyline: LatLngTuple[];
  congested: CongestedPart[]; // WALK면 항상 []
  hazardClearanceM: number | null; // 위험 구역 경계까지 최소 거리. 위험 구역이 없으면 null
  recombined: boolean;      // 두 후보를 조합한 경로면 true
  source: "KAKAO" | "FALLBACK";
}
export type RouteNoticeCode =
  | "OFFICIAL_FULL" | "OFFICIAL_UNREACHABLE" | "WALK_TOO_FAR"
  | "NO_OFFICIAL" | "NO_SAFE_ROUTE";
export interface RouteResponse {
  stateVersion: number;
  status: "OK" | "NO_SAFE_ROUTE";
  mode: TravelMode;
  official: Place | null;     // 공식 문자가 지정한 집결지. 대안을 안내해도 항상 포함
  destination: Shelter | null; // 실제 안내하는 곳
  isAlternative: boolean;     // true면 "공식 집결지 아님"을 반드시 표시
  notices: { code: RouteNoticeCode; text: LocalizedText }[];
  route: NavRoute | null;
  others: NavRoute[];         // 선택되지 않은 안전한 경로, 최대 2개
  reason: LocalizedText;      // 추천 이유
  decidedBy: "AI" | "RULE";
  startsInHazard: boolean;    // 출발지가 위험 구역 안이면 true
  computedAt: string;
}

// ---------- 상담·추출 ----------

export interface ChatMessage { role: "user" | "assistant"; content: string }
export interface ChatRequest {
  messages: ChatMessage[];  // 1~10개, 마지막은 role "user"
  lang: Lang;
  context?: {
    region?: Region;
    cards?: { alertId: string; badge: Badge; instructionId: string | null }[];
    route?: { placeName: string; mode: TravelMode; distanceM: number; durationMin: number; isAlternative: boolean };
  };
}
export interface ChatResponse {
  reply: string;
  source: "AI" | "FALLBACK";
  referencedAlertIds: string[];
}

export interface ExtractRequest { text: string; usePreset?: string } // text 1~1000자
export interface ExtractResponse {
  extraction: Extraction | null; // 실패 시 null
  verdicts: Verdict[];           // usePreset 기준, extraction.instructions 와 같은 순서. 없으면 []
}

// ---------- SOS (가상 관제) ----------

export type Mobility = "WHEELCHAIR" | "WALK_DIFFICULT" | "VISUAL" | "HEARING" | "OTHER";
export interface SosProfile {   // 앱에 저장. SOS 전송 때만 서버로 보냄
  name?: string;
  mobility: Mobility[];
  companions?: number;
  note?: string;                // 200자 이내
}
export type SosStatus = "SENT" | "ACKNOWLEDGED" | "DISPATCHED" | "CLOSED" | "CANCELLED";
export interface SosCreateRequest extends LocationInput { // 위치가 없어도 접수한다
  clientRequestId: string;      // 앱이 만든 UUID. 재전송 시 같은 값 → 중복 생성 방지
  accuracyM?: number;
  lang: Lang;
  mode?: TravelMode;
  destinationPlaceId?: string;  // 안내 중이던 피난처
  profile?: SosProfile;
}
export interface SosMessage { text: string; via: "VOICE" | "TEXT"; at: string }
export interface Agency {
  id: string;                   // "AG1"
  name: string;                 // "(가상) 안동 구조대 1"
  lat: number;
  lng: number;
  available: boolean;
  source: "SCENARIO";
}
export interface SosView {
  id: string;
  status: SosStatus;
  lat: number | null;
  lng: number | null;
  accuracyM: number | null;
  region: Region;
  lang: Lang;
  mode: TravelMode | null;
  destinationPlaceId: string | null;
  alertIds: string[];           // 전송 시점에 사용자 대상이던 문자
  profile: SosProfile | null;
  messages: SosMessage[];
  agency: Agency | null;
  cancelReason: string | null;
  createdAt: string;
  updatedAt: string;
}
export interface SosCreateResponse { sos: SosView; accessKey: string }
export type SosPatchRequest =
  | { action: "MESSAGE"; text: string; via: "VOICE" | "TEXT" } // 1~500자
  | { action: "CANCEL"; reason: string };                      // 1~200자
export interface SosResponse { sos: SosView }
export interface SosListResponse {
  items: (SosView & { nearestAgencies: { agency: Agency; distanceM: number }[] })[]; // 최신순
}
export type SosControlRequest =
  | { id: string; action: "ACKNOWLEDGE" }
  | { id: string; action: "DISPATCH"; agencyId: string }
  | { id: string; action: "CLOSE" };

// ---------- 제어 ----------

export type ControlAction = "START" | "NEXT" | "RESET";
export interface ControlRequest { action: ControlAction; scenarioId?: ScenarioId }
export interface PushResult { sent: number; failed: number; skipped: number } // skipped = 위험도 설정으로 제외
export interface ControlResponse {
  state: ScenarioState;
  push: PushResult | null;
}

export interface ApiError {
  error: { code: "BAD_REQUEST" | "UNAUTHORIZED" | "NOT_FOUND" | "CONFLICT" | "INTERNAL"; message: string };
}
```

---

## 3. REST API 상세

### 3-1. `GET /api/scenario` (BE-A)
- 응답 200: `ScenarioState`
- SOS 정보는 포함하지 않는다 (개인정보).

### 3-2. `POST /api/control` (BE-A)
- 헤더: `x-control-token`. 요청: `ControlRequest`

| action | scenarioId | 동작 |
|---|---|---|
| `START` | 필수 | 상태와 SOS 기록 초기화 후 1단계 발령 |
| `NEXT` | 무시 | 다음 단계 발령 |
| `RESET` | 무시 | 상태 초기화. **SOS 기록도 모두 삭제** |

- 발령 순서: (1) supersedes 적용 (2) AlertView 생성 (3) 위험 구역·도로·혼잡도를 새 단계 값으로 교체 (4) `version += 1` (5) `scenario:update` 전송 (6) `push = true` 면 발송
- 오류: 401 / 400 `scenarioId` 없음·잘못됨 / 409 시작 전 `NEXT`, 마지막 단계 `NEXT`

### 3-3. `POST /api/devices` (BE-B)
토큰 기준으로 덮어쓴다 (멱등). 앱은 아래 시점마다 다시 호출한다.
1. 앱 시작
2. **소켓 재연결** (서버가 재시작하면 기기 목록이 사라지므로 필수)
3. 언어·알림 위험도 변경
4. 가상 위치 변경, 또는 실제 위치가 마지막 등록 지점에서 500m 이상 이동

- 서버는 좌표를 저장하지 않고 변환된 `Region` 만 메모리에 보관한다.
- 위치가 없으면 `Region` 을 모두 null로 저장한다 (§6-6에서 "확인 필요"로 취급해 알림을 보낸다).
- 오류: 400 `token` 빈 문자열, `platform`·`lang`·`riskThreshold` 허용값 아님, 없는 `usePreset`

```json
{ "token": "fcm-token", "platform": "android", "lang": "en", "riskThreshold": "MEDIUM", "usePreset": "manhyujeong" }
```

### 3-4. `POST /api/judge` (BE-B)
- 요청: `usePreset` 또는 `lat`·`lng` 중 하나 필수. 응답 200: `JudgeResponse`
- 시작 전: `cards = []`, `primaryAlertId = null`
- 오류: 400 없는 `usePreset`, 위치 값 누락·숫자 아님

```json
// G3 발령 후 {"usePreset":"manhyujeong"} 응답 일부
{ "stateVersion": 3, "basePresetId": "manhyujeong", "primaryAlertId": "G3",
  "region": { "sigungu": "안동시", "eupmyeon": "길안면", "ri": "묵계리", "source": "PRESET" },
  "cards": [
    { "alertId": "G3", "badge": "NOW", "riskLevel": "HIGH", "verdict": "TARGET", "instructionId": "G3-1",
      "reason": { "ko": "길안면 묵계리 대상 · 현재 위치 길안면 묵계리", "en": "For Giran-myeon Mukgye-ri · You are in Giran-myeon Mukgye-ri" } }
  ] }
```

### 3-5. `POST /api/routes` (BE-B, AI 선택은 BE-C 모듈)
- 요청: `RouteRequest` (위치 필수). 응답 200: `RouteResponse`. 처리 규칙은 §7.
- 안전한 경로가 없어도 200 + `status = "NO_SAFE_ROUTE"`.
- 오류: 400 위치·`mode` 오류 / 409 시나리오 시작 전
- 전체 제한 시간 12초. 넘으면 그때까지의 규칙 결과를 반환한다.

```json
// G4 요청
{ "usePreset": "manhyujeong", "mode": "CAR" }
// 응답 예 (일부)
{ "status": "NO_SAFE_ROUTE", "mode": "CAR", "isAlternative": false, "decidedBy": "RULE",
  "official": { "id": "S2", "name": "안동체육관" }, "destination": null, "route": null, "others": [],
  "notices": [{ "code": "OFFICIAL_UNREACHABLE", "text": { "ko": "공식 집결지 안동체육관까지 위험 구역을 피해 가는 길을 찾지 못했어요.", "en": "No route to the official shelter, Andong Gymnasium (안동체육관), avoids the danger zone." } },
              { "code": "NO_SAFE_ROUTE", "text": { "ko": "위험 구역을 피해 가는 길을 찾지 못했어요. 119에 전화하고 공식 안내를 따르세요.", "en": "No route avoiding the danger zone was found. Call 119 and follow official instructions." } }] }
```

### 3-6. `POST /api/chat` (BE-C)
- 요청: `ChatRequest`. 응답 200: `ChatResponse`. 답변 언어는 `lang`.
- 시작 전: `"현재 발령된 재난문자가 없습니다."` / `"There are no active alerts."`, `source = "FALLBACK"`
- 오류: 400 `messages` 0개·10개 초과·마지막이 `user` 아님, `content` 500자 초과, `lang` 오류

### 3-7. `POST /api/extract` (BE-C)
실제 재난문자 원문을 즉석에서 추출해 보여 주는 시연·심사용 API. 시나리오 상태는 바꾸지 않는다.
- 헤더: `x-control-token` (AI 호출 한도 보호). 요청: `ExtractRequest`. 응답 200: `ExtractResponse`
- AI 오류·검증 실패: `extraction = null`, `verdicts = []`

### 3-8. SOS (BE-A)
**실제 119에 신고되지 않는 가상 기능이다.** 앱과 관제 화면 모두에 이 사실을 표시하고, 앱에는 실제 `119 전화` 버튼을 함께 둔다.

`POST /api/sos` → `SosCreateResponse`
- 같은 `clientRequestId` 가 이미 있으면 새로 만들지 않고 기존 SOS와 같은 `accessKey` 를 반환한다.
- 위치를 모르거나 행정구역 변환에 실패해도 접수한다. 시나리오 시작 전에도 접수한다.
- 행정구역 변환은 접수 응답을 막지 않도록 백그라운드로 처리한다.
- 오류: 400 `clientRequestId` 없음, `lang` 오류, `lat`·`lng` 중 하나만 있거나 숫자 아님

`GET /api/sos/{id}` → `SosResponse`. 앱은 3초마다 조회하고 `CLOSED`·`CANCELLED` 면 멈춘다. 초기화로 삭제돼 404가 오면 "시연이 초기화됐어요"를 표시하고 멈춘다.

`PATCH /api/sos/{id}` → `SosResponse`
- `MESSAGE`: 현장 설명 추가. 음성은 **앱에서 글자로 바꿔** 보내며 음성 파일은 전송하지 않는다.
- `CANCEL`: 사유 필수. `DISPATCHED` 상태에서도 가능하다.
- 오류: 401 키 불일치 / 404 / 409 이미 `CLOSED`·`CANCELLED`

`GET /api/control/sos` → `SosListResponse`. `nearestAgencies` 는 `available = true` 인 기관을 직선거리순 최대 3개. SOS 위치가 없으면 `[]`.

`POST /api/control/sos` → `SosResponse`

| action | 허용 상태 | 결과 |
|---|---|---|
| `ACKNOWLEDGE` | `SENT` | `ACKNOWLEDGED` |
| `DISPATCH` | `SENT`, `ACKNOWLEDGED` | `DISPATCHED`, `agency` 설정 |
| `CLOSE` | `DISPATCHED` | `CLOSED` |

허용되지 않는 상태면 409. 없는 `agencyId` 또는 `available = false` 면 400.

---

## 4. Socket.IO (BE-A)

| 이벤트 | 방향 | 페이로드 | 대상 | 시점 |
|---|---|---|---|---|
| `scenario:update` | 서버 → 클라이언트 | `ScenarioState` | 전체 | 연결 직후 1회, 상태 변경마다 |
| `sos:update` | 서버 → 관제 화면 | `SosView` | `control` 방만 | SOS 생성·변경마다 |
| `sos:reset` | 서버 → 관제 화면 | 없음 | `control` 방만 | `START`·`RESET` 으로 SOS 기록 삭제 시 |

- 관제 화면은 `io({ auth: { controlToken } })` 로 연결한다. 토큰이 맞을 때만 `control` 방에 넣는다.
- `sos:update` 를 전체에 보내지 않는다. 위치와 장애 정보가 들어 있다.
- 관제 화면은 연결 직후와 `sos:update` 수신 시 `GET /api/control/sos` 로 목록을 다시 읽는다.
- 앱은 `version` 이 커지면 `POST /api/judge` 를 다시 호출한다 (500ms 디바운스). 경로는 자동 재탐색하지 않는다 (§7-7).

---

## 5. 푸시 페이로드 (FCM, BE-B)

기기마다 언어가 다르므로 기기별 메시지를 만들어 `sendEach` 로 보낸다 (500개 단위). 발송 대상은 §6-6.

| 필드 | 값 |
|---|---|
| `notification.title` | ko `[시연][{officialLevel}] {sender}` / en `[DEMO][{level}] {sender}` |
| `notification.body` | ko: 원문에서 앞의 `[시연] ` 을 뺀 문자열 / en: `summary.en`. ko 100자, en 300자를 넘으면 자르고 `…` 를 붙인다 |
| `data` | `type: "ALERT"`, `scenarioId`, `alertId`, `version`, `badge`, `riskLevel` (모두 문자열) |
| `android` | `priority: "high"`, `notification: { channelId: "emergency_alerts", sound: "default" }` |
| `apns` | `headers["apns-priority"]: "10"`, `payload.aps: { sound: "default", "interruption-level": "time-sensitive" }` |

- level 영어 표기: 위급재난=`Critical`, 긴급재난=`Emergency`, 안전안내=`Advisory`
- 실패 코드가 `messaging/registration-token-not-registered` 또는 `messaging/invalid-registration-token` 이면 토큰을 삭제한다.

---

## 6. 판정·위험도·알림 규칙 (정본)

### 6-1. 행정구역 확인
1. `usePreset` 이 있으면 그 Preset의 `region`, `source = "PRESET"`. Kakao 호출 안 함.
2. `lat`·`lng` 면 `basePresetId` = 3,000m 이내 가장 가까운 Preset (없으면 null), Kakao `coord2regioncode` 호출 (타임아웃 2.5초), `region_type = "B"` 항목으로 `sigungu = region_2depth_name`, `eupmyeon = region_3depth_name`, `ri = region_4depth_name`(빈 문자열이면 null), `source = "KAKAO"`
3. 실패 시 `basePresetId` 의 행정구역(`PRESET`), 없으면 모두 null(`NONE`)
4. 시작 전이면 시나리오 JSON의 Preset을 사용한다.

### 6-2. 지시 판정 (`verdictOf`)
`targets` 각각을 판정해 가장 높은 것을 쓴다 (`TARGET` > `MAYBE` > `UNKNOWN` > `NOT_TARGET`).

| # | 조건 (위에서부터) | 판정 |
|---|---|---|
| 1 | `region.sigungu = null` | `UNKNOWN` |
| 2 | `region.sigungu` 가 `target.sigungu` 로 시작하지 않음 | `NOT_TARGET` |
| 3 | `target.eupmyeon`이 읍·면·동으로 끝나지 않거나, (면이 같거나 없고) `target.ri`가 리로 끝나지 않음 (예: 신도시, 구하령마을) | `UNKNOWN` |
| 3 | `target.eupmyeon = null`, `target.ri`만 있음 | `region.ri = null`이면 `UNKNOWN`, 같으면 `MAYBE`(같은 이름의 리가 다른 면에 있을 수 있음), 다르면 `NOT_TARGET` |
| 3 | `target.eupmyeon = null`, `target.ri = null` | `TARGET` |
| 4 | `region.eupmyeon = null` | `UNKNOWN` |
| 5 | `region.eupmyeon ≠ target.eupmyeon` | `NOT_TARGET` |
| 6 | `target.ri = null` | `TARGET` |
| 7 | `region.ri = null` | `UNKNOWN` |
| 8 | 리 일치 && `riNumbered = false` | `TARGET` |
| 9 | 리 일치 && `riNumbered = true` | `MAYBE` |
| 10 | 그 외 | `NOT_TARGET` |

### 6-3. 문자 배지 (`badgeOf`)
`status = "ACTIVE"` 인 지시만 대상으로 한다 (1행 제외).

| 순서 | 조건 | 배지 | 대표 지시 |
|---|---|---|---|
| 1 | `alert.status = "PAST"` | `PAST` | 무효된 지시 중 **사용자가 대상인 첫 지시**, 없으면 첫 지시 |
| 2 | `TARGET` && action ∈ `ACTIONABLE` | `NOW` | 그중 첫 지시 |
| 3 | `MAYBE`·`UNKNOWN` && action ∈ `ACTIONABLE` | `CHECK` | 그중 첫 지시 |
| 4 | `TARGET`·`MAYBE`·`UNKNOWN` && action ∈ {`INFO`, `LIFT`} | `INFO` | 그중 첫 지시 |
| 5 | 그 외 | `NOT_MINE` | null |

- `verdict` = 대표 지시의 판정 (없으면 `NOT_TARGET`)
- 정렬: `BADGE_ORDER` → `issuedAt` 최신순
- `primaryAlertId`: 첫 카드가 `NOW`·`CHECK` 면 그 id, 아니면 null

### 6-4. `reason` 문구
`{대상}` = 대표 지시(없으면 첫 ACTIVE 지시, 그것도 없으면 첫 지시)의 targets. 시·군 전체면 `{sigungu} 전체`, 읍·면 전체면 `{eupmyeon}`. `{현재}` = `{eupmyeon} {ri}`, 모두 null이면 `위치 확인 불가`.

| 배지 | ko | en |
|---|---|---|
| `NOW`, `NOT_MINE` | `{대상} 대상 · 현재 위치 {현재}` | `For {target} · You are in {here}` |
| `CHECK` (MAYBE) | `{대상} 대상 · 현재 위치 {현재} · 행정리 확인 필요` | `For {target} · Check your exact village` |
| `CHECK` (UNKNOWN) | `{대상} 대상 · 현재 위치를 정확히 확인할 수 없음` | `For {target} · Your location is unclear` |
| `INFO` | `{대상} 안내 · 현재 위치 {현재}` | `Notice for {target} · You are in {here}` |
| `PAST` | `{발신} {시:분} 문자로 바뀐 이전 안내` | `Replaced by the {HH:mm} alert` |

- `PAST` 의 문자는 대표 지시의 `supersededByAlertId` 로 찾는다. 사용자에게 내부 ID(`G4`)를 보여 주지 않는다.
- 영어 지명은 시나리오에 쓰는 지명만 고정 표로 둔다 (`modules/judge/names.ts`). 표에 없으면 한글 그대로 쓴다.

### 6-5. 위험도 (`riskOf(alert, badge, region)`)
AI가 정하지 않는다. 공식 긴급단계는 바꾸지 않고 따로 표시한다. 위에서부터 먼저 맞는 것.

| 위험도 | 조건 |
|---|---|
| `LOW` | 배지 `PAST` 또는 `INFO` |
| `HIGH` | 배지 `NOW`·`CHECK` 이고, (대표 지시의 `mode = "명령"` 또는 공식 단계 `위급재난`) |
| `MEDIUM` | 배지 `NOW`·`CHECK` |
| `MEDIUM` | 배지 `NOT_MINE` 이고 공식 단계가 `위급재난`·`긴급재난` |
| `LOW` | 그 외 |

### 6-6. 푸시 발송 대상 (`shouldPush`)
1. 기기의 시·군이 `alert.recipientSigungu` 에 없으면 보내지 않는다. 시·군이 null이면 포함된 것으로 본다. ("재난문자를 받은 사람"의 시연상 정의. 앱이 휴대폰의 실제 재난문자를 읽는 것은 아니다.)
2. 다음은 **설정과 상관없이 항상 보낸다**.
   - 배지 `NOW`·`CHECK` 이고 대표 지시가 `EVACUATE`·`GATHER` + `명령`
   - 배지 `NOW`·`CHECK` 이고 `isCorrection = true`
   - 사용자가 대상인 `LIFT` (해제를 모르면 대피를 계속하게 된다)
3. 그 외에는 `riskLevel ≥ riskThreshold` 일 때만 보낸다.
4. 제외한 수는 `skipped` 로 센다. 제외된 문자도 앱 목록에는 나타난다.

---

## 7. AI 대피 내비게이션 규칙 (정본)

원칙: **길은 길찾기 API가 만들고, 위험한 길은 규칙이 거르고, AI는 남은 길 중에서 고르거나 조합한다.** AI가 좌표·거리·시간·피난처를 만들지 않는다.

### 7-1. 목적지 결정
1. 공식 집결지 `official` = 판정 결과를 정렬 순서대로 보아, 처음으로 집결지가 있는 `NOW`·`CHECK` 카드의 대표 지시 집결지. 없으면, 유효한 지시의 집결지 50m 안에 이미 있을 때 그곳(도착 안내). 그것도 없으면 null.
2. `official` 로 가는 유효한 경로가 있고 정원이 남아 있으면 그곳만 안내한다 (`isAlternative = false`).
3. 아래 경우에만 대안을 찾는다. 해당 알림을 `notices` 에 넣는다.

| 상황 | code |
|---|---|
| `official = null` | `NO_OFFICIAL` |
| 현재 인원 ≥ 수용 인원 | `OFFICIAL_FULL` |
| 도보이고 경로가 5,000m 초과 또는 API가 `TOO_FAR_AWAY` | `WALK_TOO_FAR` |
| 그 밖에 유효한 경로 없음 | `OFFICIAL_UNREACHABLE` |

4. 대안 후보 = `shelters` 중 `registered = true`, 위험 구역(반경+안전거리) 밖, 정원 여유, 이 사용자에게 무효가 된 집결지가 아닌 곳. 직선거리순 최대 2곳.
5. 대안을 안내할 때는 `isAlternative = true`, `official` 도 함께 반환한다.

### 7-2. 후보 경로 생성
| 이동수단 | 기본 호출 (목적지당) | 우회 탐색 조건 | 우회 탐색 추가 호출 |
|---|---|---|---|
| `CAR` | Kakao Mobility `GET /v1/directions` 3회: `RECOMMEND`(`alternatives=true`), `DISTANCE`, `MAIN_ROAD` | §7-3을 통과한 후보가 2개 미만이거나, 모두 같은 가상 정체 구간을 지남 | 최대 30회 |
| `WALK` | Kakao Map `GET /v2/routing/walk` 3회: `route_mode` 3종 | §7-3을 통과한 후보가 없음 | 최대 4회 |

- 거의 같은 경로는 하나로 합친다. 안전한 길이 위험한 길에 합쳐지지 않도록 **§7-3 검사 뒤에** 합친다.
- 출발지가 피난처에서 50m 이내면 길찾기를 호출하지 않고 "도착"으로 안내한다 (`source = "FALLBACK"`).
- 진행 중인 똑같은 호출은 여러 기기가 결과를 함께 쓴다. 끝난 결과는 저장하지 않는다. (10대가 동시에 요청하면 초당 한도에 걸려 추천이 달라졌다)
- 우회 탐색: 안동 외곽은 대안 경로를 요청해도 1개만 오는 일이 많다. 길을 막은 위험 구역의 양옆, 모든 후보가 지나는 정체 구간의 양옆(자동차만, 150·300·500m), 출발지~목적지 직선의 양옆을 경유지로 하나씩 넣어 다시 호출한다. 결과도 §7-3 검사를 거친다.
- 우회 결과 중 이미 지난 길을 10% 넘게 다시 지나거나, 기본 후보 중 가장 빠른 시간의 3배 + 10분을 넘는 경로는 버린다.
- 도보는 직선거리가 5,000m를 넘으면 호출하지 않고 `WALK_TOO_FAR` 로 처리한다.
- 호출 타임아웃 3초. 한 요청에서 목적지별 호출은 병렬로 한다.
- 기본 호출이 모두 실패하거나, 우회 호출이 실패해 같은 정체를 지나는 길만 남으면 `fallbackRoutes` 에서 같은 Preset·목적지·이동수단 경로를 사용한다 (`source = "FALLBACK"`). 출발지가 Preset에서 300m 이내일 때만 쓰고, 이 경로도 §7-3 검사를 거친다.

### 7-3. 안전 검사 (규칙, AI가 뒤집을 수 없음)
다음 중 하나면 제외한다.
1. 경로가 위험 구역의 `radiusM + bufferM` 안을 지남
2. `CLOSED` 도로 또는 `전면` 통제 구간과 30m 이내로 50m 이상 겹침
3. 도보 5,000m 초과

- 거리 계산은 꼭짓점이 아니라 **선분 기준**으로 한다. 꼭짓점 사이가 길면 위험 구역을 놓친다.
- 길찾기 API의 선은 도로에서 시작하고 끝난다. **사용자 위치 → 경로 → 피난처** 전체를 검사한다.
- 출발지(사용자 위치)가 위험 구역 안이면 `startsInHazard = true`. 처음 벗어날 때까지의 구간은 허용하되 다시 들어가면 제외한다.

### 7-4. 혼잡 반영
- `CAR`: Kakao 응답의 `duration`(실제 교통 반영)에 `CONGESTED` 가상 구간의 지연을 더한다. 지연 = 겹친 길이 ÷ 가상 속도 − 겹친 길이 ÷ 원래 속도 (음수면 0).
- `WALK`: 도로 혼잡을 반영하지 않는다.
- 피난처 혼잡: 정원의 80% 이상이면 추천 이유에 표시하고, 100% 이상이면 §7-1에 따라 대안을 찾는다. 수용 인원이 null이면 판단하지 않고 "수용 인원 정보 없음"으로 표시한다.

### 7-5. AI 선택·재조합 (`chooseRoute`)
1. 서버가 안전 검사를 통과한 후보의 요약(ID, 목적지, 거리, 시간, 혼잡, 위험 구역까지 거리, 피난처 여유)과 **갈아탈 수 있는 지점 목록**을 AI에 보낸다.
   - 지점 `J1…` = 같은 목적지인 두 후보가 50m 이내로 다시 만나는 곳. 서버가 계산하며 최대 5개.
2. AI는 아래 중 하나로만 답한다.
   - `SELECT`: 후보 ID 하나
   - `RECOMBINE`: 앞 구간 후보 ID, 뒤 구간 후보 ID, 지점 ID
3. `RECOMBINE` 이면 서버가 앞 구간의 중간 지점, 갈아탈 지점, 뒤 구간의 중간 지점을 경유지로 넣어 **길찾기 API를 다시 호출**한다. 결과는 §7-3을 다시 통과해야 하고, 기존 최선 후보보다 빨라야 사용한다.
4. 없는 ID, 검사 실패, 시간 초과, 형식 오류면 규칙 결과를 쓴다 (`decidedBy = "RULE"`).
   - 같은 피난처로 가는 다른 후보가 3분 이상 빠르고 막힘과 위험 구역 거리도 나쁘지 않은데 AI가 느린 쪽을 고르면, 그 답도 쓰지 않는다.
5. 규칙 결과 = 혼잡 포함 소요 시간이 가장 짧은 후보. 같으면 위험 구역에서 더 먼 것.
6. 후보가 1개면 AI에 선택을 맡기지 않는다 (`RULE`).
7. 추천 이유는 AI가 쓰되, 입력에 없는 숫자·시간·장소 이름이 있거나 "안전하다", "위험이 없다"고 단정하면 서버 문구로 바꾼다.

### 7-6. 캐시와 호출 한도
- AI 선택 캐시 키 = 시나리오·단계·출발지(Preset id 또는 약 100m 단위 좌표)·이동수단·후보 요약 해시. 메모리와 `data/route-choice-cache.json` 에 저장한다.
- `retry = true` 면 캐시를 쓰지 않고 새로 묻는다. AI 호출 한도를 넘으면 기다리지 않고 바로 규칙 결과를 쓴다.
- Kakao 경로 자체는 파일로 저장하지 않는다. `fallbackRoutes` 는 사람이 미리 만든 시연용 데이터다.

### 7-7. 탐색 시점
- 사용자가 이동수단을 고른 직후, 또는 "다시 찾기"를 눌렀을 때만 탐색한다.
- 안내 중 새 문자로 공식 집결지나 위험 구역이 바뀌면 앱이 "대피 정보가 바뀌었어요"와 **다시 찾기** 버튼을 크게 띄운다. 기존 경로는 회색으로 바꾸고 "이전 경로"라고 표시한다.

### 7-8. 안전한 경로가 없을 때
`status = "NO_SAFE_ROUTE"`, `route = null`. 앱은 경로선을 그리지 않고 공식 집결지, `119 전화`, SOS 버튼, "공식 안내를 따르세요"를 표시한다.

---

## 8. AI 처리 규칙 (BE-C)

| 항목 | 문자 분석 (요약 ko·en + 추출) | 경로 선택 | 상담 | 즉석 추출 |
|---|---|---|---|---|
| 호출 시점 | 서버 시작 시 Alert마다 **1회로 묶어** 생성 | `/api/routes` | `/api/chat` | `/api/extract` |
| 타임아웃 | 20초 | 5초 | 10초 | 20초 |
| 최대 토큰 | 1500 | 400 | 300 | 1000 |
| 한도 초과 시 | 순차 호출하며 기다림 | 즉시 규칙 결과 | 즉시 대체 답변 | `extraction = null` |
| 검증 | 집결지 이름 포함, `evidence` 원문 포함 | 후보·지점 ID 존재, 숫자 | 없음 (프롬프트) | `evidence`·집결지 원문 포함 |
| 저장 | 메모리 + `data/summary-cache.json` | 메모리 + 파일 | 안 함 | 안 함 |

- 모델 `CEREBRAS_MODEL`, OpenAI 호환 주소 `https://api.cerebras.ai/v1`.
- 호출 한도(응답 헤더로 확인한 값은 분당 450회, `CEREBRAS_RPM=60`으로 여유 있게 제한. 값이 없으면 5회)는 네 기능이 **함께 쓴다**. `cerebras.ts` 에서 최근 60초 호출 수를 세고, 사용자 요청(경로·상담)을 사전 생성보다 우선한다.
- 배지 판정은 시나리오의 **검수된 지시**로 한다. AI 추출 결과는 화면 표시와 정확도 측정에 쓴다. 화면의 "AI가 읽음" 표시는 `extraction` 이 있을 때만 붙인다.

---

## 9. 외부 API 사용

### 9-1. Kakao Local: 좌표 → 행정구역 (BE-B)
```
GET https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x={lng}&y={lat}
Authorization: KakaoAK {KAKAO_REST_API_KEY}
```

### 9-2. Kakao Mobility: 자동차 길찾기 (BE-B)
```
GET https://apis-navi.kakaomobility.com/v1/directions?origin={lng},{lat}&destination={lng},{lat}&waypoints={lng},{lat}|{lng},{lat}&alternatives=true&roadevent=0
Authorization: KakaoAK {KAKAO_REST_API_KEY}
```
- `routes[]`(대안 포함), `routes[].result_code`(0만 성공으로 처리), `summary.distance`(m), `summary.duration`(초)
- `sections[].roads[]`: `vertexes`(`[x1,y1,x2,y2,…]`), `distance`, `duration`, `traffic_speed`(km/h), `traffic_state`
- `traffic_state` 값의 의미는 미확인이므로 **`traffic_speed` 만 사용한다**. 15km/h 이하이고 100m 이상인 구간을 혼잡으로 표시한다.
- 무료 일 10,000건. 사용 권한 신청이 필요한지는 첫 호출로 확인한다 (PROJECT_PLAN §16).

### 9-3. Kakao Map: 도보 경로 (BE-B)
```
GET https://dapi.kakao.com/v2/routing/walk?start_x={lng}&start_y={lat}&end_x={lng}&end_y={lat}&route_mode=BROAD_FIRST
Authorization: KakaoAK {KAKAO_REST_API_KEY}
```
- `route_mode`: `BROAD_FIRST`, `SHORTEST`, `ACCESSIBLE`. 경유지 `via_x`·`via_y` 최대 5개(쉼표 구분)
- `status = "OK"` 일 때만 `route.properties.totalDistance`(m)·`totalTime`(초), `route.legs[].steps[].path.points`(`[[x,y],…]`)
- 무료 **일 1,000건**. 도보 탐색은 목적지당 3~7건을 쓴다 (§7-2).

### 9-4. Cerebras (BE-C)
`POST https://api.cerebras.ai/v1/chat/completions`, `Authorization: Bearer {CEREBRAS_API_KEY}`. `openai` npm 패키지 사용.

### 9-5. FCM (BE-B)
`firebase-admin` 의 `messaging().sendEach()`. 키: `FIREBASE_SERVICE_ACCOUNT_PATH`.

---

## 10. 내부 모듈 인터페이스

A-0에서 BE-A가 스텁을 만들고 각 소유자가 구현으로 교체한다. 시그니처 변경은 위험도 9.

```ts
// modules/scenario/index.ts (BE-A)
export function getState(): ScenarioState;
export function getScenarios(): Scenario[];
export async function control(req: ControlRequest): Promise<ControlResponse>;
export class ControlError extends Error { constructor(public code: "BAD_REQUEST" | "CONFLICT", message: string) }

// modules/sos/index.ts (BE-A)
export function createSos(req: SosCreateRequest): SosCreateResponse;
export function getSos(id: string, accessKey: string): SosView;            // 오류 시 SosError throw
export function patchSos(id: string, accessKey: string, req: SosPatchRequest): SosView;
export function listSos(): SosListResponse;
export function controlSos(req: SosControlRequest): SosView;
export function resetSos(): void;
export class SosError extends Error { constructor(public code: "BAD_REQUEST" | "UNAUTHORIZED" | "NOT_FOUND" | "CONFLICT", message: string) }

// modules/push/index.ts (BE-B)
export async function registerDevice(req: DeviceRegisterRequest): Promise<number>;
export function countDevices(): number;
export async function sendAlertPush(alert: AlertView, state: ScenarioState): Promise<PushResult>;

// modules/judge/index.ts (BE-B)
export async function resolveRegion(loc: LocationInput): Promise<Pick<JudgeResponse, "region" | "basePresetId">>;
export function judgeRegion(region: JudgeResponse["region"], basePresetId: string | null, state: ScenarioState): JudgeResponse; // 동기
export async function judge(req: JudgeRequest, state: ScenarioState): Promise<JudgeResponse>;
export function verdictOfTargets(targets: Target[], region: Region): Verdict;

// modules/route/index.ts (BE-B)
export async function findRoute(req: RouteRequest, state: ScenarioState): Promise<RouteResponse>;

// modules/ai/index.ts (BE-C)
export function getAlertAi(alert: Alert): { summary: LocalizedText; source: "AI" | "FALLBACK"; extraction: Extraction | null }; // 동기
export async function prewarmAlerts(scenarios: Scenario[]): Promise<void>;
export async function chat(req: ChatRequest, state: ScenarioState): Promise<ChatResponse>;
export async function extract(req: ExtractRequest): Promise<ExtractResponse>;
export async function chooseRoute(input: RouteChoiceInput, opts: { skipCache: boolean }): Promise<RouteChoice | null>; // 실패·한도 초과 시 null

// modules/ai/types.ts (BE-C 소유, BE-B가 사용)
export interface RouteChoiceInput {
  cacheKey: string;
  mode: TravelMode;
  candidates: {
    id: string; placeName: LocalizedText; distanceM: number; durationMin: number;
    congestedM: number; hazardClearanceM: number | null; occupancyPct: number | null;
  }[];
  joints: { id: string; firstId: string; secondId: string; estimatedMin: number }[]; // 방향이 있다: first 앞 구간 → second 뒤 구간
}
export type RouteChoice =
  | { action: "SELECT"; candidateId: string; reason: LocalizedText }
  | { action: "RECOMBINE"; firstId: string; secondId: string; jointId: string; reason: LocalizedText };
```

**스텁 동작 (A-0)**
| 함수 | 스텁 반환 |
|---|---|
| `registerDevice` / `countDevices` | 1 / 0 |
| `sendAlertPush` | `{ sent: 0, failed: 0, skipped: 0 }` |
| `resolveRegion` | 묵계리, `source: "PRESET"`, `basePresetId: "manhyujeong"` |
| `judge`, `judgeRegion` | 위 위치, `cards: []`, `primaryAlertId: null` |
| `verdictOfTargets` | `"NOT_TARGET"` |
| `findRoute` | `data/fixtures/route-G3-CAR.json` 내용 |
| `getAlertAi` | `summaryFallback`, `source: "FALLBACK"`, `extraction: null` |
| `prewarmAlerts` | 즉시 resolve |
| `chat` | `{ reply: "(스텁) AI 상담 준비 중", source: "FALLBACK", referencedAlertIds: [] }` |
| `extract` | `{ extraction: null, verdicts: [] }` |
| `chooseRoute` | null |

**싱글턴 규칙**: Next.js 개발 모드에서 Route Handler와 `server.ts` 가 다른 모듈 인스턴스를 가질 수 있으므로 상태는 `globalThis` 에 둔다.
| 키 | 내용 | 담당 |
|---|---|---|
| `__sowhere_io` | Socket.IO `Server` | BE-A |
| `__sowhere_scenario` | 시나리오 상태 | BE-A |
| `__sowhere_sos` | SOS Map, 가상 기관 | BE-A |
| `__sowhere_push` | 기기 Map, firebase-admin 앱 | BE-B |
| `__sowhere_ai` | 문자 분석·경로 선택 캐시, 호출 시각 | BE-C |

---

## 11. 변경 절차
1. 변경이 필요한 사람이 변경안(필드·이유·영향 담당자)을 사람 개발자에게 알린다.
2. 승인 후 BE-A가 `contracts.ts` 와 이 문서를 같은 커밋으로 수정한다 (`[A] contracts: ...`).
3. 전원에게 공지하고 각자 `git pull --rebase` 후 빌드를 확인한다.
