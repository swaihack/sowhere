import type { ControlRequest } from "../../../contracts";
import { DemoApiError, OPTIONS, readObject, requireControl, respond } from "../../../lib/demo-http";
import { getScenarios, getState } from "../../../modules/scenario";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    requireControl(request);
    const { action, scenarioId } = await readObject<ControlRequest>(request);
    if (action === "NEXT") throw new DemoApiError("CONFLICT", "시나리오를 먼저 시작하세요.");
    if (action === "START" && getScenarios().some(({ id }) => id === scenarioId)) {
      throw new DemoApiError("INTERNAL", "시나리오 시작 기능을 준비 중입니다.", 501);
    }
    if (action === "RESET") return { state: getState(), push: null };
    throw new DemoApiError("BAD_REQUEST", "제어 명령과 시나리오를 확인하세요.");
  });
}
