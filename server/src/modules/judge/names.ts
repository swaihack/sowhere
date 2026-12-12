import type { Region, Target } from "../../contracts";

// 시나리오에 쓰는 지명만 둔다. 없는 이름은 한글 그대로 쓴다.
const EN: Record<string, string> = {
  안동시: "Andong-si",
  길안면: "Giran-myeon",
  묵계리: "Mukgye-ri",
  백자리: "Baekja-ri",
  천지리: "Cheonji-ri",
  충효로: "Chunghyo-ro",
  도산면: "Dosan-myeon",
  예안면: "Yean-myeon",
  동부리: "Dongbu-ri",
  토계리: "Togye-ri",
};

/** 본문에 나온 지명의 한글=영어 표. AI가 영어 철자를 지어내지 않게 함께 보낸다. */
export const placeNamesIn = (text: string): [string, string][] => Object.entries(EN).filter(([ko]) => text.includes(ko));

export const placeNameEn = (ko: string): string => EN[ko] ?? ko;

export function targetLabel(targets: Target[], lang: "ko" | "en"): string {
  const n = (s: string) => (lang === "en" ? placeNameEn(s) : s);
  return targets
    .map((t) => {
      if (!t.eupmyeon && !t.ri) return lang === "en" ? `all of ${n(t.sigungu)}` : `${t.sigungu} 전체`;
      return [t.eupmyeon, t.ri].filter((x): x is string => !!x).map(n).join(" ");
    })
    .join(", ");
}

export function regionLabel(region: Region, lang: "ko" | "en"): string {
  const parts = [region.eupmyeon, region.ri].filter((x): x is string => !!x);
  if (!parts.length) return lang === "en" ? "an unknown location" : "위치 확인 불가";
  return parts.map((s) => (lang === "en" ? placeNameEn(s) : s)).join(" ");
}
