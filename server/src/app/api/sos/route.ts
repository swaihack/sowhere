import type { SosCreateRequest } from "../../../contracts";
import { OPTIONS, readObject, respond } from "../../../lib/demo-http";
import { createSos } from "../../../modules/sos";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function POST(request: Request): Promise<Response> {
  return respond(async () => createSos(await readObject<SosCreateRequest>(request)));
}
