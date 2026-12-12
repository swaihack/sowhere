import type { Alert, Scenario } from "../../contracts";
import { createAlertAnalyzer } from "./alerts";
import { complete } from "./cerebras";
import { createRouteChooser } from "./route-choice";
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
