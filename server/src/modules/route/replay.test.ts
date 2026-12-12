import assert from "node:assert/strict";
import { test } from "node:test";
import type { Scenario } from "../../contracts";
import wildfire from "../../../data/scenarios/wildfire.json";
import { stateAt } from "../judge/testing/wildfire";
import { findRoute } from ".";
import { replayApi, requestKey } from "./replay";

const scenario = wildfire as unknown as Scenario;
const deps = {
  api: replayApi(undefined, async () => {}),
  choose: async () => { throw new Error("AI 없음"); },
  saved: () => [],
};
const find = (stage: number) => findRoute({ mode: "CAR", usePreset: "manhyujeong" }, stateAt(stage, scenario), deps);

// 저장 경로를 비워 녹음만으로 확인한다. 시나리오를 바꾸고 다시 녹음하지 않으면 여기서 깨진다.
test("녹음만으로 2단계는 길안중학교, 3단계는 안동체육관, 4단계는 길 없음", async () => {
  const g2 = await find(1);
  assert.equal(g2.status, "OK");
  assert.equal(g2.destination!.id, "S1");
  assert.equal(g2.route!.source, "KAKAO");
  const g3 = await find(2);
  assert.equal(g3.destination!.id, "S2");
  assert.equal((await find(3)).status, "NO_SAFE_ROUTE");
});

test("녹음에 없는 요청은 호출 실패로 답한다", async () => {
  const api = replayApi({}, async () => {});
  assert.deepEqual(await api.car([36.4, 128.9], [36.5, 128.8]), { routes: [], tooFar: false, failed: true });
  assert.notEqual(requestKey("car", [36.4, 128.9], [36.5, 128.8]), requestKey("walk", [36.4, 128.9], [36.5, 128.8]));
});
