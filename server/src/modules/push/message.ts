import type { Message } from "firebase-admin/messaging";
import type { AlertView, JudgeCard, Lang, OfficialLevel, ScenarioState } from "../../contracts";

const LEVEL_EN: Record<OfficialLevel, string> = { 위급재난: "Critical", 긴급재난: "Emergency", 안전안내: "Advisory" };

// 영어는 같은 내용도 글자 수가 많다. AI 요약 한도(300자)까지 보내야 집결지 이름이 잘리지 않는다.
const MAX_BODY: Record<Lang, number> = { ko: 100, en: 300 };
const cut = (s: string, lang: Lang) => {
  const chars = [...s];
  return chars.length > MAX_BODY[lang] ? chars.slice(0, MAX_BODY[lang]).join("") + "…" : s;
};

export function buildMessage(
  token: string, lang: Lang, alert: AlertView, card: JudgeCard, state: ScenarioState,
): Message {
  const en = lang === "en";
  return {
    token,
    notification: {
      title: en
        ? `[DEMO][${LEVEL_EN[alert.officialLevel]}] ${alert.sender}`
        : `[시연][${alert.officialLevel}] ${alert.sender}`,
      body: cut(en ? alert.summary.en : alert.text.replace(/^\[시연\]\s*/, ""), lang),
    },
    data: {
      type: "ALERT",
      scenarioId: state.scenarioId ?? "",
      alertId: alert.id,
      version: String(state.version),
      badge: card.badge,
      riskLevel: card.riskLevel,
    },
    android: { priority: "high", notification: { channelId: "emergency_alerts", sound: "default" } },
    apns: {
      headers: { "apns-priority": "10" },
      payload: { aps: { sound: "default", "interruption-level": "time-sensitive" } },
    },
  };
}
