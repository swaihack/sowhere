import type { SosControlRequest } from "../../../../contracts";
import { OPTIONS, readObject, requireControl, respond } from "../../../../lib/demo-http";
import { controlSos, listSos } from "../../../../modules/sos";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

export function GET(request: Request): Promise<Response> {
  return respond(() => {
    requireControl(request);
    return listSos();
  });
}

export function POST(request: Request): Promise<Response> {
  return respond(async () => {
    requireControl(request);
    return { sos: controlSos(await readObject<SosControlRequest>(request)) };
  });
}
