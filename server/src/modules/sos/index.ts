import { randomUUID } from "node:crypto";
import type {
  Agency, LocationInput, Mobility, SosControlRequest, SosCreateRequest, SosCreateResponse,
  SosListResponse, SosPatchRequest, SosProfile, SosView,
} from "../../contracts";
import agenciesData from "../../../data/agencies.json";
import { DemoApiError, keyMatches } from "../../lib/demo-http";
import { getSocketServer } from "../../lib/demo-socket";
import { haversineM, judgeRegion, resolveRegion } from "../judge";
import { getScenarios, getState } from "../scenario";

const agencies = agenciesData as Agency[];
const abilities: Mobility[] = ["WHEELCHAIR", "WALK_DIFFICULT", "VISUAL", "HEARING", "OTHER"];

interface RecordEntry { sos: SosView; accessKey: string }
interface SosStore { records: Map<string, RecordEntry>; byRequest: Map<string, string> }

function store(): SosStore {
  const globals = globalThis as typeof globalThis & { __sowhere_sos?: SosStore };
  return (globals.__sowhere_sos ??= { records: new Map(), byRequest: new Map() });
}

export class SosError extends DemoApiError {
  constructor(code: "BAD_REQUEST" | "UNAUTHORIZED" | "NOT_FOUND" | "CONFLICT", message: string) {
    super(code, message);
  }
}

function invalid(message: string): never {
  throw new SosError("BAD_REQUEST", message);
}

function nonempty(value: unknown, limit?: number): value is string {
  return typeof value === "string" && value.trim().length > 0 && (limit === undefined || value.length <= limit);
}

function validateProfile(profile: SosProfile | undefined): SosProfile | null {
  if (profile === undefined) return null;
  if (!profile || typeof profile !== "object" ||
      !Array.isArray(profile.mobility) || !profile.mobility.every((value) => abilities.includes(value)) ||
      (profile.name !== undefined && typeof profile.name !== "string") ||
      (profile.note !== undefined && (typeof profile.note !== "string" || profile.note.length > 200)) ||
      (profile.companions !== undefined && (!Number.isSafeInteger(profile.companions) || profile.companions < 0))) {
    invalid("SOS 내 정보 형식을 확인하세요.");
  }
  const { name, mobility, companions, note } = profile;
  return { name, mobility: [...mobility], companions, note };
}

function coordinates(loc: LocationInput, presets: ReturnType<typeof getState>["presets"]) {
  if (loc.usePreset !== undefined) {
    const preset = presets.find(({ id }) => id === loc.usePreset);
    if (!preset) invalid("기준 위치를 확인하세요.");
    return { lat: preset.lat, lng: preset.lng };
  }
  const { lat, lng } = loc;
  if (lat === undefined && lng === undefined) return { lat: null, lng: null };
  if (typeof lat !== "number" || typeof lng !== "number" ||
      !(Math.abs(lat) <= 90) || !(Math.abs(lng) <= 180)) {
    invalid("위도와 경도를 확인하세요.");
  }
  return { lat, lng };
}

function lookup(id: string): RecordEntry {
  const entry = store().records.get(id);
  if (!entry) throw new SosError("NOT_FOUND", "SOS 요청을 찾을 수 없습니다.");
  return entry;
}

function owned(id: string, accessKey: string): RecordEntry {
  const entry = lookup(id);
  if (!keyMatches(entry.accessKey, accessKey)) {
    throw new SosError("UNAUTHORIZED", "SOS 접근 키를 확인하세요.");
  }
  return entry;
}

function notify(sos: SosView): void {
  getSocketServer()?.to("control").emit("sos:update", sos);
}

function save(entry: RecordEntry, next: Partial<SosView>): SosView {
  entry.sos = { ...entry.sos, ...next, updatedAt: new Date().toISOString() };
  notify(entry.sos);
  if (next.status) console.info(`[sos] ${entry.sos.id} ${next.status}`);
  return structuredClone(entry.sos);
}

async function fillRegion(entry: RecordEntry, location: LocationInput, state: ReturnType<typeof getState>, presets: typeof state.presets) {
  try {
    const { region, basePresetId } = await resolveRegion(location, presets);
    if (store().records.get(entry.sos.id) !== entry) return;
    const { cards } = judgeRegion(region, basePresetId, state);
    save(entry, {
      region: { sigungu: region.sigungu, eupmyeon: region.eupmyeon, ri: region.ri },
      alertIds: cards.filter(({ badge }) => badge === "NOW" || badge === "CHECK").map(({ alertId }) => alertId),
    });
  } catch {
    // 행정구역 조회와 별개로 접수는 유지한다.
  }
}

export function createSos(req: SosCreateRequest): SosCreateResponse {
  if (!nonempty(req.clientRequestId)) invalid("clientRequestId가 필요합니다.");
  const { records, byRequest } = store();
  const previous = byRequest.get(req.clientRequestId);
  if (previous) return structuredClone(lookup(previous));

  if (req.lang !== "ko" && req.lang !== "en") invalid("지원 언어는 ko 또는 en입니다.");
  if (req.mode !== undefined && req.mode !== "WALK" && req.mode !== "CAR") invalid("이동수단을 확인하세요.");
  if (req.accuracyM !== undefined && (!Number.isFinite(req.accuracyM) || req.accuracyM < 0)) {
    invalid("위치 정확도를 확인하세요.");
  }
  if (req.destinationPlaceId !== undefined && !nonempty(req.destinationPlaceId)) invalid("피난처 ID를 확인하세요.");
  const profile = validateProfile(req.profile);
  const state = getState();
  const presets = state.presets.length ? state.presets : getScenarios()[0]?.presets ?? [];
  const { lat, lng } = coordinates(req, presets);
  const now = new Date().toISOString();
  const sos: SosView = {
    id: randomUUID(),
    status: "SENT",
    lat, lng,
    accuracyM: req.accuracyM ?? null,
    region: { sigungu: null, eupmyeon: null, ri: null },
    lang: req.lang,
    mode: req.mode ?? null,
    destinationPlaceId: req.destinationPlaceId ?? null,
    alertIds: [],
    profile,
    messages: [],
    agency: null,
    cancelReason: null,
    createdAt: now,
    updatedAt: now,
  };
  const entry = { sos, accessKey: randomUUID() };
  records.set(sos.id, entry);
  byRequest.set(req.clientRequestId, sos.id);
  notify(sos);
  console.info(`[sos] ${sos.id} SENT`);
  if (lat !== null) {
    const location = { usePreset: req.usePreset, lat: req.lat, lng: req.lng };
    setImmediate(() => void fillRegion(entry, location, state, presets));
  }
  return structuredClone(entry);
}

export function getSos(id: string, accessKey: string): SosView {
  return structuredClone(owned(id, accessKey).sos);
}

export function patchSos(id: string, accessKey: string, req: SosPatchRequest): SosView {
  const entry = owned(id, accessKey);
  const { status, messages } = entry.sos;
  if (status === "CANCELLED" || status === "CLOSED") {
    throw new SosError("CONFLICT", "종료된 SOS는 변경할 수 없습니다.");
  }
  if (req.action === "CANCEL") {
    if (!nonempty(req.reason, 200)) invalid("취소 사유를 1~200자로 입력하세요.");
    return save(entry, { status: "CANCELLED", cancelReason: req.reason.trim() });
  }
  if (req.action === "MESSAGE") {
    if (!nonempty(req.text, 500) || (req.via !== "TEXT" && req.via !== "VOICE")) {
      invalid("현장 설명은 1~500자, 입력 방식은 TEXT 또는 VOICE여야 합니다.");
    }
    return save(entry, { messages: [...messages, { text: req.text.trim(), via: req.via, at: new Date().toISOString() }] });
  }
  return invalid("지원하지 않는 SOS 요청입니다.");
}

export function listSos(): SosListResponse {
  const items = [...store().records.values()].reverse().map(({ sos }) => {
    const { lat, lng } = sos;
    const nearestAgencies = lat === null || lng === null ? [] : agencies
      .filter(({ available }) => available)
      .map((agency) => ({ agency, distanceM: haversineM({ lat, lng }, agency) }))
      .sort((a, b) => a.distanceM - b.distanceM)
      .slice(0, 3);
    return { ...sos, nearestAgencies };
  });
  return structuredClone({ items });
}

export function controlSos(req: SosControlRequest): SosView {
  if (!nonempty(req.id)) invalid("SOS ID가 필요합니다.");
  const entry = lookup(req.id);
  const { status } = entry.sos;
  switch (req.action) {
    case "ACKNOWLEDGE":
      if (status === "SENT") return save(entry, { status: "ACKNOWLEDGED" });
      break;
    case "DISPATCH": {
      if (status !== "SENT" && status !== "ACKNOWLEDGED") break;
      const agency = agencies.find(({ id, available }) => id === req.agencyId && available);
      if (!agency) invalid("출동 가능한 가상 기관을 선택하세요.");
      return save(entry, { status: "DISPATCHED", agency });
    }
    case "CLOSE":
      if (status === "DISPATCHED") return save(entry, { status: "CLOSED" });
      break;
    default:
      return invalid("지원하지 않는 관제 요청입니다.");
  }
  throw new SosError("CONFLICT", "현재 상태에서 해당 동작을 할 수 없습니다.");
}

export function resetSos(): void {
  store().records.clear();
  store().byRequest.clear();
  getSocketServer()?.to("control").emit("sos:reset");
}
