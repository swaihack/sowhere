import type {
  JudgeRequest, JudgeResponse, LocationInput, Preset, Region, ScenarioState, Target, Verdict,
} from "../../contracts";
import { getScenarios, getState } from "../scenario";
import { InputError } from "./errors";
import { coordToRegion } from "./kakao";
import { cardOf, sortCards, verdictOf } from "./rules";

const PRESET_RANGE_M = 3000;

export function haversineM(a: { lat: number; lng: number }, b: { lat: number; lng: number }): number {
  const rad = Math.PI / 180;
  const h =
    Math.sin(((b.lat - a.lat) * rad) / 2) ** 2 +
    Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin(((b.lng - a.lng) * rad) / 2) ** 2;
  return 2 * 6371000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** 시작 전에는 상태에 Preset이 없으므로 시나리오 정의에서 가져온다. */
export function currentPresets(): Preset[] {
  const { presets } = getState();
  return presets.length ? presets : (getScenarios()[0]?.presets ?? []);
}

export type Located =
  | { kind: "preset"; preset: Preset; lat: number; lng: number }
  | { kind: "coord"; lat: number; lng: number };

export function parseLocation(loc: LocationInput, presets: Preset[] = currentPresets()): Located {
  if (loc.usePreset !== undefined && loc.usePreset !== null) {
    const preset = presets.find((p) => p.id === loc.usePreset);
    if (!preset) throw new InputError("없는 기준 위치입니다 (usePreset)");
    return { kind: "preset", preset, lat: preset.lat, lng: preset.lng };
  }
  const { lat, lng } = loc;
  if (typeof lat !== "number" || typeof lng !== "number" || !(Math.abs(lat) <= 90) || !(Math.abs(lng) <= 180)) {
    throw new InputError("lat, lng 또는 usePreset이 필요합니다");
  }
  return { kind: "coord", lat, lng };
}

export async function resolveRegion(
  loc: LocationInput, presets: Preset[] = currentPresets(),
): Promise<Pick<JudgeResponse, "region" | "basePresetId">> {
  const at = parseLocation(loc, presets);
  if (at.kind === "preset") {
    return { region: { ...at.preset.region, source: "PRESET" }, basePresetId: at.preset.id };
  }
  const near = presets
    .map((p) => ({ p, d: haversineM(at, p) }))
    .filter((x) => x.d <= PRESET_RANGE_M)
    .sort((a, b) => a.d - b.d)[0]?.p;
  const basePresetId = near?.id ?? null;
  const found = await coordToRegion(at.lat, at.lng);
  if (found) return { region: { ...found, source: "KAKAO" }, basePresetId };
  if (near) return { region: { ...near.region, source: "PRESET" }, basePresetId };
  return { region: { sigungu: null, eupmyeon: null, ri: null, source: "NONE" }, basePresetId };
}

export function judgeRegion(
  region: JudgeResponse["region"], basePresetId: string | null, state: ScenarioState,
): JudgeResponse {
  const cards = sortCards(state.alerts.map((a) => cardOf(a, region, state.alerts)), state.alerts);
  const first = cards[0];
  return {
    stateVersion: state.version,
    region,
    basePresetId,
    cards,
    primaryAlertId: first && (first.badge === "NOW" || first.badge === "CHECK") ? first.alertId : null,
  };
}

export async function judge(req: JudgeRequest, state: ScenarioState): Promise<JudgeResponse> {
  const { region, basePresetId } = await resolveRegion(req);
  return judgeRegion(region, basePresetId, state);
}

export function verdictOfTargets(targets: Target[], region: Region): Verdict {
  return verdictOf(targets, region);
}
