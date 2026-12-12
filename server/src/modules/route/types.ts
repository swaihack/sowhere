import type { LatLngTuple, NavRoute } from "../../contracts";

/** 경로의 일부와 그 구간의 현재 속도 */
export interface RoadPart { polyline: LatLngTuple[]; distanceM: number; speedKmh: number | null }

/** 길찾기 API 응답을 공통 형식으로 바꾼 것 */
export interface RawRoute {
  polyline: LatLngTuple[];
  distanceM: number;
  durationSec: number;
  roads: RoadPart[]; // 도보는 []
  source: NavRoute["source"];
}

export interface FetchResult {
  routes: RawRoute[];
  tooFar: boolean; // 도보로 가기에 너무 멀다는 응답
  failed: boolean; // API 호출 자체가 실패함
}
