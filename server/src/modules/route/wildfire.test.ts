// 시연 시나리오 data/scenarios/wildfire.json 검증 (실험 E1b). 정답: PROJECT_PLAN §7-4, §7-6
// 길찾기 API 없이 저장 경로로 확인하므로 네트워크가 필요 없다.
// 실행: node --import tsx --test src/modules/route/wildfire.test.ts
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { test } from "node:test";
import type { Region, RiskLevel, Scenario } from "../../contracts";
import { judgeRegion } from "../judge";
import { shouldPush } from "../judge/rules";
import { stateAt } from "../judge/testing/wildfire";
import { findRoute } from "./index";
import { distM, lengthM } from "./geo";
import { inHazard, usesClosedRoad } from "./safety";
import type { FetchResult } from "./types";

const sc = JSON.parse(fs.readFileSync(path.resolve("data/scenarios/wildfire.json"), "utf-8")) as Scenario;
const here = sc.presets[0]!;
const down = async (): Promise<FetchResult> => ({ routes: [], tooFar: false, failed: true });
const routeAt = (stage: number) =>
  findRoute({ usePreset: here.id, mode: "CAR" }, stateAt(stage, sc), {
    api: { car: down, walk: down }, choose: async () => null, saved: () => sc.fallbackRoutes,
  });

test("단계별 문자 속성이 PROJECT_PLAN §7-3과 같다", () => {
  const rows = sc.stages.map(({ push, alert: a }) => {
    const [i] = a.instructions;
    return [push, a.officialLevel, a.isCorrection, a.supersedes.join(), i!.action, i!.mode, i!.destination?.id ?? null, i!.destinationVague, i!.targets.map((t) => t.ri).join()];
  });
  assert.deepEqual(rows, [
    [true, "긴급재난", false, "", "EVACUATE", "권고", null, true, "백자리"],
    [true, "긴급재난", false, "", "EVACUATE", "명령", "S1", false, "묵계리"],
    [true, "긴급재난", true, "G2-1", "EVACUATE", "명령", "S2", false, "묵계리"],
    [true, "긴급재난", false, "", "AVOID_ROAD", "명령", null, false, "묵계리"],
    [true, "안전안내", false, "G1-1,G3-1,G4-1", "LIFT", "안내", null, false, "백자리,묵계리"],
  ]);
  for (const { alert } of sc.stages) {
    assert.ok(alert.isVirtual);
    assert.equal(alert.instructions.length, 1);
    for (const t of alert.instructions[0]!.targets) {
      assert.deepEqual([t.sigungu, t.eupmyeon], ["안동시", "길안면"]);
      assert.ok(alert.summaryFallback.ko.includes(t.ri!) || alert.id === "G5", `${alert.id} 한국어 요약의 대상`);
      assert.ok(alert.summaryFallback.en.includes(`(${t.ri})`) || alert.id === "G5", `${alert.id} 영어 요약의 대상`);
    }
  }
});

test("저장 경로는 만휴정에서 시작해 피난처 근처에서 끝난다", () => {
  assert.deepEqual(sc.shelters.map((s) => s.id), ["S1", "S2"]);
  assert.deepEqual(sc.fallbackRoutes.map((r) => `${r.presetId} ${r.placeId} ${r.mode}`), ["manhyujeong S1 CAR", "manhyujeong S1 CAR", "manhyujeong S2 CAR"]);
  for (const r of sc.fallbackRoutes) {
    const shelter = sc.shelters.find((s) => s.id === r.placeId)!;
    assert.ok(distM(r.polyline[0]!, [here.lat, here.lng]) < 200, `${r.id} 출발`);
    assert.ok(distM(r.polyline.at(-1)!, [shelter.lat, shelter.lng]) < 200, `${r.id} 도착`);
    assert.ok(Math.abs(lengthM(r.polyline) / r.distanceM - 1) < 0.05, `${r.id} 거리`);
    const kmh = r.distanceM / 1000 / (r.durationMin / 60);
    assert.ok(kmh > 20 && kmh < 70, `${r.id} 평균 속도 ${kmh}`);
  }
});

test("4단계: 도로 통제만으로 북쪽이, 산불만으로 남쪽이 막힌다", () => {
  const { alert, roadConditions, hazards } = sc.stages[3]!;
  const control = alert.instructions[0]!.roadControl!;
  assert.deepEqual([control.type, roadConditions.length, roadConditions[0]!.kind], ["전면", 1, "CLOSED"]);
  assert.deepEqual(control.polyline, roadConditions[0]!.polyline);
  for (const r of sc.fallbackRoutes) assert.ok(usesClosedRoad(r.polyline, roadConditions, []), `${r.id} 통제 구간`);
  assert.ok(inHazard([36.4, 128.91], hazards), "만휴정 남쪽 길");
});

test("문자와 지시가 서로 맞는다", () => {
  assert.deepEqual(sc.stages.map((s) => s.id), ["G1", "G2", "G3", "G4", "G5"]);
  const known = new Set<string>();
  for (const { id, alert } of sc.stages) {
    assert.equal(alert.id, id);
    assert.match(alert.text, /^\[시연\] .*\[안동시\]$/);
    assert.ok([...alert.text.replace("[시연] ", "")].length <= 100, `${id} 푸시 본문이 잘리지 않는 길이`);
    assert.ok([...alert.summaryFallback.ko].length <= 120 && [...alert.summaryFallback.en].length <= 300);
    for (const old of alert.supersedes) assert.ok(known.has(old), `${id}가 없는 지시 ${old}를 대체함`);
    for (const i of alert.instructions) {
      known.add(i.id);
      assert.ok(alert.text.includes(i.evidence), `${i.id} evidence`);
      for (const t of i.targets) assert.ok(alert.text.includes(t.ri!), `${i.id} 대상 ${t.ri}`);
      if (!i.destination) continue;
      const { name, lat, lng } = i.destination;
      assert.ok(alert.text.includes(name) && alert.summaryFallback.ko.includes(name) && alert.summaryFallback.en.includes(name));
      const shelter = sc.shelters.find((s) => s.id === i.destination!.id)!;
      assert.deepEqual([shelter.name, shelter.lat, shelter.lng], [name, lat, lng]);
    }
  }
});

const BADGES = [
  "G1 NOT_MINE",
  "G2 NOW, G1 NOT_MINE",
  "G3 NOW, G1 NOT_MINE, G2 PAST",
  "G4 NOW, G3 NOW, G1 NOT_MINE, G2 PAST",
  "G5 INFO, G4 PAST, G3 PAST, G2 PAST, G1 PAST",
];
const RISK: RiskLevel[] = ["MEDIUM", "HIGH", "HIGH", "HIGH", "LOW"];
const HIGH_ONLY = [false, true, true, true, true];

test("만휴정의 배지, 위험도, 푸시 대상", () => {
  const region: Region = here.region;
  sc.stages.forEach((s, n) => {
    const state = stateAt(n, sc);
    const { cards } = judgeRegion({ ...region, source: "PRESET" }, here.id, state);
    assert.equal(cards.map((c) => `${c.alertId} ${c.badge}`).join(", "), BADGES[n]);
    assert.equal(cards.find((c) => c.alertId === s.id)!.riskLevel, RISK[n]);
    assert.equal(shouldPush(state.alerts[0]!, region, "HIGH"), HIGH_ONLY[n]);
    assert.ok(shouldPush(state.alerts[0]!, region, "LOW"));
    for (const c of cards) assert.doesNotMatch(c.reason.en, /[가-힣]/, "영어 화면에 한글 지명이 남지 않는다");
  });
});

test("2단계: 짧지만 막히는 길 대신 돌아가는 길을 추천한다", async () => {
  const r = await routeAt(1);
  assert.equal(r.destination?.id, "S1");
  assert.equal(r.isAlternative, false);
  assert.equal(r.route!.congested.length, 0);
  const jammed = r.others.find((o) => o.congested.length > 0)!;
  assert.ok(jammed.distanceM < r.route!.distanceM && jammed.durationMin > r.route!.durationMin);
});

test("2단계: 옆길 찾기만 실패해도 저장 경로로 안 막히는 길을 추천한다", async () => {
  const short = sc.fallbackRoutes[0]!;
  const raw = { polyline: short.polyline, distanceM: 7184, durationSec: 900, roads: [], source: "KAKAO" as const };
  const car = async (_a: unknown, _b: unknown, o: { via?: unknown[] } = {}): Promise<FetchResult> =>
    o.via ? { routes: [], tooFar: false, failed: true } : { routes: [raw], tooFar: false, failed: false };
  const r = await findRoute({ usePreset: here.id, mode: "CAR" }, stateAt(1, sc), {
    api: { car, walk: down }, choose: async () => null, saved: () => sc.fallbackRoutes,
  });
  assert.deepEqual([r.route!.congested.length, r.route!.source], [0, "FALLBACK"]);
  assert.ok(r.others.some((o) => o.congested.length > 0));
});

test("2단계: AI가 더 느리고 막히는 길을 고르면 쓰지 않는다", async () => {
  const pick = (index: number) =>
    findRoute({ usePreset: here.id, mode: "CAR" }, stateAt(1, sc), {
      api: { car: down, walk: down }, saved: () => sc.fallbackRoutes,
      choose: async (i) => ({ action: "SELECT", candidateId: i.candidates[index]!.id, reason: { ko: "막히지 않는 길이에요.", en: "This road is clear." } }),
    });
  assert.equal((await pick(0)).decidedBy, "AI");
  const bad = await pick(1);
  assert.deepEqual([bad.decidedBy, bad.route!.congested.length], ["RULE", 0]);
});

test("3단계: 안동체육관으로 바뀐다", async () => {
  const r = await routeAt(2);
  assert.equal(r.destination?.id, "S2");
  assert.equal(r.isAlternative, false);
});

test("4단계: 충효로가 통제되면 길을 만들어 내지 않는다", async () => {
  const r = await routeAt(3);
  assert.equal(r.status, "NO_SAFE_ROUTE");
  assert.equal(r.route, null);
  assert.deepEqual(r.notices.map((n) => n.code), ["OFFICIAL_UNREACHABLE", "NO_SAFE_ROUTE"]);
});

test("해제 전까지 산불 구역이 사라지거나 줄지 않는다", () => {
  for (let n = 1; n < 4; n++) {
    for (const before of sc.stages[n - 1]!.hazards) {
      assert.ok(sc.stages[n]!.hazards.some((h) => distM(h.center, before.center) + before.radiusM <= h.radiusM + 1), `${sc.stages[n]!.id}에 ${before.id}가 없음`);
    }
  }
  assert.equal(sc.stages[4]!.hazards.length, 0);
});

test("만휴정과 집결지는 어느 단계에서도 위험 구역 안이 아니다", () => {
  for (const s of sc.stages) {
    for (const p of [here, ...sc.shelters]) assert.equal(inHazard([p.lat, p.lng], s.hazards), false, `${s.id} ${p.name}`);
  }
});
