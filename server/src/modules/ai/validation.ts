export function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export function nonEmpty(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

/** Accept plain JSON, fenced JSON and a leading reasoning block emitted by some models. */
export function parseJson(content: string): unknown {
  const text = content.trim().replace(/^<think>[\s\S]*?<\/think>\s*/i, "").trim();
  const fence = /^```(?:json)?\s*\n([\s\S]*?)\n```$/i.exec(text);
  return JSON.parse(fence?.[1] ?? text) as unknown;
}

export function textWithin(value: unknown, limit: number): string | null {
  if (!nonEmpty(value)) return null;
  return Array.from(value.trim()).length <= limit ? value.trim() : null;
}
