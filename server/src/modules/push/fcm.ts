import fs from "node:fs";
import path from "node:path";
import { cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getMessaging, type Message } from "firebase-admin/messaging";

const APP_NAME = "sowhere";
const TIMEOUT_MS = 10_000;
const DEAD_TOKEN = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
]);

function getFcmApp(): App {
  const ready = getApps().find((a) => a.name === APP_NAME);
  if (ready) return ready;
  const file = process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
  if (!file) throw new Error("FIREBASE_SERVICE_ACCOUNT_PATH가 없습니다");
  const sa = JSON.parse(fs.readFileSync(path.resolve(file), "utf-8"));
  return initializeApp({ credential: cert(sa) }, APP_NAME);
}

export interface DeliveryResult { sent: number; failed: number; deadTokens: string[] }

/** FCM 발송. 어떤 오류도 던지지 않는다 (단계 발령이 푸시 때문에 멈추면 안 됨). */
export async function deliver(messages: Message[]): Promise<DeliveryResult> {
  const out: DeliveryResult = { sent: 0, failed: 0, deadTokens: [] };
  for (let i = 0; i < messages.length; i += 500) {
    const batch = messages.slice(i, i + 500);
    let timer: NodeJS.Timeout | undefined;
    try {
      const res = await Promise.race([
        getMessaging(getFcmApp()).sendEach(batch),
        new Promise<never>((_, reject) => {
          timer = setTimeout(() => reject(new Error("FCM 응답 시간 초과")), TIMEOUT_MS);
        }),
      ]);
      out.sent += res.successCount;
      out.failed += res.failureCount;
      res.responses.forEach((r, n) => {
        if (r.success) return;
        const code = r.error?.code ?? "unknown";
        console.error(`[push] 발송 실패: ${code}`);
        const m = batch[n];
        if (DEAD_TOKEN.has(code) && m && "token" in m) out.deadTokens.push(m.token);
      });
    } catch (e) {
      // 시간 초과면 실제로는 전달됐을 수 있지만 확인할 수 없으므로 실패로 센다.
      console.error("[push]", e instanceof Error ? e.message : e);
      out.failed += batch.length;
    } finally {
      clearTimeout(timer);
    }
  }
  return out;
}
