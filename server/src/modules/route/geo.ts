// 짧은 거리용 평면 근사. 안동시 크기에서는 오차가 무시할 만하다.
import type { LatLngTuple } from "../../contracts";

export interface XY { x: number; y: number }

const M_PER_LAT = 110_540;
const M_PER_LNG = 111_320;

export function projector(origin: LatLngTuple): (p: LatLngTuple) => XY {
  const cos = Math.cos((origin[0] * Math.PI) / 180);
  return ([lat, lng]) => ({ x: (lng - origin[1]) * M_PER_LNG * cos, y: (lat - origin[0]) * M_PER_LAT });
}

export const dist = (a: XY, b: XY) => Math.hypot(a.x - b.x, a.y - b.y);

export function distM(a: LatLngTuple, b: LatLngTuple): number {
  return dist({ x: 0, y: 0 }, projector(a)(b));
}

/** 점 p와 선분 ab의 최단 거리 */
export function pointToSegment(p: XY, a: XY, b: XY): number {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const len2 = dx * dx + dy * dy;
  const t = len2 === 0 ? 0 : Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2));
  return dist(p, { x: a.x + t * dx, y: a.y + t * dy });
}

export function cumulative(line: LatLngTuple[]): number[] {
  const out = [0];
  for (let i = 1; i < line.length; i++) out.push(out[i - 1]! + distM(line[i - 1]!, line[i]!));
  return out;
}

export const lengthM = (line: LatLngTuple[]): number => cumulative(line).at(-1) ?? 0;

export interface Sample { p: LatLngTuple; m: number; heading: number }

/** 경로를 stepM 간격의 점으로 나눈다. heading은 진행 방향(라디안). */
export function resample(line: LatLngTuple[], stepM: number): Sample[] {
  if (line.length < 2) return line.map((p) => ({ p, m: 0, heading: 0 }));
  const cum = cumulative(line);
  const total = cum.at(-1)!;
  const out: Sample[] = [];
  let i = 0;
  const at = (m: number): Sample => {
    while (i < line.length - 2 && cum[i + 1]! <= m) i++;
    const a = line[i]!;
    const b = line[i + 1]!;
    const seg = cum[i + 1]! - cum[i]!;
    const t = seg === 0 ? 0 : Math.min(1, (m - cum[i]!) / seg);
    const v = projector(a)(b);
    return { p: [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t], m, heading: Math.atan2(v.y, v.x) };
  };
  for (let m = 0; m < total; m += stepM) out.push(at(m));
  out.push(at(total));
  return out;
}

export function pointAt(line: LatLngTuple[], m: number): LatLngTuple {
  const cum = cumulative(line);
  for (let i = 1; i < line.length; i++) {
    if (cum[i]! >= m) {
      const seg = cum[i]! - cum[i - 1]!;
      const t = seg === 0 ? 0 : Math.max(0, (m - cum[i - 1]!) / seg);
      const a = line[i - 1]!;
      const b = line[i]!;
      return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
    }
  }
  return line.at(-1)!;
}

export interface Run { startM: number; endM: number; polyline: LatLngTuple[] }

const STEP_M = 10;
const PARALLEL_RAD = Math.PI / 6; // 30도

/**
 * line이 road를 따라 겹쳐 가는 구간을 찾는다.
 * 가까이 있어도 방향이 다르면(수직 교차 등) 겹침으로 보지 않는다.
 */
export function overlapRuns(line: LatLngTuple[], road: LatLngTuple[], withinM = 30, minRunM = 50): Run[] {
  if (line.length < 2 || road.length < 2) return [];
  const proj = projector(line[0]!);
  const segs = road.slice(1).map((b, i) => {
    const a = proj(road[i]!);
    const c = proj(b);
    return { a, b: c, heading: Math.atan2(c.y - a.y, c.x - a.x) };
  });
  const runs: Run[] = [];
  let cur: Sample[] = [];
  const flush = () => {
    if (cur.length > 1 && cur.at(-1)!.m - cur[0]!.m >= minRunM) {
      runs.push({ startM: cur[0]!.m, endM: cur.at(-1)!.m, polyline: cur.map((s) => s.p) });
    }
    cur = [];
  };
  for (const s of resample(line, STEP_M)) {
    const p = proj(s.p);
    const along = segs.some((g) => {
      if (pointToSegment(p, g.a, g.b) > withinM) return false;
      const d = Math.abs(Math.sin(s.heading - g.heading)); // 왕복 방향을 구분하지 않음
      return d <= Math.sin(PARALLEL_RAD);
    });
    if (along) cur.push(s);
    else flush();
  }
  flush();
  return runs;
}
