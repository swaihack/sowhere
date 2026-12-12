// 혼잡 계산 순수 함수. 정본: docs/API_SPEC.md §7-4
import type { CongestedPart, LatLngTuple, Occupancy, RoadCondition, Shelter } from "../../contracts";
import { LineIndex, lengthM, overlapRuns, projector, resample } from "./geo";
import type { RawRoute, RoadPart } from "./types";

const SLOW_KMH = 15;
const SLOW_MIN_M = 100;

/** 실제 교통 속도가 느린 구간. 이어진 도로는 하나로 합친다. */
function slowParts(roads: RoadPart[]): CongestedPart[] {
  const groups: RoadPart[][] = [];
  let cur: RoadPart[] = [];
  for (const r of [...roads, null]) {
    if (r && r.speedKmh !== null && r.speedKmh > 0 && r.speedKmh <= SLOW_KMH) cur.push(r);
    else if (cur.length) {
      groups.push(cur);
      cur = [];
    }
  }
  return groups
    .filter((g) => g.reduce((s, r) => s + r.distanceM, 0) >= SLOW_MIN_M)
    .map((g) => ({
      polyline: g.flatMap((r) => r.polyline),
      speedKmh: Math.round(Math.min(...g.map((r) => r.speedKmh!))),
      source: "KAKAO" as const,
    }));
}

const secs = (m: number, kmh: number) => (m / 1000 / kmh) * 3600;

/** 가상 정체 구간을 지날 때 늘어나는 시간과, 화면에 표시할 혼잡 구간 */
export function congestion(r: RawRoute, conditions: RoadCondition[]): { delaySec: number; parts: CongestedPart[]; congestedM: number } {
  const parts = slowParts(r.roads);
  const avgKmh = r.durationSec > 0 ? (r.distanceM / r.durationSec) * 3.6 : 0;
  const speedAt = (m: number): number => {
    let acc = 0;
    for (const road of r.roads) {
      acc += road.distanceM;
      if (m <= acc) return road.speedKmh && road.speedKmh > 0 ? road.speedKmh : avgKmh;
    }
    return avgKmh;
  };
  let delaySec = 0;
  for (const c of conditions) {
    if (c.kind !== "CONGESTED" || !c.speedKmh || c.speedKmh <= 0) continue;
    for (const run of overlapRuns(r.polyline, c.polyline)) {
      const len = run.endM - run.startM;
      const base = speedAt((run.startM + run.endM) / 2);
      if (base > 0) delaySec += Math.max(0, secs(len, c.speedKmh) - secs(len, base));
      parts.push({ polyline: run.polyline, speedKmh: c.speedKmh, source: "SCENARIO" });
    }
  }
  return { delaySec, parts, congestedM: Math.round(parts.reduce((s, p) => s + lengthM(p.polyline), 0)) };
}

/** 피난처 사용률(%). 수용 인원이나 현재 인원을 모르면 null */
export function occupancyPct(s: Shelter, occupancies: Occupancy[]): number | null {
  const now = occupancies.find((o) => o.placeId === s.id);
  if (!s.capacity || !now) return null;
  return Math.floor((now.current / s.capacity) * 100);
}

export const isFull = (s: Shelter, occupancies: Occupancy[]): boolean => (occupancyPct(s, occupancies) ?? 0) >= 100;

/** 두 선이 사실상 같은 길인지 */
export function sameRoute(a: LatLngTuple[], b: LatLngTuple[]): boolean {
  const la = lengthM(a);
  const lb = lengthM(b);
  if (Math.abs(la - lb) > Math.max(50, Math.max(la, lb) * 0.03)) return false;
  if (!a.length || !b.length) return false;
  const index = new LineIndex(b, 25, projector(a[0]!));
  const samples = resample(a, 25);
  return samples.filter((s) => index.nearest(s.p)).length >= samples.length * 0.95;
}
