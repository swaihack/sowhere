import type { ExtractRequest, ExtractResponse } from "../../../contracts";
import { DemoApiError, OPTIONS, readObject, requireControl, respond } from "../../../lib/demo-http";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    requireControl(request);
    const { text } = await readObject<ExtractRequest>(request);
    if (typeof text !== "string" || !text.trim() || text.length > 1000) {
      throw new DemoApiError("BAD_REQUEST", "재난문자 원문을 1~1000자로 입력하세요.");
    }
    return { extraction: null, verdicts: [] } satisfies ExtractResponse;
  });
}
