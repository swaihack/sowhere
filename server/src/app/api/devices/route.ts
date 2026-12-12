import type { DeviceRegisterRequest, DeviceRegisterResponse } from "../../../contracts";
import { handlePost, preflight } from "../../../modules/judge/http";
import { registerDevice } from "../../../modules/push";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export const OPTIONS = preflight;

export function POST(req: Request): Promise<Response> {
  return handlePost<DeviceRegisterRequest>(req, async (body): Promise<DeviceRegisterResponse> => ({ ok: true, devices: await registerDevice(body) }));
}
