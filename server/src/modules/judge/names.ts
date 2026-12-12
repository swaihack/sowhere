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

// 2025년 산불 재난문자가 나간 안동·의성·청송·영양·영덕의 읍·면과, 문자에 나온 안동 시내 동.
const TOWNS = new Map(`풍산읍 와룡면 북후면 서후면 풍천면 일직면 남후면 남선면 임하면 길안면 임동면 예안면 도산면 녹전면
수상동 수하동 정상동 정하동
의성읍 단촌면 점곡면 옥산면 사곡면 춘산면 가음면 금성면 봉양면 비안면 구천면 단밀면 단북면 안계면 다인면 신평면 안평면 안사면
청송읍 주왕산면 부남면 현동면 현서면 안덕면 파천면 진보면
영양읍 입암면 청기면 일월면 수비면 석보면
영덕읍 강구면 남정면 달산면 지품면 축산면 영해면 병곡면 창수면`.split(/\s+/).map((name) => [name.slice(0, -1), name]));

/**
 * AI가 문자 표기대로 쓴 지명을 행정구역 이름으로 바꾼다.
 * "남후" → 남후면, "업1리"·"업" → 업리(번호 있음). 마을·길 이름처럼 바꿀 수 없으면 그대로 두고, 판정이 UNKNOWN으로 처리한다.
 */
export function normalizePlace(eupmyeon: string | null, ri: string | null, riNumbered: boolean): Pick<Target, "eupmyeon" | "ri" | "riNumbered"> {
  const town = eupmyeon && (TOWNS.get(eupmyeon) ?? eupmyeon);
  if (!ri) return { eupmyeon: town, ri: null, riNumbered: false };
  if (!town && !riNumbered && (TOWNS.has(ri) || /동$/.test(ri))) {
    return { eupmyeon: TOWNS.get(ri) ?? ri, ri: null, riNumbered: false };
  }
  const plain = ri.replace(/\s*\d+리?$/, "");
  const name = /(리|마을|길|학교|도시|주변)$/.test(plain) && plain === ri ? ri : `${plain}리`;
  return { eupmyeon: town, ri: name, riNumbered: riNumbered || plain !== ri };
}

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
