// 후보 경로 생성. 안동 외곽은 대안 경로를 요청해도 1개만 오는 일이 많아(2026-12-12 실측)
// 탐색 옵션을 바꿔 보고, 그래도 부족하면 우회 경유지를 넣어 다시 요청한다.
import type { FallbackRoute, HazardZone, LatLngTuple, RoadCondition, TravelMode } from "../../contracts";
import { distM, lengthM, pointAt, projector, resample } from "./geo";
import { carRoutes, walkRoutes } from "./kakao";
import { checkHazards, inHazard } from "./safety";
import type { FetchResult, RawRoute } from "./types";

export interface RouteApi { car: typeof carRoutes; walk: typeof walkRoutes }
export const kakaoApi: RouteApi = { car: carRoutes, walk: walkRoutes };

// 비슷한 길을 여기서 합치면 안전한 길이 위험한 길에 합쳐져 사라질 수 있다. 안전 검사 뒤에 합친다.
function merge(results: FetchResult[]): FetchResult {
  return {
    routes: results.flatMap((r) => r.routes),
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
const JAM_OFFSETS_M = [150, 300, 500];
const MAX_WALK_DETOURS = 4; // 도보 길찾기는 무료 호출량이 하루 1,000건

/**
 * 우회 경유지 후보. 실제 도로는 길찾기 API가 찾는다.
 * 1) 길을 막은 위험 구역의 양옆  2) 막히는 구간의 양옆 (자동차)  3) 출발지~목적지 직선의 양옆
 */
export function detourPoints(
  from: LatLngTuple, to: LatLngTuple, mode: TravelMode, blocking: HazardZone[], jams: RoadCondition[] = [],
): LatLngTuple[] {
  const len = distM(from, to);
  if (len === 0) return [];
  const v = projector(from)(to);
  const cos = Math.cos((from[0] * Math.PI) / 180);
  const shift = (p: LatLngTuple, x: number, y: number): LatLngTuple => [p[0] + y / 110_540, p[1] + x / (111_320 * cos)];
  const out: LatLngTuple[] = [];
  for (const h of blocking.slice(0, 2)) {
    for (const extra of mode === "CAR" ? [500, 1000, 1500, 2500, 3500] : [300, 800]) {
      const d = h.radiusM + h.bufferM + extra;
      for (const side of [d, -d]) out.push(shift(h.center, (-v.y / len) * side, (v.x / len) * side));
    }
  }
  for (const { polyline } of mode === "CAR" ? jams.slice(0, 1) : []) {
    const along = projector(polyline[0]!)(polyline.at(-1)!);
    const size = Math.hypot(along.x, along.y);
    const middle = pointAt(polyline, lengthM(polyline) / 2);
    if (size === 0) continue;
    for (const offset of JAM_OFFSETS_M) {
      for (const side of [offset, -offset]) out.push(shift(middle, (-along.y / size) * side, (along.x / size) * side));
    }
  }
  for (const f of mode === "CAR" ? [0.35, 0.6] : [0.5]) {
    for (const side of mode === "CAR" ? [-0.5, 0.5] : [-0.5, -0.25, 0.25, 0.5]) out.push(shift(from, v.x * f - v.y * side, v.y * f + v.x * side));
  }
  const usable = out.filter((p) => !inHazard(p, blocking));
  return mode === "WALK" ? usable.slice(0, MAX_WALK_DETOURS) : usable;
}

export async function detourRoutes(
  api: RouteApi, mode: TravelMode, from: LatLngTuple, to: LatLngTuple, known: RawRoute[],
  hazards: HazardZone[], jams: RoadCondition[] = [],
): Promise<{ routes: RawRoute[]; incomplete: boolean }> {
  const blocking = hazards.filter((h) => known.some((k) => !checkHazards([from, ...k.polyline, to], [h]).ok));
  const results = await Promise.all(
    detourPoints(from, to, mode, blocking, jams).map((p) => (mode === "CAR" ? api.car(from, to, { via: [p] }) : api.walk(from, to, { via: [p] }))),
  );
  const best = Math.min(...known.map((k) => k.durationSec));
  const routes = merge(results).routes.filter(
    (r) =>
      backtrackRatio(r.polyline) <= MAX_BACKTRACK &&
      (!Number.isFinite(best) || r.durationSec <= best * 3 + 600),
  );
  return { routes, incomplete: results.some((r) => r.failed) };
}

const PRESET_SNAP_M = 300;

/** 길찾기 API 호출이 실패했을 때만 저장 경로를 쓴다. 출발지가 다르면 길이 맞지 않으므로 쓰지 않는다. */
export function fallbackRoutes(
  all: FallbackRoute[], presets: { id: string; lat: number; lng: number }[],
  mode: TravelMode, from: LatLngTuple, placeId: string,
): RawRoute[] {
  return all
    .filter((f) => f.mode === mode && f.placeId === placeId && f.polyline.length >= 2)
    .filter((f) => presets.some((p) => p.id === f.presetId && distM([p.lat, p.lng], from) <= PRESET_SNAP_M))
    .map((f) => ({ polyline: f.polyline, distanceM: f.distanceM, durationSec: f.durationMin * 60, roads: [], source: "FALLBACK" }));
}
