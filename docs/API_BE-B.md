# BE-B 구현 명세: 기기 등록 · 푸시 · 위치 판정

> 정본은 `API_SPEC.md`. 이 문서는 BE-B가 구현할 범위만 모은 것이다.
> 담당 파일: `server/src/modules/push/**`, `server/src/modules/judge/**`, `server/src/app/api/devices/route.ts`, `server/src/app/api/judge/route.ts`
> 시작 조건: A-0 골격이 main에 있음 (그 전에는 B-1 외부 계정 작업).

---

## 1. 구현 목록

| # | 대상 | 종류 | 작업 패키지 |
|---|---|---|---|
| 1 | Firebase 프로젝트, 앱 등록, 서비스 계정, APNs 키 연결 / Kakao 앱·키 | 외부 설정 | B-1 |
| 2 | `POST /api/devices` | REST | B-2 |
| 3 | `sendAlertPush()` (FCM 발송) | 내부 모듈 | B-2 |
| 4 | `POST /api/judge` | REST | B-3 |
| 5 | 판정 규칙 테스트 (실험 E1b) | 테스트 | B-3 |

---

## 2. B-1 외부 설정 (H0 ~ H1)

### 2-1. Firebase (무료 Spark 요금제, 결제수단 불필요)
1. Firebase 콘솔에서 프로젝트 `sowhere` 생성 (Google Analytics 꺼도 됨)
2. 팀원(FE) 계정을 프로젝트 멤버로 추가
3. Android 앱 등록: 패키지명 = FE가 공지한 applicationId (기본값 `kr.sos.sowhere`) → `google-services.json` 을 FE에게 메신저로 전달 (저장소 커밋 금지)
4. iOS 앱 등록: 번들 ID = FE 공지값 → `GoogleService-Info.plist` 를 FE에게 전달
5. 프로젝트 설정 → 서비스 계정 → 새 비공개 키 생성 → `server/secrets/firebase-service-account.json` 저장 (커밋 금지)
6. iOS 푸시: FE가 Apple Developer에서 만든 APNs 인증키(.p8), Key ID, Team ID를 받아 Firebase 프로젝트 설정 → 클라우드 메시징 → Apple 앱 구성에 업로드 (FE가 직접 업로드해도 됨)

### 2-2. Kakao Developers
1. 애플리케이션 생성 (`그래서 어디로`)
2. REST API 키 → `server/.env.local` 의 `KAKAO_REST_API_KEY`, BE-A에게도 공유(경로 작성용)
3. FE가 지도 패키지 결정 후 알려 주는 플랫폼 정보 등록: Android 패키지명·키 해시, iOS 번들 ID, (JS SDK 기반 패키지면) 웹 도메인
4. 네이티브 앱 키 / JavaScript 키를 FE에게 전달
5. 카카오맵·로컬 API 사용 설정이 필요하면 콘솔에서 활성화

### 2-3. 완료 기준
- [ ] `curl -H "Authorization: KakaoAK $KAKAO_REST_API_KEY" "https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x=128.8&y=36.7"` 정상 응답
- [ ] 서비스 계정 JSON으로 `firebase-admin` 초기화 성공 (아래 테스트 스크립트)
- [ ] FE에게 Firebase 설정 파일 2개, Kakao 앱 키 전달

---

## 3. `POST /api/devices` (B-2)

- 요청: `DeviceRegisterRequest` / 응답: `DeviceRegisterResponse`
- 검증: `token` 비어 있지 않은 문자열, `platform` ∈ {`android`, `ios`} → 아니면 400
- 저장: `globalThis.__sowhere_push.devices: Map<token, { platform, deviceName, registeredAt }>` (같은 토큰은 덮어씀)
- 응답: `{ ok: true, devices: map.size }`

---

## 4. `sendAlertPush(alert, scenarioId, version)` (B-2)

```ts
import admin from "firebase-admin";
import fs from "node:fs";
import path from "node:path";

// 최초 1회 초기화 (globalThis.__sowhere_push.app 에 보관)
const sa = JSON.parse(fs.readFileSync(path.resolve(process.env.FIREBASE_SERVICE_ACCOUNT_PATH!), "utf-8"));
admin.initializeApp({ credential: admin.credential.cert(sa) });

const body = alert.text.replace(/^\[시연\]\s*/, "");
const message: admin.messaging.MulticastMessage = {
  tokens,                                   // 등록된 전체 토큰 (500개 단위로 나눔)
  notification: {
    title: `[시연][${alert.officialLevel}] ${alert.sender}`,
    body: body.length > 100 ? body.slice(0, 100) + "…" : body,
  },
  data: { type: "ALERT", scenarioId, alertId: alert.id, version: String(version) },
  android: { priority: "high", notification: { channelId: "emergency_alerts", sound: "default" } },
  apns: {
    headers: { "apns-priority": "10" },
    payload: { aps: { sound: "default", "interruption-level": "time-sensitive" } },
  },
};
const res = await admin.messaging().sendEachForMulticast(message);
```
- 실패 응답 중 오류 코드가 `messaging/registration-token-not-registered`, `messaging/invalid-registration-token` 인 토큰은 Map에서 삭제
- 반환: `{ sent: res.successCount, failed: res.failureCount }`
- 등록 토큰 0개면 FCM 호출 없이 `{ sent: 0, failed: 0 }`
- 서비스 계정 파일이 없거나 초기화 실패 시 예외를 던지지 말고 콘솔 오류 + `{ sent: 0, failed: tokens.length }`
- 로그: `[push] W4 sent=3 failed=0`

### 4-1. 단독 테스트 스크립트
`server/src/modules/push/test-send.ts` — 인자로 받은 토큰 1개에 테스트 알림 발송
```bash
npx tsx src/modules/push/test-send.ts <FCM_TOKEN>
```

---

## 5. `POST /api/judge` (B-3)

### 5-1. 처리
```
1. 입력 검사: usePreset 이 있으면 현재 Preset 목록에 존재해야 함
              없으면 lat, lng 모두 유한한 숫자 → 아니면 400
2. state = getState()  (scenario 모듈)
3. presets = state.presets 가 비어 있으면 시나리오 JSON의 공통 Preset (getScenarios()[0].presets)
4. 행정구역 확인 (API_SPEC §6-1)
5. 각 AlertView 배지 판정 (API_SPEC §6-2, §6-3)
6. reason 생성 (API_SPEC §6-4), routePresetId 결정
7. 정렬 → primaryAlertId → JudgeResponse
```

### 5-2. 파일 구성
| 파일 | 내용 |
|---|---|
| `modules/judge/index.ts` | `judge()` export |
| `modules/judge/kakao.ts` | `coordToRegion(lat, lng): Promise<Region | null>` (타임아웃 3초, `AbortController`) |
| `modules/judge/rules.ts` | 순수 함수: `verdictOf`, `badgeOf`, `reasonOf`, `sortCards`, `nearestPreset` (외부 호출 없음) |
| `modules/judge/rules.test.ts` | 7-6 예상 배지 표 테스트 |

### 5-3. Kakao 응답 변환
```ts
const doc = json.documents.find((d: any) => d.region_type === "B");
return doc ? {
  sigungu: doc.region_2depth_name,
  eupmyeon: doc.region_3depth_name || null,
  ri: doc.region_4depth_name || null,
} : null;
```
요청 주소: `https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x=${lng}&y=${lat}` (x=경도)

### 5-4. Preset 행정구역 실측 (H3까지)
BE-A가 좌표를 확정하면 `venue`, `seowon` 좌표로 `coordToRegion` 을 호출해 결과를 사람 개발자와 BE-A에게 공유한다.
- 예상: venue = 안동시/도산면/동부리, seowon = 안동시/도산면/토계리
- 다르면 시나리오 대상 리 수정이 필요하므로 사람에게 묻는다 (위험도 9)

### 5-5. 판정 테스트 (실험 E1b)
- `rules.test.ts` 에서 시나리오 JSON을 직접 읽어 단계를 순서대로 적용한 상태를 만들고, `usePreset` = `venue`·`seowon` 각각의 배지를 PROJECT_PLAN §7-6 표와 비교
- 추가 사례: `riNumbered = true` 대상(MAYBE→CHECK), `region.ri = null`(UNKNOWN→CHECK), `source = NONE`
- 실행: `node --import tsx --test src/modules/judge/rules.test.ts` (Node 내장 테스트 러너 + tsx)
- 결과(통과 건수/전체)를 실험 E1b 결과로 BE-C·FE에게 공유 (포스터용)

---

## 6. 테스트 명령
```bash
curl -s -X POST localhost:3000/api/devices -H 'content-type: application/json' -d '{"token":"test-token","platform":"android"}'
curl -s -X POST localhost:3000/api/judge -H 'content-type: application/json' -d '{"usePreset":"venue"}' | jq
curl -s -X POST localhost:3000/api/judge -H 'content-type: application/json' -d '{"lat":36.7,"lng":128.8}' | jq '.region'
curl -s -X POST localhost:3000/api/judge -H 'content-type: application/json' -d '{}' -o /dev/null -w '%{http_code}\n'   # 400
```

## 7. 완료 기준
- [ ] Android·iOS 실기기 각 1대에서 테스트 스크립트 푸시 수신
- [ ] 제어 페이지 START 시 등록 기기 전체 수신, 제어 페이지에 sent/failed 표시
- [ ] `rules.test.ts` 가 §7-6 표 전체 통과
- [ ] Kakao 키를 빈 값으로 바꿔도 `usePreset` 또는 Preset 근처 좌표 요청이 200 (`source = PRESET`)
- [ ] 응답 시간: `usePreset` 50ms 이내, 좌표 요청 3초 이내
