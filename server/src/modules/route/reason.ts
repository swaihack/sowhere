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

export const ARRIVED_M = 50;

const km = (m: number) => (m / 1000).toFixed(1);
const distKo = (m: number) => (m >= 1000 ? `${km(m)}km` : `${Math.round(m / 10) * 10}m`);

export function templateReason(f: Facts, all: Facts[] = []): LocalizedText {
  if (f.distanceM <= ARRIVED_M) {
    return crowd({ ko: `${f.shelter.name}에 도착했어요.`, en: `You have arrived at ${nameEn(f.shelter)}.` }, f);
  }
  const ko = [`${f.shelter.name}까지 약 ${f.durationMin}분 걸리는 길이에요.`];
  const en = [`About ${f.durationMin} min to ${nameEn(f.shelter)}.`];
  if (f.hazardClearanceM !== null && f.hazardClearanceM > 0) {
    ko.push(`위험 구역에서 ${distKo(f.hazardClearanceM)} 떨어져 지나가요.`);
    en.push(`It stays ${distKo(f.hazardClearanceM).replace("km", " km").replace(/(\d)m$/, "$1 m")} from the danger zone.`);
  }
  if (f.congestedM >= 100) {
    ko.push("중간에 막히는 구간이 있어요.");
    en.push("Expect some traffic on the way.");
  } else if (all.some((o) => o.distanceM < f.distanceM && o.durationMin > f.durationMin && o.congestedM >= 100)) {
    ko.push("더 짧지만 막히는 길을 피했어요.");
    en.push("It avoids a shorter but jammed road.");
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

/** AI가 쓸 수 있는 숫자. 거리 8km가 "8분"으로 쓰이지 않도록 시간과 나머지를 나눈다. */
function numbersOf(facts: Facts[]) {
  const set = new Set<string>();
  const minutes = new Set(facts.map((f) => String(f.durationMin)));
  const gaps = new Set(facts.flatMap((f) => facts.map((g) => String(Math.abs(f.durationMin - g.durationMin)))));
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
    if (f.occupancyPct !== null) add(f.occupancyPct);
  }
  return { minutes, gaps, others: set };
}

const MINUTE = /^\s*(분|min)/i;
const COMPARED = /^\s*(분|min(ute)?s?)\s*(정도|쯤|가량|about)?\s*(더|덜|빨|느|차이|짧|길|faster|slower|quicker|shorter|longer|less|more|difference)/i;

// 목적지 이름을 지운 뒤에도 남는 시설 이름. 목록에 없는 고유명사까지 모두 잡지는 못한다.
const PLACE_KO = /시청|군청|구청|면사무소|주민센터|복지센터|병원|보건소|학교|체육관|운동장|회관|공원|광장|터미널|기차역|교회|성당|시장|마트|호텔|경찰서|소방서|도서관|박물관|(?<![유정금저])지하|옥상/;
const PLACE_EN = /\b(city hall|town hall|hospital|clinic|school|gym(nasium)?|cent(er|re)|park|station|terminal|church|temple|market|hotel|library|museum|basement|rooftop)\b/i;
const PROPER_EN = /\bto [A-Z][a-z]+/;
const GENERIC_TARGET = new Set(["피난처", "대피소", "집결지", "목적지", "그곳", "여기", "지금"]);

/** AI 문구에 근거 없는 숫자·장소·단정이 있으면 서버 문구로 바꾼다. */
export function checkedReason(ai: LocalizedText, chosen: Facts, all: Facts[], shelters: Shelter[]): LocalizedText {
  const fallback = templateReason(chosen, all);
  const near = all.flatMap((f) => (f.hazardClearanceM === null ? [] : [f.hazardClearanceM]));
  const farthest = chosen.hazardClearanceM !== null && near.some((m) => m < chosen.hazardClearanceM!) && chosen.hazardClearanceM >= Math.max(...near);
  const allowed = numbersOf(all);
  const names = [chosen.shelter.name, chosen.shelter.nameEn];
  const ok = (text: unknown): text is string => {
    if (typeof text !== "string" || !text.trim() || text.length > 300) return false;
    if (/\b[CJ]\d+\b/.test(text)) return false; // 내부 ID
    if (/안전(?!거리)|\bsafe(r|st|ly|ty)?\b/i.test(text)) return false;
    if (/위험하지 않|위험(이|은|도|성이|성은)?\s*(전혀\s*|하나도\s*)?없|(risk|danger|hazard)[- ]free|\bno (risk|danger)\b/i.test(text)) return false;
    // 모든 길이 똑같이 떨어져 있는데 "가장 멀다"고 하거나, 비교할 수 없다는 군말을 붙이는 경우
    if (!farthest && near.length > 1 && /위험|hazard|danger/i.test(text) && /멀|먼|비교|제공|far|great|maximi|compar|provided/i.test(text)) return false;
    let rest = text;
    for (const n of names) rest = rest.split(n).join(" ");
    if (shelters.some((s) => rest.includes(s.name) || rest.includes(s.nameEn))) return false;
    if (PLACE_KO.test(rest) || PLACE_EN.test(rest) || PROPER_EN.test(rest)) return false;
    if ([...rest.matchAll(/([가-힣]{2,})까지/g)].some((m) => !GENERIC_TARGET.has(m[1]!))) return false;
    const plain = rest.replace(/(\d),(?=\d{3})/g, "$1");
    return [...plain.matchAll(/\d+(?:\.\d+)?/g)].every(({ 0: n, index }) => {
      const after = plain.slice(index + n.length);
      if (!MINUTE.test(after)) return allowed.others.has(n);
      return allowed.minutes.has(n) || (allowed.gaps.has(n) && COMPARED.test(after));
    });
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
