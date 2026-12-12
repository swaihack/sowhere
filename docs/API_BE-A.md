# BE-A 구현 명세 v2: 골격 · 시나리오 · SOS · 제어·관제 화면 · 데이터

> 정본은 `API_SPEC.md`. 이 문서는 BE-A가 구현할 범위만 모은 것이다.
> 담당 파일: `server/server.ts`, `server/public/**`, `server/scripts/**`, `server/data/scenarios/*`, `server/data/agencies.json`, `server/data/fixtures/*`, `server/src/contracts.ts`, `server/src/modules/scenario/**`, `server/src/modules/sos/**`, `server/src/app/api/{scenario,control,sos}/**`

## 1. 구현 목록
| 대상 | 작업 |
|---|---|
| 골격, 스텁, `contracts.ts`, 목업 | A-0 |
| `GET /api/scenario`, `POST /api/control`, `scenario:update` | A-1 |
| `POST /api/sos`, `GET`·`PATCH /api/sos/{id}`, `GET`·`POST /api/control/sos`, `sos:update`, `dispatch.html` | A-2 |
| `wildfire.json`, 피난처, 저장 경로, 검증 스크립트 | A-3 |
| `control.html` | A-4 |

## 2. A-0 골격

### 2-1. 구조
PROJECT_PLAN §12 전체를 만든다. Route Handler는 12개 REST 엔드포인트(API_SPEC §1)를 아래 파일로 나눈다.
```
src/app/api/scenario/route.ts        GET
src/app/api/control/route.ts         POST
src/app/api/control/sos/route.ts     GET, POST
src/app/api/sos/route.ts             POST
src/app/api/sos/[id]/route.ts        GET, PATCH
src/app/api/devices/route.ts         POST   (이후 BE-B)
src/app/api/judge/route.ts           POST   (이후 BE-B)
src/app/api/routes/route.ts          POST   (이후 BE-B)
src/app/api/chat/route.ts            POST   (이후 BE-C)
src/app/api/extract/route.ts         POST   (이후 BE-C)
```
목업: `fixtures/state-wildfire-W4.json`, `judge-venue-W4.json`, `route-venue-W4-CAR.json`, `route-venue-W4-WALK.json`(대안 피난처), `sos-sample.json`

### 2-2. 패키지
`next`, `react`, `react-dom`, `socket.io`, `firebase-admin`, `openai`, 개발용 `typescript`, `tsx`, `@types/node`

### 2-3. `server.ts`
```ts
import { loadEnvConfig } from "@next/env";
loadEnvConfig(process.cwd());
import { createServer } from "node:http";
import next from "next";
import { Server } from "socket.io";
import { getState, getScenarios } from "./src/modules/scenario";
import { prewarmAlerts } from "./src/modules/ai";

const port = Number(process.env.PORT ?? 3000);
const app = next({ dev: process.env.NODE_ENV !== "production", hostname: "localhost", port });
const handle = app.getRequestHandler();

app.prepare().then(() => {
  const httpServer = createServer((req, res) => handle(req, res));
  const io = new Server(httpServer, { cors: { origin: "*" } });
  (globalThis as any).__sowhere_io = io;

  io.on("connection", (socket) => {
    const token = process.env.CONTROL_TOKEN;
    if (token && socket.handshake.auth?.controlToken === token) socket.join("control");
    socket.emit("scenario:update", getState());
  });

  httpServer.listen(port, () => {
    console.log(`[server] http://localhost:${port}`);
    prewarmAlerts(getScenarios()).catch((e) => console.error("[ai] prewarm failed", e));
  });
});
```
- `import` 는 코드보다 먼저 실행되므로, 모듈 최상단에서 `process.env` 를 읽지 않는다. 함수 안에서 읽는다.
- 실행: `"dev": "tsx watch server.ts"`, `"build": "next build && tsc --noEmit"`, `"start": "NODE_ENV=production tsx server.ts"`
- `tsx watch` 는 파일 저장 때마다 서버를 다시 띄워 상태·기기·SOS를 지운다. **시연과 리허설은 `npm run start` 로 한다.**

### 2-4. Route Handler 공통
- `export const runtime = "nodejs"; export const dynamic = "force-dynamic";`
- CORS와 `OPTIONS` 는 API_SPEC §0. `PATCH` 와 `x-sos-key` 를 빠뜨리지 않는다.
- `CONTROL_TOKEN` 이 비어 있으면 제어 API는 모두 401로 막는다 (빈 값끼리 일치 방지).

### 2-5. 완료 기준
- [ ] 10개 파일의 모든 메서드가 스텁 응답
- [ ] `GET /api/scenario` 가 `stageIndex: -1`
- [ ] 소켓 `scenario:update` 수신, `npm run build` 통과
- [ ] main 푸시 후 "A-0 완료" 공지

## 3. A-1 시나리오 엔진

### 3-1. 단계 발령 (`issueStage`)
```
1. supersedes 에 있는 지시를 SUPERSEDED 로 변경, Alert 상태(PAST/PARTIAL/ACTIVE) 재계산
2. 새 AlertView: 지시 ACTIVE, issuedAt = 현재 시각, getAlertAi(alert) 로 요약·추출 결합
3. alerts 맨 앞에 추가, hazards·roadConditions·occupancies 를 새 단계 값으로 교체
4. stageIndex, nextStageLabel, version += 1, updatedAt
5. io.emit("scenario:update", getState())
6. stage.push 면 push = await sendAlertPush(alertView, getState())
7. 로그: [control] NEXT wildfire → W4 (sent=3 failed=0 skipped=1)
```
- control 요청은 Promise 체인으로 하나씩 처리한다.
- `RESET`·`START` 는 `resetSos()` 를 호출한다. `RESET` 은 `version` 을 0으로 되돌리지 않고 1 늘린다 (앱이 변경을 알아채야 함).
- `getState()` 는 매번 복사본을 반환한다. 경로 탐색 중 단계가 바뀌어도 값이 섞이지 않게 한다.
- `stats.sockets` = `io?.engine.clientsCount ?? 0`, `stats.devices` = `countDevices()`

## 4. A-2 SOS와 가상 관제

### 4-1. 규칙
- 모듈 함수: `createSos`, `getSos`, `patchSos`, `listSos`, `controlSos`, `resetSos` (API_SPEC §10)
- `resetSos()` 는 기록을 지우고 `control` 방에 `sos:reset` 을 보낸다.
- id와 `accessKey` 는 `crypto.randomUUID()`. `accessKey` 는 생성 응답에만 넣고 `SosView` 나 로그에 넣지 않는다.
- `clientRequestId → id` Map으로 중복 생성을 막는다.
- 접수 응답을 먼저 보내고, 행정구역(`resolveRegion`)과 `alertIds`(`judgeRegion` 결과 중 `NOW`·`CHECK`)는 뒤에서 채운 다음 `sos:update` 를 다시 보낸다. 실패해도 접수는 유지한다.
- 변경마다 `io.to("control").emit("sos:update", sos)`. `io.emit` 을 쓰지 않는다.
- 로그에는 id와 상태만 남긴다. 이름·장애 여부·좌표·설명은 남기지 않는다.
- 상태 변화와 오류는 API_SPEC §3-8 표를 따른다.

### 4-2. 가상 기관 `agencies.json`
안동 지역에 3~5곳. 이름은 반드시 `(가상)` 으로 시작하고, 실제 소방서 이름이나 전화번호를 쓰지 않는다. 1곳은 `available: false` 로 두어 "바로 출동 가능한 곳" 선별을 보여 준다.

### 4-3. `dispatch.html`
- 기능: PROJECT_PLAN §9-2. 단일 HTML, 외부 CDN 없음.
- 사용자가 쓴 글(이름, 메모, 설명, 취소 사유)은 `textContent` 로만 넣는다. `innerHTML` 을 쓰면 스크립트가 실행될 수 있다.
- 토큰은 URL에서 읽은 뒤 `history.replaceState` 로 주소창에서 지운다 (화면 공유 때 노출 방지).

## 5. A-3 데이터

1. Preset 2개, 피난처 좌표·영문 이름 입력
2. **행안부 수용시설** 조회 → 안동시로 거른 뒤 이름·주소·좌표·수용 인원 정리. 도산면·예안면 근처 2~4곳을 `S5…` 로 추가. S1·S2·S3이 목록에 있는지 확인해 `registered` 를 정한다. 없으면 사람에게 알린다.
3. 단계별 위험 구역·도로·인원을 PROJECT_PLAN §7-4 의도에 맞게 작성. **W3·W4는 BE-B가 받은 실제 자동차 후보를 지도에 겹쳐 본 뒤** 놓는다. 후보가 하나뿐이면 사람에게 알린다. 도로 선은 실제 경로 응답의 좌표를 잘라 쓰면 정확하다.
4. 저장 경로(`fallbackRoutes`): `R1` venue→S1 차, `R2` seowon→S1 차, `R3` venue→S2 차, `R4` venue→가까운 등록 피난처 도보. 자동차는 Kakao Mobility 문서의 이용 조건을 확인하고, 문제가 있으면 지도에서 직접 찍어 만든다.
5. `summaryFallback` 은 한국어·영어 모두 작성
6. 검증 스크립트 `scripts/validate-scenarios.ts`
   - 모든 `supersedes` id 존재, 모든 `evidence` 가 `text` 의 부분 문자열, 좌표 0 없음, 위도 33~39·경도 124~132 범위
   - 모든 `destination.id` 가 `shelters` 에 있고 이름·좌표가 같음
   - 모든 `occupancies.placeId`, `fallbackRoutes` 의 `presetId`·`placeId` 가 존재
   - 실제 API로 받은 W3 venue→S1 자동차 후보 중 1개 이상 통과, 1개 이상 제외 (`--live` 옵션, 호출 1회)
   - 대안 후보 `registered = true` 인 곳이 1곳 이상
   - W4에서 S1과 저장 경로 `R2` 가 위험 구역+안전거리 밖
   - 저장 경로가 사용되는 단계에서 안전 검사를 통과
7. 완료 후 BE-B·FE에 "좌표 확정" 공지

## 6. A-4 제어 페이지
PROJECT_PLAN §9-1. 문자·추출 결과도 `textContent` 로 표시한다. 푸시 결과는 발송·실패·**설정으로 제외**를 나눠 보여 준다.

## 7. 테스트 명령
```bash
export T=<CONTROL_TOKEN>; B=localhost:3000/api; J='content-type: application/json'
curl -s -X POST $B/control -H "$J" -H "x-control-token: $T" -d '{"action":"START","scenarioId":"wildfire"}' | jq '.state.alerts[0].id, .push'
curl -s -X POST $B/control -H "$J" -H "x-control-token: wrong" -d '{"action":"RESET"}' -o /dev/null -w '%{http_code}\n'   # 401
# SOS: 같은 요청을 두 번 보내도 id가 같아야 한다
for i in 1 2; do curl -s -X POST $B/sos -H "$J" -d '{"clientRequestId":"test-1","lang":"ko","usePreset":"venue","profile":{"mobility":["WHEELCHAIR"]}}' | jq -r '.sos.id'; done
curl -s $B/control/sos -H "x-control-token: $T" | jq '.items[] | {id, status, nearestAgencies}'
```

## 8. 완료 기준
- [ ] W1~W5 발령, PAST/PARTIAL이 PROJECT_PLAN §7-6과 일치, 마지막 이후 `NEXT` 409
- [ ] SOS: 생성·재전송·설명·취소·확인·출동·종료, 잘못된 키 401, 종료 후 변경 409
- [ ] 토큰 없는 소켓에 `sos:update` 가 오지 않음
- [ ] 위치 없는 SOS도 접수됨
- [ ] 검증 스크립트 통과
