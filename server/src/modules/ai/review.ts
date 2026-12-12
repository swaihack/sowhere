import type { ReviewCheck as Check, ReviewField as Field, InstructionComparison as Comparison, ExtractionValidation, Alert, ExtractedInstruction, Extraction, Instruction } from "../../contracts";

type Item = ExtractedInstruction | Instruction;
// 값은 extraction.instructions[aiIndex]와 alert.instructions의 id로 조회한다.
// 지시문 근거는 원문에서 검증한 구절이며, 개별 필드의 정확성을 보장하지 않는다.
function values(item: Item) {
  return {
    targets: JSON.stringify(item.targets.map(t => JSON.stringify([t.sigungu, t.eupmyeon, t.ri, t.riNumbered])).sort()),
    targetGroups: JSON.stringify([...item.targetGroups].sort()),
    action: item.action,
    mode: item.mode,
    destinationName: "destinationName" in item ? item.destinationName : item.destination?.name ?? null,
    destinationVague: item.destinationVague,
  };
}

export function instructionKey(item: Item) {
  return JSON.stringify(values(item));
}

function check(equal: boolean): Check {
  return equal ? "MATCH" : "MISMATCH";
}

/** 검수된 시연과 정답 없는 즉석 입력을 구분한다. 위치 판정에는 사용하지 않는다. */
export function reviewExtraction(text: string, extraction: Extraction | null, reviewed?: Alert): ExtractionValidation {
  const ai = extraction?.instructions ?? [];
  const gold = reviewed?.instructions ?? [];
  const missing = !extraction || (!ai.length && (!reviewed || gold.length > 0));
  const unknown = missing || reviewed ? "UNRESOLVED" : "UNREVIEWED";
  const correction: Check = !missing && reviewed ? check(extraction.isCorrection === reviewed.isCorrection) : unknown;
  const pairs = new Map<number, Instruction>();
  const remaining = new Set(gold);
  // 먼저 같은 지시를 하나씩 소비한다. 순서와 무관하며 중복 개수는 유지한다.
  ai.forEach((item, index) => {
    const key = instructionKey(item);
    const match = [...remaining].find(candidate => instructionKey(candidate) === key);
    if (match) {
      pairs.set(index, match);
      remaining.delete(match);
    }
  });
  // 여러 지시가 있으면 양쪽에서 대상 지역이 유일할 때만 차이를 특정한다.
  const unmatched = ai.map((item, i) => pairs.has(i) ? null : values(item).targets);
  unmatched.forEach((key, i) => {
    if (!remaining.size || key === null) return;
    const single = ai.length === 1 && gold.length === 1;
    if (!single && (key === "[]" || unmatched.filter(k => k === key).length !== 1)) return;
    const matches = [...remaining].filter(item => single || values(item).targets === key);
    if (matches.length === 1) {
      pairs.set(i, matches[0]);
      remaining.delete(matches[0]);
    }
  });

  function compare(aiIndex: number | null, item?: Instruction): Comparison {
    const source = aiIndex === null ? null : ai[aiIndex];
    const a = source && values(source);
    const b = item && values(item);
    const field = (key: Field): Check => a && b ? check(a[key] === b[key]) : unknown;
    return {
      aiIndex, reviewedId: item?.id ?? null, evidence: source?.evidence ?? null,
      fields: {
        targets: field("targets"), targetGroups: field("targetGroups"), action: field("action"),
        mode: field("mode"), destinationName: field("destinationName"), destinationVague: field("destinationVague"),
      },
    };
  }
  const instructions = ai.map((_, i) => compare(i, pairs.get(i)));
  for (const item of remaining) instructions.push(compare(null, item));
  const unresolved = pairs.size !== ai.length || remaining.size > 0;
  const differs = correction === "MISMATCH" || instructions.some(row => Object.values(row.fields).includes("MISMATCH"));
  const status: Check | "FAILED" = missing ? "FAILED" : !reviewed ? "UNREVIEWED" :
    unresolved ? "UNRESOLVED" : differs ? "MISMATCH" : "MATCH";
  return {
    status, needsReview: status !== "MATCH", originalText: text,
    correctionSignal: /정정|변경/.test(text), correction, instructions,
  };
}
