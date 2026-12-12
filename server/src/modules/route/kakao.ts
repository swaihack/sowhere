// Kakao 자동차·도보 길찾기 호출. x=경도, y=위도이므로 [lat, lng]로 바꿔서 내보낸다.
import type { LatLngTuple } from "../../contracts";
import type { FetchResult, RawRoute, RoadPart } from "./types";

const TIMEOUT_MS = 3000;
const xy = ([lat, lng]: LatLngTuple) => `${lng.toFixed(6)},${lat.toFixed(6)}`;

/** parse가 던지는 오류(예상과 다른 응답 형식)도 호출 실패로 본다. */
async function call<T, R>(url: string, label: string, parse: (json: T) => R): Promise<R | null> {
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
    return parse((await res.json()) as T);
  } catch (e) {
    console.error(`[route] kakao ${label}:`, e instanceof Error ? e.name : "unknown");
    return null;
  }
}

function finite(n: number): number {
  if (typeof n !== "number" || !Number.isFinite(n)) throw new TypeError("숫자가 아닌 값");
  return n;
}

function dedupePoints(line: LatLngTuple[]): LatLngTuple[] {
  return line.filter((p, i) => i === 0 || p[0] !== line[i - 1]![0] || p[1] !== line[i - 1]![1]);
}

interface CarResponse {
  routes: {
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
  const routes = await call(`https://apis-navi.kakaomobility.com/v1/directions?${q}`, "car", parseCar);
  return { routes: routes ?? [], tooFar: false, failed: !routes };
}

function parseCar(json: CarResponse): RawRoute[] {
  const routes: RawRoute[] = [];
  for (const r of json.routes) {
    if (r.result_code !== 0 || !r.summary) continue;
    const roads: RoadPart[] = (r.sections ?? []).flatMap((s) => s.roads ?? []).map((road) => {
      const polyline: LatLngTuple[] = [];
      for (let i = 0; i + 1 < road.vertexes.length; i += 2) polyline.push([finite(road.vertexes[i + 1]!), finite(road.vertexes[i]!)]);
      return { polyline, distanceM: finite(road.distance), speedKmh: road.traffic_speed > 0 ? road.traffic_speed : null };
    });
    const polyline = dedupePoints(roads.flatMap((x) => x.polyline));
    if (polyline.length < 2) continue;
    routes.push({ polyline, roads, distanceM: finite(r.summary.distance), durationSec: finite(r.summary.duration), source: "KAKAO" });
  }
  return routes;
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
  const result = await call(`https://dapi.kakao.com/v2/routing/walk?${q}`, "walk", parseWalk);
  return result ?? { routes: [], tooFar: false, failed: true };
}

function parseWalk(json: WalkResponse): FetchResult {
  if (typeof json.status !== "string") throw new TypeError("status 없음");
  if (json.status !== "OK" || !json.route) {
    return { routes: [], tooFar: json.status === "TOO_FAR_AWAY", failed: false };
  }
  const polyline = dedupePoints(
    json.route.legs.flatMap((l) =>
      l.steps.flatMap((s) => s.path.points.map(([x, y]): LatLngTuple => [finite(y), finite(x)])),
    ),
  );
  if (polyline.length < 2) return { routes: [], tooFar: false, failed: false };
  const { totalDistance, totalTime } = json.route.properties;
  return {
    routes: [{ polyline, roads: [], distanceM: finite(totalDistance), durationSec: finite(totalTime), source: "KAKAO" }],
    tooFar: false, failed: false,
  };
}
