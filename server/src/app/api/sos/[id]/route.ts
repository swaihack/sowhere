import type { SosPatchRequest } from "../../../../contracts";
import { OPTIONS, readObject, respond } from "../../../../lib/demo-http";
import { getSos, patchSos } from "../../../../modules/sos";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export { OPTIONS };

type Context = { params: Promise<{ id: string }> };

export function GET(request: Request, context: Context): Promise<Response> {
  return respond(async () => ({ sos: getSos((await context.params).id, request.headers.get("x-sos-key") ?? "") }));
}

export function PATCH(request: Request, context: Context): Promise<Response> {
  return respond(async () => {
    const { id } = await context.params;
    const body = await readObject<SosPatchRequest>(request);
    return { sos: patchSos(id, request.headers.get("x-sos-key") ?? "", body) };
  });
}
