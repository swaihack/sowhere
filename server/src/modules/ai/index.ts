import type {
  Alert, ChatRequest, ChatResponse, ExtractRequest, ExtractResponse, Scenario, ScenarioState,
} from "../../contracts";
import { currentPresets, parseLocation } from "../judge";
import { createAlertAnalyzer } from "./alerts";
import { complete } from "./cerebras";
import { createChat } from "./chat";
import { createExtractor } from "./extract";
import { createRouteChooser } from "./route-choice";
import { reviewExtraction } from "./review";
import { aiState } from "./state";
import type { RouteChoice, RouteChoiceInput } from "./types";

export function getAlertAi(alert: Alert) {
  return createAlertAnalyzer(aiState().alerts, complete).getAlertAi(alert);
}

export function prewarmAlerts(scenarios: Scenario[]): Promise<void> {
  const state = aiState();
  return (state.warming ??= createAlertAnalyzer(state.alerts, complete).prewarmAlerts(scenarios).finally(() => {
    delete state.warming;
  }));
}

export function chooseRoute(input: RouteChoiceInput, opts: { skipCache: boolean }): Promise<RouteChoice | null> {
  return createRouteChooser(aiState().routes, complete)(input, opts);
}

export function chat(req: ChatRequest, state: ScenarioState): Promise<ChatResponse> {
  return createChat(complete)(req, state);
}

export async function extract({ text, usePreset }: ExtractRequest): Promise<ExtractResponse> {
  const at = usePreset === undefined ? null : parseLocation({ usePreset }, currentPresets());
  const result = await createExtractor(complete)(text, at?.kind === "preset" ? at.preset.region : null);
  return { ...result, validation: reviewExtraction(text, result.extraction) };
}
