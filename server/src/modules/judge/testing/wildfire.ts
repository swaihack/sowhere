// 테스트 전용 시나리오. 시연용 wildfire.json 과 다르다. 리마다 집결지가 갈리는 규칙을 검증하려고 남겨 둔다.
// 좌표·위험 구역·인원은 규칙 검증을 위해 만든 값이다 (실제 위치 아님).
import type {
  Alert, AlertView, Instruction, OfficialLevel, Place, Scenario, ScenarioState, Shelter, Stage, Target,
} from "../../../contracts";

const t = (eupmyeon: string, ri: string | null): Target => ({ sigungu: "안동시", eupmyeon, ri, riNumbered: false });
const DONGBU = t("도산면", "동부리");
const TOGYE = t("도산면", "토계리");

const shelter = (
  id: string, name: string, nameEn: string, lat: number, lng: number, capacity: number | null, registered = true,
): Shelter => ({
  id, name, nameEn, lat, lng, capacity, registered, address: "테스트", note: null,
  capacitySource: capacity === null ? null : "SCENARIO",
});

export const SHELTERS: Shelter[] = [
  shelter("S1", "도산면 행정복지센터", "Dosan-myeon Community Center", 36.73, 128.8, 200),
  shelter("S2", "안동체육관", "Andong Gymnasium", 36.56, 128.73, 1000),
  shelter("S3", "한국문화테마파크", "Korea Culture Theme Park", 36.705, 128.84, null, false),
  shelter("S5", "테스트 등록시설", "Test Shelter", 36.69, 128.845, 100),
];
const place = (id: string): Place => {
  const { capacity: _c, capacitySource: _s, registered: _r, ...p } = SHELTERS.find((s) => s.id === id)!;
  return p;
};

const ins = (
  id: string, targets: Target[], evidence: string, o: Partial<Instruction> = {},
): Instruction => ({
  id, targets, evidence, targetGroups: ["주민", "방문객"], action: "EVACUATE", mode: "명령",
  destination: null, destinationVague: false, roadControl: null, ...o,
});

const alert = (id: string, text: string, instructions: Instruction[], o: Partial<Alert> = {}): Alert => ({
  id, text, instructions, sender: "안동시", recipientSigungu: ["안동시"], officialLevel: "긴급재난" as OfficialLevel,
  disasterType: "산불", isVirtual: true, isCorrection: false, supersedes: [],
  summaryFallback: { ko: `${id} 요약`, en: `${id} summary` }, ...o,
});

const stage = (a: Alert, o: Partial<Stage> = {}): Stage => ({
  id: a.id, label: a.id, push: true, alert: a, hazards: [], roadConditions: [], occupancies: [], ...o,
});
const fire = (id: string, lat: number, lng: number, radiusM: number) => ({
  id, kind: "FIRE" as const, name: { ko: "가상 위험 구역", en: "Simulated danger zone" },
  center: [lat, lng] as [number, number], radiusM, bufferM: 300, source: "SCENARIO" as const,
});

export const wildfire: Scenario = {
  id: "wildfire", title: "도산면 산불", disasterType: "산불",
  presets: [
    { id: "venue", name: "행사장", nameEn: "Venue", lat: 36.7, lng: 128.83, region: { sigungu: "안동시", eupmyeon: "도산면", ri: "동부리" } },
    { id: "seowon", name: "도산서원", nameEn: "Dosan Seowon", lat: 36.727, lng: 128.843, region: { sigungu: "안동시", eupmyeon: "도산면", ri: "토계리" } },
  ],
  shelters: SHELTERS,
  fallbackRoutes: [
    { id: "R1", presetId: "venue", placeId: "S1", mode: "CAR", distanceM: 6000, durationMin: 9, polyline: [[36.7, 128.83], [36.7, 128.8], [36.73, 128.8]] },
  ],
  stages: [
    stage(alert("W1",
      "[시연] 예안면 야산에서 산불이 발생했습니다. 강풍으로 확산 우려가 있으니 예안면 주민과 등산객은 마을회관 등 안전한 곳으로 대피 바랍니다. [안동시]",
      [ins("W1-1", [t("예안면", null)], "예안면 주민과 등산객은 마을회관 등 안전한 곳으로 대피 바랍니다", { mode: "권고", destinationVague: true, targetGroups: ["주민", "등산객"] })]),
      { hazards: [fire("HZ-1", 36.76, 128.9, 1000)] }),
    stage(alert("W2",
      "[시연] (대피명령 발령) 산불이 도산면 방향으로 확산 중입니다. 도산면 동부리·토계리 주민과 방문객은 지금 즉시 안전한 곳으로 대피하시기 바랍니다. [안동시]",
      [ins("W2-1", [DONGBU, TOGYE], "도산면 동부리·토계리 주민과 방문객은 지금 즉시 안전한 곳으로 대피하시기 바랍니다", { destinationVague: true })]),
      { hazards: [fire("HZ-1", 36.75, 128.88, 1200)] }),
    stage(alert("W3",
      "[시연] (대피명령 발령) 도산면 동부리·토계리 주민과 방문객은 도산면 행정복지센터로 대피하시기 바랍니다. [안동시]",
      [ins("W3-1", [DONGBU], "도산면 동부리·토계리 주민과 방문객은 도산면 행정복지센터로 대피하시기 바랍니다", { destination: place("S1") }),
       ins("W3-2", [TOGYE], "도산면 동부리·토계리 주민과 방문객은 도산면 행정복지센터로 대피하시기 바랍니다", { destination: place("S1") })],
      { supersedes: ["W2-1"] }),
      { hazards: [fire("HZ-1", 36.715, 128.815, 300)], occupancies: [{ placeId: "S1", current: 120, source: "SCENARIO" }] }),
    stage(alert("W4",
      "[시연] (대피장소 변경) 산불이 도산면 행정복지센터 방향으로 번지고 있습니다. 도산면 동부리 주민과 방문객은 대피장소를 안동체육관으로 변경합니다. 토계리는 기존 대피장소를 유지합니다. [안동시]",
      [ins("W4-1", [DONGBU], "도산면 동부리 주민과 방문객은 대피장소를 안동체육관으로 변경합니다", { destination: place("S2") })],
      { supersedes: ["W3-1"], isCorrection: true }),
      { hazards: [fire("HZ-1", 36.715, 128.815, 600)],
        roadConditions: [{ id: "RD-1", kind: "CONGESTED", name: { ko: "가상 정체", en: "Simulated congestion" }, polyline: [[36.66, 128.83], [36.6, 128.83]], speedKmh: 10, source: "SCENARIO" }],
        occupancies: [{ placeId: "S2", current: 850, source: "SCENARIO" }, { placeId: "S5", current: 20, source: "SCENARIO" }] }),
    stage(alert("W5",
      "[시연] 도산면 일대 산불의 주불 진화가 완료되어 동부리·토계리 대피명령을 해제합니다. 귀가 시 잔불에 주의하시기 바랍니다. [안동시]",
      [ins("W5-1", [DONGBU, TOGYE], "동부리·토계리 대피명령을 해제합니다", { action: "LIFT", mode: "안내" })],
      { supersedes: ["W4-1", "W3-2"], officialLevel: "안전안내" })),
  ],
};

/** 시나리오를 stageIndex 단계까지 발령한 상태를 만든다. -1이면 시작 전. */
export function stateAt(stageIndex: number, sc: Scenario = wildfire): ScenarioState {
  let alerts: AlertView[] = [];
  sc.stages.slice(0, stageIndex + 1).forEach((s, n) => {
    alerts = alerts.map((a) => {
      const instructions = a.instructions.map((i) =>
        s.alert.supersedes.includes(i.id) ? { ...i, status: "SUPERSEDED" as const, supersededByAlertId: s.alert.id } : i);
      const gone = instructions.filter((i) => i.status === "SUPERSEDED").length;
      return { ...a, instructions, status: gone === 0 ? "ACTIVE" : gone === instructions.length ? "PAST" : "PARTIAL" };
    });
    alerts.unshift({
      ...s.alert,
      instructions: s.alert.instructions.map((i) => ({ ...i, status: "ACTIVE", supersededByAlertId: null })),
      status: "ACTIVE", issuedAt: new Date(Date.UTC(2026, 11, 13, 1, n * 10)).toISOString(),
      summary: s.alert.summaryFallback, summarySource: "FALLBACK", extraction: null,
    });
  });
  const cur = sc.stages[stageIndex];
  const on = stageIndex >= 0;
  return {
    version: stageIndex + 1, scenarioId: on ? sc.id : null, scenarioTitle: on ? sc.title : null, stageIndex,
    totalStages: on ? sc.stages.length : 0, nextStageLabel: sc.stages[stageIndex + 1]?.label ?? null, alerts,
    presets: on ? sc.presets : [], shelters: on ? sc.shelters : [], hazards: cur?.hazards ?? [],
    roadConditions: cur?.roadConditions ?? [], occupancies: cur?.occupancies ?? [],
    available: [], stats: { sockets: 0, devices: 0 }, updatedAt: new Date(0).toISOString(),
  };
}
