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

export type ReviewCheck = "MATCH" | "MISMATCH" | "UNRESOLVED" | "UNREVIEWED";
export type ReviewField = "targets" | "targetGroups" | "action" | "mode" | "destinationName" | "destinationVague";
export interface InstructionComparison {
  aiIndex: number | null;
  reviewedId: string | null;
  evidence: string | null;
  fields: Record<ReviewField, ReviewCheck>;
}

export interface ExtractionValidation {
  status: ReviewCheck | "FAILED"; // FAILED: 추출 실패 또는 아직 결과 없음
  needsReview: boolean; // MATCH가 아닐 때 true. 대피 대상 판정과 별개
  originalText: string;
  correctionSignal: boolean; // 원문에 정정·변경 표현이 있음
  correction: ReviewCheck; // 키워드 보정 후 isCorrection 비교
  instructions: InstructionComparison[]; // AI 순서, 대응하지 못한 검수 지시는 뒤에 추가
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
  validation?: ExtractionValidation; // 이전 스냅샷은 생략 가능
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
  validation: ExtractionValidation;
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
