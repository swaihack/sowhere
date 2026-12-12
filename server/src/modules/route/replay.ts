// 시연용 길찾기. 실제 Kakao 응답을 한 번 녹음해 두고(scripts/record-routes.ts) 같은 요청에 그대로 돌려준다.
// 안전 검사·혼잡 반영·AI 선택은 진짜 요청과 똑같이 거친다.
import recordings from "../../../data/route-recordings.json";
import type { LatLngTuple } from "../../contracts";
import type { RouteApi } from "./candidates";
import type { FetchResult } from "./types";

export type Recordings = Record<string, FetchResult>;

const point = ([lat, lng]: LatLngTuple) => `${lat.toFixed(5)},${lng.toFixed(5)}`;

export function requestKey(
  kind: "car" | "walk", from: LatLngTuple, to: LatLngTuple,
  o: { priority?: string; alternatives?: boolean; mode?: string; via?: LatLngTuple[] } = {},
): string {
  return [kind, point(from), point(to), o.priority ?? o.mode ?? "", o.alternatives ? "alt" : "", (o.via ?? []).map(point).join(";")].join("|");
}

// 실제 길찾기처럼 "찾는 중" 화면이 잠깐 보이도록 늦춘다.
const networkDelay = () => new Promise((r) => setTimeout(r, 300 + Math.random() * 400));

/** 녹음에 없는 요청은 호출 실패로 답한다. 그러면 저장 경로(fallbackRoutes)가 쓰인다. */
export function replayApi(table: Recordings = recordings as unknown as Recordings, delay: () => Promise<unknown> = networkDelay): RouteApi {
  const answer = async (key: string): Promise<FetchResult> => {
    await delay();
    return table[key] ?? { routes: [], tooFar: false, failed: true };
  };
  return {
    car: (from, to, o) => answer(requestKey("car", from, to, o)),
    walk: (from, to, o) => answer(requestKey("walk", from, to, o)),
  };
}
