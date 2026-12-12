import type { Region } from "../../contracts";

/** 좌표 → 법정동. 실패하면 null (호출한 쪽에서 대체 처리) */
export async function coordToRegion(lat: number, lng: number): Promise<Region | null> {
  const key = process.env.KAKAO_REST_API_KEY;
  if (!key) return null;
  try {
    const res = await fetch(`https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x=${lng}&y=${lat}`, {
      headers: { Authorization: `KakaoAK ${key}` },
      signal: AbortSignal.timeout(2500),
    });
    if (!res.ok) {
      console.error(`[judge] kakao region HTTP ${res.status}`);
      return null;
    }
    const json = (await res.json()) as { documents?: Record<string, string>[] };
    const doc = json.documents?.find((d) => d.region_type === "B");
    if (!doc?.region_2depth_name) return null;
    return {
      sigungu: doc.region_2depth_name,
      eupmyeon: doc.region_3depth_name || null,
      ri: doc.region_4depth_name || null,
    };
  } catch (e) {
    console.error("[judge] kakao region failed:", e instanceof Error ? e.name : "unknown");
    return null;
  }
}
