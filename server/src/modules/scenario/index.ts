import type { AlertView, ControlRequest, ControlResponse, Scenario, ScenarioState, Stage } from "../../contracts";
import wildfire from "../../../data/scenarios/wildfire.json";
import { DemoApiError } from "../../lib/demo-http";
import { getSocketServer } from "../../lib/demo-socket";
import { getAlertAi } from "../ai";
import { countDevices, sendAlertPush } from "../push";
import { resetSos } from "../sos";

// JSON imports infer coordinates as arrays. The scenario tests check the repository data.
const scenarios: Scenario[] = [wildfire as unknown as Scenario];
const available = scenarios.map(({ id, title, stages }) => ({ id, title, stageLabels: stages.map(({ label }) => label) }));

function initialState(version: number): ScenarioState {
  return {
    version,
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
    available,
    stats: { sockets: 0, devices: 0 },
    updatedAt: new Date().toISOString(),
  };
}

interface ScenarioStore {
  state: ScenarioState;
  queue: Promise<void>;
}

function store(): ScenarioStore {
  const globals = globalThis as typeof globalThis & { __sowhere_scenario?: ScenarioStore };
  return (globals.__sowhere_scenario ??= { state: initialState(0), queue: Promise.resolve() });
}

export class ControlError extends DemoApiError {
  constructor(code: "BAD_REQUEST" | "CONFLICT", message: string) {
    super(code, message);
  }
}

export function getScenarios(): Scenario[] {
  return structuredClone(scenarios);
}

export function getState(): ScenarioState {
  return structuredClone({
    ...store().state,
    stats: { sockets: getSocketServer()?.engine.clientsCount ?? 0, devices: countDevices() },
  });
}

function supersede(alert: AlertView, stage: Stage): AlertView {
  const instructions = alert.instructions.map((instruction) =>
    stage.alert.supersedes.includes(instruction.id) && instruction.status === "ACTIVE"
      ? { ...instruction, status: "SUPERSEDED" as const, supersededByAlertId: stage.id }
      : instruction,
  );
  const active = instructions.filter(({ status }) => status === "ACTIVE").length;
  const status = active === 0 ? "PAST" : active === instructions.length ? "ACTIVE" : "PARTIAL";
  return { ...alert, instructions, status };
}

async function issueStage(scenario: Scenario, index: number, previous: ScenarioState): Promise<ControlResponse> {
  const stage = scenario.stages[index];
  const ai = getAlertAi(stage.alert);
  const issuedAt = new Date().toISOString();
  const alert: AlertView = {
    ...stage.alert,
    instructions: stage.alert.instructions.map((instruction) => ({
      ...instruction,
      status: "ACTIVE",
      supersededByAlertId: null,
    })),
    status: "ACTIVE",
    issuedAt,
    summary: ai.summary,
    summarySource: ai.source,
    extraction: ai.extraction,
    validation: ai.validation,
  };
  store().state = {
    ...previous,
    version: previous.version + 1,
    scenarioId: scenario.id,
    scenarioTitle: scenario.title,
    stageIndex: index,
    totalStages: scenario.stages.length,
    nextStageLabel: scenario.stages[index + 1]?.label ?? null,
    alerts: [alert, ...previous.alerts.map((old) => supersede(old, stage))],
    presets: scenario.presets,
    shelters: scenario.shelters,
    hazards: stage.hazards,
    roadConditions: stage.roadConditions,
    occupancies: stage.occupancies,
    updatedAt: issuedAt,
  };
  const state = getState();
  getSocketServer()?.emit("scenario:update", state);
  const push = stage.push ? await sendAlertPush(state.alerts[0], state) : null;
  console.info(`[control] ${scenario.id} ${stage.id}`, push);
  return { state, push };
}

async function applyControl(req: ControlRequest): Promise<ControlResponse> {
  const current = store().state;
  switch (req.action) {
    case "RESET": {
      resetSos();
      store().state = initialState(current.version + 1);
      const state = getState();
      getSocketServer()?.emit("scenario:update", state);
      console.info("[control] RESET");
      return { state, push: null };
    }
    case "START": {
      const scenario = scenarios.find(({ id }) => id === req.scenarioId);
      if (!scenario) throw new ControlError("BAD_REQUEST", "유효한 시나리오를 선택하세요.");
      resetSos();
      return issueStage(scenario, 0, initialState(current.version));
    }
    case "NEXT": {
      const scenario = scenarios.find(({ id }) => id === current.scenarioId);
      if (!scenario) throw new ControlError("CONFLICT", "시나리오를 먼저 시작하세요.");
      const next = current.stageIndex + 1;
      if (!scenario.stages[next]) throw new ControlError("CONFLICT", "이미 마지막 단계입니다.");
      return issueStage(scenario, next, current);
    }
    default:
      throw new ControlError("BAD_REQUEST", "지원하지 않는 제어 명령입니다.");
  }
}

export function control(req: ControlRequest): Promise<ControlResponse> {
  const current = store();
  const result = current.queue.then(() => applyControl(req));
  current.queue = result.then(() => undefined, () => undefined);
  return result;
}
