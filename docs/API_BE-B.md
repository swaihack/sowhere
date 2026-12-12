# BE-B 구현 명세 v2: 외부 설정 · 푸시 · 위치 판정 · 대피 경로

> 정본은 `API_SPEC.md`. 판정·위험도·푸시 규칙은 API_SPEC §6, 경로 규칙은 API_SPEC §7.
> 담당 파일: `server/src/modules/{push,judge,route}/**`, `server/src/app/api/{devices,judge,routes}/route.ts`

## 1. 구현 목록
| 대상 | 작업 |
|---|---|
| Firebase·Kakao 설정, 길찾기 API 2종 확인 | B-1 |
| `POST /api/devices`, `sendAlertPush()` | B-2 |
| `POST /api/judge`, 위험도, `shouldPush`, 실험 E1b | B-3 |
| `POST /api/routes`, 실험 E3(P1) | B-4 |

## 2. B-1 외부 설정 (H0 ~ H1)

**Firebase**: 프로젝트 `sowhere` 생성 → FE 초대 → Android 앱 등록(FE가 공지한 applicationId) → 서비스 계정 키를 `server/secrets/firebase-service-account.json` 에 저장. iOS 앱과 APNs 키는 P1.

**Kakao**: 앱 생성 → REST API 키를 `server/.env.local` 에 저장 → 카카오맵·로컬 사용 설정 → FE에 앱 키 전달.

**키 확인 3종** (같은 REST API 키를 쓴다)
```bash
A="Authorization: KakaoAK $KAKAO_REST_API_KEY"
# 1) 행정구역
curl -s -H "$A" "https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x=128.83&y=36.70"
# 2) 자동차 길찾기: 권한 오류가 나면 카카오모빌리티 사용 권한이 필요한지 확인
curl -s -H "$A" "https://apis-navi.kakaomobility.com/v1/directions?origin=128.83,36.70&destination=128.72,36.56&alternatives=true" | jq '.routes | length, .[0].summary.distance, .[0].summary.duration'
# 3) 도보 경로
curl -s -H "$A" "https://dapi.kakao.com/v2/routing/walk?start_x=128.83&start_y=36.70&end_x=128.84&end_y=36.71" | jq '.status, .route.properties'
```
위 좌표는 안동 근처의 대략값이다. 2번이나 3번이 안 되면 바로 전원에게 알린다. 그 이동수단은 저장 경로로만 시연한다.

## 3. B-2 기기 등록·푸시

### 3-1. `POST /api/devices` (`registerDevice`)
- 저장: `globalThis.__sowhere_push.devices: Map<token, { platform, deviceName, lang, riskThreshold, region, registeredAt }>`
- 위치가 오면 `resolveRegion()` 결과만 저장하고 좌표는 버린다. 위치가 없으면 모두 null.

### 3-2. `sendAlertPush(alert, state)`
```
기기마다:
  region = 저장값 (sigungu 가 null 이면 source "NONE", 아니면 "KAKAO")
  card   = judgeRegion(region, null, state).cards 에서 alert.id 인 카드
  shouldPush(alert, card, 대표 지시, region, riskThreshold) 가 false → skipped += 1
  true → 기기 언어로 메시지 생성 (API_SPEC §5)
500개씩 messaging().sendEach(messages)
무효 토큰 삭제 → { sent, failed, skipped }
```
- `firebase-admin` 은 최초 1회만 초기화해 `globalThis.__sowhere_push.app` 에 둔다.
- 초기화 실패·키 없음이면 예외를 던지지 않고 콘솔 오류 + `failed = 보낼 기기 수`.
- 테스트용 가짜 토큰은 계속 실패로 잡힐 수 있으니 시연 전에 서버를 다시 시작해 지운다.
- 단독 테스트: `npx tsx src/modules/push/test-send.ts <FCM_TOKEN>`

## 4. B-3 위치 판정·위험도

| 파일 | 내용 |
|---|---|
| `judge/index.ts` | API_SPEC §10의 export |
| `judge/kakao.ts` | `coordToRegion(lat, lng)`, 타임아웃 2.5초 |
| `judge/rules.ts` | 순수 함수: `verdictOf`, `badgeOf`, `riskOf`, `reasonOf`, `sortCards`, `shouldPush` |
| `judge/names.ts` | 영어 지명 표 |
| `judge/rules.test.ts` | 실험 E1b |

Kakao 변환:
```ts
const doc = json.documents.find((d: any) => d.region_type === "B");
return doc ? { sigungu: doc.region_2depth_name || null, eupmyeon: doc.region_3depth_name || null, ri: doc.region_4depth_name || null } : null;
```

**테스트 (E1b)**: 시나리오 JSON을 단계대로 적용한 상태를 만들어 비교한다.
- 시연 시나리오: PROJECT_PLAN §7-4 경로와 §7-6 배지·위험도·푸시 표 (`route/wildfire.test.ts`)
- 판정 규칙: 리마다 집결지가 갈리는 테스트 전용 시나리오(`judge/testing/wildfire.ts`)
- 경계: `riNumbered`, `region.ri = null`, `region.eupmyeon = null`, 위치 없음(알림을 보내야 함), 안동시 밖 기기(보내지 않음)
- 해제 뒤 지난 안내의 이유가 내게 해당하는 문자를 가리키는지
- 실행: `node --import tsx --test src/modules/judge/rules.test.ts`

**Preset 실측**: 만휴정 좌표가 Kakao에서 길안면 묵계리로 나오는 것을 확인했다 (2026-12-12).

## 5. B-4 대피 경로 엔진

### 5-1. 파일
| 파일 | 내용 |
|---|---|
| `route/index.ts` | `findRoute()` 전체 흐름 |
| `route/kakao-car.ts`, `route/kakao-walk.ts` | 호출과 공통 형식 변환 (`[lng,lat]` → `[lat,lng]`) |
| `route/safety.ts` | 순수 함수: 선분-위험 구역 거리, 통제 구간 겹침, 출발지 예외 |
| `route/cost.ts` | 순수 함수: 정체 지연, 피난처 여유, 규칙 점수 |
| `route/destination.ts` | 공식 집결지, 대안 후보 |
| `route/joints.ts` (P1) | 갈아탈 지점 계산 |
| `route/route.test.ts` | 단위·시나리오 테스트 |

### 5-2. 처리 순서
```
1. 입력 검사. 시작 전이면 409
2. resolveRegion → judgeRegion → official 결정
3. official 이 있고 정원이 남아 있으면: 후보 생성 → 안전 검사 → 통과분이 있으면 6번
4. 알림 코드 기록 (NO_OFFICIAL / OFFICIAL_FULL / WALK_TOO_FAR / OFFICIAL_UNREACHABLE)
5. 대안 피난처 최대 2곳 후보 생성 → 안전 검사. 통과분이 없으면 NO_SAFE_ROUTE 반환
6. 정체 지연·위험 거리·피난처 여유 계산, 규칙 결과 확보
7. 후보 2개 이상이면 chooseRoute() → 검증 → (P1) RECOMBINE 처리
8. RouteResponse 생성. 이유에 쓰는 숫자는 서버 값 사용
```
- `judgeRegion` 은 1건의 판정 결과를 재사용한다. 같은 요청에서 Kakao 행정구역을 두 번 부르지 않는다.
- 전체 12초 제한. 규칙 결과를 먼저 확보하고 AI는 남은 시간 안에서만 기다린다.

### 5-3. 거리 계산
출발지 근처에서 위경도를 미터 평면으로 바꿔 계산한다. `x = (lng − lng0) × 111320 × cos(lat0)`, `y = (lat − lat0) × 110540`. 안동시 크기에서는 충분히 정확하다.
- 위험 구역: 각 **선분**과 중심의 최단 거리 < `radiusM + bufferM` 이면 침범
- 통제 구간: 경로를 10m 간격으로 나눠 통제선과 30m 이내인 연속 길이를 잰다. 50m 이상이면 제외 (단순 교차는 허용)

### 5-4. 재조합 (P1)
- 지점: 목적지가 같은 두 후보를 50m 간격으로 나눠, 100m 이상 떨어졌다가 50m 이내로 다시 만나는 곳. 출발지·목적지 300m 이내는 제외. 최대 5개.
- 경유지 = 앞 구간 중간점, 갈아탈 지점, 뒤 구간 중간점. 자동차는 `waypoints`(`|` 구분), 도보는 `via_x`·`via_y`(쉼표 구분).
- 결과가 안전 검사를 통과하고 기존 최선보다 빠를 때만 사용한다. 되돌아가는 길이 생기면 보통 더 느려서 걸러진다.

### 5-5. 테스트
- 선분이 위험 구역을 가로지르지만 꼭짓점은 모두 밖인 경로 → 제외
- 출발지가 위험 구역 안 → 벗어나는 경로 허용, 다시 들어가면 제외
- 통제 구간과 수직 교차 → 허용, 나란히 50m 이상 → 제외
- 공식 집결지 정원 100% → `OFFICIAL_FULL` + 대안. 수용 인원 null → 정원 판단 안 함
- AI가 없는 ID 반환, 시간 초과, 한도 초과 → `RULE` 결과
- 길찾기 API 실패 → 저장 경로. 저장 경로도 위험하면 `NO_SAFE_ROUTE`
- PROJECT_PLAN §7-4 예상 경로 표

### 5-6. 실험 E3 (P1)
안동 안 출발지 10곳을 먼저 정하고(결과를 보고 고르지 않는다), 시내 피난처 1곳까지 자동차 후보를 받는다. `analysis/data/firms_andong_20250322-0331.csv` 의 2025-03-25(한국시간) 감지 지점 1km 안을 지나는지 ① 첫 추천 경로 ② 안전 검사 후 경로로 비교한다. 안전한 후보가 없던 횟수도 함께 적는다.

## 6. 테스트 명령
```bash
B=localhost:3000/api; J='content-type: application/json'
curl -s -X POST $B/devices -H "$J" -d '{"token":"test","platform":"android","lang":"ko","riskThreshold":"HIGH","usePreset":"manhyujeong"}'
curl -s -X POST $B/judge -H "$J" -d '{"usePreset":"manhyujeong"}' | jq '.cards[] | {alertId, badge, riskLevel}'
curl -s -X POST $B/judge -H "$J" -d '{}' -o /dev/null -w '%{http_code}\n'   # 400
curl -s -X POST $B/routes -H "$J" -d '{"usePreset":"manhyujeong","mode":"CAR"}' | jq '{status, isAlternative, destination: .destination.name, decidedBy, reason, notices}'
```

## 7. 완료 기준
- [ ] 길찾기 API 2종의 사용 가능 여부를 H1까지 공유
- [ ] Android 실기기 푸시 수신, 영어 기기는 영어로 수신
- [ ] "높음만" 기기가 G1은 받지 않고 G5 해제는 받음
- [ ] 배지·위험도·푸시 표 전체 통과
- [ ] 예상 경로 표 통과, 위험 구역을 지나는 경로가 한 번도 반환되지 않음
- [ ] 대안 안내 때 `isAlternative`·`official`·`notices` 가 모두 채워짐
- [ ] Kakao·Cerebras 키를 비워도 만휴정에서 오류 없이 응답
