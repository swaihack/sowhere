// devices·judge·routes API 공통 처리 (CORS, JSON 해석, 오류 응답)
import type { ApiError } from "../../contracts";
import { InputError, StateError } from "./errors";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PATCH, OPTIONS",
  "Access-Control-Allow-Headers": "content-type, x-control-token, x-sos-key, ngrok-skip-browser-warning",
};

export function preflight(): Response {
  return new Response(null, { status: 204, headers: CORS });
}

function fail(status: number, code: ApiError["error"]["code"], message: string): Response {
  return Response.json({ error: { code, message } } satisfies ApiError, { status, headers: CORS });
}

/** 본문을 읽어 handler에 넘긴다. 필드 검증은 각 모듈이 InputError로 처리한다. */
export async function handlePost<T>(req: Request, handler: (body: T) => Promise<unknown>): Promise<Response> {
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return fail(400, "BAD_REQUEST", "JSON 본문이 필요합니다");
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return fail(400, "BAD_REQUEST", "JSON 객체가 필요합니다");
  }
  try {
    return Response.json(await handler(body as T), { headers: CORS });
  } catch (e) {
    if (e instanceof InputError) return fail(400, "BAD_REQUEST", e.message);
    if (e instanceof StateError) return fail(409, "CONFLICT", e.message);
    console.error("[api]", e);
    return fail(500, "INTERNAL", "서버 오류가 발생했습니다");
  }
}
