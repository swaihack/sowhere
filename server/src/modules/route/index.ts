// AI 대피 내비게이션. 길은 길찾기 API가 만들고, 위험한 길은 규칙이 거르고, AI는 남은 길에서 고른다.
// 정본: docs/API_SPEC.md §7
import { createHash } from "node:crypto";
import type {
  FallbackRoute, LatLngTuple, NavRoute, RoadCondition, RouteNoticeCode, RouteRequest, RouteResponse, ScenarioState, Shelter, TravelMode,
} from "../../contracts";
import { chooseRoute } from "../ai";
import type { RouteChoice, RouteChoiceInput } from "../ai/types";
import { judgeRegion, parseLocation, resolveRegion } from "../judge";
import { InputError, StateError } from "../judge/errors";
import { getScenarios } from "../scenario";
import { baseRoutes, backtrackRatio, detourRoutes, fallbackRoutes, kakaoApi, type RouteApi } from "./candidates";
import { replayApi } from "./replay";
import { congestion, isFull, occupancyPct, sameRoute } from "./cost";
import { alternativeShelters, arrivedPlace, officialPlace, shelterOf } from "./destination";
import { distM, overlapRuns } from "./geo";
import { findJoints, type Joint } from "./joints";
import { ARRIVED_M, checkedReason, noticeText, templateReason, type Facts } from "./reason";
import { MAX_WALK_M, inHazard, isSafe } from "./safety";
import type { FetchResult, RawRoute } from "./types";

const TOTAL_MS = 12_000;
const AI_MS = 5_500;
const RECOMBINE_MS = 3_200;
const RESERVE_MS = 300; // 응답을 만드는 시간

export interface RouteDeps {
  api: RouteApi;
  choose: typeof chooseRoute;
  saved: (scenarioId: string | null) => FallbackRoute[]; // 길찾기 API 장애 때 쓰는 저장 경로
  totalMs?: number;
}

const defaultDeps: RouteDeps = {
  // 시연은 녹음한 응답을 쓴다. 실제 길찾기는 ROUTE_API=kakao.
  api: process.env.ROUTE_API === "kakao" ? kakaoApi : replayApi(),
  choose: chooseRoute,
  saved: (id) => getScenarios().find((s) => s.id === id)?.fallbackRoutes ?? [],
};

interface Candidate { nav: NavRoute; facts: Facts; exactMin: number }

export async function findRoute(
  req: RouteRequest, state: ScenarioState, deps: RouteDeps = defaultDeps,
): Promise<RouteResponse> {
  const started = Date.now();
  const left = () => (deps.totalMs ?? TOTAL_MS) - (Date.now() - started);
  const api = withDeadline(deps.api, left);
  const timed = { ...deps, api };
  if (req.mode !== "WALK" && req.mode !== "CAR") throw new InputError("mode는 WALK 또는 CAR입니다");
  if (state.stageIndex < 0) throw new StateError("시나리오가 아직 시작되지 않았습니다");
  const at = parseLocation(req, state.presets);

  const from: LatLngTuple = [at.lat, at.lng];
  const startsInHazard = inHazard(from, state.hazards);
  const { region, basePresetId } = await resolveRegion(req, state.presets);
  const place = officialPlace(judgeRegion(region, basePresetId, state), state) ?? arrivedPlace(from, state);
  const official = place ? shelterOf(place, state) : null;
  const codes: RouteNoticeCode[] = [];

  let cands: Candidate[] = [];
  if (!official) codes.push("NO_OFFICIAL");
  else if (isFull(official, state.occupancies)) codes.push("OFFICIAL_FULL");
  else {
    const found = await safeCandidates(timed, req.mode, from, official, state);
    cands = found.cands;
    if (!cands.length) codes.push(found.tooFar ? "WALK_TOO_FAR" : "OFFICIAL_UNREACHABLE");
  }

  const isAlternative = !cands.length;
  if (isAlternative) {
    const shelters = alternativeShelters(from, req.mode, region, place, state);
    const found = await Promise.all(shelters.map((s) => safeCandidates(timed, req.mode, from, s, state)));
    cands = found.flatMap((f) => f.cands);
  }
  cands.sort(byRule);
  cands = cands.slice(0, 5);
  cands.forEach((c, i) => (c.nav.id = `C${i + 1}`));

  const base = {
    stateVersion: state.version, mode: req.mode, official: place, computedAt: new Date().toISOString(),
  };
  if (!cands.length) {
    codes.push("NO_SAFE_ROUTE");
    return {
      ...base, status: "NO_SAFE_ROUTE", destination: null, isAlternative: false,
      notices: notices(codes, official), route: null, others: [], reason: noticeText("NO_SAFE_ROUTE", null),
      decidedBy: "RULE", startsInHazard,
    };
  }

  let picked = cands[0]!;
  let decidedBy: RouteResponse["decidedBy"] = "RULE";
  let reason = templateReason(picked.facts, cands.map((c) => c.facts));
  if (cands.length > 1) {
    const joints = findJoints(cands.map((c) => ({ ...c.nav })));
    const wait = Math.min(AI_MS, left() - 500);
    const choice = wait > 500 ? await askAi(deps.choose, req, from, state, cands, joints, wait) : null;
    const result = choice && (await applyChoice(choice, cands, joints, api, from, state, left));
    if (result) {
      picked = result;
      decidedBy = "AI";
      reason = checkedReason(choice.reason, picked.facts, [...cands.map((c) => c.facts), picked.facts], state.shelters);
    }
  }

  return {
    ...base, status: "OK", destination: picked.facts.shelter, isAlternative,
    notices: notices(codes, official), route: picked.nav,
    others: cands.filter((c) => c !== picked).slice(0, 2).map((c) => c.nav),
    reason, decidedBy, startsInHazard,
  };
}

const byRule = (a: Candidate, b: Candidate) =>
  a.nav.durationMin - b.nav.durationMin ||
  (b.nav.hazardClearanceM ?? Infinity) - (a.nav.hazardClearanceM ?? Infinity) ||
  a.exactMin - b.exactMin;

const notices = (codes: RouteNoticeCode[], official: Shelter | null) =>
  codes.map((code) => ({ code, text: noticeText(code, official) }));

function evaluate(
  raw: RawRoute, mode: TravelMode, from: LatLngTuple, shelter: Shelter, state: ScenarioState,
): Candidate | null {
  // 이미 무효가 된 문자의 통제는 반영하지 않는다.
  const controls = state.alerts
    .flatMap((a) => a.instructions)
    .flatMap((i) => (i.status === "ACTIVE" && i.roadControl ? [i.roadControl] : []));
  const safe = isSafe(raw, from, [shelter.lat, shelter.lng], mode, state.hazards, state.roadConditions, controls);
  if (!safe.ok) return null;
  const jam = mode === "CAR" ? congestion(raw, state.roadConditions) : { delaySec: 0, parts: [], congestedM: 0 };
  const exactMin = (raw.durationSec + jam.delaySec) / 60;
  const durationMin = Math.max(1, Math.round(exactMin));
  const distanceM = Math.round(raw.distanceM);
  return {
    exactMin,
    nav: {
      id: "", mode, placeId: shelter.id, distanceM, durationMin, polyline: raw.polyline, congested: jam.parts,
      hazardClearanceM: safe.clearanceM, recombined: false, source: raw.source,
    },
    facts: {
      shelter, durationMin, distanceM, congestedM: jam.congestedM, hazardClearanceM: safe.clearanceM,
      occupancyPct: occupancyPct(shelter, state.occupancies),
    },
  };
}

/** 거의 같은 길은 먼저 도착하는 쪽만 남긴다. 안전 검사를 통과한 후보에만 쓴다. */
function distinct(cands: Candidate[]): Candidate[] {
  const out: Candidate[] = [];
  for (const c of [...cands].sort(byRule)) {
    if (!out.some((k) => sameRoute(k.nav.polyline, c.nav.polyline))) out.push(c);
  }
  return out;
}

/** 길찾기 API는 출발지와 목적지가 거의 같으면 경로를 주지 않는다. */
function arrivedRoute(from: LatLngTuple, to: LatLngTuple): RawRoute {
  const distanceM = distM(from, to);
  return { polyline: [from, to], distanceM, durationSec: distanceM, roads: [], source: "FALLBACK" };
}

/** 남은 시간이 지나면 호출 실패로 처리해 전체 제한 시간을 지킨다. */
function withDeadline(api: RouteApi, left: () => number): RouteApi {
  const limit = async (call: () => Promise<FetchResult>): Promise<FetchResult> => {
    const failed: FetchResult = { routes: [], tooFar: false, failed: true };
    const ms = left() - RESERVE_MS;
    if (ms <= 0) return failed;
    let timer: NodeJS.Timeout | undefined;
    try {
      return await Promise.race([call(), new Promise<FetchResult>((r) => (timer = setTimeout(() => r(failed), ms)))]);
    } finally {
      clearTimeout(timer);
    }
  };
  return { car: (...a) => limit(() => api.car(...a)), walk: (...a) => limit(() => api.walk(...a)) };
}

async function safeCandidates(
  { api, saved }: RouteDeps, mode: TravelMode, from: LatLngTuple, shelter: Shelter, state: ScenarioState,
): Promise<{ cands: Candidate[]; tooFar: boolean }> {
  const to: LatLngTuple = [shelter.lat, shelter.lng];
  const check = (rs: RawRoute[], known: Candidate[] = []) =>
    distinct([...known, ...rs.flatMap((r) => evaluate(r, mode, from, shelter, state) ?? [])]);
  // 위험 구역 안의 피난처로는 어떤 길도 안내하지 않으므로 호출하지 않는다.
  if (inHazard(to, state.hazards)) return { cands: [], tooFar: false };
  if (distM(from, to) <= ARRIVED_M) return { cands: check([arrivedRoute(from, to)]), tooFar: false };
  // 직선거리부터 한도를 넘으면 걸어서 갈 수 없으므로 호출하지 않는다.
  if (mode === "WALK" && distM(from, to) > MAX_WALK_M) return { cands: [], tooFar: true };

  const savedRoutes = () => fallbackRoutes(saved(state.scenarioId), state.presets, mode, from, shelter.id);
  const first = await baseRoutes(api, mode, from, to);
  if (first.failed) {
    return { cands: check(savedRoutes()), tooFar: false };
  }
  const tooFar =
    mode === "WALK" &&
    (first.routes.length ? first.routes.every((r) => r.distanceM > MAX_WALK_M) : first.tooFar);
  if (tooFar) return { cands: [], tooFar };

  let cands = check(first.routes);
  const jams = mode === "CAR" ? sharedJams(cands, state.roadConditions) : [];
  if (first.routes.length && (jams.length || cands.length < (mode === "CAR" ? 2 : 1))) {
    const detours = await detourRoutes(api, mode, from, to, first.routes, state.hazards, jams);
    cands = check(detours.routes, cands);
    // 옆길을 찾다가 호출이 실패해 막히는 길만 남았으면 저장 경로도 후보로 본다.
    if (detours.incomplete && jams.length && sharedJams(cands, state.roadConditions).length) cands = check(savedRoutes(), cands);
  }
  return { cands, tooFar: false };
}

/** 안전한 후보가 모두 지나는 정체 구간. 비켜 갈 길이 없으면 고를 것도 없으므로 옆길을 더 찾는다. */
function sharedJams(cands: Candidate[], conditions: RoadCondition[]): RoadCondition[] {
  if (!cands.length) return [];
  return conditions.filter(
    (c) => c.kind === "CONGESTED" && c.polyline.length >= 2 && cands.every((k) => overlapRuns(k.nav.polyline, c.polyline).length > 0),
  );
}

async function askAi(
  choose: typeof chooseRoute, req: RouteRequest, from: LatLngTuple, state: ScenarioState,
  cands: Candidate[], joints: Joint[], waitMs: number,
): Promise<RouteChoice | null> {
  // 실시간 교통으로 몇 초씩 바뀌어도 같은 상황이면 캐시가 맞도록 값을 뭉뚱그린다.
  const shape = cands.map((c) => [c.nav.placeId, Math.round(c.nav.distanceM / 300), Math.round(c.nav.durationMin / 5), c.facts.congestedM >= 100,
    Math.round((c.nav.hazardClearanceM ?? -300) / 300)]);
  const origin = req.usePreset ?? from.map((v) => v.toFixed(3)).join(",");
  const hash = createHash("sha1").update(JSON.stringify(shape)).digest("hex").slice(0, 12);
  const input: RouteChoiceInput = {
    cacheKey: [state.scenarioId, state.stageIndex, origin, req.mode, hash].join(":"),
    mode: req.mode,
    candidates: cands.map((c) => ({
      id: c.nav.id, placeName: { ko: c.facts.shelter.name, en: c.facts.shelter.nameEn }, distanceM: c.nav.distanceM,
      durationMin: c.nav.durationMin, congestedM: c.facts.congestedM, hazardClearanceM: c.nav.hazardClearanceM,
      occupancyPct: c.facts.occupancyPct,
    })),
    joints: joints.map(({ via: _via, ...j }) => j),
  };
  let timer: NodeJS.Timeout | undefined;
  try {
    return await Promise.race([
      choose(input, { skipCache: req.retry === true }),
      new Promise<null>((resolve) => (timer = setTimeout(() => resolve(null), waitMs))),
    ]);
  } catch (e) {
    console.error("[route] AI 선택 실패:", e instanceof Error ? e.name : "unknown");
    return null;
  } finally {
    clearTimeout(timer);
  }
}

const SLOWER_MIN = 3;

/** 같은 피난처로 가면서 a가 몇 분 더 빠르고, 막힘과 위험 구역 거리도 b보다 나쁘지 않다. */
const clearlyBetter = (a: Candidate, b: Candidate) =>
  a.nav.placeId === b.nav.placeId &&
  b.nav.durationMin - a.nav.durationMin >= SLOWER_MIN &&
  a.facts.congestedM <= b.facts.congestedM &&
  (a.nav.hazardClearanceM ?? Infinity) >= (b.nav.hazardClearanceM ?? Infinity);

/** AI 답을 검증해 적용한다. 쓸 수 없으면 null (규칙 결과 사용) */
async function applyChoice(
  choice: RouteChoice, cands: Candidate[], joints: Joint[], api: RouteApi,
  from: LatLngTuple, state: ScenarioState, left: () => number,
): Promise<Candidate | null> {
  if (!choice.reason) return null;
  if (choice.action === "SELECT") {
    const chosen = cands.find((c) => c.nav.id === choice.candidateId);
    return chosen && !cands.some((c) => clearlyBetter(c, chosen)) ? chosen : null;
  }
  if (choice.action !== "RECOMBINE") return null;
  const joint = joints.find((j) => j.id === choice.jointId && j.firstId === choice.firstId && j.secondId === choice.secondId);
  const first = joint && cands.find((c) => c.nav.id === joint.firstId);
  if (!joint || !first || left() < RECOMBINE_MS) return null;

  const { shelter } = first.facts;
  const { mode } = first.nav;
  const to: LatLngTuple = [shelter.lat, shelter.lng];
  const res = mode === "CAR" ? await api.car(from, to, { via: joint.via }) : await api.walk(from, to, { via: joint.via });
  const made = res.routes
    .filter((r) => backtrackRatio(r.polyline) <= 0.1)
    .flatMap((r) => evaluate(r, mode, from, shelter, state) ?? [])[0];
  if (!made || made.exactMin >= cands[0]!.exactMin) return null;
  made.nav.id = "C0";
  made.nav.recombined = true;
  return made;
}

