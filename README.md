# 그래서, 어디로? (sowhere)

재난문자가 나에게 해당하는지, 무엇을 해야 하는지, 어디로 가야 하는지를 위치 기준으로 알려 주는 모바일 앱.

## 구조

```
docs/                  기획서, 작업 분배, API 명세
app/                   Flutter 앱                         FE
server/                Next.js + Socket.IO 서버
├─ public/             제어 페이지                         BE-A
├─ data/scenarios/     시나리오 JSON                       BE-A
├─ data/fixtures/      목업 JSON                           BE-A
└─ src/
   ├─ app/api/         scenario, control                   BE-A
   │                   devices, judge                      BE-B
   │                   chat                                BE-C
   └─ modules/         scenario                            BE-A
                       push, judge                         BE-B
                       ai                                  BE-C
analysis/              데이터 분석 (Python)                BE-C
```

작업 전 `docs/PROJECT_PLAN.md` 와 `docs/TASKS.md` 를 먼저 읽는다.
비밀 정보(`.env.local`, `server/secrets/`, Firebase 설정 파일)는 커밋하지 않는다.
