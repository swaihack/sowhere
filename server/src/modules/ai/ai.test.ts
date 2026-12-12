import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test, type TestContext } from "node:test";
import type { Alert, Scenario } from "../../contracts";
import { createAlertAnalyzer } from "./alerts";
import { ConfigurationError, createCompleter, LimitError, TimeoutError } from "./cerebras";
import { createRouteChooser } from "./route-choice";
import { JsonCache } from "./state";
import type { RouteChoiceInput } from "./types";

class TestCache extends JsonCache {
  saved = Promise.resolve();
  override set(key: string, value: unknown): Promise<void> { return (this.saved = super.set(key, value)); }
}

async function memoryAndDisk(t: TestContext) {
  const dir = await mkdtemp(join(tmpdir(), "sowhere-ai-test-"));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const file = join(dir, "cache.json");
  return { file, cache: new TestCache(file) };
}

const shelter = {
  id: "S1", name: "안동체육관", nameEn: "Andong Gymnasium", lat: 36.5, lng: 128.7, note: null,
  address: "안동시", capacity: null, capacitySource: null, registered: false,
};
const target = (ri: string) => ({ sigungu: "안동시", eupmyeon: "도산면", ri, riNumbered: false });
const evidence = "동부리·토계리 주민은 안동체육관으로 대피하세요";
const alert: Alert = {
  id: "W3", sender: "안동시", recipientSigungu: ["안동시"], officialLevel: "긴급재난", disasterType: "산불",
  text: `[시연] 산불. ${evidence}.`, isVirtual: true, isCorrection: false, supersedes: [],
  summaryFallback: { ko: "시연 안내예요.", en: "This is a drill." },
  instructions: [{
    id: "W3-1", targets: [target("동부리"), target("토계리")], targetGroups: ["주민"], action: "EVACUATE", mode: "명령",
    destination: shelter, destinationVague: false, roadControl: null, evidence,
  }],
};
const scenarios: Scenario[] = [{
  id: "wildfire", title: "산불", disasterType: "산불", presets: [], shelters: [shelter], fallbackRoutes: [],
  stages: [{ id: alert.id, label: alert.id, push: true, alert, hazards: [], roadConditions: [], occupancies: [] }],
}];
const summary = { ko: "산불이 났어요. 대상 주민은 안동체육관으로 대피하세요.", en: "Evacuate to Andong Gymnasium (안동체육관)." };
const extracted = {
  targets: [target("토계리"), target("동부리")], targetGroups: ["주민"], action: "EVACUATE", mode: "명령",
  destinationName: shelter.name, destinationVague: false, evidence,
};
const result = { summary, isCorrection: false, instructions: [extracted] };
const quiet = () => {};

const input: RouteChoiceInput = {
  cacheKey: "wildfire:3:36.696,128.843:CAR:fixture", mode: "CAR",
  candidates: [
    { id: "C1", placeName: { ko: "안동체육관", en: "Andong Gymnasium" }, distanceM: 1200, durationMin: 12, congestedM: 300, hazardClearanceM: 600, occupancyPct: null },
    { id: "C2", placeName: { ko: "안동체육관", en: "Andong Gymnasium" }, distanceM: 1400, durationMin: 10, congestedM: 0, hazardClearanceM: 800, occupancyPct: null },
  ],
  joints: [{ id: "J1", firstId: "C1", secondId: "C2", estimatedMin: 9 }],
};
const reason = { ko: "정체가 적어요.", en: "There is less traffic." };
const selected = { action: "SELECT", candidateId: "C2", reason };

test("prewarm batches languages and extraction; caches and invalidates changed text", async (t) => {
  const { file, cache } = await memoryAndDisk(t);
  let calls = 0;
  const ai = createAlertAnalyzer(cache, async (messages, opts) => {
    calls++;
    assert.deepEqual(opts, { maxTokens: 1500, timeoutMs: 20_000, wait: true });
    assert.match(String(messages[1]?.content), /Andong Gymnasium/);
    return `<think>omitted</think>\n\`\`\`json\n${JSON.stringify(result)}\n\`\`\``;
  }, quiet);
  assert.equal(ai.getAlertAi(alert).source, "FALLBACK");
  await ai.prewarmAlerts(scenarios);
  assert.deepEqual(ai.getAlertAi(alert), {
    source: "AI", summary, extraction: { source: "AI", instructions: [extracted], isCorrection: false, matchesReviewed: true },
  });
  await ai.prewarmAlerts(scenarios);
  assert.equal(calls, 1);
  const restored = createAlertAnalyzer(new JsonCache(file), async () => { throw new Error("unexpected call"); }, quiet);
  assert.deepEqual(restored.getAlertAi(alert), ai.getAlertAi(alert));
  assert.equal(restored.getAlertAi({ ...alert, text: `${alert.text} 정정` }).source, "FALLBACK");
});

test("prewarm merges separately validated parts and tracks reviewed mismatches", async (t) => {
  const { cache } = await memoryAndDisk(t);
  const answers = [
    { ...result, instructions: [{ ...extracted, evidence: "없는 근거" }] },
    { ...result, summary: { ...summary, en: "Missing the Korean shelter name." }, isCorrection: true },
  ];
  let calls = 0;
  const ai = createAlertAnalyzer(cache, async () => JSON.stringify(answers[calls++]), quiet);
  await ai.prewarmAlerts(scenarios);
  assert.equal(calls, 2);
  assert.deepEqual(ai.getAlertAi(alert).summary, summary);
  assert.equal(ai.getAlertAi(alert).extraction?.matchesReviewed, false);
});

test("invalid evidence or destination never replaces review data; missing credentials and damaged cache fall back", async (t) => {
  const { file, cache } = await memoryAndDisk(t);
  await writeFile(file, "{broken");
  let calls = 0;
  const ai = createAlertAnalyzer(cache, async () => {
    calls++;
    return JSON.stringify({ ...result, instructions: [{ ...extracted, destinationName: "다른 체육관" }] });
  }, quiet);
  await ai.prewarmAlerts(scenarios);
  assert.equal(calls, 2);
  assert.deepEqual(ai.getAlertAi(alert), { source: "AI", summary, extraction: null });
  const unavailable = createAlertAnalyzer(new JsonCache(`${file}.missing`), async () => { throw new ConfigurationError(); }, quiet);
  await unavailable.prewarmAlerts(scenarios);
  assert.deepEqual(unavailable.getAlertAi(alert), { source: "FALLBACK", summary: alert.summaryFallback, extraction: null });
});

test("an empty extraction cannot enter cache when the reviewed alert has instructions", async (t) => {
  const { cache } = await memoryAndDisk(t);
  let calls = 0;
  const ai = createAlertAnalyzer(cache, async (messages) => {
    calls++;
    assert.match(String(messages[0]?.content), /전면 통제.*AVOID_ROAD\/명령/);
    assert.match(String(messages[0]?.content), /부수적 일반 주의.*별도 지시로 추출하지 마라/);
    return JSON.stringify({ ...result, instructions: [] });
  }, quiet);
  await ai.prewarmAlerts(scenarios);
  assert.equal(calls, 2);
  assert.deepEqual(ai.getAlertAi(alert), { source: "AI", summary, extraction: null });
});

test("route selection persists, bypasses cache on retry and sends only candidate facts", async (t) => {
  const { file, cache } = await memoryAndDisk(t);
  const noisy = {
    ...input,
    candidates: input.candidates.map((item) => ({ ...item, coordinates: [36.696, 128.843] })),
    joints: input.joints.map((item) => ({ ...item, via: [36.696, 128.843] })),
    sos: "must stay local",
  };
  let calls = 0;
  const choose = createRouteChooser(cache, async (messages, opts) => {
    assert.deepEqual(opts, { maxTokens: 400, timeoutMs: 5000, wait: false });
    assert.deepEqual(JSON.parse(String(messages[1]?.content)), { mode: input.mode, candidates: input.candidates.map(({ occupancyPct: _, ...rest }) => rest), joints: input.joints });
    return JSON.stringify({ ...selected, candidateId: ++calls === 1 ? "C2" : "C1" });
  });
  assert.deepEqual(await choose(noisy, { skipCache: false }), selected);
  assert.deepEqual(await choose(input, { skipCache: false }), selected);
  assert.equal(calls, 1);
  await cache.saved;
  const disk = await readFile(file, "utf8");
  assert.doesNotMatch(disk, /36\.696|128\.843/);
  const restored = createRouteChooser(new JsonCache(file), async () => { throw new Error("unexpected call"); });
  assert.deepEqual(await restored(input, { skipCache: false }), selected);
  assert.deepEqual(await choose(input, { skipCache: true }), { ...selected, candidateId: "C1" });
  assert.equal(calls, 2);
  await cache.saved;
});

test("G2 passes the longer, faster, uncongested candidate through selection and cache", async (t) => {
  const { cache } = await memoryAndDisk(t);
  // Measured G2 distance, ETA and congestion; other fields are synthetic.
  const congested = { ...input.candidates[0]!, id: "C3", distanceM: 7184, durationMin: 20, congestedM: 199 };
  const clear = { ...congested, id: "C1", distanceM: 7887, durationMin: 15, congestedM: 0 };
  const g2: RouteChoiceInput = { ...input, cacheKey: "wildfire:G2:test", candidates: [congested, clear], joints: [] };
  let calls = 0;
  const choice = { ...selected, candidateId: clear.id };
  const choose = createRouteChooser(cache, async (messages) => {
    calls++;
    // 두 후보의 위험 구역 거리와 피난처 여유가 같으므로 보내지 않는다.
    const sent = ({ hazardClearanceM: _h, occupancyPct: _o, ...rest }: typeof clear) => rest;
    assert.deepEqual(JSON.parse(String(messages[1]?.content)).candidates, [sent(congested), sent(clear)]);
    return JSON.stringify(choice);
  });
  assert.deepEqual(await choose(g2, { skipCache: false }), choice);
  await cache.saved;
  assert.deepEqual(await choose(g2, { skipCache: false }), choice);
  assert.equal(calls, 1);
});

test("route refuses unknown candidates and reversed or stale joints; single route skips AI", async (t) => {
  const { cache } = await memoryAndDisk(t);
  const valid = { action: "RECOMBINE", firstId: "C1", secondId: "C2", jointId: "J1", reason };
  const answers = [{ ...selected, candidateId: "C9" }, { ...valid, firstId: "C2", secondId: "C1" }, valid];
  let calls = 0;
  const choose = createRouteChooser(cache, async () => JSON.stringify(answers[calls++]));
  assert.equal(await choose({ ...input, candidates: input.candidates.slice(0, 1) }, { skipCache: false }), null);
  assert.equal(calls, 0);
  assert.equal(await choose(input, { skipCache: false }), null);
  assert.equal(await choose(input, { skipCache: false }), null);
  assert.deepEqual(await choose(input, { skipCache: false }), valid);
  assert.equal(await choose({ ...input, joints: [] }, { skipCache: false }), null);
  await cache.saved;
});

test("route uses fallback on malformed response or provider failure without caching the failure", async (t) => {
  const { cache } = await memoryAndDisk(t);
  let calls = 0;
  const choose = createRouteChooser(cache, async () => {
    if (++calls === 1) return "not JSON";
    if (calls === 2) throw new LimitError();
    return JSON.stringify(selected);
  });
  assert.equal(await choose(input, { skipCache: false }), null);
  assert.equal(await choose(input, { skipCache: false }), null);
  assert.deepEqual(await choose(input, { skipCache: false }), selected);
  await cache.saved;
});

function virtualClock() {
  let now = 0;
  return {
    now: () => now,
    sleep: async (ms: number) => { now += ms; },
    rpm: () => 5,
    state: { calls: [], nextWarmAt: 0, cooldownUntil: 0 },
  };
}
const warm = { maxTokens: 1500, timeoutMs: 20_000, wait: true };
const interactive = { maxTokens: 400, timeoutMs: 5_000, wait: false };

test("limiter spaces background calls, saves two interactive slots, expires the window", async () => {
  const deps = virtualClock();
  const send = createCompleter(async () => "ok", deps);
  await send([], warm);
  await send([], warm);
  await send([], warm);
  assert.deepEqual(deps.state.calls, [0, 13_000, 26_000]);
  await send([], interactive);
  await send([], interactive);
  await assert.rejects(send([], interactive), LimitError);
  assert.equal(deps.now(), 26_000);
  await send([], warm);
  assert.equal(deps.now(), 86_000);
});

test("provider 429 retries once for prewarm, never retries interactively", async () => {
  const deps = virtualClock();
  let calls = 0;
  const send = createCompleter(async () => { calls++; throw { status: 429 }; }, deps);
  await assert.rejects(send([], warm), LimitError);
  assert.equal(calls, 2);
  assert.equal(deps.now(), 13_000);
  await assert.rejects(send([], interactive), LimitError);
  assert.equal(calls, 2);
  await deps.sleep(13_000);
  await assert.rejects(send([], interactive), LimitError);
  assert.equal(calls, 3);
});

test("deadline aborts a stalled transport", async () => {
  const clock = virtualClock();
  let aborted = false;
  const send = createCompleter(async (_, __, signal) => new Promise<string>((resolve) => {
    signal.addEventListener("abort", () => { aborted = true; resolve("late"); }, { once: true });
  }), clock);
  await assert.rejects(send([], { ...interactive, timeoutMs: 10 }), TimeoutError);
  assert.equal(aborted, true);
});
