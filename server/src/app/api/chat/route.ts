import type { ChatRequest } from "../../../contracts";
import { DemoApiError, OPTIONS, readObject, respond } from "../../../lib/demo-http";
import { chat } from "../../../modules/ai";
import { getState } from "../../../modules/scenario";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    const body = await readObject<ChatRequest>(request);
    const { lang, messages } = body;
    if ((lang !== "ko" && lang !== "en") || !Array.isArray(messages) ||
        messages.length < 1 || messages.length > 10 || messages.at(-1)?.role !== "user" ||
        messages.some((item) => !item || (item.role !== "user" && item.role !== "assistant") ||
          typeof item.content !== "string" || item.content.length > 500)) {
      throw new DemoApiError("BAD_REQUEST", "상담 요청 형식을 확인하세요.");
    }
    return chat(body, getState());
  });
}
