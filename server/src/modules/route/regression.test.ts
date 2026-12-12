// 2026-12-12 검증에서 찾은 버그의 재현 테스트
// 실행: node --import tsx --test src/modules/route/regression.test.ts
import assert from "node:assert/strict";
import { afterEach, test } from "node:test";
import type { HazardZone, LatLngTuple, ScenarioState, Shelter } from "../../contracts";
import { stateAt } from "../judge/testing/wildfire";
import { detourPoints, type RouteApi } from "./candidates";
import { lengthM } from "./geo";
import { findRoute, type RouteDeps } from "./index";
import { carRoutes, walkRoutes } from "./kakao";
import { checkedReason, type Facts } from "./reason";
import { usesClosedRoad } from "./safety";
import type { FetchResult, RawRoute } from "./types";

const realFetch = globalThis.fetch;
afterEach(() => {
  globalThis.fetch = realFetch;
  delete process.env.KAKAO_REST_API_KEY;
});

const VENUE: LatLngTuple = [36.7, 128.83];
const S1: LatLngTuple = [36.73, 128.8];
const COS = Math.cos((VENUE[0] * Math.PI) / 180);
/** p에서 동쪽 x m, 북쪽 y m */
const off = (p: LatLngTuple, x: number, y: number): LatLngTuple => [p[0] + y / 110_540, p[1] + x / (111_320 * COS)];
const raw = (polyline: LatLngTuple[]): RawRoute => {
  const distanceM = lengthM(polyline);
  return { polyline, distanceM, durationSec: distanceM / 12, roads: [], source: "KAKAO" };
};
const ok = (routes: RawRoute[]): FetchResult => ({ routes, tooFar: false, failed: false });
const none: RouteApi = { car: async () => ok([]), walk: async () => ok([]) };
const deps = (api: Partial<RouteApi>, o: Partial<RouteDeps> = {}): RouteDeps => ({
  api: { ...none, ...api }, choose: async () => null, saved: () => [], ...o,
});
const w3 = (hazards: [LatLngTuple, number, number][] = []): ScenarioState => {
  const s = stateAt(2);
  s.hazards = hazards.map(([center, radiusM, bufferM], i): HazardZone => ({
    id: `h${i}`, kind: "FIRE", name: { ko: "", en: "" }, center, radiusM, bufferM, source: "SCENARIO",
  }));
  return s;
};
const toS1 = (make: (a: LatLngTuple, b: LatLngTuple) => LatLngTuple[][]): RouteApi["car"] => async (a, b) =>
  ok(Math.abs(b[0] - S1[0]) < 1e-9 ? make(a, b).map(raw) : []);
const go = (s: ScenarioState, d: RouteDeps) => findRoute({ usePreset: "venue", mode: "CAR" }, s, d);

test("도로 시작점이 위험 구역 안이면, 밖에 있는 사용자를 안으로 보내지 않는다", async () => {
  const center = off(VENUE, 450, 0); // 사용자는 중심에서 450m, 구역은 400m
  const r = await go(w3([[center, 300, 100]]), deps({ car: toS1((_a, b) => [[off(center, -250, 0), b]]) }));
  assert.equal(r.status, "NO_SAFE_ROUTE");
  assert.equal(r.startsInHazard, false);
});

test("위험 구역 안의 사용자는 도로 시작점이 밖이어도 startsInHazard = true", async () => {
  const zone: [LatLngTuple, number, number] = [VENUE, 100, 100];
  const r = await go(w3([zone]), deps({ car: toS1((a, b) => [[off(a, -250, 100), b]]) }));
  assert.deepEqual([r.status, r.startsInHazard], ["OK", true]);
  const blocked = await go(w3([zone]), deps({}));
  assert.deepEqual([blocked.status, blocked.startsInHazard], ["NO_SAFE_ROUTE", true]);
});

test("위험 구역 안의 공식 집결지는 도로가 밖에서 끝나도 추천하지 않는다", async () => {
  const r = await go(w3([[off(S1, -400, 0), 300, 200]]), deps({ car: toS1((a, b) => [[a, off(b, 150, 0)]]) }));
  assert.notEqual(r.destination?.id, "S1");
  assert.equal(r.notices[0]!.code, "OFFICIAL_UNREACHABLE");
});

test("굽은 길이 통제 도로를 따라가면 제외하고, 비스듬한 교차는 허용한다", () => {
  const closed = [{ id: "", name: { ko: "", en: "" }, kind: "CLOSED" as const, polyline: [VENUE, off(VENUE, 2000, 0)], speedKmh: null, source: "SCENARIO" as const }];
  for (const [amp, wave] of [[15, 80], [20, 100], [25, 150], [15, 120], [28, 200]] as const) {
    const line = Array.from({ length: 200 }, (_, i) => off(VENUE, i * 10, amp * Math.sin((2 * Math.PI * i * 10) / wave)));
    assert.equal(usesClosedRoad(line, closed, []), true, `${amp}/${wave}`);
  }
  assert.equal(usesClosedRoad([off(VENUE, 700, -300), off(VENUE, 1300, 300)], closed, []), false, "45도 교차");
});

test("위험한 길과 비슷해도 안전한 우회로는 버리지 않는다", async () => {
  // 전체 12km 중 위험 구역 근처에서만 벌어지는 두 길
  const far = off(S1, 0, 0);
  const a = VENUE;
  const start = off(a, -6000, -1500);
  const hazardAt = off(a, -3000, -1500 - 420);
  const direct = [a, off(a, 0, -1500), start, far];
  const bypass = [a, off(a, 0, -1500), off(a, -2700, -1500), off(a, -2750, -1370), off(a, -3250, -1370), off(a, -3300, -1500), start, far];
  const s = w3([[hazardAt, 250, 200]]);
  for (const order of [[direct, bypass], [bypass, direct]]) {
    const r = await go(s, deps({ car: toS1(() => order) }));
    assert.deepEqual([r.status, r.destination?.id, r.isAlternative], ["OK", "S1", false]);
  }
  const viaDetour: RouteApi["car"] = async (x, y, o = {}) => (await toS1(() => [o.via ? bypass : direct])(x, y));
  assert.equal((await go(s, deps({ car: viaDetour }))).destination?.id, "S1");
});

test("모든 호출이 느려도 전체 제한 시간 안에 답한다", async () => {
  const slow: RouteApi["car"] = (a, b) => new Promise((res) => setTimeout(() => res(ok([raw([a, b])])), 400));
  const s = w3([[off(VENUE, -1300, 1600), 150, 50], [off(VENUE, 600, -500), 100, 50], [off(VENUE, -4400, -7700), 150, 50]]);
  const t = Date.now();
  await go(s, deps({ car: slow }, { totalMs: 1200 }));
  assert.ok(Date.now() - t <= 1250, `${Date.now() - t}ms`);
});

test("이미 공식 집결지에 있으면 다른 곳으로 보내지 않는다", async () => {
  for (const mode of ["CAR", "WALK"] as const) {
    const r = await findRoute({ lat: S1[0], lng: S1[1], mode }, stateAt(2), deps({}));
    assert.deepEqual([r.status, r.destination?.id, r.isAlternative], ["OK", "S1", false]);
    assert.ok(r.reason.ko.includes("도착"));
  }
});

test("도보 호출 하나가 너무 멀다고 해도 나머지 정상 경로를 쓴다", async () => {
  const from = off(S1, 2000, 0);
  const walk: RouteApi["walk"] = async (a, b, o = {}) =>
    o.mode === "ACCESSIBLE" ? { routes: [], tooFar: true, failed: false } : ok([raw([a, b])]);
  const r = await findRoute({ lat: from[0], lng: from[1], mode: "WALK" }, stateAt(2), deps({ walk }));
  assert.deepEqual([r.status, r.destination?.id], ["OK", "S1"]);
});

test("예상과 다른 Kakao 응답은 호출 실패로 처리한다", async () => {
  process.env.KAKAO_REST_API_KEY = "test";
  const reply = (body: unknown) => {
    globalThis.fetch = async () => Response.json(body);
  };
  const summary = { distance: 100, duration: 10 };
  for (const body of [
    null, [], { routes: {} }, { routes: [null] },
    { routes: [{ result_code: 0, summary, sections: [{ roads: [{ distance: 1, traffic_speed: 1 }] }] }] },
    { routes: [{ result_code: 0, summary, sections: [{ roads: [{ distance: 1, traffic_speed: 1, vertexes: ["a", 1, 2, 3] }] }] }] },
  ]) {
    reply(body);
    assert.equal((await carRoutes(VENUE, S1)).failed, true, JSON.stringify(body));
  }
  for (const body of [null, {}, { status: "OK", route: { properties: {}, legs: [{ steps: [{}] }] } }]) {
    reply(body);
    assert.equal((await walkRoutes(VENUE, S1)).failed, true, JSON.stringify(body));
  }
  reply({ status: "SAME_POINT", route: { properties: {}, legs: [] } });
  assert.deepEqual(await walkRoutes(VENUE, S1), { routes: [], tooFar: false, failed: false });
});

test("AI 문구: 없는 장소, 다른 피난처, 안전 단정은 서버 문구로 바꾼다", () => {
  const [a, b] = stateAt(3).shelters;
  const facts = (shelter: Facts["shelter"]): Facts => ({ shelter, durationMin: 34, distanceM: 25778, congestedM: 0, hazardClearanceM: 900, occupancyPct: 50 });
  const [other, chosen] = [{ ...facts(a!), hazardClearanceM: 500 }, facts(b!)];
  const kept = (ko: string, en = "This road has less traffic.") =>
    checkedReason({ ko, en }, chosen, [other, chosen], [a!, b!]).ko === ko;
  for (const bad of ["안동시청으로 가는 길이에요. 시청 지하로 대피하세요.", "안동병원까지 가는 빠른 길이에요.", "가장 안전한 경로예요.", "가장 안전하게 갈 수 있는 길이에요.", "도산면 행정복지센터까지 가는 길이에요."]) {
    assert.equal(kept(bad), false, bad);
  }
  for (const bad of ["This is the safest route.", "Go to Andong City Hall.", "Fast road to Andong Hospital."]) {
    assert.equal(kept("차가 덜 막혀요.", bad), false, bad);
  }
  for (const good of ["차가 덜 막히는 길이에요.", "안동체육관까지 34분 걸려요.", "위험 구역에서 더 멀리 돌아가는 길이에요.", "피난처까지 가장 빨리 갈 수 있어요."]) {
    assert.equal(kept(good, "About 34 min to Andong Gymnasium, with less traffic."), true, good);
  }
});

test("긴 경로 여러 개를 비교해도 서버를 오래 멈추지 않는다", async () => {
  // 25km, 15m 간격 경로 12개
  const wavy = (k: number) => Array.from({ length: 1700 }, (_, i) => off(VENUE, -i * 2 + 300 * Math.sin(i / (40 + k)), -i * 15 - k * 40));
  const s = stateAt(3);
  s.hazards = [];
  const car: RouteApi["car"] = async (_a, _b, o = {}) => ok(o.alternatives ? Array.from({ length: 12 }, (_, k) => raw(wavy(k))) : []);
  const t = performance.now();
  await go(s, deps({ car }));
  assert.ok(performance.now() - t < 1000, `${Math.round(performance.now() - t)}ms`);
});

test("안전한 후보가 모두 같은 정체를 지나면 옆길을 찾아 추천한다", async () => {
  const unit = (m: number, side: number): LatLngTuple => {
    const p = { x: (S1[1] - VENUE[1]) * 111_320 * COS, y: (S1[0] - VENUE[0]) * 110_540 };
    const len = Math.hypot(p.x, p.y);
    return off(VENUE, (p.x * m - p.y * side) / len, (p.y * m + p.x * side) / len);
  };
  const total = lengthM([VENUE, S1]);
  const s = w3();
  s.roadConditions = [{
    id: "J", name: { ko: "", en: "" }, kind: "CONGESTED", speedKmh: 3, source: "SCENARIO",
    polyline: [unit(1800, 0), unit(2000, 0), unit(2200, 0)],
  }];
  // 기본 호출은 정체를 지나는 길만 준다. 경유지가 정체 바로 옆일 때만 옆길을 준다.
  const car: RouteApi["car"] = async (a, b, o = {}) => {
    if (Math.abs(b[0] - S1[0]) > 1e-9) return ok([]);
    const via = o.via?.[0];
    if (!via) return ok([raw([a, b]), raw([a, unit(total / 4, 600), unit(1500, 0), b])]);
    if (lengthM([via, unit(2000, 0)]) > 600) return ok([]);
    return ok([raw([a, unit(1500, 0), unit(1500, 200), unit(2500, 200), unit(2500, 0), b])]);
  };
  const r = await go(s, deps({ car }));
  assert.equal(r.route!.congested.length, 0);
  assert.ok(r.others.some((o) => o.congested.length > 0 && o.distanceM < r.route!.distanceM));
});

test("여러 기기가 같은 길을 동시에 물으면 Kakao를 한 번만 부른다", async () => {
  process.env.KAKAO_REST_API_KEY = "test";
  let calls = 0;
  globalThis.fetch = async () => {
    calls++;
    await new Promise((r) => setTimeout(r, 20));
    return Response.json({ routes: [{ result_code: 0, summary: { distance: 900, duration: 60 }, sections: [{ roads: [{ distance: 900, traffic_speed: 40, vertexes: [128.83, 36.7, 128.84, 36.7] }] }] }] });
  };
  const results = await Promise.all(Array.from({ length: 10 }, () => carRoutes(VENUE, S1)));
  assert.equal(calls, 1);
  assert.ok(results.every((r) => r.routes.length === 1));
  await carRoutes(VENUE, S1);
  assert.equal(calls, 2, "끝난 결과는 저장하지 않고 새 교통 정보를 받는다");
  await Promise.all([carRoutes(VENUE, S1), carRoutes(S1, VENUE)]);
  assert.equal(calls, 4, "다른 길은 따로 부른다");
});

test("위험 구역까지 거리가 달라지면 AI 선택 캐시를 다시 쓰지 않는다", async () => {
  const keys: string[] = [];
  const side = off(VENUE, -3500, 500);
  for (const gap of [1500, 2500]) {
    const s = w3([[off(side, -gap, 0), 200, 100]]);
    const car = toS1((a, b) => [[a, b], [a, side, b]]);
    await go(s, deps({ car }, { choose: async (i) => { keys.push(i.cacheKey); return null; } }));
  }
  assert.equal(keys.length, 2);
  assert.notEqual(keys[0], keys[1]);
});

test("지역을 벗어나 집결지에 도착한 사람에게 도착으로 안내한다", async () => {
  process.env.KAKAO_REST_API_KEY = "test";
  globalThis.fetch = async () =>
    Response.json({ documents: [{ region_type: "B", region_2depth_name: "안동시", region_3depth_name: "예안면", region_4depth_name: "정산리" }] });
  const s = stateAt(2);
  const place = s.alerts[0]!.instructions.find((i) => i.destination)!.destination!;
  const r = await findRoute({ lat: place.lat, lng: place.lng, mode: "CAR" }, s, deps({}));
  assert.deepEqual([r.status, r.destination?.id, r.isAlternative], ["OK", place.id, false]);
  assert.ok(r.reason.ko.includes("도착"));
  const away = await findRoute({ lat: place.lat + 0.01, lng: place.lng, mode: "CAR" }, s, deps({}));
  assert.equal(away.official, null, "대상이 아닌 사람에게 집결지를 지정하지 않는다");
});

test("정체 구간의 좌표 수가 달라도 구간 가운데에서 옆길을 찾는다", () => {
  const to = off(VENUE, 4000, 0);
  const jam = (polyline: LatLngTuple[]) => [{ id: "J", name: { ko: "", en: "" }, kind: "CONGESTED" as const, speedKmh: 3, source: "SCENARIO" as const, polyline }];
  const [a, b] = [off(VENUE, 1800, 0), off(VENUE, 2200, 0)];
  const first = (line: LatLngTuple[]) => detourPoints(VENUE, to, "CAR", [], jam(line))[0]!;
  for (const line of [[a, b], [a, off(VENUE, 1850, 0), b], [a, off(VENUE, 2000, 0), b]]) {
    assert.ok(Math.abs(lengthM([first(line), off(VENUE, 2000, 0)]) - 150) < 5, `${line.length}점`);
  }
});

test("이유: 모든 길이 위험 구역에서 같은 거리면 '가장 멀다'는 AI 문구를 쓰지 않는다", () => {
  const shelter = { id: "S1", name: "길안중학교", nameEn: "Giran Middle School", lat: 36, lng: 128 } as Shelter;
  const f = (distanceM: number, durationMin: number, congestedM: number, hazardClearanceM: number) =>
    ({ shelter, distanceM, durationMin, congestedM, hazardClearanceM, occupancyPct: null });
  const ai = { ko: "위험 구역에서 가장 먼 길이에요.", en: "It is the farthest from the hazard zone." };
  const same = [f(7887, 14, 0, 3171), f(7184, 19, 199, 3171)];
  const shown = checkedReason(ai, same[0]!, same, [shelter]);
  assert.match(shown.ko, /막히는 길을 피했어요/);
  assert.match(shown.en, /avoids a shorter but jammed road/);
  const apart = [f(27902, 34, 0, 1250), f(57218, 71, 0, 460)];
  assert.deepEqual(checkedReason(ai, apart[0]!, apart, [shelter]), ai);
});
