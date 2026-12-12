import type { LocalizedText, TravelMode } from "../../contracts";

export interface RouteChoiceInput {
  cacheKey: string;
  mode: TravelMode;
  candidates: {
    id: string; placeName: LocalizedText; distanceM: number; durationMin: number;
    congestedM: number; hazardClearanceM: number | null; occupancyPct: number | null;
  }[];
  joints: { id: string; firstId: string; secondId: string; estimatedMin: number }[];
}

export type RouteChoice =
  | { action: "SELECT"; candidateId: string; reason: LocalizedText }
  | { action: "RECOMBINE"; firstId: string; secondId: string; jointId: string; reason: LocalizedText };
