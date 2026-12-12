import { OPTIONS, pending, requireControl, respond } from "../../../../lib/demo-http";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function GET(request: Request): Promise<Response> {
  return respond(() => {
    requireControl(request);
    return { items: [] };
  });
}

export function POST(request: Request): Promise<Response> {
  return pending("가상 관제 제어 기능을 준비 중입니다.", request);
}
