// Kakao 자동차·도보 길찾기 호출. x=경도, y=위도이므로 [lat, lng]로 바꿔서 내보낸다.
import type { LatLngTuple } from "../../contracts";
import type { FetchResult, RawRoute, RoadPart } from "./types";

const TIMEOUT_MS = 3000;
const xy = ([lat, lng]: LatLngTuple) => `${lng.toFixed(6)},${lat.toFixed(6)}`;

async function call<T>(url: string, label: string): Promise<T | null> {
  const key = process.env.KAKAO_REST_API_KEY;
  if (!key) return null;
  try {
    const res = await fetch(url, {
      headers: { Authorization: `KakaoAK ${key}` },
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    if (!res.ok) {
      console.error(`[route] kakao ${label} HTTP ${res.status}`);
      return null;
    }
    return (await res.json()) as T;
  } catch (e) {
    console.error(`[route] kakao ${label}:`, e instanceof Error ? e.name : "unknown");
    return null;
  }
}

function dedupePoints(line: LatLngTuple[]): LatLngTuple[] {
  return line.filter((p, i) => i === 0 || p[0] !== line[i - 1]![0] || p[1] !== line[i - 1]![1]);
}

interface CarResponse {
  routes?: {
    result_code: number;
    summary?: { distance: number; duration: number };
    sections?: { roads?: { distance: number; traffic_speed: number; vertexes: number[] }[] }[];
  }[];
}

export type CarPriority = "RECOMMEND" | "DISTANCE" | "MAIN_ROAD";

export async function carRoutes(
  from: LatLngTuple, to: LatLngTuple,
  o: { priority?: CarPriority; alternatives?: boolean; via?: LatLngTuple[] } = {},
): Promise<FetchResult> {
  const q = new URLSearchParams({
    origin: xy(from), destination: xy(to), priority: o.priority ?? "RECOMMEND",
    alternatives: String(o.alternatives ?? false), roadevent: "0",
  });
  if (o.via?.length) q.set("waypoints", o.via.map(xy).join("|"));
  const json = await call<CarResponse>(`https://apis-navi.kakaomobility.com/v1/directions?${q}`, "car");
  if (!json) return { routes: [], tooFar: false, failed: true };

  const routes: RawRoute[] = [];
  for (const r of json.routes ?? []) {
    if (r.result_code !== 0 || !r.summary) continue;
    const roads: RoadPart[] = (r.sections ?? []).flatMap((s) => s.roads ?? []).map((road) => {
      const polyline: LatLngTuple[] = [];
      for (let i = 0; i + 1 < road.vertexes.length; i += 2) polyline.push([road.vertexes[i + 1]!, road.vertexes[i]!]);
      return { polyline, distanceM: road.distance, speedKmh: road.traffic_speed > 0 ? road.traffic_speed : null };
    });
    const polyline = dedupePoints(roads.flatMap((x) => x.polyline));
    if (polyline.length < 2) continue;
    routes.push({ polyline, roads, distanceM: r.summary.distance, durationSec: r.summary.duration, source: "KAKAO" });
  }
  return { routes, tooFar: false, failed: false };
}

interface WalkResponse {
  status: string;
  route?: {
    properties: { totalDistance: number; totalTime: number };
    legs: { steps: { path: { points: [number, number][] } }[] }[];
  };
}

export type WalkMode = "BROAD_FIRST" | "SHORTEST" | "ACCESSIBLE";

export async function walkRoutes(
  from: LatLngTuple, to: LatLngTuple, o: { mode?: WalkMode; via?: LatLngTuple[] } = {},
): Promise<FetchResult> {
  const n = (v: number) => v.toFixed(6);
  const q = new URLSearchParams({
    start_x: n(from[1]), start_y: n(from[0]), end_x: n(to[1]), end_y: n(to[0]), route_mode: o.mode ?? "BROAD_FIRST",
  });
  if (o.via?.length) {
    q.set("via_x", o.via.map((v) => n(v[1])).join(","));
    q.set("via_y", o.via.map((v) => n(v[0])).join(","));
  }
  const json = await call<WalkResponse>(`https://dapi.kakao.com/v2/routing/walk?${q}`, "walk");
  if (!json) return { routes: [], tooFar: false, failed: true };
  if (json.status !== "OK" || !json.route) {
    return { routes: [], tooFar: json.status === "TOO_FAR_AWAY", failed: false };
  }
  const polyline = dedupePoints(
    json.route.legs.flatMap((l) => l.steps.flatMap((s) => s.path.points.map(([x, y]): LatLngTuple => [y, x]))),
  );
  if (polyline.length < 2) return { routes: [], tooFar: false, failed: false };
  const { totalDistance, totalTime } = json.route.properties;
  return {
    routes: [{ polyline, roads: [], distanceM: totalDistance, durationSec: totalTime, source: "KAKAO" }],
    tooFar: false, failed: false,
  };
}
