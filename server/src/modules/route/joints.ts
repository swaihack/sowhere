// 두 후보를 이어 붙일 수 있는 지점 계산. 정본: docs/API_SPEC.md §7-5
import type { LatLngTuple } from "../../contracts";
import { distM, lengthM, pointAt, projector, resample } from "./geo";

export interface Joint {
  id: string;
  firstId: string;
  secondId: string;
  estimatedMin: number;
  via: LatLngTuple[]; // 앞 구간 중간, 갈아탈 곳, 뒤 구간 중간
}
export interface JointInput { id: string; placeId: string; polyline: LatLngTuple[]; durationMin: number }

const NEAR_M = 50;
const APART_M = 100;
const END_MARGIN_M = 300;

/** 떨어졌다가 다시 만나는 지점들: [a에서의 거리, b에서의 거리] */
function meetings(a: LatLngTuple[], b: LatLngTuple[]): { aM: number; bM: number; p: LatLngTuple }[] {
  const proj = projector(a[0]!);
  const bs = resample(b, 25).map((s) => ({ ...proj(s.p), m: s.m }));
  const total = lengthM(a);
  const out: { aM: number; bM: number; p: LatLngTuple }[] = [];
  let apart = false;
  for (const s of resample(a, 25)) {
    const p = proj(s.p);
    let near = { d: Infinity, m: 0 };
    for (const q of bs) {
      const d = Math.hypot(p.x - q.x, p.y - q.y);
      if (d < near.d) near = { d, m: q.m };
    }
    if (near.d > APART_M) apart = true;
    else if (apart && near.d <= NEAR_M) {
      apart = false;
      if (s.m > END_MARGIN_M && total - s.m > END_MARGIN_M) out.push({ aM: s.m, bM: near.m, p: s.p });
    }
  }
  return out;
}

export function findJoints(cands: JointInput[]): Joint[] {
  const out: Omit<Joint, "id">[] = [];
  for (const a of cands) {
    for (const b of cands) {
      if (a.id === b.id || a.placeId !== b.placeId) continue;
      const la = lengthM(a.polyline);
      const lb = lengthM(b.polyline);
      for (const m of meetings(a.polyline, b.polyline)) {
        // 만난 뒤에 다시 갈라지지 않으면 이어 붙여도 원래 경로와 같다.
        if (!divergesAfter(a.polyline, b.polyline, m.aM, m.bM)) continue;
        out.push({
          firstId: a.id, secondId: b.id,
          estimatedMin: Math.max(1, Math.round((m.aM / la) * a.durationMin + (1 - m.bM / lb) * b.durationMin)),
          via: [pointAt(a.polyline, m.aM / 2), m.p, pointAt(b.polyline, (m.bM + lb) / 2)],
        });
      }
    }
  }
  return out
    .sort((x, y) => x.estimatedMin - y.estimatedMin)
    .slice(0, 5)
    .map((j, i) => ({ ...j, id: `J${i + 1}` }));
}

function divergesAfter(a: LatLngTuple[], b: LatLngTuple[], aM: number, bM: number): boolean {
  const rest = resample(b, 50).filter((s) => s.m > bM);
  const as = resample(a, 50).filter((s) => s.m > aM);
  return rest.some((s) => as.every((q) => distM(s.p, q.p) > APART_M));
}
