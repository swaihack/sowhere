# 「그래서, 어디로?」 프로젝트 기획서 (최종)

> 대상 독자: 이 저장소에서 작업하는 개발자와 AI 에이전트(서브 에이전트 포함).
> 이 문서는 프로젝트의 전체 구조, 동작 흐름, 규칙, 시나리오 데이터의 **정본**이다.

| 항목 | 내용 |
|---|---|
| 문서 버전 | final-1 (2026-12-12 작성) |
| 대회 | 제8회 SW-AI교육 창의융합 해커톤 (경상북도교육청 주최), 고등부 |
| 일시·장소 | 2026-12-12(토) ~ 12-13(일) 무박 2일, 안동국제컨벤션센터 (경북 안동시 도산면 월천길 301) |
| 개발 시간 | 10시간 (H0 ~ H10) |
| 팀 | 백엔드 3명 (BE-A, BE-B, BE-C), 프론트·디자인 1명 (FE) |

---

## 0. 문서 체계

| 문서 | 내용 | 읽는 시점 |
|---|---|---|
| `docs/PROJECT_PLAN.md` | 전체 구조, 흐름, 규칙, 시나리오 데이터 (이 문서) | 모든 작업 전 |
| `docs/TASKS.md` | 담당자별 작업 패키지, 완료 기준, 일정 | 작업 시작 전 |
| `docs/API_SPEC.md` | 전체 API, 데이터 모델, 소켓, 푸시, 내부 모듈 인터페이스 | API 구현·호출 전 |
| `docs/API_BE-A.md` | BE-A 구현 명세 | BE-A 작업 시 |
| `docs/API_BE-B.md` | BE-B 구현 명세 | BE-B 작업 시 |
| `docs/API_BE-C.md` | BE-C 구현 명세 | BE-C 작업 시 |

**문서 간 충돌 시 우선순위**: `API_SPEC.md`(인터페이스·데이터 모델) > `PROJECT_PLAN.md`(흐름·규칙·시나리오) > `TASKS.md` > 담당자별 API 문서.
충돌을 발견하면 임의로 고치지 말고 사람 개발자에게 알린다 (14장 결정 정책).

---

## 1. 프로젝트 개요

| 항목 | 내용 |
|---|---|
| 서비스명 | 그래서, 어디로? |
| 코드명 | `sowhere` |
| 한 줄 정의 | 재난문자를 받은 사람(특히 지역을 잘 모르는 방문객)에게, 그 문자가 **자신에게 해당하는지**, **무엇을 해야 하는지**, **어디로 가야 하는지**를 위치 기준으로 판정해 보여 주는 모바일 앱 |
| 대회 대주제 | 데이터로 읽고, AI로 여는 미래 S.O.S 2.0 |
| 포스터 데이터 영역 | 교통·안전 |
| 세부 키워드 | 환경기후, 교통안전, 재난대비, 여행객 |

**세부 키워드 반영 위치**

| 키워드 | 반영 위치 |
|---|---|
| 재난대비 | 재난문자 수신 → 대피 판정·경로 안내 (서비스 전체) |
| 여행객 | 대상 사용자: 지명을 모르는 방문객·등산객. 기준 위치에 관광지(도산서원) 포함 |
| 교통안전 | 교통통제 문자 → 통제 구간 지도 표시, 차량 이동 경로 |
| 환경기후 | 산불·홍수 시나리오, 포스터 데이터 분석의 기후 파트 (11장) |

---

## 2. 해결하는 문제

- 2025년 3월 경북 산불 당시 대피 장소가 안내 후 짧은 시간 안에 변경되거나(청송군은 이틀간 세 차례 정정), 차량·도로 위에서 인명 피해가 다수 발생했다.
- 재난문자는 시·군 단위로 발송되지만 본문은 "○○면 ○○리 주민은 ○○로"처럼 읍·면·리 단위로 대상을 지정한다. 지역을 모르는 방문객은 자신이 대상인지, 집결지가 어디인지 판단하기 어렵다.
- 정부 웹 서비스(국민안전24)는 재난문자를 목록·원문으로 보여 주며, 문자 본문 속 대상 지역 판정, 집결지 지도 표시, 정정 문자에 따른 이전 지시 무효 표시, 교통통제 경고 기능은 확인되지 않았다 (2026-12-12 조사). 정부 앱 2종(안전디딤돌, Emergency Ready App)은 같은 항목이 미확인이다 (16장).
- 이 서비스는 위 4가지(대상 판정, 집결지 지도, 정정 반영, 교통통제 표시)를 제공한다.

---

## 3. 범위

### 3-1. 구현 범위 (In)
1. 시나리오 기반 재난문자 발령: 제어 페이지에서 산불·홍수 시나리오를 단계별로 발령
2. 푸시 알림: 단계 발령 시 앱 설치 기기 전체에 FCM 푸시 (Android, iOS)
3. 실시간 동기화: Socket.IO로 앱·제어 페이지에 상태 변경 전달
4. 위치 판정: 사용자 좌표 → Kakao Local API로 행정구역(시·군/읍·면/리) 확인 → 문자별 배지 판정
5. 알림 상세 화면: 배지, 공식 긴급단계, AI 요약, 행동 지시, Kakao Map(내 위치, 집결지, 사전 작성 경로, 통제 구간), 원문, 이전 안내 이력
6. AI 요약: 문자별 상황 요약을 Cerebras API로 생성해 캐시
7. AI 상담: 현재 시나리오 정보 안에서만 답하는 채팅 (Cerebras API)
8. 가상 위치 전환: 앱에서 기준 위치(행사장 / 도산서원)를 수동 선택
9. 포스터용 데이터 분석·실험 (11장, 서비스와 분리된 트랙)

### 3-2. 구현하지 않음 (Out)
| 항목 | 대체 |
|---|---|
| 실제 긴급재난문자 API 수신 | 시나리오 더미 데이터 |
| 데이터베이스 | 서버 메모리 상태 (재시작 시 초기화) |
| 서버 배포 | 맥북 localhost + ngrok |
| 로그인·회원 관리 | 없음 (FCM 토큰으로 기기 식별) |
| 실시간 길찾기 계산 | 시나리오 데이터에 사전 작성한 경로만 표시 |
| 임베디드(아두이노) | 없음 |
| 다국어 | 한국어만 |
| 시나리오 외 상황 대응 | 지정된 시나리오로만 동작 |

---

## 4. 시스템 구성

### 4-1. 구성도
```
┌─────────────────────────────┐
│ 제어 페이지 control.html      │  맥북 브라우저 (http://localhost:3000/control.html?token=...)
└──────────────┬──────────────┘
               │ POST /api/control, Socket.IO 수신
               ▼
┌──────────────────────────────────────────────────────────────┐
│ Next.js(TypeScript) 커스텀 서버 + Socket.IO  (맥북 :3000)       │
│  ├─ scenario 모듈 (BE-A): 시나리오 로드, 단계 진행, 메모리 상태    │
│  ├─ push 모듈 (BE-B): 기기 토큰 관리, FCM 발송 ──────▶ FCM ─▶ APNs │
│  ├─ judge 모듈 (BE-B): 좌표 → 행정구역 → 배지 ──▶ Kakao Local API │
│  └─ ai 모듈 (BE-C): 요약 캐시, 상담 ─────────────▶ Cerebras API   │
└──────────────▲───────────────────────────────────────────────┘
               │ HTTPS / WSS
        ┌──────┴──────┐
        │ ngrok 고정 도메인 │
        └──────▲──────┘
               │
┌──────────────┴──────────────┐
│ Flutter 앱 (Android, iOS)    │  Kakao Map 표시, FCM 수신, Socket.IO 연결
└─────────────────────────────┘
```

### 4-2. 기술 스택
| 영역 | 기술 |
|---|---|
| 앱 | Flutter (Android, iOS) |
| 서버 | Next.js (TypeScript, App Router Route Handlers) + Node 커스텀 서버(`server.ts`) + Socket.IO |
| 상태 저장 | 서버 메모리 (`globalThis` 싱글턴). DB 없음 |
| 푸시 | Firebase Cloud Messaging (firebase-admin), iOS는 APNs 인증키 연동 |
| 지도 | Kakao Map (앱), Kakao Local API 좌표→행정구역 (서버) |
| AI | Cerebras Inference API (OpenAI 호환, `https://api.cerebras.ai/v1`) |
| 터널 | ngrok (고정 도메인) |
| 분석 | Python (pandas, matplotlib) |

### 4-3. 외부 서비스와 키
| 서비스 | 용도 | 필요한 것 | 발급·관리 |
|---|---|---|---|
| Firebase (Spark, 무료) | FCM 푸시 | 프로젝트, Android·iOS 앱 등록, 서비스 계정 키(JSON) | BE-B |
| Apple Developer | iOS 푸시 | APNs 인증키(.p8), Key ID, Team ID, 번들 ID | FE (계정 보유자) |
| Kakao Developers | 서버 행정구역 조회, 앱 지도 | 앱 1개: REST API 키(서버), 네이티브 앱 키 또는 JavaScript 키(앱, 지도 패키지에 따라) | BE-B (앱 생성), FE (플랫폼 정보 제공) |
| Cerebras | 요약·상담 | API 키, 모델 ID | BE-C |
| ngrok | 외부 접속 | 계정 authtoken, 고정 도메인 | BE-A |

**식별자 (H0에 FE가 확정 후 공지)**: Android applicationId·iOS 번들 ID 기본값 `kr.sos.sowhere`

---

## 5. 동작 흐름

### 5-1. 앱 시작
1. 알림 권한, 위치 권한 요청
2. FCM 토큰 발급 → `POST /api/devices` 로 등록
3. Socket.IO 연결 → 서버가 즉시 `scenario:update` 로 현재 상태 전송
4. 현재 위치 확보 → `POST /api/judge` → 홈 화면에 카드 목록 표시 (시나리오 시작 전이면 "평상시" 화면)

### 5-2. 단계 발령 (시연자가 제어 페이지에서 조작)
1. 제어 페이지에서 `START`(시나리오 선택) 또는 `NEXT` 클릭 → `POST /api/control`
2. scenario 모듈이 다음 단계를 적용: 새 Alert 추가, `supersedes` 에 따라 이전 지시 상태 갱신, `version` 증가
3. AlertView 생성 시 ai 모듈 `getSummary()` 로 캐시된 요약을 붙임 (없으면 `summaryFallback`)
4. Socket.IO로 전체 클라이언트에 `scenario:update` 전송
5. 단계의 `push: true` 이면 push 모듈 `sendAlertPush()` → 등록된 모든 기기에 FCM 발송
6. 응답으로 새 상태와 푸시 결과 반환 → 제어 페이지에 표시

### 5-3. 알림 확인 (사용자)
1. 푸시 탭 → 앱이 `alertId` 로 알림 상세 화면 열기 (앱이 켜져 있으면 소켓 수신 후 앱 내 배너·로컬 알림 표시)
2. 앱이 현재 좌표로 `POST /api/judge` 호출 (가상 위치 선택 시 `usePreset` 전송)
3. 응답의 카드 배지, 대표 지시, 경로 presetId를 사용해 화면 구성
4. 지도: 내 위치 마커, 집결지 마커, 사전 작성 경로(`routes` 중 `routePresetId` 와 일치하는 것), 통제 구간, 무효된 이전 집결지(회색)

### 5-4. AI 상담
1. 상세 화면의 "AI에게 물어보기" → 상담 화면
2. 사용자 질문 + 최근 대화(최대 10개) + 판정 결과(`region`, `cards`)를 `POST /api/chat` 으로 전송
3. 서버는 현재 시나리오 상태를 근거 자료로 Cerebras에 질의, 근거 밖 내용은 답하지 않음
4. 예: 사용자 "그래서 이게 무슨 일인 거야?" → AI "도산면 일대로 산불이 번지고 있어요. 동부리에 계신 분은 안동체육관으로 대피하라는 안내가 나왔어요."

### 5-5. 리셋
제어 페이지 `RESET` → 상태 초기화(`stageIndex = -1`, 알림 목록 비움) → 소켓 전송 → 앱은 "평상시" 화면

---

## 6. 핵심 규칙 (정본)

### 6-1. 공식 정보 원칙
1. 서비스는 공식 지시(대상, 행동, 집결지)를 바꾸거나 새로 만들지 않는다. 표시하는 집결지·경로는 시나리오 데이터에 작성된 것뿐이다.
2. 모든 카드에서 문자 원문을 볼 수 있어야 한다.
3. 공식 긴급단계(`위급재난` / `긴급재난` / `안전안내`)는 시나리오 데이터 값을 그대로 표시한다. AI가 판단하지 않는다.
4. 모든 시나리오 문자는 가상이다. 원문 앞에 `[시연]` 이 포함되어 있고, 앱의 모든 카드와 푸시 제목 앞에 `[시연]` 을 표시한다.

### 6-2. 위치 판정 (지시 단위)
입력: 사용자 행정구역 `Region { sigungu, eupmyeon, ri }`
지시(Instruction)의 `targets` 중 하나와 비교해 가장 높은 판정을 그 지시의 판정으로 한다.

| 조건 | 판정 (Verdict) |
|---|---|
| `region.source = NONE` (위치 확인 불가) | `UNKNOWN` |
| 시·군 일치 && `target.eupmyeon = null` (시·군 전체) | `TARGET` |
| 시·군·읍면 일치 && `target.ri = null` (읍·면 전체) | `TARGET` |
| 시·군·읍면 일치 && `target.ri` 일치 && `riNumbered = false` | `TARGET` |
| 시·군·읍면 일치 && `target.ri` 일치 && `riNumbered = true` | `MAYBE` |
| 시·군·읍면 일치 && `target.ri ≠ null` && `region.ri = null` | `UNKNOWN` |
| 그 외 | `NOT_TARGET` |

판정 우선순위: `TARGET` > `MAYBE` > `UNKNOWN` > `NOT_TARGET`
시·군 비교: `region.sigungu` 가 `target.sigungu` 로 시작하면 일치 (예: "포항시 남구"와 "포항시").
대상자 조건(`targetGroups`: 주민, 방문객, 등산객 등)은 판정에 쓰지 않고 화면에 표시만 한다.

### 6-3. 카드 배지
문자(Alert)마다 상태가 `ACTIVE` 인 지시들의 판정을 모아 배지 하나를 붙인다.

| 배지 | 화면 표기 | 조건 (위에서부터 먼저 맞는 것) |
|---|---|---|
| `PAST` | 이전 안내 | Alert 상태가 `PAST` (모든 지시가 무효) |
| `NOW` | 지금 할 일 | `TARGET` 인 지시 중 action ∈ {EVACUATE, GATHER, STAY_INDOOR, AVOID_ROAD} 존재 |
| `CHECK` | 확인 필요 | `MAYBE` 또는 `UNKNOWN` 인 지시 중 위 행동 존재 |
| `INFO` | 참고 | `TARGET`·`MAYBE`·`UNKNOWN` 인 지시 중 action ∈ {INFO, LIFT} 존재 |
| `NOT_MINE` | 내 대상 아님 | 그 외 (모든 지시가 `NOT_TARGET`) |

- **정렬**: `NOW` → `CHECK` → `INFO` → `NOT_MINE` → `PAST`. 같은 배지 안에서는 `issuedAt` 최신순.
- **대표 지시 (`instructionId`)**: 배지를 결정한 지시. 여러 개면 문자 내 순서상 첫 번째.
- **대표 카드 (`primaryAlertId`)**: 정렬 후 첫 카드의 배지가 `NOW` 또는 `CHECK` 일 때 그 카드, 아니면 `null`.
- **이유 문구 (`reason`)**: 7-6 예상 표와 API_SPEC §7 템플릿을 따른다.

### 6-4. 정정·해제
- 시나리오 데이터의 `Alert.supersedes` 에 무효화할 지시 ID를 미리 작성한다. 런타임에 자동 추론하지 않는다.
- 단계가 발령되면 `supersedes` 에 있는 지시의 상태를 `SUPERSEDED`, `supersededByAlertId` 를 새 Alert ID로 바꾼다.
- Alert 상태: 모든 지시가 `SUPERSEDED` 면 `PAST`, 일부만이면 `PARTIAL`, 없으면 `ACTIVE`.
- `LIFT`(대피 해제) 지시도 `supersedes` 로 이전 대피 지시를 무효화한다.
- 한 문자에서 같은 집결지라도 리별로 나중에 다르게 바뀔 수 있는 경우, 시나리오 데이터에서 지시를 리별로 나눠 작성한다 (예: W3-1, W3-2).

### 6-5. 경로 표시
- 기준 위치(Preset): `venue`(행사장), `seowon`(도산서원). 좌표는 7-1.
- `basePresetId`: 요청에 `usePreset` 이 있으면 그 값. 없으면 사용자 좌표에서 3,000m 이내의 가장 가까운 Preset. 없으면 `null`.
- 표시 경로: 대표 지시의 `routes` 중 `presetId = basePresetId` 인 것. 없으면 경로 없이 집결지 마커만 표시하고 "이 위치에서의 경로는 준비되지 않았습니다" 표시.
- 행정구역 확인 실패 시(Kakao 오류·타임아웃) `basePresetId` 의 Preset 행정구역으로 대체(`source = PRESET`), Preset도 없으면 `source = NONE`.

### 6-6. AI 요약
- 대상: 모든 시나리오의 모든 Alert. 서버 시작 시 백그라운드로 생성해 메모리와 `server/data/summary-cache.json` 에 저장.
- 형식: 한국어 2문장 이내, 120자 이내. 1문장: 무슨 일인지. 2문장: 누가 어디로 무엇을 해야 하는지.
- 검증: Alert의 지시 중 집결지가 있으면 요약에 그 집결지 이름이 그대로 포함되어야 한다. 실패·오류 시 `summaryFallback` 사용(`summarySource = FALLBACK`).
- 요약은 개인화하지 않는다 (판정과 무관한 문자 기준 요약).

### 6-7. AI 상담
- 근거 자료: 현재 `ScenarioState`(발령된 Alert의 원문, 지시, 상태, 집결지, 경로 거리·시간, 통제 구간)와 요청의 `context`(사용자 행정구역, 카드 배지).
- 근거 밖 질문(예: 다른 지역, 의료 판단, 실시간 도로 상황)에는 "공식 재난문자와 119 안내를 확인하세요"로 답한다.
- 집결지·경로를 새로 제안하지 않는다. 집결지 이름은 근거 자료의 표기 그대로 쓴다.
- 한국어, 4문장 이내. 오류·타임아웃 시 대표 카드 요약으로 대체 답변(`source = FALLBACK`).

---

## 7. 시나리오 데이터 (정본)

- 모든 문자는 **가상**이며 장소는 행사장 주변 실제 장소를 사용한다.
- 좌표(`lat`, `lng`)와 경로는 BE-A가 Kakao Map으로 확인해 `server/data/scenarios/*.json` 에 채운다 (TASKS A-3).
- 아래 장소가 존재하지 않거나 대피소로 부적절하면 교체 전에 사람 개발자에게 확인한다 (위험도 9).
- 문자 원문 문구 변경도 사람 확인 대상이다 (위험도 9).

### 7-1. 기준 위치 (Preset)
| id | 이름 | 주소 | 행정구역 (Region) |
|---|---|---|---|
| `venue` | 안동국제컨벤션센터 (행사장) | 경북 안동시 도산면 월천길 301 | 안동시 / 도산면 / 동부리 ❓ |
| `seowon` | 도산서원 | 경북 안동시 도산면 도산서원길 154 ❓ | 안동시 / 도산면 / 토계리 ❓ |

❓ 표시는 BE-B가 `coord2regioncode` 실제 호출로 확인 (TASKS B-3). 결과가 다르면 사람에게 알리고 7-3·7-4의 대상 리를 함께 수정한다.

### 7-2. 장소 (Place)
| id | 이름 | 용도 | note |
|---|---|---|---|
| `S1` | 도산면 행정복지센터 | 산불 1차 대피소, 홍수 토계리 대피소 | null |
| `S2` | 안동체육관 | 산불 변경 대피소 | null |
| `S3` | 한국문화테마파크 | 홍수 동부리 1차 대피소 | null |
| `S4` | 안동국제컨벤션센터 본관 | 홍수 동부리 변경 대피소 (수직 대피) | "본관 2층 이상으로 이동" |

### 7-3. 산불 시나리오 `wildfire` (제목: "도산면 산불")
| 단계 | Stage id | 라벨(제어 페이지) | push | 발신 | 긴급단계 |
|---|---|---|---|---|---|
| 1 | `W1` | 예안면 산불 발생 (행사장 비대상) | true | 안동시 | 긴급재난 |
| 2 | `W2` | 도산면 대피 권고 (집결지 미지정) | true | 안동시 | 긴급재난 |
| 3 | `W3` | 도산면 대피명령 (행정복지센터) | true | 안동시 | 긴급재난 |
| 4 | `W4` | 동부리 대피장소 변경 (안동체육관) | true | 안동시 | 긴급재난 |
| 5 | `W5` | 대피명령 해제 | true | 안동시 | 안전안내 |

**원문과 지시**

`W1` 원문:
> [시연] 예안면 야산에서 산불이 발생했습니다. 강풍으로 확산 우려가 있으니 예안면 주민과 등산객은 마을회관 등 안전한 곳으로 대피 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | vague | supersedes |
|---|---|---|---|---|---|---|---|
| `W1-1` | 안동시/예안면/전체 | 주민, 등산객 | EVACUATE | 권고 | null | true | - |

`W2` 원문:
> [시연] (대피명령 발령) 산불이 도산면 방향으로 확산 중입니다. 도산면 동부리·토계리 주민과 방문객은 지금 즉시 안전한 곳으로 대피하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | vague | supersedes |
|---|---|---|---|---|---|---|---|
| `W2-1` | 안동시/도산면/동부리, 안동시/도산면/토계리 | 주민, 방문객 | EVACUATE | 명령 | null | true | - |

`W3` 원문:
> [시연] (대피명령 발령) 도산면 동부리·토계리 주민과 방문객은 도산면 행정복지센터로 대피하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | vague | routes | supersedes |
|---|---|---|---|---|---|---|---|---|
| `W3-1` | 안동시/도산면/동부리 | 주민, 방문객 | EVACUATE | 명령 | S1 | false | `R1`(venue→S1) | `W2-1` |
| `W3-2` | 안동시/도산면/토계리 | 주민, 방문객 | EVACUATE | 명령 | S1 | false | `R2`(seowon→S1) | (위와 같은 Alert) |

`W3.supersedes = ["W2-1"]`

`W4` 원문:
> [시연] (대피장소 변경) 산불이 도산면 행정복지센터 방향으로 번지고 있습니다. 도산면 동부리 주민과 방문객은 대피장소를 안동체육관으로 변경합니다. 토계리는 기존 대피장소를 유지합니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | vague | routes |
|---|---|---|---|---|---|---|---|
| `W4-1` | 안동시/도산면/동부리 | 주민, 방문객 | EVACUATE | 명령 | S2 | false | `R3`(venue→S2) |

`W4.isCorrection = true`, `W4.supersedes = ["W3-1"]`

`W5` 원문:
> [시연] 도산면 일대 산불의 주불 진화가 완료되어 동부리·토계리 대피명령을 해제합니다. 귀가 시 잔불에 주의하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | vague |
|---|---|---|---|---|---|---|
| `W5-1` | 안동시/도산면/동부리, 안동시/도산면/토계리 | 주민, 방문객 | LIFT | 안내 | null | false |

`W5.supersedes = ["W4-1", "W3-2"]`

### 7-4. 홍수 시나리오 `flood` (제목: "도산면 호우·침수")
| 단계 | Stage id | 라벨 | push | 발신 | 긴급단계 |
|---|---|---|---|---|---|
| 1 | `F1` | 안동 호우경보 (전체 참고) | true | 기상청 | 안전안내 |
| 2 | `F2` | 토계리 대피 (행사장 비대상) | true | 안동시 | 긴급재난 |
| 3 | `F3` | 동부리 대피명령 + 월천길 통제 | true | 안동시 | 긴급재난 |
| 4 | `F4` | 동부리 대피장소 변경 (본관 수직 대피) | true | 안동시 | 긴급재난 |

`F1` 원문:
> [시연] 경북 안동에 호우경보가 발효되었습니다. 하천·계곡 접근을 삼가고 저지대 주민은 대피를 준비하시기 바랍니다. [기상청]

| 지시 | targets | action | mode | destination | vague |
|---|---|---|---|---|---|
| `F1-1` | 안동시/전체 | INFO | 안내 | null | false |

`F2` 원문:
> [시연] 안동호 수위 상승으로 도산면 토계리 저지대 침수가 우려됩니다. 토계리 주민과 관광객은 도산면 행정복지센터로 대피하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | routes |
|---|---|---|---|---|---|---|
| `F2-1` | 안동시/도산면/토계리 | 주민, 관광객 | EVACUATE | 권고 | S1 | `R2`(seowon→S1) |

`F3` 원문:
> [시연] (대피명령 발령) 도산면 동부리 일대 도로 침수가 시작되었습니다. 동부리 주민과 방문객은 한국문화테마파크로 대피하시기 바랍니다. 월천길 일부 구간은 통행이 전면 통제됩니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | routes | roadControl |
|---|---|---|---|---|---|---|---|
| `F3-1` | 안동시/도산면/동부리 | 주민, 방문객 | EVACUATE | 명령 | S3 | `R4`(venue→S3) | null |
| `F3-2` | 안동시/도산면/동부리 | 운전자 | AVOID_ROAD | 명령 | null | - | `RC1`(월천길 일부, 전면) |

`F4` 원문:
> [시연] (대피장소 변경) 한국문화테마파크 진입로가 침수되어 동부리 대피장소를 안동국제컨벤션센터 본관 2층 이상으로 변경합니다. 이동 중인 분은 본관으로 이동하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | routes |
|---|---|---|---|---|---|---|
| `F4-1` | 안동시/도산면/동부리 | 주민, 방문객 | EVACUATE | 명령 | S4 | [] (수직 대피, note 표시) |

`F4.isCorrection = true`, `F4.supersedes = ["F3-1"]`

### 7-5. 작성할 경로·통제 구간
| id | 종류 | 출발 | 도착 | 이동수단 |
|---|---|---|---|---|
| `R1` | Route | venue | S1 | CAR |
| `R2` | Route | seowon | S1 | CAR |
| `R3` | Route | venue | S2 | CAR |
| `R4` | Route | venue | S3 | WALK |
| `RC1` | RoadControl | 월천길 중 행사장 진입 구간 약 300~800m | - | - |

작성 방법: Kakao Mobility 길찾기 API로 1회 생성해 `polyline`, `distanceM`, `durationMin` 을 JSON에 저장. 사용 불가 시 Kakao Map에서 꺾이는 지점을 찍어 수동 작성 (점 10~30개).

### 7-6. 예상 배지 표 (테스트·실험 1b 정답)
각 단계 발령 직후 `POST /api/judge {usePreset}` 결과의 카드 배지. 표기 순서가 응답 `cards` 정렬 순서다 (같은 배지 안에서 최신 발령순).

**산불**
| 단계 후 | venue (동부리) | seowon (토계리) |
|---|---|---|
| W1 | W1 `NOT_MINE` | W1 `NOT_MINE` |
| W2 | W2 `NOW`(집결지 미지정), W1 `NOT_MINE` | W2 `NOW`(집결지 미지정), W1 `NOT_MINE` |
| W3 | W3 `NOW`(S1, R1), W1 `NOT_MINE`, W2 `PAST` | W3 `NOW`(S1, R2), W1 `NOT_MINE`, W2 `PAST` |
| W4 | W4 `NOW`(S2, R3), W3 `NOT_MINE`(PARTIAL), W1 `NOT_MINE`, W2 `PAST` | W3 `NOW`(S1, R2, PARTIAL), W4 `NOT_MINE`, W1 `NOT_MINE`, W2 `PAST` |
| W5 | W5 `INFO`, W1 `NOT_MINE`, W4 `PAST`, W3 `PAST`, W2 `PAST` | W5 `INFO`, W1 `NOT_MINE`, W4 `PAST`, W3 `PAST`, W2 `PAST` |

**홍수**
| 단계 후 | venue (동부리) | seowon (토계리) |
|---|---|---|
| F1 | F1 `INFO` | F1 `INFO` |
| F2 | F1 `INFO`, F2 `NOT_MINE` | F2 `NOW`(S1, R2), F1 `INFO` |
| F3 | F3 `NOW`(S3, R4, RC1), F1 `INFO`, F2 `NOT_MINE` | F2 `NOW`, F1 `INFO`, F3 `NOT_MINE` |
| F4 | F4 `NOW`(S4, note), F3 `NOW`(F3-2 통제, PARTIAL), F1 `INFO`, F2 `NOT_MINE` | F2 `NOW`, F1 `INFO`, F4 `NOT_MINE`, F3 `NOT_MINE`(PARTIAL) |

---

## 8. 앱 화면 명세 (Flutter, FE)

| id | 화면 | 구성 요소 | 데이터 |
|---|---|---|---|
| `A-1` | 시작·권한 | 알림·위치 권한 요청, 서버 연결 상태(소켓 연결됨/끊김), 기기 등록 결과 | `POST /api/devices`, Socket.IO |
| `A-2` | 홈 | 상단: 현재 위치(좌표, 행정구역 "안동시 도산면 동부리", 기준 위치 이름), 가상 위치 선택(실제 GPS / 행사장 / 도산서원). 본문: 시나리오 시작 전이면 "평상시입니다", 시작 후 배지 순 카드 목록 | `GET /api/scenario` 또는 소켓 상태 + `POST /api/judge` |
| `A-3` | 알림 상세 | ① 배지(지금 할 일/확인 필요/참고/내 대상 아님/이전 안내) ② 공식 긴급단계 태그·발신·시각 ③ `[시연]` 표시 ④ AI 요약 ⑤ 행동 문구: "대피 명령 → 안동체육관 (약 OO km, OO분)" 또는 "공식 문자가 집결지를 특정하지 않음" 또는 Place.note ⑥ 대상: 대상 지역·대상자 조건 ⑦ 판정 이유(`reason`) ⑧ 지도 ⑨ 원문 펼치기 ⑩ 이전 안내 이력("행정복지센터 → 안동체육관으로 변경") ⑪ "AI에게 물어보기" 버튼 | 상태 + 판정 |
| `A-4` | 지도 (A-3 내부) | 내 위치 마커, 기준 위치 마커, 집결지 마커, 무효된 이전 집결지 회색 마커, 경로 polyline(파랑), 통제 구간 polyline(빨강) | 상태의 Place·Route·RoadControl |
| `A-5` | AI 상담 | 채팅 목록, 입력창, 추천 질문 칩: "그래서 이게 무슨 일이야?", "어디로 가야 해?", "얼마나 걸려?", "차로 가도 돼?" | `POST /api/chat` |

**알림 동작**
| 상황 | Android | iOS |
|---|---|---|
| 앱 종료·백그라운드 | FCM 시스템 알림 (채널 `emergency_alerts`, 중요도 최대) | APNs 알림 (가능하면 `time-sensitive`) |
| 앱 실행 중 | 소켓 수신 → 앱 내 배너 + 로컬 알림(`flutter_local_notifications`) | 포그라운드 표시 옵션 활성화 + 앱 내 배너 |
| 알림 탭 | `data.alertId` 로 A-3 열기 | 동일 |

**공통 요청 규칙**: 모든 HTTP 요청과 Socket.IO 연결에 헤더 `ngrok-skip-browser-warning: true` 추가. `BASE_URL` 은 `--dart-define=BASE_URL=https://<ngrok 고정 도메인>` 으로 주입.

---

## 9. 제어 페이지 명세 (`server/public/control.html`, BE-A)

| 영역 | 내용 |
|---|---|
| 인증 | URL 쿼리 `?token=` 값을 메모리에 보관, 모든 `POST /api/control` 에 `x-control-token` 헤더로 전송 |
| 시나리오 선택 | `wildfire` / `flood` 버튼 (`available` 목록) |
| 조작 | `START`(선택 시나리오), `NEXT`, `RESET` 버튼. 처리 중 버튼 비활성화 |
| 현재 상태 | 시나리오 제목, 단계 `stageIndex+1 / totalStages`, 현재 단계 라벨, 다음 단계 라벨(`nextStageLabel`) |
| 문자 미리보기 | 최신 Alert 원문, 요약, 요약 출처(AI/FALLBACK) |
| 통계 | 소켓 연결 수, 등록 기기 수, 마지막 푸시 결과(sent/failed) |
| 로그 | 조작 시각·결과 목록 (최신 20개) |
| 실시간 | Socket.IO(`/socket.io/socket.io.js`)로 `scenario:update` 수신 시 화면 갱신 |

---

## 10. 시연 환경과 운영

### 10-1. 실행 순서 (맥북)
1. `cd server && npm run dev` → `http://localhost:3000`
2. 서버 로그에서 AI 요약 사전 생성 완료 확인 (`[ai] prewarm done n/9`)
3. `ngrok http 3000 --url=<고정 도메인>` (구버전 CLI는 `--domain=`)
4. 브라우저: `http://localhost:3000/control.html?token=<CONTROL_TOKEN>`
5. 시연 기기(Android 1대 이상, iPhone 1대 이상)에서 앱 실행 → 제어 페이지의 등록 기기 수 확인

### 10-2. 시연 전 체크리스트
- [ ] 맥북 절전 해제, 충전기 연결
- [ ] 맥북은 팀원 휴대폰 핫스팟 연결 (행사장 Wi-Fi 대비)
- [ ] 시연 기기 알림 권한·위치 권한 허용, 방해금지 모드 해제
- [ ] `RESET` 후 `START wildfire` → W1~W5 전체 1회 리허설
- [ ] 가상 위치 `도산서원` 전환 시 W4 배지가 7-6 표와 일치
- [ ] AI 상담 질문 4개 응답 확인

### 10-3. 시연 순서 (기본)
1. 산불 W1: 행사장 휴대폰 "내 대상 아님" (예안면 문자)
2. W2: "지금 할 일" + "공식 문자가 집결지를 특정하지 않음"
3. W3: 집결지(도산면 행정복지센터)와 경로 표시
4. W4: 대피장소 변경 → 이전 집결지 회색, 새 경로(안동체육관). 같은 화면에서 가상 위치를 도산서원으로 바꾸면 기존 대피소 유지
5. AI 상담: "그래서 이게 무슨 일이야?", "어디로 가야 해?"
6. (시간 여유) 홍수 F2~F4: 같은 면 다른 리 판정, 통제 구간 빨간 선, 수직 대피

### 10-4. 장애 대응
| 장애 | 대응 |
|---|---|
| 푸시 미수신 | 앱 실행 상태에서 소켓 갱신으로 진행. 제어 페이지 푸시 결과 확인 |
| ngrok 끊김 | `ngrok` 재실행 (고정 도메인이라 앱 설정 변경 불필요) |
| Kakao 행정구역 조회 실패 | 앱에서 가상 위치(행사장)로 전환 → `usePreset` 사용 |
| Cerebras 오류·한도 초과 | 요약은 캐시·대체 문구, 상담은 대체 답변으로 자동 전환 |
| 서버 재시작 | 상태 초기화됨 → 앱 재등록 필요 없음(앱 시작 시 자동 등록), `START` 부터 다시 |

---

## 11. 데이터 분석·실험 트랙 (포스터용, BE-C 주도)

서비스 코드와 분리된 `analysis/` 디렉터리에서 진행한다.

### 11-1. 데이터
- 원본: 공공데이터포털 파일데이터 「행정안전부_재난문자」 (https://www.data.go.kr/data/15170392/fileData.do), 2023-10-23 ~ 2026-10-14
- 1차 집계(재검증 필요): 2025-03 전체 2,049건, 2025-03-22~31 수신지역에 안동시·의성군·청송군·영양군·영덕군 포함 285건
- 원본 CSV는 저장소에 커밋하지 않는다. 필터 결과 CSV(285건)는 `analysis/data/` 에 커밋한다.
- 재파싱 시 본문 내 줄바꿈을 처리하는 CSV 파서를 사용한다 (pandas `read_csv` 기본 따옴표 처리). 포털 표기 행 수(59,799)와 다르면 원인을 기록한다.

### 11-2. 분석 지표
| id | 지표 | 필수 |
|---|---|---|
| H1 | 수신지역이 시·군 전체인 대피 문자 중 본문이 읍·면·리 단위로 대상을 좁힌 비율 (지자체별) | 필수 |
| H2 | 대피·집결 문자 중 집결지 없이 "안전한 곳"처럼 표현한 비율 | 필수 |
| H4 | 같은 대상의 지시가 변경·정정된 사례 수와 간격(분) | 필수 |
| H6 | "등산객", "관광객", "방문객" 언급 문자 수 | 필수 |
| H7 | 풍속 7m/s 이상 시간대와 미만 시간대의 대피 문자 수·간격·정정 수 비교 (ASOS: 안동 136, 의성 278, 청송 276, 영덕 277) | 필수 |
| H3 | 집결지가 주소 없이 시설명만 있는 비율 | 선택 |
| H5 | 집결지 중 공식 대피시설 목록에 없는 비율 | 선택 |
| H8 | 읍·면별 첫 대피명령 시각과 동서 위치의 관계 | 선택 |

H7·H8은 상관 관계로만 기술한다.

### 11-3. 처리 절차
1. CSV 재파싱 → 285건 재확인
2. Cerebras로 지시 단위 추출 (10건씩 묶음 호출, 출력 형식은 API_BE-C.md 부록)
3. 대피·집결·정정 문자는 사람이 전수 검수, 나머지는 행동 분류만 검수
4. 지표 계산 → 그래프 PNG (`analysis/out/`)

### 11-4. 실험
| id | 실험 | 방법 | 담당 |
|---|---|---|---|
| E1 | AI 추출 정확도 | 11-3 검수 결과와 AI 추출 결과를 항목별 비교(지시 분리 개수, 행동, 대상, 집결지, 정정 여부) | BE-C |
| E1b | 판정 규칙 검증 | 7-6 예상 배지 표를 정답으로 `judge` 결과와 비교 (자동 테스트) | BE-B |
| E2 | 사용성 | 참가자 20~30명. 독립변인: 원문+공식 긴급단계 화면 / 앱 카드 화면. 종속변인: 적용 여부 정답, 행동·집결지 정답, 응답 시간, 놓침 건수(대상인데 놓침), 착각 건수(비대상인데 대상이라 답함). 4문항 중 2문항은 대상 위치, 2문항은 비대상 위치. 방식 배정은 참가자마다 교차 | FE 주도, 전원 |

---

## 12. 저장소 구조와 소유권

```
/                         (monorepo, main 브랜치 단일)
├─ docs/                  문서 (사람만 수정)
├─ app/                   Flutter 앱                          FE
├─ server/
│  ├─ server.ts           커스텀 서버, Socket.IO 초기화       BE-A
│  ├─ public/control.html 제어 페이지                          BE-A
│  ├─ data/
│  │  ├─ scenarios/       wildfire.json, flood.json            BE-A
│  │  ├─ fixtures/        목업 상태·판정 응답 JSON             BE-A (생성), 각자 추가 가능
│  │  └─ summary-cache.json  AI 요약 캐시 (git 제외)           BE-C
│  ├─ secrets/            서비스 계정 키 등 (git 제외)
│  └─ src/
│     ├─ contracts.ts     공용 타입 (정본: API_SPEC §2)        BE-A (변경은 사람 승인)
│     ├─ app/api/scenario/route.ts                             BE-A
│     ├─ app/api/control/route.ts                              BE-A
│     ├─ app/api/devices/route.ts                              BE-B
│     ├─ app/api/judge/route.ts                                BE-B
│     ├─ app/api/chat/route.ts                                 BE-C
│     ├─ modules/scenario/                                     BE-A
│     ├─ modules/push/                                         BE-B
│     ├─ modules/judge/                                        BE-B
│     └─ modules/ai/                                           BE-C
└─ analysis/              데이터 분석 (Python)                 BE-C
```
- 초기 골격(모든 파일의 첫 버전, 스텁 포함)은 BE-A가 만든다 (TASKS A-0). 이후에는 위 소유자만 해당 파일을 수정한다.
- 다른 담당자 파일 수정이 필요하면 소유자에게 요청한다 (위험도 8).

---

## 13. 환경 변수·비밀 정보

`server/.env.local` (git 제외, `server/.env.example` 은 커밋)
```
PORT=3000
CONTROL_TOKEN=            # 제어 API 인증 토큰 (임의 문자열)
KAKAO_REST_API_KEY=       # Kakao Local API, Kakao Mobility 길찾기
CEREBRAS_API_KEY=
CEREBRAS_MODEL=           # Cerebras 콘솔 또는 GET /v1/models 에서 확인한 모델 ID
FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json
```

커밋 금지 목록: `.env*`(예시 제외), `server/secrets/**`, `*.p8`, `google-services.json`, `GoogleService-Info.plist`, `server/data/summary-cache.json`, 원본 재난문자 CSV.
앱의 Firebase 설정 파일은 FE 로컬에만 둔다.

---

## 14. 에이전트 작업 규칙

### 14-1. 결정 정책
- 결정의 주체는 사람 개발자다.
- 선택지의 위험도를 1~10으로 평가해 **8 이상이면 작업을 멈추고 사람에게 묻는다.** 7 이하는 에이전트가 결정하고 커밋 메시지에 한 줄로 기록한다.

| 위험도 | 예시 |
|---|---|
| 10 | 비밀 키·토큰 커밋 또는 외부 노출, `git push --force`, 히스토리 재작성, 다른 사람 작업물 삭제 |
| 9 | `contracts.ts`·API 요청/응답 형태 변경, 시나리오 문구·장소·대상 변경, 결제·새 계정이 필요한 서비스 추가 |
| 8 | 다른 담당자 소유 파일 수정, API 엔드포인트 추가·삭제, 핵심 라이브러리 교체(Socket.IO, firebase-admin 등), 시연 흐름 변경 |
| 7 이하 | 자기 모듈 내부 구현·리팩터링, 로그, 자기 모듈 테스트, 오타 수정 |

- 질문 형식: 상황 1줄, 선택지 2~3개, 추천안과 이유 1줄, 영향받는 담당자.

### 14-2. Git 규칙
- PR 없이 `main` 에 직접 커밋·푸시한다.
- 작업 시작 전: `git pull --rebase origin main`
- 푸시 전 (반드시):
  1. `git pull --rebase origin main`
  2. 충돌 발생 시: 자기 소유 파일이면 해결 → `git add` → `git rebase --continue`. 다른 사람 소유 파일이면 `git rebase --abort` 후 사람에게 알린다.
  3. 서버 변경 시 `cd server && npm run build`, 앱 변경 시 `cd app && flutter analyze` 통과 확인
  4. `git push origin main`
- 커밋 메시지 접두어: `[A]`, `[B]`, `[C]`, `[FE]`, `[DOC]`. 예: `[B] judge: 리 단위 판정 규칙 구현`
- 30~60분마다 작게 커밋한다. `--force` 금지.

---

## 15. 일정 (H0 = 개발 시작, 예: 18:00)

| 시점 | 마일스톤 |
|---|---|
| H0 ~ H1 | 저장소 골격·스텁 main 반영 (A-0), 외부 계정·키 발급 (B-1, C-1 시작, F-1) |
| H1 ~ H5 | 모듈별 병렬 개발 (목업·스텁 사용) |
| **H5** | **1차 통합**: START → 푸시 수신 → 상세 화면 판정·지도 → AI 상담 (Android) |
| H5 ~ H8 | 시나리오 데이터 완성, iOS 푸시, 화면 보완, E2 실험 진행 |
| **H8** | **기능 동결** (이후 버그 수정만) |
| H8 ~ H10 | 리허설, 시연 영상 촬영, 분석 그래프 마무리 |
| H10 이후 | 포스터·보고서 작성, 발표 연습 |

---

## 16. 미확인 사항
| 항목 | 확인 방법 | 담당 | 기한 |
|---|---|---|---|
| 행사장·도산서원의 법정리 (동부리·토계리) | `coord2regioncode` 실제 호출 | BE-B | H3 |
| 장소 S1~S4 존재·좌표·대피소 적합성 | Kakao Map 검색 | BE-A | H4 |
| Kakao Mobility 길찾기 API 사용 가능 여부 | REST 키로 1회 호출 | BE-A | H4 |
| Flutter 카카오맵 패키지와 필요한 키 종류 | 30분 스파이크 | FE | H1 |
| Dart `socket_io_client` 와 서버 Socket.IO 버전 호환 | 패키지 문서 + 연결 테스트 | FE, BE-A | H2 |
| Cerebras 모델 ID와 실제 호출 한도 (무료 체험 등급은 분당 약 5회로 알려짐) | 콘솔·`GET /v1/models` | BE-C | H1 |
| ngrok 고정 도메인과 CLI 옵션 | `ngrok version`, 대시보드 | BE-A | H2 |
| 정부 앱 2종의 문자 해석 기능 유무 | 휴대폰 설치 후 확인·캡처 | FE | H9 |
| 계획서·보고서 제출 마감, 발표 시간 | 현장 공지 | 전원 | 즉시 |
