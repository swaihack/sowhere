# BE-A 구현 명세: 서버 골격 · 시나리오 엔진 · 소켓 · 제어

> 정본은 `API_SPEC.md`. 이 문서는 BE-A가 구현할 범위만 모은 것이다.
> 담당 파일: `server/server.ts`, `server/public/control.html`, `server/data/scenarios/*`, `server/data/fixtures/*`(생성), `server/src/contracts.ts`, `server/src/modules/scenario/**`, `server/src/app/api/scenario/route.ts`, `server/src/app/api/control/route.ts`
> A-0 골격 단계에서는 모든 서버 파일의 첫 버전을 만든다. 이후 다른 담당자 파일은 수정하지 않는다.

---

## 1. 구현 목록

| # | 대상 | 종류 | 작업 패키지 |
|---|---|---|---|
| 1 | 저장소·서버 골격, 스텁, `contracts.ts`, 목업 JSON | 기반 | A-0 |
| 2 | `GET /api/scenario` | REST | A-1 |
| 3 | `POST /api/control` | REST | A-1 |
| 4 | `scenario:update` | Socket.IO | A-1 |
| 5 | `control.html` | 정적 페이지 | A-2 |
| 6 | `wildfire.json`, `flood.json` (좌표·경로 포함) | 데이터 | A-3 |

---

## 2. A-0 골격 (H0 ~ H1, 다른 담당자의 시작 조건)

### 2-1. 생성할 구조
```
server/
├─ package.json            scripts: dev, build, start, typecheck
├─ tsconfig.json
├─ next.config.ts
├─ server.ts
├─ .env.example
├─ public/control.html     (A-2 전까지 "준비 중" 한 줄)
├─ data/scenarios/wildfire.json   (A-3 전까지 좌표 0, 경로 빈 배열 상태의 초안)
├─ data/scenarios/flood.json
├─ data/fixtures/state-wildfire-W4.json     ScenarioState 예시 (API_SPEC §3-1 형태)
├─ data/fixtures/judge-venue-W4.json        JudgeResponse 예시 (API_SPEC §3-4 형태)
└─ src/
   ├─ contracts.ts                         API_SPEC §2 그대로 복사
   ├─ app/api/scenario/route.ts
   ├─ app/api/control/route.ts
   ├─ app/api/devices/route.ts             → modules/push 호출 (이후 BE-B 소유)
   ├─ app/api/judge/route.ts               → modules/judge 호출 (이후 BE-B 소유)
   ├─ app/api/chat/route.ts                → modules/ai 호출 (이후 BE-C 소유)
   ├─ modules/scenario/index.ts
   ├─ modules/push/index.ts                스텁 (이후 BE-B 소유)
   ├─ modules/judge/index.ts               스텁 (이후 BE-B 소유)
   └─ modules/ai/index.ts                  스텁 (이후 BE-C 소유)
```
루트: `.gitignore` (PROJECT_PLAN §13 커밋 금지 목록 포함), `app/`, `analysis/`, `docs/` 디렉터리.

### 2-2. 패키지
`next`, `react`, `react-dom`, `socket.io`, `firebase-admin`, `openai`, 개발용 `typescript`, `tsx`, `@types/node`

### 2-3. `server.ts` 골격
```ts
import { createServer } from "node:http";
import next from "next";
import { Server } from "socket.io";
import { getState, getScenarios } from "./src/modules/scenario";
import { prewarmSummaries } from "./src/modules/ai";

const port = Number(process.env.PORT ?? 3000);
const dev = process.env.NODE_ENV !== "production";
const app = next({ dev, hostname: "localhost", port });
const handle = app.getRequestHandler();

app.prepare().then(() => {
  const httpServer = createServer((req, res) => handle(req, res));
  const io = new Server(httpServer, { cors: { origin: "*" } });
  (globalThis as any).__sowhere_io = io;

  io.on("connection", (socket) => {
    socket.emit("scenario:update", getState());
  });

  httpServer.listen(port, () => {
    console.log(`[server] http://localhost:${port}`);
    prewarmSummaries(getScenarios()).catch((e) => console.error("[ai] prewarm failed", e));
  });
});
```
- 실행: `"dev": "tsx watch server.ts"`, `"build": "next build && tsc --noEmit"`, `"start": "NODE_ENV=production tsx server.ts"`
- `.env.local` 로드: Next가 Route Handler용으로 로드한다. `server.ts` 에서도 쓰려면 `@next/env` 의 `loadEnvConfig(process.cwd())` 를 맨 위에서 호출한다.

### 2-4. Route Handler 공통
- 모든 핸들러 `export const runtime = "nodejs"; export const dynamic = "force-dynamic";`
- CORS 헤더 `Access-Control-Allow-Origin: *`, `OPTIONS` 핸들러 (허용 헤더: `content-type, x-control-token, ngrok-skip-browser-warning`)
- 오류는 `ApiError` 형식

### 2-5. 완료 기준
- [ ] `npm run dev` → `curl localhost:3000/api/scenario` 가 `stageIndex: -1` 상태 반환
- [ ] 5개 엔드포인트 모두 스텁 응답 200
- [ ] 브라우저 콘솔 `io("http://localhost:3000").on("scenario:update", console.log)` 수신
- [ ] `npm run build` 통과
- [ ] main 푸시 후 전원에게 "A-0 완료" 공지

---

## 3. `GET /api/scenario`

- 응답: `getState()` 결과 (`ScenarioState`)
- `stats.sockets` = `globalThis.__sowhere_io?.engine.clientsCount ?? 0`
- `stats.devices` = `countDevices()` (push 모듈)
- 시작 전: `scenarioId: null`, `scenarioTitle: null`, `stageIndex: -1`, `totalStages: 0`, `nextStageLabel: null`, `alerts: []`, `presets: []`

---

## 4. `POST /api/control`

### 4-1. 처리
```
1. x-control-token ≠ process.env.CONTROL_TOKEN → 401
2. body.action 검사 → 400
3. START: scenarioId 검사(400) → 상태 초기화 → 1단계 발령
   NEXT : 시작 전 → 409 / 마지막 단계 → 409 / 아니면 다음 단계 발령
   RESET: 상태 초기화, version += 1, 소켓 전송, push = null
4. 응답 ControlResponse
```

### 4-2. 단계 발령 (`issueStage(stage)`)
```
1. 현재 alerts의 모든 InstructionView 중 id ∈ stage.alert.supersedes 를
   status = "SUPERSEDED", supersededByAlertId = stage.alert.id 로 변경
2. 각 AlertView의 status 재계산:
   모든 지시 SUPERSEDED → "PAST" / 일부 → "PARTIAL" / 없음 → "ACTIVE"
3. 새 AlertView 생성:
   instructions → status "ACTIVE", supersededByAlertId null
   issuedAt = new Date().toISOString()
   { text: summary, source: summarySource } = getSummary(stage.alert)
   status = "ACTIVE"
4. alerts 맨 앞에 추가, stageIndex 갱신, nextStageLabel 갱신, version += 1, updatedAt 갱신
5. io.emit("scenario:update", getState())
6. stage.push 이면 push = await sendAlertPush(newAlertView, scenarioId, version), 아니면 null
7. 콘솔 로그: [control] START wildfire → W1 (push sent=3 failed=0)
```
- 한 요청 처리 중 다른 control 요청이 오면 순서대로 처리한다 (Promise 체인으로 직렬화).

### 4-3. 상태 보관
`globalThis.__sowhere_scenario = { scenarios, current: { scenarioId, stageIndex, alerts, version, updatedAt } }`
시나리오 JSON은 서버 시작 시 `data/scenarios/*.json` 에서 로드한다.

---

## 5. Socket.IO `scenario:update`
- 연결 직후 1회 `getState()` 전송 (`server.ts`)
- 상태 변경 시 `io.emit` 으로 전체 전송
- `globalThis.__sowhere_io` 가 없으면(빌드 시점 등) 전송을 건너뛴다

---

## 6. A-2 제어 페이지 `public/control.html`
- 단일 HTML 파일, 바닐라 JS, 외부 CDN 없음
- `<script src="/socket.io/socket.io.js"></script>` 로 클라이언트 로드
- 기능 명세: PROJECT_PLAN §9
- 버튼 동작: `fetch("/api/control", { method: "POST", headers: { "content-type": "application/json", "x-control-token": token }, body })`
- 오류 응답의 `error.message` 를 화면에 빨간색으로 표시
- 접속: `http://localhost:3000/control.html?token=<CONTROL_TOKEN>`

---

## 7. A-3 시나리오 데이터
- 정본: PROJECT_PLAN §7 (원문, 지시, supersedes, 경로 목록). 문구·장소·대상 변경은 위험도 9.
- 작업:
  1. Preset 2개, Place 4개 좌표를 Kakao Map에서 확인해 입력 (`address` 포함)
  2. Route R1~R4: API_SPEC §8-2 길찾기 API로 생성 → `polyline`, `distanceM`, `durationMin` 입력 (`vertexes` 를 `[lat, lng]` 순서로 변환). 불가 시 Kakao Map에서 꺾이는 지점 10~30개를 찍어 수동 작성하고 거리·시간은 Kakao Map 길찾기 화면 값 입력
  3. RoadControl RC1: 월천길 중 행사장 진입 구간 300~800m 를 점 5~15개로 작성
  4. `summaryFallback` 은 PROJECT_PLAN §6-6 형식으로 Alert마다 작성
  5. 두 JSON의 `presets` 는 동일하게 유지
  6. 스크립트로 검증: 모든 `supersedes` id 존재, 모든 `evidence` 가 `text` 의 부분 문자열, 좌표 0 없음
- 완료 후 BE-B에 "좌표 확정" 공지 (BE-B가 Preset 행정구역 실측)

---

## 8. 테스트 명령
```bash
export T=$CONTROL_TOKEN
curl -s localhost:3000/api/scenario | jq '.stageIndex, .version'
curl -s -X POST localhost:3000/api/control -H 'content-type: application/json' -H "x-control-token: $T" -d '{"action":"START","scenarioId":"wildfire"}' | jq '.state.alerts[0].id, .push'
curl -s -X POST localhost:3000/api/control -H 'content-type: application/json' -H "x-control-token: $T" -d '{"action":"NEXT"}' | jq '.state.stageIndex'
# W4까지 진행 후: W3 status가 PARTIAL, W3-1이 SUPERSEDED 인지
curl -s localhost:3000/api/scenario | jq '.alerts[] | {id, status, ins: [.instructions[] | {id, status}]}'
curl -s -X POST localhost:3000/api/control -H 'content-type: application/json' -H "x-control-token: wrong" -d '{"action":"RESET"}' -o /dev/null -w '%{http_code}\n'   # 401
```

## 9. 완료 기준 (A-1 ~ A-3)
- [ ] 산불 W1~W5, 홍수 F1~F4 전 단계가 오류 없이 발령되고 상태가 PROJECT_PLAN §7-6 의 PAST/PARTIAL과 일치
- [ ] 마지막 단계 이후 `NEXT` → 409
- [ ] 제어 페이지에서 START/NEXT/RESET, 통계, 미리보기, 로그 동작
- [ ] 소켓 연결된 두 브라우저 탭이 동시에 갱신
- [ ] 시나리오 JSON 검증 스크립트 통과
