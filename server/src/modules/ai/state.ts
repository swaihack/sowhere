import { readFileSync } from "node:fs";
import { rename, rm, writeFile } from "node:fs/promises";
import { randomUUID } from "node:crypto";
import { resolve } from "node:path";
import { isObject } from "./validation";

const MAX_ENTRIES = 256;

/** Best-effort cache: unavailable or damaged disk storage must not break an API response. */
export class JsonCache {
  private entries?: Map<string, unknown>;
  private pending = Promise.resolve();

  constructor(private readonly path: string) {}

  private load() {
    if (!this.entries) {
      this.entries = new Map();
      try {
        const data: unknown = JSON.parse(readFileSync(this.path, "utf8"));
        if (isObject(data)) this.entries = new Map(Object.entries(data).slice(-MAX_ENTRIES));
      } catch { /* A cache miss. */ }
    }
    return this.entries;
  }

  get(key: string): unknown { return this.load().get(key); }

  set(key: string, value: unknown): Promise<void> {
    const entries = this.load();
    entries.delete(key);
    entries.set(key, value);
    if (entries.size > MAX_ENTRIES) entries.delete(entries.keys().next().value!);
    // Serialize snapshots so concurrent updates cannot replace a newer snapshot with an older one.
    const snapshot = JSON.stringify(Object.fromEntries(entries));
    this.pending = this.pending.then(async () => {
      const tmp = `${this.path}.${randomUUID()}.tmp`;
      try {
        await writeFile(tmp, snapshot, { flag: "wx", mode: 0o600 });
        await rename(tmp, this.path);
      } catch {
        await rm(tmp, { force: true }).catch(() => undefined);
      }
    });
    return this.pending;
  }
}

interface AiState {
  calls: number[];
  nextWarmAt: number;
  cooldownUntil: number;
  alerts: JsonCache;
  routes: JsonCache;
  warming?: Promise<void>;
}

export function aiState(): AiState {
  const host = globalThis as typeof globalThis & { __sowhere_ai?: AiState };
  return (host.__sowhere_ai ??= {
    calls: [], nextWarmAt: 0, cooldownUntil: 0,
    alerts: new JsonCache(resolve("data/summary-cache.json")),
    routes: new JsonCache(resolve("data/route-choice-cache.json")),
  });
}
