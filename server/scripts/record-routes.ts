// 시연 위치에서 1~5단계에 필요한 길찾기 요청을 실제 Kakao로 한 번씩 보내 data/route-recordings.json에 저장한다.
// 시나리오의 위험 구역·정체·피난처를 바꾸면 다시 실행한다: npx tsx scripts/record-routes.ts
import { writeFileSync } from "node:fs";
import { loadEnvConfig } from "@next/env";
import type { Scenario } from "../src/contracts";
import wildfire from "../data/scenarios/wildfire.json";
import type { RouteApi } from "../src/modules/route/candidates";
import type { Recordings } from "../src/modules/route/replay";
import type { FetchResult } from "../src/modules/route/types";

loadEnvConfig(process.cwd());

async function main() {
  const { findRoute } = await import("../src/modules/route");
  const { kakaoApi } = await import("../src/modules/route/candidates");
  const { requestKey } = await import("../src/modules/route/replay");
  const { stateAt } = await import("../src/modules/judge/testing/wildfire");
  const scenario = wildfire as unknown as Scenario;
  const table: Recordings = {};
  let failures = 0;

  const record = async (key: string, call: () => Promise<FetchResult>) => {
    for (let attempt = 0; attempt < 4; attempt++) {
      const result = await call();
      if (!result.failed) return (table[key] = result);
      await new Promise((r) => setTimeout(r, 1000 * (attempt + 1)));
    }
    failures++;
    return { routes: [], tooFar: false, failed: true };
  };
  const api: RouteApi = {
    car: (from, to, o) => record(requestKey("car", from, to, o), () => kakaoApi.car(from, to, o)),
    walk: (from, to, o) => record(requestKey("walk", from, to, o), () => kakaoApi.walk(from, to, o)),
  };

  for (let stage = 0; stage < scenario.stages.length; stage++) {
    for (const preset of scenario.presets) {
      for (const mode of ["CAR", "WALK"] as const) {
        // AI 선택은 호출을 늘리지 않으므로 녹음에서는 건너뛰고 규칙 선택을 쓴다.
        const res = await findRoute({ mode, usePreset: preset.id }, stateAt(stage, scenario), {
          api, saved: () => scenario.fallbackRoutes, totalMs: 120_000,
          choose: async () => { throw new Error("녹음에서는 AI를 부르지 않음"); },
        });
        console.log(scenario.stages[stage]!.id, preset.id, mode, res.status, res.route ? `${res.route.distanceM}m` : "");
      }
    }
  }
  writeFileSync("data/route-recordings.json", JSON.stringify(table) + "\n");
  console.log(`saved ${Object.keys(table).length} requests, ${failures} failed`);
}

main();
