# 그래서, 어디로? (sowhere) · Flutter 화면 초안

재난문자 대응 앱 "그래서, 어디로?"의 화면 초안 v28
(https://claude.ai/artifact/4VLJW2DxVXq1h2d8zdX2DC)을 Flutter로 옮긴 앱입니다.
화면과 화면 이동만 만들었고, 데이터는 모두 시연용 더미 값입니다.

## 실행

Flutter 3.50 이상(Dart 3.14 이상)이 필요합니다.

```bash
flutter pub get
flutter run            # 연결된 기기나 에뮬레이터에서 실행
flutter run -d chrome  # 웹 브라우저에서 바로 보기
```

검사와 테스트:

```bash
flutter analyze
flutter test
```

## 화면과 경로

| 경로 | 화면 |
| --- | --- |
| `/` | A-0 온보딩 1/3 · 언어 선택 |
| `/start` | A-1 온보딩 2/3 · 알림·위치·SOS 정보 제공 동의 |
| `/profile` | A-1b 온보딩 3/3 · SOS 기본 정보 (한 항목씩, 나이·신장은 휠) |
| `/profile?edit=1` | 설정에서 기본 정보 고치기 (모든 항목을 한 화면에) |
| `/home` | A-2 홈 (평상시 / 산불 진행 중). A-2a 위치 기준 목록은 위치 알약 아래로 펼쳐짐 |
| `/home/alert/:id` | A-3 알림 상세 (원문은 제목 옆 "원문" 칩 → 창) |
| `/home/alert/:id/ask` | A-5 AI에게 묻기 |
| `/home/sos` | A-6 SOS 구조 요청 (2초 길게 눌러 보내기) |
| `/home/sos/sent` | A-7 보낸 뒤 |

산불 시나리오는 홈 오른쪽 위 설정 버튼에서 켜고 끕니다.

## 폴더

```
lib/
  main.dart              앱 시작, 라이트 모드 테마, 한국어 로케일
  router.dart            go_router 경로
  theme/                 색(tokens.dart), 글자 단계(app_type.dart), 테마
  data/                  모델과 더미 데이터(dummy_data.dart)
  state/app_state.dart   앱 상태(ChangeNotifier + InheritedNotifier, 패키지 없음)
  widgets/               버튼·칩·카드·SOS 막대, 휠·목록 시트, 지도 자리, 길게 누르기 버튼
  screens/               화면 9개
assets/icons/            3D 아이콘 10개 (화면 초안과 같은 파일)
assets/fonts/            폰트 넣을 자리 (지금은 비어 있음)
test/widget_test.dart    화면 흐름 테스트 5개
docs/preview/            테스트 환경에서 그린 화면 그림 (아래 참고)
```

## 자리만 만든 것 (실제 연결 없음)

- **폰트**: Pretendard(본문)와 Paperlogy(제목) 파일이 없어서 기기 기본 폰트로 보입니다.
  파일을 `assets/fonts/`에 넣고 `pubspec.yaml`의 `fonts:` 주석을 풀면 바로 적용됩니다.
  파일 이름은 주석에 적힌 것과 맞춰 주세요.
- **지도**: 카카오맵 대신 화면 초안의 그림을 그대로 그린 자리(`widgets/map_placeholder.dart`)입니다.
  도착지 3D 핀만 이미지로 올렸습니다. "길 안내 시작"은 안내 문구만 띄웁니다.
- **재난문자 수신, 위치(GPS), 대상 판정**: 더미 데이터로 대신합니다.
  위치 기준을 "실제 GPS"로 고르면 "확인 필요" 상태를 보여 줍니다.
- **AI 상담**: 정해진 답만 돌려줍니다(`Dummy.cannedAnswer`).
- **SOS 전송, 음성 녹음, 119 전화**: 실제로 보내거나 걸지 않습니다. 보낸 내용은 앱 상태에만 남습니다.
- **언어**: 언어를 골라도 화면 글자는 한국어 그대로입니다.
- **SOS 화면(A-6) 3D 아이콘**: 아직 없어서 비워 뒀습니다. 생기면 `Icons3d.sos`에 경로만 넣으면 나옵니다.

## 화면 초안과 다르게 정한 것

- 설정 버튼은 시연용 시트를 엽니다: 산불 시나리오 켜기/끄기, 기본 정보 고치기, 언어 다시 고르기.
- 위치 기준마다 홈 내용이 다릅니다. 행사장은 안동체육관, 도산서원은 도산면 행정복지센터,
  실제 GPS는 "확인 필요"입니다.
- A-7 보낸 뒤 화면에 홈으로 돌아가는 X 버튼을 넣었습니다.
- A-1b에서 답한 항목은 최근 것부터 새 질문 아래에 쌓이고, 쌓인 칸도 눌러서 고칠 수 있습니다.

## 화면 그림 (docs/preview)

에뮬레이터 없이 Flutter 테스트 환경에서 393×852 크기로 그린 그림입니다.
제목도 Pretendard로 그렸고, 중국어·일본어 글자는 테스트용 폰트에 없어 네모로 보입니다.
실제 기기에서는 기기 폰트로 보입니다. 그림자 흐림은 테스트 환경에서 그려지지 않아 진하게 보일 수 있습니다.
