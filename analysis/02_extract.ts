// 재난문자 285건을 서비스와 같은 프롬프트·검증 코드로 추출한다. 1건씩 처리하고, 검증에 실패하면 1회 다시 시도한다.
// 실행(server 폴더): npx tsx ../analysis/02_extract.ts ../analysis/data/filtered.csv ../analysis/data/extracted.jsonl
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { ALERT_SYSTEM, PROMPT_VERSION, parseExtraction } from "../server/src/modules/ai/alerts";
import { complete } from "../server/src/modules/ai/cerebras";
import { parseJson } from "../server/src/modules/ai/validation";
import { placeNamesIn } from "../server/src/modules/judge/names";

function parseCsv(text: string): Record<string, string>[] {
  const rows: string[][] = [[""]];
  let quoted = false;
  for (let i = 0; i < text.length; i += 1) {
    const c = text[i]!;
    const row = rows.at(-1)!;
    if (quoted) {
      if (c !== '"') row[row.length - 1] += c;
      else if (text[i + 1] === '"') { row[row.length - 1] += '"'; i += 1; } else quoted = false;
    } else if (c === '"') quoted = true;
    else if (c === ",") row.push("");
    else if (c === "\n") rows.push([""]);
    else if (c !== "\r") row[row.length - 1] += c;
  }
  const [head, ...body] = rows.filter((r) => r.length > 1);
  return body.map((r) => Object.fromEntries(head!.map((k, i) => [k, r[i] ?? ""])));
}

async function main() {
  process.loadEnvFile(".env.local");
  const [input, output] = process.argv.slice(2);
  if (!input || !output) throw new Error("입력 CSV와 출력 JSONL 경로가 필요합니다.");
  if (existsSync(output)) throw new Error(`이미 있는 파일입니다: ${output}`);
  const alerts = parseCsv(readFileSync(input, "utf8").replace(/^﻿/, ""));
  const results = new Map<string, unknown>();
  let next = 0;
  const worker = async () => {
    for (let alert = alerts[next++]; alert; alert = alerts[next++]) {
      const text = alert.body!;
      const regions = [...new Set(alert.received_region!.match(/[가-힣]+[시군](?=\s|,|$)/g) ?? [])];
      const content = JSON.stringify({ sender: regions[0] ?? "", recipientSigungu: regions, placeNames: placeNamesIn(text), text });
      let extraction = null;
      for (let attempt = 0; attempt < 2 && !extraction; attempt += 1) {
        try {
          const answer = await complete([{ role: "system", content: ALERT_SYSTEM }, { role: "user", content }], { maxTokens: 1500, timeoutMs: 20_000, wait: true });
          extraction = parseExtraction(parseJson(answer), text);
          if (!extraction?.instructions.length) extraction = null;
        } catch { /* 실패도 결과로 남긴다. */ }
      }
      results.set(alert.msg_id!, extraction);
      if (results.size % 25 === 0) console.log(`${results.size}/${alerts.length}`);
    }
  };
  await Promise.all(Array.from({ length: 8 }, worker));
  const meta = { prompt: PROMPT_VERSION, model: process.env.CEREBRAS_MODEL };
  writeFileSync(output, alerts.map(({ msg_id }) => JSON.stringify({ msg_id, ...meta, extraction: results.get(msg_id!) ?? null })).join("\n") + "\n", { flag: "wx" });
  console.log(`완료 ${alerts.length}건, 추출 실패 ${[...results.values()].filter((v) => !v).length}건`);
}

void main();
