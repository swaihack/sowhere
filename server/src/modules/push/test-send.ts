// 실기기 1대 발송 확인: npx tsx src/modules/push/test-send.ts <FCM_TOKEN> [ko|en]
import { loadEnvConfig } from "@next/env";
import { stateAt } from "../judge/testing/wildfire";
import { getScenarios } from "../scenario";
import { judgeRegion } from "../judge";
import { deliver } from "./fcm";
import { buildMessage } from "./message";

async function main() {
  loadEnvConfig(process.cwd());
  const [token, lang] = process.argv.slice(2);
  if (!token) throw new Error("FCM 토큰을 인자로 넣어 주세요");
  const state = stateAt(2, getScenarios()[0]); // 대피장소 변경 문자
  const alert = state.alerts[0]!;
  const preset = state.presets[0]!;
  const card = judgeRegion({ ...preset.region, source: "PRESET" }, preset.id, state).cards.find((c) => c.alertId === alert.id)!;
  const res = await deliver([buildMessage(token, lang === "en" ? "en" : "ko", alert, card, state)]);
  console.log(`sent=${res.sent} failed=${res.failed}`);
  process.exitCode = res.sent === 1 ? 0 : 1;
}
main().catch((e) => {
  console.error(e instanceof Error ? e.message : e);
  process.exitCode = 1;
});
