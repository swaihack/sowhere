import type { Message } from "firebase-admin/messaging";
import { RISK_ORDER } from "../../contracts";
import type {
  AlertView, DeviceRegisterRequest, JudgeResponse, Lang, PushResult, RiskLevel, ScenarioState,
} from "../../contracts";
import { judgeRegion, parseLocation, resolveRegion } from "../judge";
import { InputError } from "../judge/errors";
import { shouldPush } from "../judge/rules";
import { deliver } from "./fcm";
import { buildMessage } from "./message";

export interface Device {
  platform: "android" | "ios";
  deviceName: string | null;
  lang: Lang;
  riskThreshold: RiskLevel;
  region: JudgeResponse["region"]; // 좌표는 저장하지 않는다
  registeredAt: string;
}

interface PushStore { devices: Map<string, Device>; seq: Map<string, number> }

function store(): PushStore {
  const g = globalThis as typeof globalThis & { __sowhere_push?: PushStore };
  return (g.__sowhere_push ??= { devices: new Map(), seq: new Map() });
}

const NO_REGION: JudgeResponse["region"] = { sigungu: null, eupmyeon: null, ri: null, source: "NONE" };

export async function registerDevice(req: DeviceRegisterRequest): Promise<number> {
  if (typeof req.token !== "string" || !req.token.trim()) throw new InputError("token이 필요합니다");
  if (req.platform !== "android" && req.platform !== "ios") throw new InputError("platform은 android 또는 ios입니다");
  if (req.lang !== "ko" && req.lang !== "en") throw new InputError("lang은 ko 또는 en입니다");
  if (!RISK_ORDER.includes(req.riskThreshold)) throw new InputError("riskThreshold는 LOW, MEDIUM, HIGH 중 하나입니다");

  const hasLocation = req.usePreset != null || req.lat != null || req.lng != null;
  if (hasLocation) parseLocation(req); // 잘못된 요청은 저장된 값을 건드리기 전에 거부한다

  const { devices, seq } = store();
  const token = req.token.trim();
  // 같은 기기의 요청이 겹치면 마지막 요청만 남긴다 (행정구역 조회 시간이 서로 다를 수 있음).
  const mine = (seq.get(token) ?? 0) + 1;
  seq.set(token, mine);
  const save = (region: Device["region"]) =>
    devices.set(token, {
      platform: req.platform,
      deviceName: typeof req.deviceName === "string" ? req.deviceName.slice(0, 50) : null,
      lang: req.lang,
      riskThreshold: req.riskThreshold,
      region,
      registeredAt: new Date().toISOString(),
    });

  if (!hasLocation) save(NO_REGION);
  else {
    // 행정구역을 조회하는 동안 발령된 문자도 받도록 먼저 저장한다. 위치를 모르면 "확인 필요"로 취급된다.
    save(devices.get(token)?.region ?? NO_REGION);
    const { region } = await resolveRegion(req);
    if (seq.get(token) === mine) save(region);
  }
  return devices.size;
}

export function countDevices(): number {
  return store().devices.size;
}

/** 기기별로 보낼지 정하고 메시지를 만든다 (발송은 하지 않음) */
export function planPush(
  devices: Map<string, Device>, alert: AlertView, state: ScenarioState,
): { messages: Message[]; skipped: number } {
  const messages: Message[] = [];
  let skipped = 0;
  for (const [token, d] of devices) {
    const card = judgeRegion(d.region, null, state).cards.find((c) => c.alertId === alert.id);
    if (!card || !shouldPush(alert, d.region, d.riskThreshold)) skipped += 1;
    else messages.push(buildMessage(token, d.lang, alert, card, state));
  }
  return { messages, skipped };
}

export async function sendAlertPush(alert: AlertView, state: ScenarioState): Promise<PushResult> {
  const { devices, seq } = store();
  const { messages, skipped } = planPush(devices, alert, state);
  const { sent, failed, deadTokens } = messages.length
    ? await deliver(messages)
    : { sent: 0, failed: 0, deadTokens: [] };
  for (const t of deadTokens) {
    devices.delete(t);
    seq.delete(t);
  }
  console.log(`[push] ${alert.id} sent=${sent} failed=${failed} skipped=${skipped}`);
  return { sent, failed, skipped };
}
