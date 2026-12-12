import { DemoApiError, OPTIONS, respond } from "../../../../lib/demo-http";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

function missing(): Promise<Response> {
  return respond(() => {
    throw new DemoApiError("NOT_FOUND", "SOS 요청을 찾을 수 없습니다.");
  });
}

export { missing as GET, missing as PATCH };
