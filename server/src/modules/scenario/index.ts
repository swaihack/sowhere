import type { Scenario, ScenarioState } from "../../contracts";
import wildfire from "../../../data/scenarios/wildfire.json";
import { getSocketServer } from "../../lib/demo-socket";
import { countDevices } from "../push";

// JSON imports infer coordinates as arrays. The scenario tests check the repository data.
const scenarios: Scenario[] = [wildfire as unknown as Scenario];
const available = scenarios.map(({ id, title, stages }) => ({
  id,
  title,
  stageLabels: stages.map(({ label }) => label),
}));
const initializedAt = new Date().toISOString();

export function getScenarios(): Scenario[] {
  return structuredClone(scenarios);
}

export function getState(): ScenarioState {
  return {
    version: 0,
    scenarioId: null,
    scenarioTitle: null,
    stageIndex: -1,
    totalStages: 0,
    nextStageLabel: null,
    alerts: [],
    presets: [],
    shelters: [],
    hazards: [],
    roadConditions: [],
    occupancies: [],
    available: structuredClone(available),
    stats: { sockets: getSocketServer()?.engine.clientsCount ?? 0, devices: countDevices() },
    updatedAt: initializedAt,
  };
}
