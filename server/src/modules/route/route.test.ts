// 길찾기 API와 AI를 가짜로 바꿔 PROJECT_PLAN §7-4 예상 경로와 실패 상황을 검증한다.
// 실행: node --import tsx --test src/modules/route/route.test.ts
import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import type { LatLngTuple, RouteRequest, ScenarioState } from "../../contracts";
import type { RouteChoice, RouteChoiceInput } from "../ai/types";
import { stateAt, wildfire } from "../judge/testing/wildfire";
import { detourPoints, type RouteApi } from "./candidates";
import { distM, lengthM } from "./geo";
import { findRoute, type RouteDeps } from "./index";
import { findJoints } from "./joints";
import { checkedReason, type Facts } from "./reason";
import type { FetchResult, RawRoute } from "./types";

beforeEach(() => {
  delete process.env.KAKAO_REST_API_KEY;
});

const raw = (polyline: LatLngTuple[], kmh: number): RawRoute => {
  const distanceM = lengthM(polyline);
  return { polyline, distanceM, durationSec: (distanceM / 1000 / kmh) * 3600, roads: [{ polyline, distanceM, speedKmh: kmh }], source: "KAKAO" };
};
const ok = (routes: RawRoute[]): FetchResult => ({ routes, tooFar: false, failed: false });
const down: FetchResult = { routes: [], tooFar: false, failed: true };

/** 직선, 서쪽 먼저, 남북 먼저 세 길을 돌려주는 가짜 길찾기 */
const lines = (a: LatLngTuple, b: LatLngTuple): LatLngTuple[][] => [[a, b], [a, [a[0], b[1]], b], [a, [b[0], a[1]], b]];
const api: RouteApi = {
  car: async (a, b, o = {}) => ok(o.via ? [raw([a, ...o.via, b], 40)] : o.alternatives ? lines(a, b).map((l) => raw(l, 50)) : []),
  walk: async (a, b, o = {}) => ok(o.via ? [] : [raw([a, b], 4)]),
};
const noAi: RouteDeps["choose"] = async () => null;
const deps = (o: Partial<RouteDeps> = {}): RouteDeps => ({ api, choose: noAi, saved: () => wildfire.fallbackRoutes, ...o });
const at = (usePreset: string, mode: "WALK" | "CAR"): RouteRequest => ({ usePreset, mode });

const EXPECTED: [number, string, "WALK" | "CAR", string, boolean, string[]][] = [
  [2, "venue", "WALK", "S5", true, ["NO_OFFICIAL"]],
  [2, "venue", "CAR", "S5", true, ["NO_OFFICIAL"]],
  [3, "venue", "CAR", "S1", false, []],
  [3, "seowon", "CAR", "S1", false, []],
  [4, "venue", "CAR", "S2", false, []],
  [4, "venue", "WALK", "S5", true, ["WALK_TOO_FAR"]],
  [4, "seowon", "CAR", "S1", false, []],
];
for (const [stage, preset, mode, place, alt, codes] of EXPECTED) {
  test(`W${stage} ${preset} ${mode} → ${place}`, async () => {
    const r = await findRoute(at(preset, mode), stateAt(stage - 1), deps());
    assert.equal(r.status, "OK");
    assert.equal(r.destination!.id, place);
    assert.equal(r.route!.placeId, place);
    assert.equal(r.isAlternative, alt);
    assert.deepEqual(r.notices.map((n) => n.code), codes);
    assert.equal(r.decidedBy, "RULE");
    if (r.route!.hazardClearanceM !== null) assert.ok(r.route!.hazardClearanceM >= 300, "안전거리 유지");
  });
}

test("W3: 위험 구역을 지나는 최단 경로는 결과 어디에도 없다", async () => {
  const r = await findRoute(at("venue", "CAR"), stateAt(2), deps());
  for (const n of [r.route!, ...r.others]) assert.ok(n.polyline.length > 2);
});

test("W4: 정체 구간을 지나는 길은 추천에서 밀린다", async () => {
  const through: RouteApi = {
    ...api,
    car: async (a, b, o = {}) => ok(o.alternatives ? [raw([a, [36.6, 128.83], [b[0], 128.83], b], 60), raw([a, [a[0], b[1]], b], 55)] : []),
  };
  const r = await findRoute(at("venue", "CAR"), stateAt(3), deps({ api: through }));
  assert.equal(r.route!.congested.length, 0);
  assert.equal(r.others[0]!.congested[0]!.source, "SCENARIO");
  assert.ok(r.reason.ko.includes("85%"));
});

test("우회 경유지는 길을 막은 위험 구역의 양옆에 놓고, 위험 구역 안에는 놓지 않는다", () => {
  const h = stateAt(2).hazards;
  const pts = detourPoints([36.7, 128.83], [36.73, 128.8], "CAR", h);
  assert.equal(pts.filter((p) => Math.abs(distM(p, h[0]!.center) - 1100) < 5).length, 2, "양옆 각 1곳");
  assert.ok(pts.every((p) => distM(p, h[0]!.center) >= 600));
  assert.equal(detourPoints([36.7, 128.83], [36.73, 128.8], "WALK", h).length, 4, "도보 호출량 제한");
});

test("기본 후보가 모두 막히면 경유지를 넣어 우회로를 찾는다", async () => {
  const only: RouteApi = { ...api, car: async (a, b, o = {}) => ok([raw(o.via ? [a, ...o.via, b] : [a, b], 50)]) };
  const r = await findRoute(at("venue", "CAR"), stateAt(2), deps({ api: only }));
  assert.deepEqual([r.status, r.isAlternative, r.destination!.id], ["OK", false, "S1"]);
});

test("정원이 찬 공식 집결지 대신 등록 피난처를 안내한다", async () => {
  const s = stateAt(2);
  s.occupancies = [{ placeId: "S1", current: 200, source: "SCENARIO" }];
  const r = await findRoute(at("venue", "CAR"), s, deps());
  assert.deepEqual(r.notices.map((n) => n.code), ["OFFICIAL_FULL"]);
  assert.equal(r.isAlternative, true);
  assert.equal(r.official!.id, "S1");
  assert.notEqual(r.destination!.id, "S1");
});

test("모두 막히면 경로 없이 공식 안내로 돌린다", async () => {
  const s = stateAt(2);
  s.hazards = [{ ...s.hazards[0]!, center: [36.7, 128.83], radiusM: 30_000 }];
  const r = await findRoute(at("venue", "CAR"), s, deps());
  assert.deepEqual([r.status, r.route, r.destination, r.others.length], ["NO_SAFE_ROUTE", null, null, 0]);
  assert.deepEqual(r.notices.map((n) => n.code), ["OFFICIAL_UNREACHABLE", "NO_SAFE_ROUTE"]);
});

test("길찾기 API 장애: 저장 경로도 안전 검사를 거친다", async () => {
  const broken: RouteApi = { car: async () => down, walk: async () => down };
  const r = await findRoute(at("venue", "CAR"), stateAt(2), deps({ api: broken }));
  assert.equal(r.route!.source, "FALLBACK");
  const s = stateAt(2);
  s.hazards = [{ ...s.hazards[0]!, center: [36.7, 128.8] }]; // 저장 경로의 모퉁이
  assert.equal((await findRoute(at("venue", "CAR"), s, deps({ api: broken }))).status, "NO_SAFE_ROUTE");
  const far = await findRoute({ lat: 36.71, lng: 128.83, mode: "CAR" }, stateAt(2), deps({ api: broken }));
  assert.equal(far.status, "NO_SAFE_ROUTE", "출발지가 다르면 저장 경로를 쓰지 않음");
});

test("잘못된 요청과 시작 전 상태", async () => {
  await assert.rejects(findRoute({ usePreset: "venue", mode: "BUS" as never }, stateAt(2), deps()));
  await assert.rejects(findRoute({ mode: "CAR" }, stateAt(2), deps()));
  await assert.rejects(findRoute(at("venue", "CAR"), stateAt(-1), deps()));
});

const pick = (f: (i: RouteChoiceInput) => Partial<RouteChoice>): RouteDeps["choose"] => async (i) =>
  ({ action: "SELECT", reason: { ko: "차가 덜 막히는 길이에요.", en: "This road has less traffic." }, ...f(i) }) as RouteChoice;
const run = (choose: RouteDeps["choose"], s: ScenarioState = stateAt(3), a = api) =>
  findRoute(at("venue", "CAR"), s, deps({ choose, api: a }));

test("AI가 고른 후보를 쓰고, 없는 ID·예외·무응답이면 규칙 결과를 쓴다", async () => {
  // 후보 시간이 비슷할 때(2분 차이)만 AI가 고를 여지가 있다.
  const close: RouteApi = { ...api, car: async (a, b, o = {}) => ok(o.alternatives ? lines(a, b).map((l, n) => raw(l, n ? 64 : 50)) : []) };
  const byAi = await run(pick((i) => ({ candidateId: i.candidates[1]!.id })), stateAt(3), close);
  assert.deepEqual([byAi.decidedBy, byAi.route!.id], ["AI", "C2"]);
  assert.ok(byAi.reason.ko.startsWith("차가 덜 막히는 길이에요."));
  for (const bad of [
    pick(() => ({ candidateId: "C99" })),
    pick((i) => ({ candidateId: i.candidates[1]!.id })), // 8분 느리고 위험 구역에도 더 가까운 길
    (async () => { throw new Error("x"); }) as RouteDeps["choose"],
    pick((i) => ({ action: "RECOMBINE", jointId: "J9", firstId: i.candidates[0]!.id, secondId: i.candidates[1]!.id }) as Partial<RouteChoice>),
  ]) {
    const r = await run(bad);
    assert.deepEqual([r.decidedBy, r.route!.id], ["RULE", "C1"]);
  }
});

test("AI가 응답하지 않아도 제한 시간 안에 규칙 결과를 준다", async () => {
  const t = Date.now();
  const r = await run(() => new Promise(() => {}));
  assert.equal(r.decidedBy, "RULE");
  assert.ok(Date.now() - t < 7000);
});

test("AI 문구의 근거 없는 숫자·장소·안전 단정은 서버 문구로 바꾼다", () => {
  const [s1, s2] = stateAt(3).shelters;
  const f: Facts = { shelter: s2!, durationMin: 34, distanceM: 25778, congestedM: 0, hazardClearanceM: 900, occupancyPct: 50 };
  const check = (ko: string, en = "Fine route.") => checkedReason({ ko, en }, f, [f], [s1!, s2!]).ko === ko;
  assert.equal(check("안동체육관까지 34분, 25.8km 길이에요."), true);
  assert.equal(check("안동체육관까지 12분 걸려요."), false);
  assert.equal(check("도산면 행정복지센터로 가는 길이에요."), false);
  assert.equal(check("이 길은 안전합니다."), false);
  assert.equal(check("C1이 좋아요."), false);
  assert.equal(check("빠른 길이에요.", "It is safe."), false);
  assert.equal(check("위험 구역과 거리를 유지하며 가요."), true, "유지하며는 지하가 아니다");
  assert.equal(check("지하로 가세요."), false);
  assert.equal(check("26분이면 도착해요."), false, "거리 25.8km의 반올림 값을 시간으로 쓰면 안 된다");
  assert.equal(check("위험이 전혀 없는 길이에요."), false);
  assert.equal(check("위험하지 않은 길이에요."), false);
  assert.equal(check("빠른 길이에요.", "This route guarantees your safety."), false);
  assert.equal(check("빠른 길이에요.", "This road is completely risk-free."), false);
  const slower: Facts = { ...f, durationMin: 39 };
  const compare = (ko: string) => checkedReason({ ko, en: "Fine route." }, f, [f, slower], [s1!, s2!]).ko === ko;
  assert.equal(compare("다른 길보다 5분 빨라요."), true);
  assert.equal(compare("안동체육관까지 5분이면 도착해요."), false);
  assert.equal(compare("39분 걸리는 길보다 빨라요."), true);
});

// 두 길이 가운데에서 한 번 만나는 모양
const A: LatLngTuple = [36.7, 128.83];
const B: LatLngTuple = [36.56, 128.73];
const M: LatLngTuple = [36.63, 128.78];
const north: LatLngTuple[] = [A, [36.69, 128.79], M, [36.6, 128.73], B];
const south: LatLngTuple[] = [A, [36.65, 128.82], M, [36.57, 128.77], B];

test("갈아탈 지점은 갈라졌다가 다시 만나는 곳에서만 나온다", () => {
  const j = (id: string, polyline: LatLngTuple[], placeId = "S2") => ({ id, placeId, polyline, durationMin: 20 });
  assert.equal(findJoints([j("C1", north), j("C2", south)]).length, 2);
  assert.equal(findJoints([j("C1", north), j("C2", south, "S1")]).length, 0, "목적지가 다름");
  assert.equal(findJoints([j("C1", north), j("C2", north)]).length, 0, "같은 길");
});

test("재조합: 다시 호출한 결과가 더 빠를 때만 쓴다", async () => {
  const s = stateAt(3);
  s.hazards = [];
  s.roadConditions = [];
  const recombine = pick((i) => {
    const joint = i.joints[0]!;
    return { action: "RECOMBINE", jointId: joint.id, firstId: joint.firstId, secondId: joint.secondId } as Partial<RouteChoice>;
  });
  const withSpeed = (kmh: number): RouteApi => ({
    ...api,
    car: async (a, b, o = {}) => ok(o.via ? [raw([a, ...o.via, b], kmh)] : o.alternatives ? [raw(north, 50), raw(south, 50)] : []),
  });
  const fast = await run(recombine, s, withSpeed(90));
  assert.deepEqual([fast.route!.recombined, fast.decidedBy, fast.others.length], [true, "AI", 2]);
  const slow = await run(recombine, s, withSpeed(20));
  assert.deepEqual([slow.route!.recombined, slow.decidedBy], [false, "RULE"]);
});
