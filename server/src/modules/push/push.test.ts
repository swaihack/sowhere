// 실행: node --import tsx --test src/modules/push/push.test.ts
import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import type { DeviceRegisterRequest } from "../../contracts";
import { stateAt } from "../judge/testing/wildfire";
import { countDevices, planPush, registerDevice, sendAlertPush, type Device } from "./index";

const devices = () =>
  (globalThis as unknown as { __sowhere_push: { devices: Map<string, Device> } }).__sowhere_push.devices;
const req = (o: Partial<DeviceRegisterRequest> = {}): DeviceRegisterRequest => ({
  token: "a", platform: "android", lang: "ko", riskThreshold: "LOW", usePreset: "venue", ...o,
});

beforeEach(() => {
  delete (globalThis as { __sowhere_push?: unknown }).__sowhere_push;
  delete process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
  delete process.env.KAKAO_REST_API_KEY;
});

test("같은 토큰은 덮어쓰고 좌표는 저장하지 않는다", async () => {
  await registerDevice(req({ usePreset: undefined, lat: 36.7001, lng: 128.8301 }));
  assert.equal(await registerDevice(req({ usePreset: undefined, lat: 36.7001, lng: 128.8301, lang: "en" })), 1);
  const d = devices().get("a")!;
  assert.equal(d.lang, "en");
  assert.equal(d.region.ri, "동부리"); // Kakao 실패 → 가까운 기준 위치
  assert.ok(!JSON.stringify(d).includes("36.7"));
});

test("잘못된 등록 요청은 거부한다", async () => {
  for (const bad of [{ token: " " }, { platform: "web" }, { lang: "jp" }, { riskThreshold: "ALL" }, { usePreset: "없음" }]) {
    await assert.rejects(registerDevice(req(bad as Partial<DeviceRegisterRequest>)));
  }
  assert.equal(countDevices(), 0);
});

test("W4: 높음만 받는 기기는 행사장에만 발송, 언어별 문구", async () => {
  await registerDevice(req({ token: "venue-ko", riskThreshold: "HIGH" }));
  await registerDevice(req({ token: "venue-en", riskThreshold: "HIGH", lang: "en" }));
  await registerDevice(req({ token: "seowon", riskThreshold: "HIGH", usePreset: "seowon" }));
  await registerDevice(req({ token: "no-location", riskThreshold: "HIGH", usePreset: undefined }));
  const state = stateAt(3);
  const { messages, skipped } = planPush(devices(), state.alerts[0]!, state);
  assert.equal(skipped, 1);
  assert.deepEqual(messages.map((m) => (m as { token: string }).token), ["venue-ko", "venue-en", "no-location"]);
  assert.equal(messages[0]!.notification!.title, "[시연][긴급재난] 안동시");
  assert.ok(messages[0]!.notification!.body!.startsWith("(대피장소 변경)"));
  assert.equal([...messages[0]!.notification!.body!].length, 101);
  assert.equal(messages[1]!.notification!.title, "[DEMO][Emergency] 안동시");
  assert.equal(messages[1]!.notification!.body, "W4 summary");
  assert.deepEqual(messages[0]!.data, { type: "ALERT", scenarioId: "wildfire", alertId: "W4", version: "4", badge: "NOW", riskLevel: "HIGH" });
});

test("Firebase 키가 없어도 예외 없이 실패 수를 돌려준다", async () => {
  await registerDevice(req());
  const state = stateAt(1);
  assert.deepEqual(await sendAlertPush(state.alerts[0]!, state), { sent: 0, failed: 1, skipped: 0 });
});

test("등록 기기가 없으면 발송하지 않는다", async () => {
  const state = stateAt(1);
  assert.deepEqual(await sendAlertPush(state.alerts[0]!, state), { sent: 0, failed: 0, skipped: 0 });
});

test("등록 중에 발령된 문자도 놓치지 않는다 (위치 확인 전에는 확인 필요로 본다)", async () => {
  const realFetch = globalThis.fetch;
  process.env.KAKAO_REST_API_KEY = "test";
  let answer = () => {};
  globalThis.fetch = () =>
    new Promise((resolve) => {
      answer = () => resolve(Response.json({ documents: [{ region_type: "B", region_2depth_name: "안동시", region_3depth_name: "도산면", region_4depth_name: "토계리" }] }));
    });
  try {
    const pending = registerDevice(req({ usePreset: undefined, lat: 36.7, lng: 128.83 }));
    const state = stateAt(1);
    assert.equal(planPush(devices(), state.alerts[0]!, state).messages.length, 1);
    answer();
    assert.equal(await pending, 1);
    assert.equal(devices().get("a")!.region.ri, "토계리");
  } finally {
    globalThis.fetch = realFetch;
  }
});

test("잘못된 요청이 겹쳐도 먼저 온 정상 등록은 남는다", async () => {
  const good = registerDevice(req({ usePreset: undefined, lat: 36.7, lng: 128.83 }));
  await assert.rejects(registerDevice(req({ usePreset: "없음" })));
  assert.equal(await good, 1);
});
