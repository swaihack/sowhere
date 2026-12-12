import type { ChatRequest, ChatResponse } from "../../../contracts";
import { DemoApiError, OPTIONS, readObject, respond } from "../../../lib/demo-http";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    const { lang, messages } = await readObject<ChatRequest>(request);
    if ((lang !== "ko" && lang !== "en") || !Array.isArray(messages) ||
        messages.length < 1 || messages.length > 10 || messages.at(-1)?.role !== "user" ||
        messages.some((item) => !item || (item.role !== "user" && item.role !== "assistant") ||
          typeof item.content !== "string" || item.content.length > 500)) {
      throw new DemoApiError("BAD_REQUEST", "상담 요청 형식을 확인하세요.");
    }
    return {
      reply: lang === "en" ? "There are no active alerts." : "현재 발령된 재난문자가 없습니다.",
      source: "FALLBACK",
      referencedAlertIds: [],
    } satisfies ChatResponse;
  });
}
