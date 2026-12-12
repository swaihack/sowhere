import type { ExtractResponse, Region } from "../../contracts";
import { placeNamesIn } from "../judge/names";
import { verdictOf } from "../judge/rules";
import { ALERT_SYSTEM, parseExtraction } from "./alerts";
import type { Complete } from "./cerebras";
import { parseJson } from "./validation";

type ParsedResult = Omit<ExtractResponse, "validation">;
const EMPTY: ParsedResult = { extraction: null, verdicts: [] };

/** 심사용 즉석 추출. 결과를 저장하지 않으므로 같은 문자도 매번 새로 읽는다. */
export function createExtractor(call: Complete) {
  return async function extract(text: string, region: Region | null): Promise<ParsedResult> {
    try {
      const content = JSON.stringify({
        sender: "안동시", recipientSigungu: ["안동시"], placeNames: placeNamesIn(text), text,
      });
      const answer = await call([{ role: "system", content: ALERT_SYSTEM }, { role: "user", content }], {
        maxTokens: 1000, timeoutMs: 20_000, wait: false,
      });
      const parsed = parseExtraction(parseJson(answer), text);
      if (!parsed) return EMPTY;
      return {
        extraction: { source: "AI", ...parsed, matchesReviewed: null },
        verdicts: region ? parsed.instructions.map(({ targets }) => verdictOf(targets, region)) : [],
      };
    } catch {
      return EMPTY;
    }
  };
}
