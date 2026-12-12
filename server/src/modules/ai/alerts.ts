import { createHash } from "node:crypto";
import type {
  Action, Alert, ExtractedInstruction, Extraction, LocalizedText, Mode, Scenario, Target,
} from "../../contracts";
import { ConfigurationError, LimitError, type Complete } from "./cerebras";
import type { JsonCache } from "./state";
import { isObject, nonEmpty, parseJson, textWithin } from "./validation";
import { placeNamesIn } from "../judge/names";
import prompt from "./alert-prompt.json";

const PROMPT_VERSION = prompt.version;
export const ALERT_SYSTEM = prompt.lines.join("\n");

const ACTIONS: Action[] = ["EVACUATE", "GATHER", "STAY_INDOOR", "AVOID_ROAD", "LIFT", "INFO"];
const MODES: Mode[] = ["명령", "권고", "안내"];
type AlertAi = { summary: LocalizedText; source: "AI" | "FALLBACK"; extraction: Extraction | null };
type Parts = { summary: LocalizedText | null; extraction: Extraction | null };

function hash(alert: Alert) {
  return createHash("sha1").update(JSON.stringify([PROMPT_VERSION, alert.text, alert.sender, alert.recipientSigungu])).digest("hex");
}

function validateSummary(value: unknown, alert: Alert): LocalizedText | null {
  if (!isObject(value)) return null;
  const ko = textWithin(value.ko, 120);
  const en = textWithin(value.en, 300);
  if (!ko || !en) return null;
  const names = alert.instructions.flatMap(({ destination }) => destination ? [destination.name] : []);
  return names.every((name) => ko.includes(name) && en.includes(name)) ? { ko, en } : null;
}

function target(value: unknown): Target | null {
  if (!isObject(value)) return null;
  const { sigungu, eupmyeon, ri, riNumbered } = value;
  if (!nonEmpty(sigungu) || !(eupmyeon === null || nonEmpty(eupmyeon)) || !(ri === null || nonEmpty(ri)) ||
      typeof riNumbered !== "boolean" || (eupmyeon === null && ri !== null) || (riNumbered && ri === null)) return null;
  // 모델이 "업1리"를 그대로 남기면 업리 주민이 "대상 아님"이 된다. 번호를 떼고 표시만 남긴다.
  const name = ri?.trim() ?? null;
  const plain = name?.replace(/\s*\d+리$/, "리") ?? null;
  return { sigungu: sigungu.trim(), eupmyeon: eupmyeon?.trim() ?? null, ri: plain, riNumbered: riNumbered || plain !== name };
}

function instruction(value: unknown, text: string): ExtractedInstruction | null {
  if (!isObject(value)) return null;
  const { action, mode, destinationName, destinationVague, evidence } = value;
  const parsedAction = ACTIONS.find((item) => item === action);
  const parsedMode = MODES.find((item) => item === mode);
  if (!parsedAction || !parsedMode || !nonEmpty(evidence) || !text.includes(evidence) ||
      typeof destinationVague !== "boolean" ||
      !(destinationName === null || (nonEmpty(destinationName) && text.includes(destinationName) && !destinationVague)) ||
      !Array.isArray(value.targets) || !Array.isArray(value.targetGroups)) return null;
  const targets: Target[] = [];
  for (const item of value.targets) {
    const found = target(item);
    if (!found) return null;
    targets.push(found);
  }
  const targetGroups: string[] = [];
  for (const group of value.targetGroups) {
    if (!nonEmpty(group)) return null;
    targetGroups.push(group.trim());
  }
  return { targets, targetGroups, action: parsedAction, mode: parsedMode, destinationName, destinationVague, evidence };
}

function canonical(value: Omit<ExtractedInstruction, "evidence">) {
  const targets = value.targets.map((t) => JSON.stringify([t.sigungu, t.eupmyeon, t.ri, t.riNumbered])).sort();
  return JSON.stringify([value.action, value.mode, value.destinationName, value.destinationVague, targets, [...value.targetGroups].sort()]);
}

/** 형식과 원문 근거만 확인한다. 검수 정답과의 비교는 하지 않는다. */
export function parseExtraction(value: unknown, text: string): Pick<Extraction, "instructions" | "isCorrection"> | null {
  if (!isObject(value) || typeof value.isCorrection !== "boolean" || !Array.isArray(value.instructions)) return null;
  const instructions: ExtractedInstruction[] = [];
  for (const raw of value.instructions) {
    const result = instruction(raw, text);
    if (!result) return null;
    instructions.push(result);
  }
  return { instructions, isCorrection: value.isCorrection };
}

function validateExtraction(value: unknown, alert: Alert): Extraction | null {
  const parsed = parseExtraction(value, alert.text);
  if (!parsed || (!parsed.instructions.length && alert.instructions.length > 0)) return null;
  const { instructions, isCorrection } = parsed;
  const actual = instructions.map(canonical).sort();
  const expected = alert.instructions.map((item) => canonical({ ...item, destinationName: item.destination?.name ?? null })).sort();
  const matchesReviewed = isCorrection === alert.isCorrection && actual.length === expected.length &&
    actual.every((entry, i) => entry === expected[i]);
  return { source: "AI", instructions, isCorrection, matchesReviewed };
}

function cachedParts(cache: JsonCache, alert: Alert): Parts {
  const value = cache.get(alert.id);
  if (!isObject(value) || value.hash !== hash(alert)) return { summary: null, extraction: null };
  return { summary: validateSummary(value.summary, alert), extraction: validateExtraction(value.extraction, alert) };
}

const options = { maxTokens: 1500, timeoutMs: 20_000, wait: true };

export function createAlertAnalyzer(cache: JsonCache, call: Complete, log: (line: string) => void = console.info) {
  function getAlertAi(alert: Alert): AlertAi {
    const { summary, extraction } = cachedParts(cache, alert);
    return { summary: summary ?? alert.summaryFallback, source: summary ? "AI" : "FALLBACK", extraction };
  }

  async function prewarmAlerts(scenarios: Scenario[]): Promise<void> {
    const items = scenarios.flatMap((scenario) => scenario.stages.map(({ alert }) => ({ scenario, alert })));
    let summaries = 0;
    let extractions = 0;
    let configured = true;
    for (const [i, { scenario, alert }] of items.entries()) {
      const parts = cachedParts(cache, alert);
      if (configured && (!parts.summary || !parts.extraction)) {
        const names = new Map([...scenario.presets, ...scenario.shelters].map(({ name, nameEn }) => [name, nameEn]));
        for (const { destination } of alert.instructions) {
          if (destination) names.set(destination.name, destination.nameEn);
        }
        for (const [ko, en] of placeNamesIn(alert.text)) names.set(ko, en);
        const content = JSON.stringify({ sender: alert.sender, recipientSigungu: alert.recipientSigungu, placeNames: [...names], text: alert.text });
        for (let attempt = 0; attempt < 2; attempt += 1) {
          try {
            const result = parseJson(await call([{ role: "system", content: ALERT_SYSTEM }, { role: "user", content }], options));
            if (isObject(result)) {
              parts.summary ??= validateSummary(result.summary, alert);
              parts.extraction ??= validateExtraction(result, alert);
            }
          } catch (error) {
            if (error instanceof ConfigurationError || (isObject(error) && (error.status === 401 || error.status === 403))) {
              configured = false;
            }
            // HTTP 429 already has its own retry policy. Don't retry configuration/authentication failures.
            if (!configured || error instanceof LimitError) break;
          }
          if (parts.summary && parts.extraction) break;
        }
        if (parts.summary || parts.extraction) await cache.set(alert.id, { hash: hash(alert), ...parts });
      }
      if (parts.summary) summaries += 1;
      if (parts.extraction) extractions += 1;
      log(`[ai] prewarm ${i + 1}/${items.length} ${alert.id} ${parts.summary && parts.extraction ? "ok" : parts.summary || parts.extraction ? "partial" : "fallback"}`);
    }
    log(`[ai] prewarm done ${items.length}/${items.length} (summary=${summaries} extraction=${extractions})`);
  }

  return { getAlertAi, prewarmAlerts };
}
