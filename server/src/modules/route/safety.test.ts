// 실행: node --import tsx --test src/modules/route/safety.test.ts
import assert from "node:assert/strict";
import { test } from "node:test";
import type { HazardZone, LatLngTuple, RoadCondition } from "../../contracts";
import { congestion, sameRoute } from "./cost";
import { overlapRuns } from "./geo";
import { checkHazards, isSafe, usesClosedRoad } from "./safety";

// 중심에서 동쪽 x m, 북쪽 y m 지점
const C: LatLngTuple = [36.7, 128.83];
const at = (x: number, y: number): LatLngTuple => [C[0] + y / 110_540, C[1] + x / (111_320 * Math.cos((C[0] * Math.PI) / 180))];
const zone = (radiusM: number, bufferM: number): HazardZone => ({
  id: "h", kind: "FIRE", name: { ko: "", en: "" }, center: C, radiusM, bufferM, source: "SCENARIO",
});
const road = (kind: "CLOSED" | "CONGESTED", polyline: LatLngTuple[], speedKmh: number | null = null): RoadCondition => ({
  id: "r", name: { ko: "", en: "" }, kind, polyline, speedKmh, source: "SCENARIO",
});

test("꼭짓점이 모두 밖이어도 선분이 위험 구역을 가로지르면 제외", () => {
  assert.equal(checkHazards([at(-5000, 0), at(5000, 0)], [zone(300, 200)]).ok, false);
});

test("안전거리 안이면 제외, 바깥이면 통과하고 경계까지 거리를 계산", () => {
  assert.equal(checkHazards([at(-2000, 450), at(2000, 450)], [zone(300, 200)]).ok, false);
  const r = checkHazards([at(-2000, 800), at(2000, 800)], [zone(300, 200)]);
  assert.equal(r.ok, true);
  assert.ok(Math.abs(r.clearanceM! - 500) <= 1);
});

test("위험 구역 안에서 출발", () => {
  const z = [zone(500, 200)];
  const out = checkHazards([at(400, 0), at(3000, 0)], z);
  assert.deepEqual([out.ok, out.startsInHazard, out.clearanceM], [true, true, 0]);
  assert.equal(checkHazards([at(400, 0), at(3000, 0), at(3000, 300), at(-3000, 300)], z).ok, false, "나갔다가 다시 들어감");
  assert.equal(checkHazards([at(400, 0), at(-3000, 0)], z).ok, false, "중심을 지나 벗어남");
  assert.equal(checkHazards([at(400, 0), at(420, 0)], z).ok, false, "벗어나지 못함");
  assert.equal(checkHazards([at(600, 0), at(-3000, 0)], z).ok, false, "안전거리에서 출발해 위험 구역 통과");
});

test("위험 구역이 없으면 거리 값은 null", () => {
  assert.deepEqual(checkHazards([at(0, 0), at(10, 0)], []), { ok: true, startsInHazard: false, clearanceM: null });
});

test("통제 도로: 나란히 가면 제외, 수직 교차는 허용", () => {
  const closed = [road("CLOSED", [at(0, 0), at(1000, 0)])];
  assert.equal(usesClosedRoad([at(-500, 10), at(1500, 10)], closed, []), true);
  assert.equal(usesClosedRoad([at(1500, 10), at(-500, 10)], closed, []), true, "반대 방향");
  assert.equal(usesClosedRoad([at(500, -500), at(500, 500)], closed, []), false);
  assert.equal(usesClosedRoad([at(-500, 100), at(1500, 100)], closed, []), false, "100m 떨어진 길");
  const control = { id: "c", name: "", polyline: closed[0]!.polyline };
  assert.equal(usesClosedRoad([at(-500, 0), at(1500, 0)], [], [{ ...control, type: "전면" }]), true);
  assert.equal(usesClosedRoad([at(-500, 0), at(1500, 0)], [], [{ ...control, type: "부분" }]), false);
});

test("도보는 5km를 넘으면 제외", () => {
  const r = { polyline: [at(0, 0), at(100, 0)], distanceM: 5001 };
  assert.equal(isSafe(r, at(0, 0), at(100, 0), "WALK", [], [], []).ok, false);
  assert.equal(isSafe(r, at(0, 0), at(100, 0), "CAR", [], [], []).ok, true);
});

test("가상 정체 지연: 1km를 60km/h 대신 10km/h로 지나면 약 5분 증가", () => {
  const line = [at(0, 0), at(6000, 0)];
  const r = { polyline: line, distanceM: 6000, durationSec: 360, roads: [{ polyline: line, distanceM: 6000, speedKmh: 60 }], source: "KAKAO" as const };
  const c = congestion(r, [road("CONGESTED", [at(2000, 0), at(3000, 0)], 10)]);
  assert.ok(Math.abs(c.delaySec - 300) < 25, String(c.delaySec));
  assert.equal(c.parts[0]!.source, "SCENARIO");
  assert.equal(congestion(r, [road("CONGESTED", [at(2000, 0), at(3000, 0)], 90)]).delaySec, 0, "더 빠른 값이면 지연 없음");
});

test("실제 교통이 느린 구간은 이어서 하나로 표시", () => {
  const seg = (a: number, b: number, speedKmh: number) => ({ polyline: [at(a, 0), at(b, 0)], distanceM: b - a, speedKmh });
  const r = { polyline: [at(0, 0), at(1000, 0)], distanceM: 1000, durationSec: 100, source: "KAKAO" as const, roads: [seg(0, 80, 12), seg(80, 160, 9), seg(160, 900, 50), seg(900, 950, 5)] };
  const { parts } = congestion(r, []);
  assert.deepEqual(parts.map((p) => p.speedKmh), [9]);
});

test("겹침 길이와 같은 길 판정", () => {
  const [run] = overlapRuns([at(0, 0), at(3000, 0)], [at(1000, 5), at(2000, 5)]);
  assert.ok(Math.abs(run!.endM - run!.startM - 1050) <= 30);
  assert.equal(sameRoute([at(0, 0), at(2000, 0)], [at(0, 5), at(1000, 5), at(2000, 5)]), true);
  assert.equal(sameRoute([at(0, 0), at(1000, 600), at(2000, 0)], [at(0, 0), at(1000, -600), at(2000, 0)]), false);
});
