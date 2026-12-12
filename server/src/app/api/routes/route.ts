import type { RouteRequest } from "../../../contracts";
import { handlePost, preflight } from "../../../modules/judge/http";
import { findRoute } from "../../../modules/route";
import { getState } from "../../../modules/scenario";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export const OPTIONS = preflight;

export function POST(req: Request): Promise<Response> {
  return handlePost<RouteRequest>(req, (body) => findRoute(body, getState()));
}
