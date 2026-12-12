// 추천 이유 문구. 숫자와 장소는 서버 값만 쓴다. 정본: docs/API_SPEC.md §7-5
import type { LocalizedText, RouteNoticeCode, Shelter } from "../../contracts";

export interface Facts {
  shelter: Shelter;
  durationMin: number;
  distanceM: number;
  congestedM: number;
  hazardClearanceM: number | null;
  occupancyPct: number | null;
}

const km = (m: number) => (m / 1000).toFixed(1);
const distKo = (m: number) => (m >= 1000 ? `${km(m)}km` : `${Math.round(m / 10) * 10}m`);

export function templateReason(f: Facts): LocalizedText {
  const ko = [`${f.shelter.name}까지 약 ${f.durationMin}분 걸리는 길이에요.`];
  const en = [`About ${f.durationMin} min to ${nameEn(f.shelter)}.`];
  if (f.hazardClearanceM !== null && f.hazardClearanceM > 0) {
    ko.push(`위험 구역에서 ${distKo(f.hazardClearanceM)} 떨어져 지나가요.`);
    en.push(`It stays ${distKo(f.hazardClearanceM).replace("km", " km").replace(/(\d)m$/, "$1 m")} from the danger zone.`);
  }
  if (f.congestedM >= 100) {
    ko.push("중간에 막히는 구간이 있어요.");
    en.push("Expect some traffic on the way.");
  }
  return crowd({ ko: ko.join(" "), en: en.join(" ") }, f);
}

const nameEn = (s: Shelter) => `${s.nameEn} (${s.name})`;

function crowd(r: LocalizedText, f: Facts): LocalizedText {
  if (f.occupancyPct === null || f.occupancyPct < 80) return r;
  return {
    ko: `${r.ko} 피난처에 사람이 많아요 (정원의 ${f.occupancyPct}%).`,
    en: `${r.en} The shelter is crowded (${f.occupancyPct}% full).`,
  };
}

function numbersOf(facts: Facts[]): Set<string> {
  const set = new Set<string>();
  const add = (n: number) => {
    set.add(String(n));
    set.add(String(Math.round(n)));
  };
  for (const f of facts) {
    for (const m of [f.distanceM, f.congestedM, f.hazardClearanceM]) {
      if (m === null) continue;
      add(m);
      set.add(km(m));
      add(Math.round(m / 1000));
      add(Math.round(m / 100) * 100);
      add(Math.round(m / 10) * 10);
    }
    add(f.durationMin);
    if (f.occupancyPct !== null) add(f.occupancyPct);
    for (const g of facts) add(Math.abs(f.durationMin - g.durationMin));
  }
  return set;
}

/** AI 문구에 근거 없는 숫자·장소·단정이 있으면 서버 문구로 바꾼다. */
export function checkedReason(ai: LocalizedText, chosen: Facts, all: Facts[], shelters: Shelter[]): LocalizedText {
  const fallback = templateReason(chosen);
  const allowed = numbersOf(all);
  const known = new Set(all.flatMap((f) => [f.shelter.name, f.shelter.nameEn]));
  const ok = (text: unknown): text is string => {
    if (typeof text !== "string" || !text.trim() || text.length > 300) return false;
    if (shelters.some((s) => (text.includes(s.name) && !known.has(s.name)) || (text.includes(s.nameEn) && !known.has(s.nameEn)))) return false;
    if (/\b[CJ]\d+\b/.test(text)) return false; // 내부 ID
    if (/안전(해요|합니다|하다|한 길)|\b(is|are|completely) safe\b/i.test(text)) return false;
    let rest = text;
    for (const n of known) rest = rest.split(n).join(" ");
    return (rest.replace(/(\d),(?=\d{3})/g, "$1").match(/\d+(?:\.\d+)?/g) ?? []).every((n) => allowed.has(n));
  };
  if (!ok(ai.ko) || !ok(ai.en)) return fallback;
  return crowd({ ko: ai.ko.trim(), en: ai.en.trim() }, chosen);
}

export function noticeText(code: RouteNoticeCode, official: Shelter | null): LocalizedText {
  const ko = official?.name ?? "";
  const en = official ? nameEn(official) : "";
  switch (code) {
    case "NO_OFFICIAL":
      return { ko: "공식 문자가 집결지를 정하지 않았어요.", en: "The official alert did not name a shelter." };
    case "OFFICIAL_FULL":
      return { ko: `공식 집결지 ${ko}의 정원이 찼어요.`, en: `The official shelter, ${en}, is full.` };
    case "WALK_TOO_FAR":
      return { ko: `공식 집결지 ${ko}까지 걸어서 가기에는 너무 멀어요.`, en: `The official shelter, ${en}, is too far to walk.` };
    case "OFFICIAL_UNREACHABLE":
      return { ko: `공식 집결지 ${ko}까지 위험 구역을 피해 가는 길을 찾지 못했어요.`, en: `No route to the official shelter, ${en}, avoids the danger zone.` };
    case "NO_SAFE_ROUTE":
      return {
        ko: "위험 구역을 피해 가는 길을 찾지 못했어요. 119에 전화하고 공식 안내를 따르세요.",
        en: "No route avoiding the danger zone was found. Call 119 and follow official instructions.",
      };
  }
}
