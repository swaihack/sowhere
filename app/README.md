# 레벤 (sowhere) · Flutter 앱

재난문자 대응 앱 "레벤"의 Flutter 앱입니다.
`server/`의 시연 서버(API_SPEC.md)에 붙어서 재난문자 판정, 대피 경로, AI 상담, 가상 관제 SOS를 보여 줍니다.

## 실행

Flutter 3.50 이상(Dart 3.14 이상)이 필요합니다.

```bash
flutter pub get
flutter run                                              # 기본 서버(ngrok 주소)에 붙어요
flutter run --dart-define=BASE_URL=https://다른-주소.ngrok-free.dev   # 다른 서버
flutter run --dart-define=MAP=vector                     # 카카오 지도 대신 직접 그린 지도
```

- 기본 서버 주소는 `lib/config.dart`의 ngrok 주소입니다. 모든 요청에 `ngrok-skip-browser-warning` 헤더를 붙여요.
- 기기에서는 `https://` 주소만 됩니다. `http://` 주소(같은 와이파이의 노트북 등)는 iOS ATS와 Android 평문 통신 차단에 막혀요.
- 시나리오 진행(START, NEXT, RESET)은 서버의 `/control` 화면에서 합니다. 앱은 `/api/control`을 부르지 않아요.
- 앱 안에는 카카오·AI 키가 없습니다. 지도는 서버의 `/map` 페이지를 WebView로 띄워요.
  **카카오 개발자 콘솔에서 ngrok 도메인을 JavaScript 키의 사이트 도메인으로 등록해야** 지도 타일이 나옵니다.
  10초 안에 지도가 준비되지 않으면 직접 그린 지도로 바꿔요.

검사와 테스트:

```bash
flutter analyze
flutter test                                              # 가짜 서버로 도는 테스트
LIVE_BASE_URL=http://localhost:3000 flutter test --tags live   # 실제 서버에 붙는 테스트
```

## 안드로이드 푸시

1. `app/android/app/google-services.json`은 저장소에 들어 있어요. 따로 받을 것은 없어요. 서버용 `firebase-service-account.json`은 비밀이라 절대 올리지 않아요.
2. 앱을 설치하고 온보딩을 끝내면 알림 권한을 물어요. 허용해야 푸시가 와요.
3. 앱을 화면 밖으로 보내거나 화면을 끄고, 서버 제어 화면에서 다음 단계를 눌러요. 알림을 누르면 그 문자가 열려요.
4. 서버 로그에 `[push] G2 sent=1`이 나오면 Firebase가 받은 거예요.

알림 채널은 `emergency_alerts`(높음, 진동)이고 `MainActivity.kt`에서 만들어요. 아이폰 푸시는 없어요.
**실제 폰에서는 아직 확인하지 않았어요.**

## 실제로 하는 것과 시연용인 것

| 실제 | 시연용 |
| --- | --- |
| 서버 상태 조회, socket.io `scenario:update` 받기, 기기 등록 | 재난문자는 서버 시나리오(G0~G5)가 만든 것 |
| 판정(`/api/judge`), 경로(`/api/route`), AI 상담(`/api/chat`) | 피난처 혼잡도, 도로 상태 |
| SOS 보내기·3초 조회·설명 추가·취소(`/api/sos`) | 관제는 가상 관제 화면. 실제 119에 신고되지 않아요 |
| GPS(geolocator), 119 전화 앱 열기(url_launcher) | 앱이 켜져 있으면 새 문자를 앱 안 배너로 보여 줌. 안드로이드 푸시는 아래 참고 |

## 화면과 경로

| 경로 | 화면 |
| --- | --- |
| `/` → `/start` → `/profile` | 온보딩 (언어, 동의, SOS 기본 정보). 끝내면 다음부터 건너뜀 |
| `/home` | 홈: 위치 기준, 지금 할 일 카드, 다른 문자, 설정 시트 |
| `/home/alert/:id` | 알림 상세 (지도, 요약, AI가 읽은 결과, 바뀐 순서, 원문) |
| `/home/route?mode=WALK\|CAR` | 대피 경로 (이동수단은 시트에서 고름) |
| `/home/ask`, `/home/alert/:id/ask` | AI에게 묻기 |
| `/home/sos`, `/home/sos/status` | SOS 보내기, 보낸 뒤 상태 |

## 폴더

```
lib/
  config.dart        서버 주소, 지도 방식, 제한 시간
  api/               서버 계약 타입(contracts.dart), HTTP·socket 클라이언트
  state/             AppStore(앱 상태), 경로·SOS 세션, 위치, 기본 정보, 저장
  i18n/strings.dart  화면 글자 (한국어·영어. 그 밖의 언어는 영어 화면)
  map/               카카오 WebView 지도, 직접 그린 지도, 지도에 그릴 내용
  screens/ widgets/  화면과 공용 위젯
test/
  fixtures/          서버 fixture와 단계별(G0~G5) 실제 응답
  fake_api.dart      위젯·상태 테스트용 가짜 서버
```

## 아직 확인하지 못한 것

- 실제 기기에서의 GPS 권한·위치, 카카오 지도 타일(도메인 등록 필요)
- 폰트: Pretendard·Paperlogy 파일이 없어 기기 기본 폰트로 보입니다.
  `assets/fonts/`에 넣고 `pubspec.yaml`의 `fonts:` 주석을 풀면 적용됩니다.
- `docs/preview/`의 그림은 더미 데이터 시절 화면 초안입니다.
