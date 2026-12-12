// 실험 E1b: PROJECT_PLAN §7-6 표 검증
// 실행: node --import tsx --test src/modules/judge/rules.test.ts
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { test } from "node:test";
import type { Region, RiskLevel, Scenario } from "../../contracts";
import { cardOf, shouldPush, sortCards, verdictOf } from "./rules";
import { stateAt, wildfire } from "./testing/wildfire";

const BADGES: Record<string, string[]> = {
  venue: [
    "W1 NOT_MINE",
    "W2 NOW, W1 NOT_MINE",
    "W3 NOW, W1 NOT_MINE, W2 PAST",
    "W4 NOW, W3 NOT_MINE, W1 NOT_MINE, W2 PAST",
    "W5 INFO, W1 NOT_MINE, W4 PAST, W3 PAST, W2 PAST",
  ],
  seowon: [
    "W1 NOT_MINE",
    "W2 NOW, W1 NOT_MINE",
    "W3 NOW, W1 NOT_MINE, W2 PAST",
    "W3 NOW, W4 NOT_MINE, W1 NOT_MINE, W2 PAST",
    "W5 INFO, W1 NOT_MINE, W4 PAST, W3 PAST, W2 PAST",
  ],
};
const RISK: Record<string, RiskLevel[]> = {
  venue: ["MEDIUM", "HIGH", "HIGH", "HIGH", "LOW"],
  seowon: ["MEDIUM", "HIGH", "HIGH", "MEDIUM", "LOW"],
};
const PUSH_HIGH_ONLY: Record<string, boolean[]> = {
  venue: [false, true, true, true, true],
  seowon: [false, true, true, false, true],
};

const judgeAt = (sc: Scenario, stage: number, region: Region) => {
  const { alerts } = stateAt(stage, sc);
  return { alerts, cards: sortCards(alerts.map((a) => cardOf(a, region, alerts)), alerts) };
};

// BE-A가 실제 시나리오를 채우면 같은 표로 함께 검증한다.
const sources: [string, Scenario][] = [["테스트 시나리오", wildfire]];
const real = path.resolve("data/scenarios/wildfire.json");
if (fs.existsSync(real)) sources.push(["wildfire.json", JSON.parse(fs.readFileSync(real, "utf-8")) as Scenario]);

for (const [label, sc] of sources) {
  for (const preset of sc.presets) {
    for (let s = 0; s < 5; s++) {
      test(`${label}: W${s + 1} ${preset.id}`, () => {
        const { alerts, cards } = judgeAt(sc, s, preset.region);
        assert.equal(cards.map((c) => `${c.alertId} ${c.badge}`).join(", "), BADGES[preset.id]![s]);
        assert.equal(cards.find((c) => c.alertId === `W${s + 1}`)!.riskLevel, RISK[preset.id]![s]);
        assert.equal(shouldPush(alerts[0]!, preset.region, "HIGH"), PUSH_HIGH_ONLY[preset.id]![s]);
        assert.equal(shouldPush(alerts[0]!, preset.region, "LOW"), true);
      });
    }
  }
}

const dongbu: Region = { sigungu: "안동시", eupmyeon: "도산면", ri: "동부리" };
const unknown: Region = { sigungu: null, eupmyeon: null, ri: null };

test("판정 경계", () => {
  const t = { sigungu: "안동시", eupmyeon: "도산면", ri: "동부리", riNumbered: false };
  assert.equal(verdictOf([t], dongbu), "TARGET");
  assert.equal(verdictOf([{ ...t, riNumbered: true }], dongbu), "MAYBE");
  assert.equal(verdictOf([t], { ...dongbu, ri: null }), "UNKNOWN");
  assert.equal(verdictOf([t], { ...dongbu, eupmyeon: null, ri: null }), "UNKNOWN");
  assert.equal(verdictOf([t], unknown), "UNKNOWN");
  assert.equal(verdictOf([t], { ...dongbu, sigungu: "대구광역시" }), "NOT_TARGET");
  assert.equal(verdictOf([{ ...t, sigungu: "포항시", eupmyeon: null, ri: null }], { sigungu: "포항시 남구", eupmyeon: "오천읍", ri: null }), "TARGET");
  assert.equal(verdictOf([{ ...t, ri: "토계리" }, { ...t, riNumbered: true }], dongbu), "MAYBE");
});

test("위치를 모르면 확인 필요로 보고 알림을 보낸다", () => {
  const { alerts, cards } = judgeAt(wildfire, 3, unknown);
  assert.equal(cards[0]!.badge, "CHECK");
  assert.equal(shouldPush(alerts[0]!, unknown, "HIGH"), true);
});

test("발송 지역 밖 기기에는 보내지 않는다", () => {
  const { alerts } = judgeAt(wildfire, 3, dongbu);
  assert.equal(shouldPush(alerts[0]!, { sigungu: "대구광역시 중구", eupmyeon: null, ri: null }, "LOW"), false);
});

test("해제 뒤 이전 안내 이유는 내게 해당하는 문자를 가리킨다", () => {
  const togye: Region = { ...dongbu, ri: "토계리" };
  const reason = (r: Region) => judgeAt(wildfire, 4, r).cards.find((c) => c.alertId === "W3")!.reason;
  // W4 = 10:30, W5 = 10:40 (한국시간)
  assert.equal(reason(dongbu).ko, "안동시 10:30 문자로 바뀐 이전 안내");
  assert.equal(reason(togye).ko, "안동시 10:40 문자로 바뀐 이전 안내");
  assert.equal(reason(togye).en, "Replaced by the 10:40 alert");
});
