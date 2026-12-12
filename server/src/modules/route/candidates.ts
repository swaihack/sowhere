// 후보 경로 생성. 안동 외곽은 대안 경로를 요청해도 1개만 오는 일이 많아(2026-12-12 실측)
// 탐색 옵션을 바꿔 보고, 그래도 부족하면 우회 경유지를 넣어 다시 요청한다.
import type { FallbackRoute, LatLngTuple, TravelMode } from "../../contracts";
import { sameRoute } from "./cost";
import { distM, projector, resample } from "./geo";
import { carRoutes, walkRoutes } from "./kakao";
import type { FetchResult, RawRoute } from "./types";

export interface RouteApi { car: typeof carRoutes; walk: typeof walkRoutes }
export const kakaoApi: RouteApi = { car: carRoutes, walk: walkRoutes };

function merge(results: FetchResult[]): FetchResult {
  const routes: RawRoute[] = [];
  for (const r of results.flatMap((x) => x.routes)) {
    if (!routes.some((k) => sameRoute(k.polyline, r.polyline))) routes.push(r);
  }
  return {
    routes,
    tooFar: results.some((r) => r.tooFar),
    failed: results.every((r) => r.failed),
  };
}

export async function baseRoutes(api: RouteApi, mode: TravelMode, from: LatLngTuple, to: LatLngTuple): Promise<FetchResult> {
  return merge(
    await Promise.all(
      mode === "CAR"
        ? [
            api.car(from, to, { priority: "RECOMMEND", alternatives: true }),
            api.car(from, to, { priority: "DISTANCE" }),
            api.car(from, to, { priority: "MAIN_ROAD" }),
          ]
        : [
            api.walk(from, to, { mode: "BROAD_FIRST" }),
            api.walk(from, to, { mode: "SHORTEST" }),
            api.walk(from, to, { mode: "ACCESSIBLE" }),
          ],
    ),
  );
}

/** 이미 지나온 길을 다시 지나는 비율 (0~1). 경유지 때문에 갔다가 되돌아오는 경로를 걸러낸다. */
export function backtrackRatio(line: LatLngTuple[]): number {
  if (line.length < 2) return 0;
  const proj = projector(line[0]!);
  const pts = resample(line, 50).map((s) => ({ ...proj(s.p), m: s.m }));
  let repeated = 0;
  pts.forEach((p, i) => {
    for (let j = 0; j < i; j++) {
      const q = pts[j]!;
      if (p.m - q.m < 400) break;
      if (Math.hypot(p.x - q.x, p.y - q.y) < 25) {
        repeated++;
        break;
      }
    }
  });
  return repeated / pts.length;
}

const MAX_BACKTRACK = 0.1;

/** 직선 경로의 양옆 지점. 실제 도로는 길찾기 API가 찾는다. */
function detourPoints(from: LatLngTuple, to: LatLngTuple, mode: TravelMode): LatLngTuple[] {
  const len = distM(from, to);
  const v = projector(from)(to);
  const cos = Math.cos((from[0] * Math.PI) / 180);
  const out: LatLngTuple[] = [];
  // 도보는 무료 호출량이 하루 1,000건이라 4곳만 시험한다.
  const along = mode === "CAR" ? [0.35, 0.6] : [0.5];
  for (const f of along) {
    for (const side of [-0.5, -0.25, 0.25, 0.5]) {
      const x = v.x * f - v.y * side;
      const y = v.y * f + v.x * side;
      if (len > 0) out.push([from[0] + y / 110_540, from[1] + x / (111_320 * cos)]);
    }
  }
  return out;
}

export async function detourRoutes(
  api: RouteApi, mode: TravelMode, from: LatLngTuple, to: LatLngTuple, known: RawRoute[],
): Promise<RawRoute[]> {
  const results = await Promise.all(
    detourPoints(from, to, mode).map((p) => (mode === "CAR" ? api.car(from, to, { via: [p] }) : api.walk(from, to, { via: [p] }))),
  );
  const best = Math.min(...known.map((k) => k.durationSec));
  return merge(results).routes.filter(
    (r) =>
      backtrackRatio(r.polyline) <= MAX_BACKTRACK &&
      (!Number.isFinite(best) || r.durationSec <= best * 3 + 600) &&
      !known.some((k) => sameRoute(k.polyline, r.polyline)),
  );
}

const PRESET_SNAP_M = 300;

/** 길찾기 API를 쓸 수 없을 때만 저장 경로를 쓴다. 출발지가 다르면 길이 맞지 않으므로 쓰지 않는다. */
export function fallbackRoutes(
  all: FallbackRoute[], presets: { id: string; lat: number; lng: number }[],
  mode: TravelMode, from: LatLngTuple, placeId: string,
): RawRoute[] {
  return all
    .filter((f) => f.mode === mode && f.placeId === placeId && f.polyline.length >= 2)
    .filter((f) => presets.some((p) => p.id === f.presetId && distM([p.lat, p.lng], from) <= PRESET_SNAP_M))
    .map((f) => ({ polyline: f.polyline, distanceM: f.distanceM, durationSec: f.durationMin * 60, roads: [], source: "FALLBACK" }));
}
