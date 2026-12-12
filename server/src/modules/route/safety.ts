// 안전 검사 순수 함수. 정본: docs/API_SPEC.md §7-3. AI가 결과를 뒤집을 수 없다.
import type { HazardZone, LatLngTuple, RoadCondition, RoadControl, TravelMode } from "../../contracts";
import { dist, distM, overlapRuns, pointToSegment, projector, type XY } from "./geo";

export const MAX_WALK_M = 5000;
const EPS_M = 1;

/** 원 안에서 출발한 선이 처음 원을 벗어난 뒤의 나머지. 끝까지 못 벗어나면 null */
function afterExit(pts: XY[], c: XY, r: number): XY[] | null {
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1]!;
    const b = pts[i]!;
    if (dist(b, c) < r) continue;
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const fx = a.x - c.x;
    const fy = a.y - c.y;
    const A = dx * dx + dy * dy;
    const B = 2 * (fx * dx + fy * dy);
    const C = fx * fx + fy * fy - r * r;
    const t = A === 0 ? 1 : Math.min(1, (-B + Math.sqrt(Math.max(0, B * B - 4 * A * C))) / (2 * A));
    return [{ x: a.x + dx * t, y: a.y + dy * t }, ...pts.slice(i)];
  }
  return null;
}

const minDist = (pts: XY[], c: XY): number => {
  if (pts.length === 1) return dist(pts[0]!, c);
  let best = Infinity;
  for (let i = 1; i < pts.length; i++) best = Math.min(best, pointToSegment(c, pts[i - 1]!, pts[i]!));
  return best;
};

/** 출발지가 원 안이면 벗어나는 구간만 허용한다. 벗어나면서 중심 쪽으로 더 들어가면 막는다. */
function avoidsCircle(pts: XY[], c: XY, r: number): boolean {
  const startD = dist(pts[0]!, c);
  if (startD >= r) return minDist(pts, c) >= r;
  const rest = afterExit(pts, c, r);
  if (!rest) return false;
  return minDist(pts, c) >= startD - r * 0.2 && minDist(rest, c) >= r - EPS_M;
}

export interface HazardCheck { ok: boolean; startsInHazard: boolean; clearanceM: number | null }

export function checkHazards(line: LatLngTuple[], hazards: HazardZone[]): HazardCheck {
  if (!line.length) return { ok: false, startsInHazard: false, clearanceM: null };
  let ok = true;
  let startsInHazard = false;
  let clearance = Infinity;
  for (const h of hazards) {
    const proj = projector(h.center);
    const c = { x: 0, y: 0 };
    const pts = line.map(proj);
    const outer = h.radiusM + h.bufferM;
    if (dist(pts[0]!, c) < outer) startsInHazard = true;
    // 안전거리 안에서 출발해도 실제 위험 구역(radiusM)을 지나는 길은 허용하지 않는다.
    if (!avoidsCircle(pts, c, outer) || !avoidsCircle(pts, c, h.radiusM)) ok = false;
    clearance = Math.min(clearance, minDist(pts, c) - h.radiusM);
  }
  return { ok, startsInHazard, clearanceM: hazards.length ? Math.max(0, Math.round(clearance)) : null };
}

export function inHazard(p: LatLngTuple, hazards: HazardZone[]): boolean {
  return hazards.some((h) => distM(h.center, p) < h.radiusM + h.bufferM);
}

/** 완전히 막힌 도로를 따라가는 구간이 있으면 true. 단순 교차는 허용한다. */
export function usesClosedRoad(line: LatLngTuple[], conditions: RoadCondition[], controls: RoadControl[]): boolean {
  const closed = [
    ...conditions.filter((c) => c.kind === "CLOSED").map((c) => c.polyline),
    ...controls.filter((c) => c.type === "전면").map((c) => c.polyline),
  ];
  return closed.some((road) => overlapRuns(line, road).length > 0);
}

export function isSafe(
  r: { polyline: LatLngTuple[]; distanceM: number }, from: LatLngTuple, to: LatLngTuple, mode: TravelMode,
  hazards: HazardZone[], conditions: RoadCondition[], controls: RoadControl[],
): HazardCheck {
  // 길찾기 API의 선은 도로에서 시작하고 끝난다. 사용자와 피난처까지의 연결 구간도 함께 검사한다.
  const h = checkHazards([from, ...r.polyline, to], hazards);
  const ok = h.ok && !(mode === "WALK" && r.distanceM > MAX_WALK_M) && !usesClosedRoad(r.polyline, conditions, controls);
  return { ...h, ok };
}
