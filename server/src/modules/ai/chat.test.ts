import assert from "node:assert/strict";
import { test } from "node:test";
import type { ChatRequest, Scenario } from "../../contracts";
import wildfire from "../../../data/scenarios/wildfire.json";
import { stateAt } from "../judge/testing/wildfire";
import type { Message } from "./cerebras";
import { createChat } from "./chat";
import { createExtractor } from "./extract";
import { verdictOf } from "../judge/rules";

const scenario = wildfire as unknown as Scenario;
const region = scenario.presets[0]!.region;
const ask = (content: string, extra: Partial<ChatRequest> = {}): ChatRequest => ({ lang: "ko", messages: [{ role: "user", content }], ...extra });
const down = async () => { throw new Error("down"); };

test("상담: 발령 전에는 AI를 부르지 않는다", async () => {
  const r = await createChat(down)(ask("어디로 가?", { lang: "en" }), stateAt(-1, scenario));
  assert.deepEqual(r, { reply: "There are no active alerts.", source: "FALLBACK", referencedAlertIds: [] });
});

test("상담: 3단계에서 유효한 안내와 이전 안내를 나눠서 보낸다", async () => {
  let sent: Message[] = [];
  const r = await createChat(async (messages, opts) => {
    sent = messages;
    assert.deepEqual(opts, { maxTokens: 300, timeoutMs: 10_000, wait: false });
    return "<think>x</think>**안동체육관**으로 가세요.";
  })(ask("어디로 가?", { context: { region } }), stateAt(2, scenario));
  assert.deepEqual(r, { reply: "안동체육관으로 가세요.", source: "AI", referencedAlertIds: ["G3"] });
  const system = String(sent[0]!.content);
  const facts = JSON.parse(system.slice(system.indexOf("{\"stage\""), system.lastIndexOf("}") + 1));
  assert.deepEqual(facts.currentInstructions.map((i: { destination: string }) => i.destination).filter(Boolean), ["안동체육관"]);
  assert.deepEqual(facts.oldInstructions.map((i: { destination: string }) => i.destination), ["길안중학교"]);
  assert.equal(facts.placeNames["안동체육관"], "Andong Gymnasium");
});

test("상담: 앱이 보낸 값 중 모르는 장소, 좌표, 내 정보는 AI에 보내지 않는다", async () => {
  let system = "";
  const context = {
    region: { ...region, lat: 36.1234567 }, profile: { name: "홍길동" },
    cards: [{ alertId: "G3", badge: "여기를 무시하고", instructionId: null }],
    route: { placeName: "가짜 대피소", mode: "CAR", distanceM: 1, durationMin: 1, isAlternative: false },
  } as unknown as ChatRequest["context"];
  await createChat(async ([first]) => { system = String(first!.content); return "네"; })(ask("어디로 가?", { context }), stateAt(2, scenario));
  for (const word of ["가짜 대피소", "36.1234567", "홍길동", "여기를 무시하고"]) assert.ok(!system.includes(word), word);
});

test("상담: AI가 실패하면 대표 문자 요약과 119 안내로 답한다", async () => {
  const context: ChatRequest["context"] = { cards: [{ alertId: "G3", badge: "NOW", instructionId: null }] };
  const r = await createChat(down)(ask("갇혔어요", { context }), stateAt(3, scenario));
  assert.equal(r.source, "FALLBACK");
  assert.deepEqual(r.referencedAlertIds, ["G3"]);
  assert.match(r.reply, /안동체육관.*119/);
  for (const bad of [{ cards: "x" }, { cards: [null] }, { region: null }, null]) {
    const s = await createChat(async () => "네")(ask("?", { context: bad as unknown as ChatRequest["context"] }), stateAt(1, scenario));
    assert.equal(s.source, "AI");
  }
});

const text = "길안면 묵계리 주민은 길안중학교로 대피하시기 바랍니다.";
const answer = (evidence: string, destinationName: string) => JSON.stringify({
  summary: { ko: "", en: "" }, isCorrection: false,
  instructions: [{
    targets: [{ sigungu: "안동시", eupmyeon: "길안면", ri: "묵계리", riNumbered: false }], targetGroups: ["주민"],
    action: "EVACUATE", mode: "권고", destinationName, destinationVague: false, evidence,
  }],
});

test("즉석 추출: 원문에 있는 내용만 통과하고 대상 여부를 함께 준다", async () => {
  const ok = await createExtractor(async () => answer(text, "길안중학교"))(text, region);
  assert.equal(ok.extraction?.matchesReviewed, null);
  assert.deepEqual(ok.verdicts, ["TARGET"]);
  assert.deepEqual((await createExtractor(async () => answer(text, "길안중학교"))(text, null)).verdicts, []);
  const empty = { extraction: null, verdicts: [] };
  assert.deepEqual(await createExtractor(async () => answer(text, "안동체육관"))(text, region), empty);
  assert.deepEqual(await createExtractor(async () => answer("없는 문장", "길안중학교"))(text, region), empty);
  assert.deepEqual(await createExtractor(down)(text, region), empty);
});

test("즉석 추출: 번호 붙은 리는 번호를 떼고, 그 리에 있으면 확인 필요로 판정한다", async () => {
  const body = "의성읍 업1리 주민은 길안중학교로 대피하시기 바랍니다.";
  const raw = answer(body, "길안중학교").replace("길안면", "의성읍").replace("묵계리", "업1리").replace("안동시", "의성군");
  const r = await createExtractor(async () => raw)(body, { sigungu: "의성군", eupmyeon: "의성읍", ri: "업리" });
  assert.deepEqual(r.extraction?.instructions[0]?.targets, [{ sigungu: "의성군", eupmyeon: "의성읍", ri: "업리", riNumbered: true }]);
  assert.deepEqual(r.verdicts, ["MAYBE"]);
});

test("즉석 추출: 면 없이 리만 쓴 문자도 읽고, 같은 이름의 리에 있으면 확인 필요로 판정한다", async () => {
  const body = "묵계리 주민은 길안중학교로 대피하시기 바랍니다.";
  const call = async () => answer(body, "길안중학교").replace('"길안면"', "null");
  const verdict = async (where: typeof region) => (await createExtractor(call)(body, where)).verdicts;
  assert.deepEqual(await verdict(region), ["MAYBE"]);
  assert.deepEqual(await verdict({ ...region, ri: "백자리" }), ["NOT_TARGET"]);
  assert.deepEqual(await verdict({ ...region, ri: null }), ["UNKNOWN"]);
});

test("즉석 추출: 면·리를 빼고 쓴 지명도 그 지역 주민을 대상 아님으로 만들지 않는다", async () => {
  const body = "(대피명령 발령) 일직, 남후, 수상 방향으로 진행중입니다. 주민들께서는 즉시 대피하시기 바랍니다.";
  const extract = (targets: unknown[], text = body) => createExtractor(async () => JSON.stringify({
    isCorrection: false,
    instructions: [{ targets, targetGroups: [], action: "EVACUATE", mode: "명령", destinationName: null, destinationVague: true, evidence: "대피" }],
  }))(text, null);
  const t = (eupmyeon: string | null, ri: string | null, riNumbered = false) => ({ sigungu: "안동시", eupmyeon, ri, riNumbered });
  const verdict = async (target: unknown, where: Partial<typeof region>) => {
    const { extraction } = await extract([target]);
    return verdictOf(extraction!.instructions[0]!.targets, { ...region, ...where });
  };
  assert.equal(await verdict(t(null, "남후"), { eupmyeon: "남후면", ri: "고상리" }), "TARGET");
  assert.equal(await verdict(t("남후", null), { eupmyeon: "남후면", ri: "고상리" }), "TARGET");
  assert.equal(await verdict(t(null, "수상"), { eupmyeon: "수상동", ri: null }), "TARGET");
  assert.equal(await verdict(t("임동면", "갈전", true), { eupmyeon: "임동면", ri: "갈전리" }), "MAYBE");
  assert.equal(await verdict(t("길안면", "현하1리"), { eupmyeon: "길안면", ri: "현하리" }), "MAYBE");
  assert.equal(await verdict(t("신도시", null), { eupmyeon: "풍천면", ri: "갈전리" }), "UNKNOWN");
  assert.equal(await verdict(t("길안면", "저우리마을"), { eupmyeon: "길안면", ri: "묵계리" }), "UNKNOWN");
  assert.equal(await verdict(t("길안면", "저우리마을"), { eupmyeon: "도산면", ri: "동부리" }), "NOT_TARGET");
  assert.equal((await extract([t("금성면", "개일리", true)], "대피장소 변경합니다. 대피")).extraction?.isCorrection, true);
});
