import { timingSafeEqual } from "node:crypto";
import type { ApiError } from "../contracts";

type ErrorCode = ApiError["error"]["code"];

const statusOf: Record<ErrorCode, number> = {
  BAD_REQUEST: 400,
  UNAUTHORIZED: 401,
  NOT_FOUND: 404,
  CONFLICT: 409,
  INTERNAL: 500,
};

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PATCH, OPTIONS",
  "Access-Control-Allow-Headers": "content-type, x-control-token, x-sos-key, ngrok-skip-browser-warning",
  "Cache-Control": "no-store",
};

export class DemoApiError extends Error {
  constructor(public readonly code: ErrorCode, message: string, public readonly status = statusOf[code]) {
    super(message);
  }
}

export function keyMatches(expected: string | undefined, actual: unknown): boolean {
  if (!expected || typeof actual !== "string") return false;
  const left = Buffer.from(expected);
  const right = Buffer.from(actual);
  return left.length === right.length && timingSafeEqual(left, right);
}

export function requireControl(request: Request): void {
  if (!keyMatches(process.env.CONTROL_TOKEN, request.headers.get("x-control-token"))) {
    throw new DemoApiError("UNAUTHORIZED", "제어 토큰을 확인하세요.");
  }
}

export async function readObject<T>(request: Request): Promise<T> {
  const body: unknown = await request.json().catch(() => null);
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw new DemoApiError("BAD_REQUEST", "JSON 객체가 필요합니다.");
  }
  return body as T;
}

export function OPTIONS(): Response {
  return new Response(null, { status: 204, headers });
}

export async function respond(operation: () => unknown | Promise<unknown>): Promise<Response> {
  try {
    return Response.json(await operation(), { headers });
  } catch (error) {
    const known = error instanceof DemoApiError;
    const code = known ? error.code : "INTERNAL";
    if (!known) console.error("[demo-api] 요청 처리 실패");
    const body: ApiError = {
      error: { code, message: known ? error.message : "서버 오류가 발생했습니다." },
    };
    return Response.json(body, { status: known ? error.status : 500, headers });
  }
}

export function pending(message: string, request?: Request): Promise<Response> {
  return respond(() => {
    if (request) requireControl(request);
    throw new DemoApiError("INTERNAL", message, 501);
  });
}
