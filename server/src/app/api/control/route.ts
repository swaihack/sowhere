import type { ControlRequest } from "../../../contracts";
import { OPTIONS, readObject, requireControl, respond } from "../../../lib/demo-http";
import { control } from "../../../modules/scenario";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    requireControl(request);
    return control(await readObject<ControlRequest>(request));
  });
}
