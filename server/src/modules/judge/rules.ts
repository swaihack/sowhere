// 판정 규칙 순수 함수. 정본: docs/API_SPEC.md §6. 외부 호출 없음.
import { ACTIONABLE, BADGE_ORDER, RISK_ORDER } from "../../contracts";
import type {
  AlertView, Badge, InstructionView, JudgeCard, LocalizedText, Region, RiskLevel, Target, Verdict,
} from "../../contracts";
import { regionLabel, targetLabel } from "./names";

const VERDICT_RANK: Record<Verdict, number> = { NOT_TARGET: 0, UNKNOWN: 1, MAYBE: 2, TARGET: 3 };

function verdictOfOne(t: Target, r: Region): Verdict {
  if (r.sigungu === null) return "UNKNOWN";
  if (!r.sigungu.startsWith(t.sigungu)) return "NOT_TARGET";
  // "신도시", "구하령마을"처럼 행정구역이 아닌 이름은 비교할 수 없다. "대상 아님"으로 단정하지 않는다.
  const vagueTown = t.eupmyeon !== null && !/[읍면동]$/.test(t.eupmyeon);
  const vagueRi = t.ri !== null && !t.ri.endsWith("리");
  if (vagueTown || (vagueRi && (t.eupmyeon === null || r.eupmyeon === null || r.eupmyeon === t.eupmyeon))) return "UNKNOWN";
  if (t.eupmyeon === null && t.ri !== null) {
    // "백자리 주민은"처럼 리만 쓴 문자. 같은 이름의 리가 다른 면에 있을 수 있어 확정하지 않는다.
    if (r.ri === null) return "UNKNOWN";
    return r.ri === t.ri ? "MAYBE" : "NOT_TARGET";
  }
  if (t.eupmyeon === null) return "TARGET";
  if (r.eupmyeon === null) return "UNKNOWN";
  if (r.eupmyeon !== t.eupmyeon) return "NOT_TARGET";
  if (t.ri === null) return "TARGET";
  if (r.ri === null) return "UNKNOWN";
  if (r.ri !== t.ri) return "NOT_TARGET";
  return t.riNumbered ? "MAYBE" : "TARGET";
}

/** 대상 여러 개 중 가장 높은 판정 */
export function verdictOf(targets: Target[], region: Region): Verdict {
  return targets.reduce<Verdict>((best, t) => {
    const v = verdictOfOne(t, region);
    return VERDICT_RANK[v] > VERDICT_RANK[best] ? v : best;
  }, "NOT_TARGET");
}

export interface BadgeResult {
  badge: Badge;
  verdict: Verdict;
  instruction: InstructionView | null; // 대표 지시
}

export function badgeOf(alert: AlertView, region: Region): BadgeResult {
  const judged = alert.instructions.map((i) => ({ i, v: verdictOf(i.targets, region) }));
  if (alert.status === "PAST") {
    const rep = judged.find((x) => x.v === "TARGET") ?? judged.find((x) => x.v !== "NOT_TARGET") ?? judged[0];
    return { badge: "PAST", verdict: rep?.v ?? "NOT_TARGET", instruction: rep?.i ?? null };
  }
  const active = judged.filter((x) => x.i.status === "ACTIVE");
  const actionable = active.filter((x) => ACTIONABLE.includes(x.i.action));
  const now = actionable.find((x) => x.v === "TARGET");
  if (now) return { badge: "NOW", verdict: now.v, instruction: now.i };
  const check = actionable.find((x) => x.v === "MAYBE" || x.v === "UNKNOWN");
  if (check) return { badge: "CHECK", verdict: check.v, instruction: check.i };
  const info = active.find((x) => !ACTIONABLE.includes(x.i.action) && x.v !== "NOT_TARGET");
  if (info) return { badge: "INFO", verdict: info.v, instruction: info.i };
  return { badge: "NOT_MINE", verdict: "NOT_TARGET", instruction: null };
}

/** 앱 전용 위험도. 공식 긴급단계(officialLevel)를 바꾸지 않는다. */
export function riskOf(alert: AlertView, r: BadgeResult): RiskLevel {
  if (r.badge === "PAST" || r.badge === "INFO") return "LOW";
  if (r.badge === "NOW" || r.badge === "CHECK") {
    return r.instruction?.mode === "명령" || alert.officialLevel === "위급재난" ? "HIGH" : "MEDIUM";
  }
  return alert.officialLevel === "안전안내" ? "LOW" : "MEDIUM";
}

const hhmm = (iso: string) =>
  new Intl.DateTimeFormat("en-GB", { timeZone: "Asia/Seoul", hour: "2-digit", minute: "2-digit", hourCycle: "h23" })
    .format(new Date(iso));

export function reasonOf(alert: AlertView, r: BadgeResult, region: Region, alerts: AlertView[]): LocalizedText {
  if (r.badge === "PAST") {
    const by = alerts.find((a) => a.id === r.instruction?.supersededByAlertId);
    if (!by) return { ko: "새 문자로 바뀐 이전 안내", en: "Replaced by a newer alert" };
    const t = hhmm(by.issuedAt);
    return { ko: `${by.sender} ${t} 문자로 바뀐 이전 안내`, en: `Replaced by the ${t} alert` };
  }
  const shown = r.instruction ?? alert.instructions.find((i) => i.status === "ACTIVE") ?? alert.instructions[0];
  const targets = shown?.targets ?? [];
  const ko = targetLabel(targets, "ko");
  const en = targetLabel(targets, "en");
  const hereKo = regionLabel(region, "ko");
  const hereEn = regionLabel(region, "en");
  if (r.badge === "CHECK") {
    return r.verdict === "MAYBE"
      ? { ko: `${ko} 대상 · 현재 위치 ${hereKo} · 행정리 확인 필요`, en: `For ${en} · Check your exact village` }
      : { ko: `${ko} 대상 · 현재 위치를 정확히 확인할 수 없음`, en: `For ${en} · Your location is unclear` };
  }
  if (r.badge === "INFO") {
    return { ko: `${ko} 안내 · 현재 위치 ${hereKo}`, en: `Notice for ${en} · You are in ${hereEn}` };
  }
  return { ko: `${ko} 대상 · 현재 위치 ${hereKo}`, en: `For ${en} · You are in ${hereEn}` };
}

export function cardOf(alert: AlertView, region: Region, alerts: AlertView[]): JudgeCard {
  const r = badgeOf(alert, region);
  return {
    alertId: alert.id,
    badge: r.badge,
    riskLevel: riskOf(alert, r),
    verdict: r.verdict,
    instructionId: r.instruction?.id ?? null,
    reason: reasonOf(alert, r, region, alerts),
  };
}

/** 배지순 → 최신순. issuedAt이 같으면 alerts 순서(최신 발령이 앞)를 유지한다. */
export function sortCards(cards: JudgeCard[], alerts: AlertView[]): JudgeCard[] {
  const at = new Map(alerts.map((a) => [a.id, Date.parse(a.issuedAt)]));
  return [...cards].sort(
    (a, b) =>
      BADGE_ORDER.indexOf(a.badge) - BADGE_ORDER.indexOf(b.badge) ||
      (at.get(b.alertId) ?? 0) - (at.get(a.alertId) ?? 0),
  );
}

/** 이 기기에 푸시를 보낼지 결정한다 (API_SPEC §6-6) */
export function shouldPush(alert: AlertView, region: Region, threshold: RiskLevel): boolean {
  const { sigungu } = region;
  if (sigungu !== null && !alert.recipientSigungu.some((s) => sigungu.startsWith(s))) return false;

  const r = badgeOf(alert, region);
  const mine = r.badge === "NOW" || r.badge === "CHECK";
  if (mine && alert.isCorrection) return true;
  // 대표 지시가 아니어도 내가 대상인 대피 명령·해제가 하나라도 있으면 놓치지 않게 한다.
  const mustKnow = alert.instructions.some(
    (i) =>
      i.status === "ACTIVE" &&
      verdictOf(i.targets, region) !== "NOT_TARGET" &&
      (i.action === "LIFT" || ((i.action === "EVACUATE" || i.action === "GATHER") && i.mode === "명령")),
  );
  if (mustKnow) return true;
  return RISK_ORDER.indexOf(riskOf(alert, r)) >= RISK_ORDER.indexOf(threshold);
}
