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
import { inHazard } from "./safety";
import type { FetchResult } from "./types";

const sc = JSON.parse(fs.readFileSync(path.resolve("data/scenarios/wildfire.json"), "utf-8")) as Scenario;
const here = sc.presets[0]!;
const down = async (): Promise<FetchResult> => ({ routes: [], tooFar: false, failed: true });
const routeAt = (stage: number) =>
  findRoute({ usePreset: here.id, mode: "CAR" }, stateAt(stage, sc), {
    api: { car: down, walk: down }, choose: async () => null, saved: () => sc.fallbackRoutes,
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

test("만휴정과 집결지는 어느 단계에서도 위험 구역 안이 아니다", () => {
  for (const s of sc.stages) {
    for (const p of [here, ...sc.shelters]) assert.equal(inHazard([p.lat, p.lng], s.hazards), false, `${s.id} ${p.name}`);
  }
});
