import { setTimeout as sleep } from "node:timers/promises";
import type OpenAI from "openai";
import { aiState } from "./state";

export type Message = OpenAI.ChatCompletionMessageParam;
export type Complete = (messages: Message[], opts: {
  maxTokens: number; timeoutMs: number; wait: boolean;
}) => Promise<string>;

const WINDOW_MS = 60_000;
const SPACING_MS = 13_000;

export class LimitError extends Error {}
export class ConfigurationError extends Error {}
export class TimeoutError extends Error {}

interface LimiterState { calls: number[]; nextWarmAt: number; cooldownUntil: number }
interface LimiterDeps {
  now: () => number;
  sleep: (ms: number) => Promise<unknown>;
  rpm: () => number;
  state: LimiterState;
}

async function reserve(wait: boolean, deps: LimiterDeps) {
  const { state } = deps;
  for (;;) {
    const now = deps.now();
    state.calls = state.calls.filter((time) => time > now - WINDOW_MS);
    // Leave two slots for interactive calls whenever the provider quota permits it.
    const rpm = deps.rpm();
    const cap = wait ? Math.max(1, rpm - 2) : rpm;
    const release = state.calls.length >= cap
      ? state.calls[state.calls.length - cap]! + WINDOW_MS
      : now;
    const next = Math.max(release, state.cooldownUntil, wait ? state.nextWarmAt : now);
    if (next <= now) {
      state.calls.push(now);
      if (wait) state.nextWarmAt = now + Math.min(SPACING_MS, Math.ceil(WINDOW_MS / cap));
      return;
    }
    if (!wait) throw new LimitError("Cerebras call limit reached");
    await deps.sleep(next - now);
  }
}

export function createCompleter(
  send: (messages: Message[], maxTokens: number, signal: AbortSignal) => Promise<string>,
  deps: LimiterDeps,
): Complete {
  return async (messages, opts) => {
    for (let attempt = 0; ; attempt += 1) {
      await reserve(opts.wait, deps);
      const controller = new AbortController();
      let timer: ReturnType<typeof setTimeout> | undefined;
      try {
        const deadline = new Promise<never>((_, reject) => {
          timer = setTimeout(() => {
            reject(new TimeoutError("Cerebras request timed out"));
            controller.abort();
          }, opts.timeoutMs);
        });
        return await Promise.race([send(messages, opts.maxTokens, controller.signal), deadline]);
      } catch (err) {
        if (typeof err !== "object" || err === null || !("status" in err) || err.status !== 429) throw err;
        deps.state.cooldownUntil = Math.max(deps.state.cooldownUntil, deps.now() + SPACING_MS);
        if (!opts.wait || attempt > 0) throw new LimitError("Cerebras returned HTTP 429");
      } finally {
        clearTimeout(timer);
      }
    }
  };
}

export const complete: Complete = async (messages, opts) => {
  const apiKey = process.env.CEREBRAS_API_KEY?.trim();
  const model = process.env.CEREBRAS_MODEL?.trim();
  if (!apiKey || !model) throw new ConfigurationError("Cerebras is not configured");
  const rpm = Number(process.env.CEREBRAS_RPM ?? 5);
  const limited = createCompleter(async (request, maxTokens, signal) => {
    const { default: Client } = await import("openai");
    signal.throwIfAborted();
    const client = new Client({ apiKey, baseURL: "https://api.cerebras.ai/v1", maxRetries: 0 });
    const result = await client.chat.completions.create({
      model, messages: request, temperature: 0.2, max_completion_tokens: maxTokens,
      // Qwen은 기본값이면 생각 과정에 토큰을 다 써서 답이 비어 온다.
      ...(model.startsWith("qwen") ? { reasoning_effort: "none" as const } : {}),
    }, { signal });
    const content = result.choices[0]?.message.content;
    if (typeof content !== "string" || !content.trim()) throw new Error("Empty Cerebras response");
    return content;
  }, { state: aiState(), now: Date.now, sleep, rpm: () => Number.isSafeInteger(rpm) && rpm > 0 ? rpm : 5 });
  return limited(messages, opts);
};
