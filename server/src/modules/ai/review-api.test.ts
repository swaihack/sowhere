import assert from "node:assert/strict";
import test from "node:test";
import { POST as extract } from "../../app/api/extract/route";
import { POST as control } from "../../app/api/control/route";
import { GET as scenario } from "../../app/api/scenario/route";

test("추출 실패와 시나리오 발령 시 HTTP 응답에 검증 결과가 남는다", async t => {
  const env = process.env;
  process.env = { ...env, CONTROL_TOKEN: "review-test", CEREBRAS_API_KEY: "" };
  t.after(() => { process.env = env; });
  const post = (path: string, data: object) => new Request(`http://localhost/api/${path}`, {
    method: "POST", headers: { "x-control-token": "review-test" }, body: JSON.stringify(data),
  });
  const text = "집결장소 변경 안내";
  const response = await extract(post("extract", { text }));
  assert.equal(response.status, 200);
  const result = await response.json();
  assert.equal(result.extraction, null);
  assert.deepEqual(result.verdicts, []);
  assert.equal(result.validation.originalText, text);
  assert.equal(result.validation.status, "FAILED");
  assert.equal(result.validation.needsReview, true);
  assert.equal(result.validation.correctionSignal, true);

  const start = await control(post("control", { action: "START", scenarioId: "wildfire" }));
  assert.equal(start.status, 200);
  const first = (await start.json()).state.alerts[0];
  assert.equal(first.validation.originalText, first.text);
  assert.equal(first.validation.needsReview, first.extraction?.matchesReviewed !== true);
  const state = await (await scenario()).json();
  assert.deepEqual(state.alerts[0].validation, first.validation);
});
