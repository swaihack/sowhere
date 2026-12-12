import { OPTIONS, respond } from "../../../lib/demo-http";
import { getState } from "../../../modules/scenario";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function GET(): Promise<Response> {
  return respond(getState);
}
