import type { JudgeRequest } from "../../../contracts";
import { handlePost, preflight } from "../../../modules/judge/http";
import { judge } from "../../../modules/judge";
import { getState } from "../../../modules/scenario";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export const OPTIONS = preflight;

export function POST(req: Request): Promise<Response> {
  return handlePost<JudgeRequest>(req, (body) => judge(body, getState()));
}
