import type { ExtractRequest } from "../../../contracts";
import { DemoApiError, OPTIONS, readObject, requireControl, respond } from "../../../lib/demo-http";
import { extract } from "../../../modules/ai";
import { InputError } from "../../../modules/judge/errors";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    requireControl(request);
    const { text, usePreset } = await readObject<ExtractRequest>(request);
    if (typeof text !== "string" || !text.trim() || text.length > 1000) {
      throw new DemoApiError("BAD_REQUEST", "재난문자 원문을 1~1000자로 입력하세요.");
    }
    try {
      return await extract({ text, usePreset });
    } catch (error) {
      if (error instanceof InputError) throw new DemoApiError("BAD_REQUEST", error.message);
      throw error;
    }
  });
}
