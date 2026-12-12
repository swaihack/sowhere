# 그래서, 어디로? (sowhere)

재난문자를 AI가 읽어, 지역을 잘 모르는 사람에게 내가 대상인지, 어디로 어떻게 가야 하는지 알려 주고 구조 요청까지 이어 주는 안동 산불 대피 앱.

> 시연용 프로젝트다. 재난문자와 SOS 관제는 가상이며 실제 119에 신고되지 않는다.

## 구조

```
docs/                  기획서, 작업 분배, API 명세, 과정 기록
app/                   Flutter 앱                             FE
server/                Next.js + Socket.IO 서버
├─ public/             제어 페이지, 가상 관제 화면             BE-A
├─ data/               시나리오, 가상 기관, 목업               BE-A
└─ src/
   ├─ app/api/         scenario, control, sos                  BE-A
   │                   devices, judge, routes                  BE-B
   │                   chat, extract                           BE-C
   └─ modules/         scenario, sos                           BE-A
                       push, judge, route                      BE-B
                       ai                                      BE-C
analysis/              데이터 분석 (Python)                    BE-C
```

작업 전 `docs/PROJECT_PLAN.md` 와 `docs/TASKS.md` 를 먼저 읽는다.
비밀 정보(`.env.local`, `server/secrets/`, Firebase 설정 파일)는 커밋하지 않는다.
