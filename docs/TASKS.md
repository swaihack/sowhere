# 작업 분배 (TASKS)

> 팀: 백엔드 3명(BE-A, BE-B, BE-C), 프론트·디자인 1명(FE). 개발 시간 10시간 (H0 ~ H10).
> 전체 구조는 `PROJECT_PLAN.md`, 인터페이스는 `API_SPEC.md`, 담당자별 구현 상세는 `API_BE-A.md` / `API_BE-B.md` / `API_BE-C.md`.

---

## 0. 작업 규칙 요약 (전원, 에이전트 포함)

1. **분리 원칙**: 한 담당자 안에서 순서가 있는 작업(A가 끝나야 B 가능)은 한 작업 패키지로 묶었다. 담당자 사이 의존은 `API_SPEC.md` 의 인터페이스와 스텁·목업으로 끊었다. 다른 담당자 작업 완료를 기다리지 말고 스텁·목업으로 먼저 진행한다.
2. **파일 소유권**: PROJECT_PLAN §12 표의 소유자만 해당 파일을 수정한다. 다른 담당자 파일 수정은 위험도 8 → 사람에게 묻는다.
3. **결정 정책**: 위험도 8 이상만 사람에게 묻는다 (PROJECT_PLAN §14-1). 그 외는 에이전트가 결정하고 커밋 메시지에 기록한다.
4. **Git**: PR 없이 `main` 직접 푸시. 푸시 전 반드시 `git pull --rebase origin main` → 충돌 해결 → 빌드 확인 → 푸시. `--force` 금지 (PROJECT_PLAN §14-2).
5. **커밋**: 30~60분마다, 접두어 `[A]` `[B]` `[C]` `[FE]` `[DOC]`.
6. **비밀 정보**: `.env.local`, `server/secrets/`, `.p8`, Firebase 설정 파일은 커밋하지 않고 메신저로 전달한다.

---

## 1. 담당 개요

| 담당 | 영역 | 작업 패키지 | 소유 경로 |
|---|---|---|---|
| BE-A | 서버 골격, 시나리오 엔진, 소켓, 제어 페이지, 시나리오 데이터, 시연 운영 | A-0, A-1, A-2, A-3, A-4 | `server/server.ts`, `server/public/`, `server/data/scenarios/`, `server/data/fixtures/`, `server/src/contracts.ts`, `server/src/modules/scenario/`, `server/src/app/api/scenario/`, `server/src/app/api/control/` |
| BE-B | Firebase·Kakao 설정, 기기 등록, 푸시, 위치 판정 | B-1, B-2, B-3 | `server/src/modules/push/`, `server/src/modules/judge/`, `server/src/app/api/devices/`, `server/src/app/api/judge/` |
| BE-C | AI 요약·상담, 데이터 분석·실험 E1 | C-1, C-2 | `server/src/modules/ai/`, `server/src/app/api/chat/`, `analysis/` |
| FE | Flutter 앱, 디자인, 실험 E2 자극물, 포스터 디자인 | F-1, F-2, F-3, F-4 | `app/` |

---

## 2. BE-A

### A-0. 저장소·서버 골격 [H0 ~ H1] ⚠️ 최우선 (다른 BE의 코드 작업 시작 조건)
- 내용: 모노레포 디렉터리, Next.js(TS) + 커스텀 `server.ts` + Socket.IO, `contracts.ts`(API_SPEC §2 그대로), 5개 Route Handler 첫 버전, 4개 모듈 스텁(API_SPEC §9), 목업 JSON 2개, `.env.example`, `.gitignore`, `server/README.md`(실행 방법)
- 상세: API_BE-A §2
- 완료 기준: API_BE-A §2-5 전부 + main 푸시 + 전원 공지 "A-0 완료"

### A-1. 시나리오 엔진·상태·소켓·제어 API [H1 ~ H4]
- 내용: 시나리오 JSON 로드, START/NEXT/RESET, supersedes 반영, AlertView 생성(요약은 `getSummary`), `version` 관리, `scenario:update` 전송, 푸시 호출(`sendAlertPush`), `GET /api/scenario`, `POST /api/control`(토큰 인증, 오류 코드), 요청 직렬화
- 상세: API_BE-A §3 ~ §5
- 완료 기준: 산불·홍수 전 단계 발령, §7-6의 PAST/PARTIAL 상태 일치, 409·401 동작

### A-2. 제어 페이지 [H4 ~ H5]
- 내용: `public/control.html` (PROJECT_PLAN §9)
- 완료 기준: START/NEXT/RESET, 현재·다음 단계, 문자 미리보기, 통계, 푸시 결과, 로그, 소켓 실시간 갱신

### A-3. 시나리오 데이터 완성 [H2 ~ H6] (A-1과 교대로 진행)
- 내용: Preset 2개·Place 4개 좌표, Route R1~R4, RoadControl RC1, `summaryFallback`, 검증 스크립트 (API_BE-A §7)
- 시나리오 문구·장소·대상 변경은 위험도 9 → 사람에게 묻는다
- 완료 기준: 검증 스크립트 통과 + BE-B·FE에게 "좌표 확정" 공지

### A-4. 시연 운영 [H6 ~ H10]
- 내용: ngrok 계정·고정 도메인 확보(H2까지), 실행 순서 문서화(`server/README.md`), PROJECT_PLAN §10 체크리스트 운영, 리허설 진행, 시연 영상 촬영 시 제어 담당
- 완료 기준: 외부 LTE 휴대폰에서 `https://<도메인>/api/scenario` 200, 리허설 2회 무중단

---

## 3. BE-B

### B-1. 외부 서비스 설정 [H0 ~ H1] (A-0과 병렬)
- 내용: Firebase 프로젝트·Android/iOS 앱 등록·서비스 계정 키·FE 멤버 추가, Kakao 앱·REST 키, FE 지도 패키지에 맞춘 플랫폼 등록 (API_BE-B §2)
- 외부 대기: FE의 applicationId·번들 ID 공지(H0+10분), FE의 지도 패키지 결정(H1), FE의 APNs 키(.p8, H3)
- 완료 기준: API_BE-B §2-3

### B-2. 기기 등록·푸시 모듈 [H1 ~ H4]
- 내용: `POST /api/devices`, 기기 Map, `sendAlertPush()`(FCM, 무효 토큰 정리), 테스트 발송 스크립트 (API_BE-B §3, §4)
- 완료 기준: Android 실기기 테스트 푸시 수신(H4), iOS는 APNs 키 연결 후(H6까지)

### B-3. 위치 판정 [H3 ~ H7]
- 내용: Kakao 좌표→행정구역, 판정 규칙 순수 함수, `POST /api/judge`, Preset 실측(A-3 좌표 확정 후), 판정 테스트 = 실험 E1b (API_BE-B §5)
- 대기 중 진행: 좌표 확정 전에는 PROJECT_PLAN §7-1의 행정구역 값으로 테스트 작성
- 완료 기준: API_BE-B §7

---

## 4. BE-C

### C-1. AI 요약·상담 [H0 ~ H5]
- H0 ~ H1 (A-0 전): Cerebras 키 발급·`GET /v1/models` 로 모델 후보 확인, 한국어 응답 비교, 프롬프트 초안
- H1 ~ H5: `cerebras.ts`, `prewarmSummaries`·`getSummary`(캐시 파일 포함), `POST /api/chat`, 대체 처리 (API_BE-C §2 ~ §4)
- 완료 기준: API_BE-C §6

### C-2. 데이터 분석·실험 E1 [H4 ~ H10] (C-1 완료 후, 서버와 독립)
- 내용: 원본 CSV 재파싱(285건 재확인), Cerebras 지시 추출(다른 팀원 키 또는 요약 사전 생성 이후), 검수표 생성, 대피·집결·정정 문자 전수 검수, H1·H2·H4·H6·H7 그래프, E1 결과 (API_BE-C §7)
- 원본 CSV 위치: 팀원 Mac의 Aside 작업 폴더 (`행정안전부_재난문자_20261014.csv`, `경북산불_재난문자_20250322-0331_5개시군.csv`). 원본은 커밋하지 않는다.
- 검수 인력이 부족하면 H8 이후 BE-A·BE-B가 검수를 나눠 맡는다
- 완료 기준: API_BE-C §7-6

---

## 5. FE

### F-1. 앱 기반·연결 [H0 ~ H2]
- H0+10분: Android applicationId·iOS 번들 ID 확정 후 공지 (기본값 `kr.sos.sowhere`)
- H0 ~ H1: Kakao Map Flutter 패키지 스파이크(30분) → 선택 결과와 필요한 키 종류(네이티브 앱 키 / JavaScript 키 + 도메인)를 BE-B에 공지
- 내용: `app/` Flutter 프로젝트, 알림·위치 권한, `BASE_URL`(`--dart-define`), HTTP 클라이언트(`ngrok-skip-browser-warning` 헤더), Socket.IO 클라이언트(서버 Socket.IO v4 호환 패키지 버전 확인), 목업 모드(`server/data/fixtures/*.json` 을 앱 assets로 복사해 사용)
- 완료 기준: 목업 모드에서 홈 카드 목록 표시, 실서버 연결 시 `scenario:update` 수신 로그

### F-2. 푸시 [H2 ~ H5]
- 외부 대기: Firebase 설정 파일(B-1, H1)
- 내용: `firebase_core`·`firebase_messaging`, Android 채널 `emergency_alerts`(중요도 최대), Android 13+ 알림 권한, iOS 기능(Push Notifications, Background Modes → Remote notifications, Time Sensitive Notifications), APNs 인증키(.p8) 생성 후 BE-B에 전달 또는 Firebase에 직접 업로드, FCM 토큰 → `POST /api/devices`, 포그라운드 수신 시 로컬 알림(`flutter_local_notifications`), 알림 탭 → `data.alertId` 로 상세 화면
- 완료 기준: Android에서 제어 페이지 START → 알림 탭 → 상세 화면 열림(H5), iOS 동일(H7)

### F-3. 화면 [H1 ~ H8]
- 내용: PROJECT_PLAN §8의 A-1 ~ A-5
- 우선순위: ① A-3 상세 + A-4 지도(경로·집결지·이전 집결지 회색·통제 구간 빨강) ② A-2 홈 카드 목록·위치 표시·가상 위치 전환 ③ A-5 AI 상담 ④ 디자인 다듬기
- 규칙: 모든 카드·화면에 `[시연]` 표시, 원문 펼치기 필수, 집결지가 없으면 "공식 문자가 집결지를 특정하지 않음", `routePresetId` 가 없으면 "이 위치에서의 경로는 준비되지 않았습니다"
- 소켓 `scenario:update` 수신 시 `version` 이 커졌으면 `POST /api/judge` 재호출 (500ms 디바운스)
- 완료 기준: PROJECT_PLAN §7-6 표대로 기기 화면 배지가 나옴 (venue·seowon 전환), 상담 질문 4개 동작

### F-4. 실험 자극물·정부 앱 확인·포스터 디자인 [H6 ~]
- E2 자극물 (H6 ~ H7): 문항 4개 × (원문+공식 긴급단계 화면 / 앱 카드 화면) 이미지 8장, 각 문항 위치 표시(★) 지도 이미지. 2문항 대상 위치, 2문항 비대상 위치 (PROJECT_PLAN §11-4)
- E2 진행 (H7 ~ H8): 기록지(정답, 응답 시간, 놓침, 착각) 준비, 진행 리드
- 정부 앱 확인 (H9까지): 안전디딤돌·Emergency Ready App 설치 → 문자 상세 화면, 정정 표시, 지도 연결 여부 캡처
- 포스터 디자인 (H10 이후): BE-C의 그래프·문장, BE-B의 E1b 결과 반영

---

## 6. 담당자 간 대기 지점

| 기다리는 작업 | 필요한 것 | 제공 | 예정 | 기다리는 동안 |
|---|---|---|---|---|
| BE-B, BE-C 서버 코드 | A-0 골격 | BE-A | H1 | B-1 외부 설정, C-1 키·프롬프트, C-2 분석 |
| B-1 Firebase 앱 등록 | applicationId·번들 ID | FE | H0+10분 | Firebase 프로젝트 생성 |
| B-1 Kakao 플랫폼 등록 | 지도 패키지·키 종류 | FE | H1 | REST 키로 서버 API 테스트 |
| F-2 푸시 | Firebase 설정 파일 | BE-B | H1 | F-1, F-3 |
| B-2 iOS 푸시 | APNs 키(.p8) | FE | H3 | Android 먼저 |
| B-3 Preset 실측 | 확정 좌표 | BE-A | H4 | 문서 값으로 테스트 작성 |
| FE 실서버 연동 | 동작하는 서버 | BE 전원 | H5 | 목업 모드 |
| F-4 E2 자극물 | 상세 화면 | FE | H6 | - |
| 포스터 | 그래프·실험 결과 | BE-C, BE-B, FE | H10 | - |

---

## 7. 통합 체크포인트

| 시점 | 이름 | 확인 항목 | 주관 |
|---|---|---|---|
| H1 | CP1 골격 | 전원 `git pull` 후 `cd server && npm run dev` 성공, 5개 API 스텁 200 | BE-A |
| H5 | CP2 Android 1차 통합 | 제어 페이지 START wildfire → Android 푸시 수신 → 탭 → 상세 화면 배지·요약·지도(W3에서 경로 R1) → AI 상담 1회 응답 | BE-A |
| H8 | CP3 기능 동결 | iOS 푸시 포함, 산불·홍수 전 단계가 §7-6 표와 일치, ngrok 경유 LTE 접속, 장애 대응(§10-4) 1회씩 시험 | BE-A |
| H10 | CP4 리허설 | PROJECT_PLAN §10-3 순서로 2회 무중단, 시연 영상 촬영 완료 | 전원 |

H8 이후에는 버그 수정만 한다. 새 기능 추가는 위험도 8.

---

## 8. 시간표

| 시간 | BE-A | BE-B | BE-C | FE |
|---|---|---|---|---|
| H0 ~ H1 | A-0 골격 | B-1 Firebase·Kakao | C-1 키·모델·프롬프트 | F-1 식별자 공지, 지도 스파이크 |
| H1 ~ H2 | A-1 엔진 | B-2 기기 등록 | C-1 요약 모듈 | F-1 연결·목업 |
| H2 ~ H3 | A-1 / A-3 좌표 | B-2 FCM 발송 | C-1 요약 모듈 | F-2 푸시 |
| H3 ~ H4 | A-1 제어 API / A-3 | B-3 판정 규칙·테스트 | C-1 상담 API | F-2 푸시 / F-3 상세 |
| H4 ~ H5 | A-2 제어 페이지 | B-3 Kakao·judge API | C-1 마무리 / C-2 재파싱 | F-3 상세·지도 |
| **H5** | **CP2** | **CP2** | **CP2** | **CP2** |
| H5 ~ H6 | A-3 경로·통제 구간 | B-3 Preset 실측, iOS 푸시 | C-2 지시 추출 | F-3 홈·가상 위치 |
| H6 ~ H7 | A-4 ngrok·운영 문서 | B-3 E1b 결과 | C-2 검수 | F-4 E2 자극물 / F-3 상담 |
| H7 ~ H8 | 버그 수정, E2 보조 | 버그 수정, E2 보조 | C-2 검수·지표 | F-4 E2 진행, iOS 확인 |
| **H8** | **CP3 기능 동결** | | | |
| H8 ~ H10 | 리허설·영상 제어 | 버그 수정·검수 지원 | C-2 그래프·E1 | 영상 촬영, 정부 앱 캡처 |
| H10 ~ | 포스터·발표 (전원) | | | |

---

## 9. 서브 에이전트에 작업을 넘길 때

서브 에이전트에게는 아래를 함께 전달한다.
1. 읽을 문서: `docs/PROJECT_PLAN.md` §1·§4·§6·§12·§14, `docs/API_SPEC.md` 전체, 담당자별 API 문서 중 해당 절
2. 작업 패키지 ID와 완료 기준 (이 문서 §2 ~ §5)
3. 수정 가능한 파일 경로 목록 (소유 경로만)
4. 금지 사항: `contracts.ts` 변경, 다른 담당자 파일 수정, 시나리오 문구 변경, 비밀 정보 커밋, `git push --force`
5. 종료 시 보고 형식: 변경 파일 목록, 실행한 테스트 명령과 결과, 위험도 8 이상으로 판단해 멈춘 결정(있으면)
