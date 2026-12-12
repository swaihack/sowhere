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

/** 선까지의 최단 거리를 빠르게 찾는 격자. withinM보다 먼 점은 null */
export class LineIndex {
  private readonly cells = new Map<string, { a: XY; b: XY; m: number; heading: number }[]>();
  private readonly size: number;
  constructor(line: LatLngTuple[], private readonly withinM: number, private readonly proj: (p: LatLngTuple) => XY) {
    this.size = Math.max(withinM, 50);
    const pts = line.map(proj);
    let m = 0;
    for (let i = 1; i < pts.length; i++) {
      const a = pts[i - 1]!;
      const b = pts[i]!;
      const len = dist(a, b);
      const heading = Math.atan2(b.y - a.y, b.x - a.x);
      const n = Math.max(1, Math.ceil(len / 200));
      for (let k = 0; k < n; k++) {
        const at = (t: number): XY => ({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
        this.add({ a: at(k / n), b: at((k + 1) / n), m: m + (len * k) / n, heading });
      }
      m += len;
    }
  }

  private add(seg: { a: XY; b: XY; m: number; heading: number }) {
    const c = (v: number) => Math.floor(v / this.size);
    const w = this.withinM;
    for (let x = c(Math.min(seg.a.x, seg.b.x) - w); x <= c(Math.max(seg.a.x, seg.b.x) + w); x++) {
      for (let y = c(Math.min(seg.a.y, seg.b.y) - w); y <= c(Math.max(seg.a.y, seg.b.y) + w); y++) {
        const key = `${x},${y}`;
        const list = this.cells.get(key);
        if (list) list.push(seg);
        else this.cells.set(key, [seg]);
      }
    }
  }

  /** d = 거리, m = 선의 시작부터 가장 가까운 곳까지의 길이 */
  nearest(point: LatLngTuple): { d: number; m: number; heading: number } | null {
    const p = this.proj(point);
    let best: { d: number; m: number; heading: number } | null = null;
    for (const s of this.cells.get(`${Math.floor(p.x / this.size)},${Math.floor(p.y / this.size)}`) ?? []) {
      const d = pointToSegment(p, s.a, s.b);
      if (d > this.withinM || (best && d >= best.d)) continue;
      const len = dist(s.a, s.b);
      const t = len === 0 ? 0 : ((p.x - s.a.x) * (s.b.x - s.a.x) + (p.y - s.a.y) * (s.b.y - s.a.y)) / (len * len);
      best = { d, m: s.m + Math.max(0, Math.min(1, t)) * len, heading: s.heading };
    }
    return best;
  }
}

const STEP_M = 10;
const PARALLEL_SIN = Math.sin(Math.PI / 6); // 30도
const CROSSING_MAX_M = 120; // 폭 60m(양쪽 30m)를 30도로 비스듬히 건널 때의 길이

/**
 * line이 road를 따라 겹쳐 가는 구간을 찾는다.
 * 굽은 길은 방향이 계속 바뀌므로 road를 따라 나아간 거리로 판단하고,
 * 짧게 스쳐 지나가는 교차만 방향을 함께 본다.
 */
export function overlapRuns(line: LatLngTuple[], road: LatLngTuple[], withinM = 30, minRunM = 50): Run[] {
  if (line.length < 2 || road.length < 2) return [];
  const index = new LineIndex(road, withinM, projector(line[0]!));
  const runs: Run[] = [];
  let cur: { s: Sample; m: number; parallel: boolean }[] = [];
  const flush = () => {
    const first = cur[0];
    const last = cur.at(-1);
    if (first && last) {
      const length = last.s.m - first.s.m;
      let lo = Infinity;
      let hi = -Infinity;
      let parallelM = 0;
      let parallelFrom: number | null = null;
      for (const c of cur) {
        lo = Math.min(lo, c.m);
        hi = Math.max(hi, c.m);
        parallelFrom = c.parallel ? (parallelFrom ?? c.s.m) : null;
        if (parallelFrom !== null) parallelM = Math.max(parallelM, c.s.m - parallelFrom);
      }
      if (parallelM >= minRunM || (length >= CROSSING_MAX_M && hi - lo >= minRunM)) {
        runs.push({ startM: first.s.m, endM: last.s.m, polyline: cur.map((c) => c.s.p) });
      }
    }
    cur = [];
  };
  for (const s of resample(line, STEP_M)) {
    const near = index.nearest(s.p);
    if (near) cur.push({ s, m: near.m, parallel: Math.abs(Math.sin(s.heading - near.heading)) <= PARALLEL_SIN });
    else flush();
  }
  flush();
  return runs;
}
