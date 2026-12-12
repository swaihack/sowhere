// 목적지 결정. 정본: docs/API_SPEC.md §7-1
import type { JudgeResponse, LatLngTuple, Place, Region, ScenarioState, Shelter, TravelMode } from "../../contracts";
import { verdictOf } from "../judge/rules";
import { isFull } from "./cost";
import { distM } from "./geo";
import { ARRIVED_M } from "./reason";
import { MAX_WALK_M, inHazard } from "./safety";

/** 공식 문자가 이 사용자에게 지정한 집결지 */
export function officialPlace(judged: JudgeResponse, state: ScenarioState): Place | null {
  for (const card of judged.cards) {
    if (card.badge !== "NOW" && card.badge !== "CHECK") continue;
    const place = state.alerts
      .find((a) => a.id === card.alertId)
      ?.instructions.find((i) => i.id === card.instructionId)?.destination;
    if (place) return place;
  }
  return null;
}

/** 대상 지역을 벗어나 이미 유효한 집결지에 도착했으면 그곳. 대상이 아니라는 이유로 "길 없음"이 나오지 않게 한다. */
export function arrivedPlace(from: LatLngTuple, state: ScenarioState): Place | null {
  for (const i of state.alerts.flatMap((a) => a.instructions)) {
    if (i.status === "ACTIVE" && i.destination && distM(from, [i.destination.lat, i.destination.lng]) <= ARRIVED_M) return i.destination;
  }
  return null;
}

export function shelterOf(place: Place, state: ScenarioState): Shelter {
  return state.shelters.find((s) => s.id === place.id) ?? { ...place, capacity: null, capacitySource: null, registered: false };
}

/** 이 사용자에게 무효가 된 집결지 (예: 대피장소 변경 전의 장소) */
function cancelledPlaceIds(region: Region, state: ScenarioState): Set<string> {
  const ids = new Set<string>();
  for (const i of state.alerts.flatMap((a) => a.instructions)) {
    if (i.status === "SUPERSEDED" && i.destination && verdictOf(i.targets, region) !== "NOT_TARGET") ids.add(i.destination.id);
  }
  return ids;
}

export function alternativeShelters(
  from: LatLngTuple, mode: TravelMode, region: Region, official: Place | null, state: ScenarioState,
): Shelter[] {
  const cancelled = cancelledPlaceIds(region, state);
  return state.shelters
    .filter((s) => s.registered && s.id !== official?.id && !cancelled.has(s.id))
    .filter((s) => !isFull(s, state.occupancies) && !inHazard([s.lat, s.lng], state.hazards))
    .map((s) => ({ s, d: distM(from, [s.lat, s.lng]) }))
    .filter((x) => mode === "CAR" || x.d <= MAX_WALK_M)
    .sort((a, b) => a.d - b.d)
    .slice(0, 2)
    .map((x) => x.s);
}
