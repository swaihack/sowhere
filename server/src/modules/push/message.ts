import type { Message } from "firebase-admin/messaging";
import type { AlertView, JudgeCard, Lang, OfficialLevel, ScenarioState } from "../../contracts";

const LEVEL_EN: Record<OfficialLevel, string> = { 위급재난: "Critical", 긴급재난: "Emergency", 안전안내: "Advisory" };

const cut = (s: string) => {
  const chars = [...s];
  return chars.length > 100 ? chars.slice(0, 100).join("") + "…" : s;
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
      body: cut(en ? alert.summary.en : alert.text.replace(/^\[시연\]\s*/, "")),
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
