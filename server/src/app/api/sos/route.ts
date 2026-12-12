import { OPTIONS, pending } from "../../../lib/demo-http";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(): Promise<Response> {
  return pending("시연용 SOS 접수 기능을 준비 중입니다.");
}
