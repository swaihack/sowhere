import 'package:flutter/widgets.dart';

import '../api/contracts.dart';
import '../state/app_store.dart';
import '../state/profile.dart';

/// 화면 글자. 한 줄에 한국어와 영어를 나란히 둬서 번역이 빠질 수 없게 했어요.
/// 서버가 보내는 글(요약, 판정 이유, 경로 안내)은 LocalizedText.of(lang)로 읽어요.
class S {
  const S(this.lang);

  static S of(BuildContext context) => S(AppScope.of(context).lang);

  final Lang lang;
  bool get ko => lang == Lang.ko;
  String _t(String ko, String en) => this.ko ? ko : en;

  // ─────────────────────────── 공통 ───────────────────────────
  String get appTitle => _t('레벤', '레벤');
  String get demo => _t('시연', 'Demo');
  String get demoData => _t('시연 데이터', 'Demo data');
  String get example => _t('예시', 'Example');
  String get back => _t('뒤로', 'Back');
  String get close => _t('닫기', 'Close');
  String get toHome => _t('홈으로', 'Home');
  String get next => _t('다음', 'Next');
  String get save => _t('저장', 'Save');
  String get retry => _t('다시 시도', 'Try again');
  String get call119 => _t('119 전화', 'Call 119');
  String get call119Hint => _t('전화 앱만 열고 자동으로 걸지 않아요', 'Opens the dialer only. It does not call.');
  String get cannotOpenDialer => _t('전화 앱을 열 수 없어요. 119를 직접 눌러 주세요.', 'Could not open the dialer. Dial 119 yourself.');
  String get serverUnreachable => _t('서버에 연결할 수 없어요', 'Cannot reach the server');
  String get serverUnreachableSub =>
      _t('인터넷 연결을 확인하고 다시 시도해 주세요.', 'Check your connection and try again.');
  String get loading => _t('불러오는 중이에요', 'Loading');
  String get notStarted => _t('아직 시작된 재난 상황이 없어요.', 'No disaster scenario is running yet.');

  // ─────────────────────────── 온보딩 ───────────────────────────
  String get chooseLanguage => _t('언어를 선택하세요', 'Choose your language');
  String get englishUiNote => _t('(영어 화면)', '(English UI)');
  String get onboardingProgress => _t('온보딩 진행', 'Setup progress');
  String onboardingStep(int step, int total) => _t('$total단계 중 $step단계', 'Step $step of $total');
  String get startTitle => _t('문자가 오면, 갈 곳만 알려 드려요', 'When an alert comes, we tell you where to go');
  String get alertsRow => _t('알림', 'Alerts');
  String get alertsRowDesc =>
      _t('앱을 켜 두면 새 재난문자를 화면 위에 바로 보여 드려요', 'While the app is open, new alerts show up right away');
  String get locationRow => _t('위치', 'Location');
  String get locationRowDesc => _t('문자가 내 지역 대상인지 판정해요', 'We check whether an alert is for where you are');
  String get sosInfoRow => _t('SOS 정보 제공 ', 'Share info for SOS ');
  String get optional => _t('(선택)', '(optional)');
  String get sosInfoRowDesc => _t(
        'SOS를 누를 때만 위치, 현장 설명, 기본 정보(이름, 나이, 신장, 국적, 언어, 적은 경우 장애 상황)를 가상 관제로 보내요.',
        'Only when you press SOS, we send your location, what you wrote, and basic info (name, age, height, '
            'nationality, language, any disability you entered) to the virtual dispatch.',
      );
  String get agreeAndRegister => _t('동의하고 기본 정보 등록', 'Agree and add my info');
  String get startWithoutSos => _t('SOS 정보 없이 시작', 'Start without SOS info');
  String get profileTitle => _t('기본 정보', 'My info');
  String get profileNote => _t('SOS를 보낼 때만 함께 전달돼요. 입력값은 시연용 예시예요.', 'Sent only with SOS. The values are demo examples.');
  String get profileNoteEdit => _t('SOS를 보낼 때만 함께 전달돼요.', 'Sent only with SOS.');
  String get saveAndStart => _t('저장하고 시작', 'Save and start');
  String get fieldName => _t('이름', 'Name');
  String get fieldAge => _t('나이', 'Age');
  String get fieldHeight => _t('대략적인 신장', 'Approx. height');
  String get fieldNation => _t('국적', 'Nationality');
  String get fieldLanguage => _t('사용하는 언어', 'Language');
  String get fieldDisability => _t('장애 상황 (선택)', 'Disability (optional)');
  String get askName => _t('이름을 알려 주세요', 'What is your name?');
  String get askAge => _t('나이를 알려 주세요', 'How old are you?');
  String get askHeight => _t('대략적인 신장을 알려 주세요', 'About how tall are you?');
  String get askNation => _t('국적을 알려 주세요', 'What is your nationality?');
  String get askLanguage => _t('사용하는 언어를 알려 주세요', 'Which language do you use?');
  String get askDisability => _t('구조대가 알아야 할 장애 상황이 있나요?', 'Anything rescuers should know?');
  String get disabilityHint =>
      _t('예: 휠체어를 사용해요, 청각장애가 있어 글로 소통해요', 'e.g. I use a wheelchair, I am deaf and use text');
  String get unitAge => _t('세', 'yrs');
  String get pickHint => _t('눌러서 고르기', 'Tap to choose');
  List<String> get nations => ko
      ? const ['대한민국', '미국', '중국', '일본', '베트남', '기타']
      : const ['Korea', 'USA', 'China', 'Japan', 'Vietnam', 'Other'];
  static const sosLanguages = ['한국어', 'English', '中文', '日本語', 'Tiếng Việt'];

  // ─────────────────────────── 홈 ───────────────────────────
  String get settings => _t('설정', 'Settings');
  String get calmTitle => _t('평상시입니다', 'All clear');
  String get calmSub => _t('받은 재난문자가 없어요.', 'No disaster alerts right now.');
  String othersCount(int n) => _t('다른 문자 $n', 'Other alerts $n');
  String receivedCount(int n) => _t('받은 문자 $n', 'Alerts $n');
  String get seeRoute => _t('대피 경로 보기', 'See evacuation route');
  String get seeDetail => _t('자세히 보기', 'Details');
  String get noLocationTitle => _t('위치를 확인할 수 없어요', 'We cannot find your location');
  String get noLocationSub => _t(
        '위치 권한과 GPS를 확인하거나, 위치 기준을 시연 위치로 바꿔 보세요.',
        'Check location permission and GPS, or switch to the demo location.',
      );
  String get changeLocation => _t('위치 기준 바꾸기', 'Change location');
  String get locationCheckNeeded => _t('위치 확인 필요', 'Location unclear');
  String get sosBarTitle => _t('구조 요청', 'Request rescue');
  String get sosBarCalm => _t('내 위치와 함께 가상 관제로', 'Sends your location to virtual dispatch');
  String get sosBarActive => _t('혼자 대피가 어려울 때', 'If you cannot evacuate alone');
  String get sosBarOpen => _t('보낸 구조 요청 보기', 'See your rescue request');
  String get newAlert => _t('새 재난문자', 'New alert');
  String get disconnected => _t('다시 연결하는 중이에요', 'Reconnecting');

  // 위치 기준
  String get whichLocation => _t('어느 위치를 기준으로 볼까요?', 'Which location should we use?');
  String get gpsName => _t('실제 GPS', 'Real GPS');
  String get gpsDesc => _t('지금 휴대폰 위치', 'Where your phone is now');
  String get gpsPill => _t('현재 위치 · GPS', 'Current location · GPS');
  String get gpsLocating => _t('위치 찾는 중 · GPS', 'Finding you · GPS');
  String get gpsFailedPill => _t('위치 확인 불가 · GPS', 'Location unknown · GPS');
  String presetPill(String name, Region? r) =>
      r?.eupmyeon == null ? name : '${[r!.eupmyeon, ?r.ri].join(' ')} · $name';

  // 설정 시트
  String get settingsLocation => _t('위치 기준', 'Location');
  String get editProfile => _t('SOS 기본 정보 고치기', 'Edit my SOS info');
  String get clearProfile => _t('내 정보 지우기', 'Delete my info');
  String get profileCleared => _t('휴대폰에 저장한 내 정보를 지웠어요.', 'Your info was deleted from this phone.');
  String get chooseLanguageAgain => _t('언어 다시 고르기', 'Choose language again');
  String get resetAll => _t('완전 초기화', 'Reset everything');
  String get resetAllTitle => _t('처음부터 다시 시작할까요?', 'Start over?');
  String get resetAllBody => _t(
        '언어, 내 정보, 위치 기준, 알림 설정을 휴대폰에서 모두 지워요. 보낸 구조 요청이 있으면 취소해요.',
        'Deletes your language, info, location and alert settings from this phone. An open rescue request is cancelled.',
      );
  String get resetAllConfirm => _t('모두 지우기', 'Delete everything');
  String get resetAllCancelReason => _t('앱 초기화', 'App reset');
  String get resetAllFailed => _t(
        '지금은 초기화하지 못했어요. 구조 요청을 확인하고 다시 눌러 주세요.',
        'Could not reset now. Check your rescue request and try again.',
      );
  String get alertRisk => _t('알림 위험도', 'Alert level');
  String get alertRiskSub =>
      _t('고른 위험도 이상만 알려요. 내가 대상인 대피 명령, 장소 변경, 해제는 항상 알려요.',
          'Only alerts at or above this level. Evacuation orders for you, shelter changes and lifts always come.');
  String riskChoice(RiskLevel r) => switch (r) {
        RiskLevel.low => _t('전부', 'All'),
        RiskLevel.medium => _t('중간 이상', 'Medium+'),
        RiskLevel.high => _t('높음만', 'High only'),
      };
  String connection(bool connected, String host) =>
      connected ? _t('연결됨 · $host', 'Connected · $host') : _t('다시 연결 중 · $host', 'Reconnecting · $host');

  // ─────────────────────────── 배지·위험도·공식 단계 ───────────────────────────
  String badge(AlertBadge b) => switch (b) {
        AlertBadge.now => _t('지금 할 일', 'Act now'),
        AlertBadge.check => _t('확인 필요', 'Check'),
        AlertBadge.info => _t('참고', 'Info'),
        AlertBadge.notMine => _t('내 대상 아님', 'Not for me'),
        AlertBadge.past => _t('이전 안내', 'Replaced'),
      };
  String risk(RiskLevel r) => switch (r) {
        RiskLevel.high => _t('위험도 높음', 'Risk high'),
        RiskLevel.medium => _t('위험도 중간', 'Risk medium'),
        RiskLevel.low => _t('위험도 낮음', 'Risk low'),
      };
  String official(OfficialLevel l) => ko
      ? l.wire
      : switch (l) {
          OfficialLevel.critical => 'Critical',
          OfficialLevel.emergency => 'Emergency',
          OfficialLevel.advisory => 'Advisory',
        };

  // ─────────────────────────── 문자 제목 ───────────────────────────

  /// 지금 할 일 카드와 상세 화면 제목: "길안중학교로 대피"
  String actionTitle(AlertView a, InstructionView? i) {
    final dest = i?.destination;
    return switch (i?.action) {
      AlertAction.evacuate when dest != null => _t('${dest.name}${_ro(dest.name)} 대피', 'Evacuate to ${dest.label(lang)}'),
      AlertAction.gather when dest != null => _t('${dest.name}${_ro(dest.name)} 모이기', 'Gather at ${dest.label(lang)}'),
      AlertAction.evacuate || AlertAction.gather => _t('지금 대피하세요', 'Evacuate now'),
      AlertAction.stayIndoor => _t('실내에 머무르세요', 'Stay indoors'),
      AlertAction.avoidRoad => switch (i?.roadControl?.name) {
          final road? => _t('$road 통행 금지', 'Do not use $road'),
          null => _t('통제 도로를 피하세요', 'Avoid closed roads'),
        },
      AlertAction.lift => _t('대피가 해제됐어요', 'Evacuation lifted'),
      AlertAction.info || null => _t('${a.disasterType} 안내', 'Notice: ${a.disasterType}'),
    };
  }

  /// 목록 한 줄: "대피 명령 · 길안중학교", "대피장소 변경 · 안동체육관"
  String actionPhrase(AlertView a, InstructionView? i) {
    final dest = i?.destination?.label(lang);
    final withDest = dest == null ? '' : ' · $dest';
    final mode = switch (i?.mode) {
      InstructionMode.order => _t('명령', 'order'),
      InstructionMode.advise => _t('권고', 'advisory'),
      _ => _t('안내', 'notice'),
    };
    if (a.isCorrection && dest != null) return _t('대피장소 변경$withDest', 'Shelter changed$withDest');
    return switch (i?.action) {
      AlertAction.evacuate => _t('대피 $mode$withDest', 'Evacuation $mode$withDest'),
      AlertAction.gather => _t('집결 $mode$withDest', 'Gathering $mode$withDest'),
      AlertAction.stayIndoor => _t('실내 대피 $mode', 'Stay-indoors $mode'),
      AlertAction.avoidRoad => switch (i?.roadControl?.name) {
          final road? => _t('도로 통제 · $road', 'Road closed · $road'),
          null => _t('도로 통제', 'Road closed'),
        },
      AlertAction.lift => _t('대피·통제 해제', 'Orders lifted'),
      AlertAction.info || null => _t('${a.disasterType} 안내', 'Notice: ${a.disasterType}'),
    };
  }

  String actionName(AlertAction a) => switch (a) {
        AlertAction.evacuate => _t('대피', 'Evacuate'),
        AlertAction.gather => _t('집결', 'Gather'),
        AlertAction.stayIndoor => _t('실내 대피', 'Stay indoors'),
        AlertAction.avoidRoad => _t('도로 통제', 'Road closed'),
        AlertAction.lift => _t('해제', 'Lifted'),
        AlertAction.info => _t('안내', 'Notice'),
      };

  String modeName(InstructionMode m) => switch (m) {
        InstructionMode.order => _t('명령', 'Order'),
        InstructionMode.advise => _t('권고', 'Advisory'),
        InstructionMode.notice => _t('안내', 'Notice'),
      };

  /// 받침에 따라 "로" / "으로" (ㄹ 받침은 "로")
  static String _ro(String word) {
    if (word.isEmpty) return '로';
    final c = word.codeUnitAt(word.length - 1);
    if (c < 0xAC00 || c > 0xD7A3) return '(으)로';
    final jong = (c - 0xAC00) % 28;
    return jong == 0 || jong == 8 ? '로' : '으로';
  }

  String time(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  String distance(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)}km' : '${m.round()}m';
  String minutes(int m) => _t('$m분', '$m min');
  String travelMode(TravelMode m) => m == TravelMode.walk ? _t('도보', 'Walk') : _t('차', 'Car');
  String byMode(TravelMode m) => m == TravelMode.walk ? _t('걸어서', 'On foot') : _t('차로', 'By car');

  // ─────────────────────────── 알림 상세 ───────────────────────────
  String get original => _t('원문', 'Original');
  String get originalTitle => _t('문자 원문', 'Original alert text');
  String get originalKoNote =>
      _t('원문은 공식 문자 그대로예요.', 'The original is shown in Korean, exactly as sent.');
  String get aiSummary => _t('AI 요약', 'AI summary');
  String get summary => _t('요약', 'Summary');
  String get aiRead => _t('AI가 읽은 결과', 'What AI read');
  String get aiReadTargets => _t('대상', 'For');
  String get aiReadAction => _t('행동', 'Action');
  String get aiReadDestination => _t('집결지', 'Shelter');
  String get aiReadCorrection => _t('정정 문자', 'Correction');
  String get yes => _t('예', 'Yes');
  String get aiMatches => _t('사람이 검수한 결과와 같아요', 'Matches the human-reviewed answer');
  String get aiDiffers => _t('검수한 결과와 달라요. 원문을 꼭 확인하세요.', 'Differs from the reviewed answer. Check the original.');
  String get reviewBasis => _t('대피 대상은 AI 결과가 아닌 검수된 지시와 위치로 판정해요.',
      'Eligibility uses reviewed instructions and location, not the AI reading.');
  String get reviewChange => _t('원문에 정정·변경 표현이 있어요.', 'The message mentions a change or correction.');
  String get reviewMode => _t('지시 강도', 'Urgency');
  String get reviewVague => _t('장소 모호', 'Vague location');
  String get reviewNo => _t('아니요', 'No');
  String get reviewMissing => _t('표기 없음', 'Not stated');
  String get reviewUnpaired => _t('지시를 짝지을 수 없어요', 'No clear pairing');
  String reviewTitle(String status) => switch (status) {
        'MATCH' => aiMatches,
        'MISMATCH' => aiDiffers,
        'UNRESOLVED' => _t('지시를 하나씩 대조할 수 없어요. 원문을 확인하세요.', 'Could not pair all instructions. Check the original.'),
        'FAILED' => _t('AI 분석 결과가 없어요. 원문을 확인하세요.', 'AI analysis unavailable. Check the original.'),
        _ => _t('아직 검수되지 않았어요. 원문을 확인하세요.', 'Not yet reviewed. Check the original.'),
      };
  String reviewPair(String reviewed, String ai) => _t('불일치 · 검수: $reviewed\nAI: $ai', 'Mismatch · Reviewed: $reviewed\nAI: $ai');
  String reviewMatch(String value) => _t('$value · 일치', '$value · Match');
  String reviewedOnly(String value) => _t('검수: $value', 'Reviewed: $value');
  String get aiEvidence => _t('원문에서 읽은 부분', 'Where it was read in the original');
  String get whyMe => _t('왜 나에게 해당하나요', 'Why this applies to me');
  String get whyTarget => _t('대상 지역', 'Area');
  String get whyGroups => _t('대상자', 'Who');
  String get whyMyPlace => _t('내 위치', 'You are in');
  String get whyJudgement => _t('판정', 'Result');
  String get locationUnknown => _t('위치 확인 불가', 'Unknown');
  String get history => _t('안내가 바뀐 순서', 'How the instructions changed');
  String get historyNow => _t('지금', 'now');
  String get historyVoid => _t('무효', 'replaced');
  String get askAi => _t('AI에게 묻기', 'Ask AI');
  String get startRoute => _t('길 안내 시작', 'Start route');
  String get findRouteAnyway => _t('그래도 대피 경로 찾기', 'Find a route anyway');
  String get lifted => _t('대피가 해제됐어요', 'Evacuation lifted');
  String get liftedSub => _t('공식 안내에 따라 귀가하거나 머무르세요.', 'Follow official guidance to return or stay.');
  String get alertGone => _t('이 문자는 시연이 초기화돼 사라졌어요.', 'This alert is gone because the demo was reset.');
  String sentBy(String sender, String hhmm) => _t('$sender $hhmm 문자', '$sender alert at $hhmm');

  // ─────────────────────────── 이동수단 ───────────────────────────
  String get howToGo => _t('어떻게 이동할까요?', 'How will you go?');
  String get howToGoSub => _t('고른 수단으로 위험 구역을 피하는 길을 찾아요.', 'We find a route that avoids the danger zone.');
  String get walkTile => _t('걸어서', 'On foot');
  String get carTile => _t('차로', 'By car');
  String get walkTileSub => _t('가까운 곳일 때', 'For nearby places');
  String get carTileSub => _t('먼 곳일 때', 'For farther places');

  // ─────────────────────────── 경로 ───────────────────────────
  String get routeTitle => _t('대피 경로', 'Evacuation route');
  String get searching => _t('위험 구역을 피하는 길을 찾고 있어요', 'Finding a route that avoids danger');
  String get searchingSub => _t('최대 20초 걸려요. 급하면 아래 119나 SOS를 누르세요.', 'This can take up to 20 s. In a hurry, use 119 or SOS below.');
  String get notOfficial => _t('공식 집결지가 아닌 대안', 'Not the official shelter');
  String officialIs(String name) => _t('공식 집결지: $name', 'Official shelter: $name');
  String get aiReason => _t('AI 추천 이유', 'Why AI chose this');
  String get ruleReason => _t('추천 이유', 'Why this route');
  String get occupancy => _t('피난처 혼잡도', 'Shelter crowding');
  String occupancyValue(int current, int? capacity) =>
      capacity == null ? _t('현재 $current명', '$current people now') : _t('$current / $capacity명', '$current / $capacity people');
  String get occupancyUnknown => _t('수용 인원 정보 없음', 'No capacity info');
  String get otherRoutes => _t('다른 경로', 'Other routes');
  String routeNumber(int n) => _t('경로 $n', 'Route $n');
  String get notices => _t('알아 둘 것', 'Notes');
  String get research => _t('다시 찾기', 'Search again');
  String get staleTitle => _t('대피 정보가 바뀌었어요', 'Evacuation info changed');
  String get staleSub => _t('지도의 회색 선은 이전 경로예요. 다시 찾아 주세요.', 'The grey line is the old route. Search again.');
  String get previousRoute => _t('이전 경로', 'Old route');
  String get noSafeTitle => _t('안전한 길을 찾지 못했어요', 'No safe route found');
  String get followOfficial => _t('공식 안내를 따르세요', 'Follow official instructions');
  String get officialShelter => _t('공식 집결지', 'Official shelter');
  String get noOfficial => _t('공식 집결지가 아직 없어요', 'No official shelter yet');
  String get startsInHazard => _t('지금 위험 구역 안에 있어요. 바로 벗어나세요.', 'You are inside the danger zone. Leave now.');
  String get routeFailed => _t('경로를 받지 못했어요', 'Could not get a route');
  String get routeConflict => _t('아직 시작된 재난 상황이 없어 경로를 찾을 수 없어요.', 'No scenario is running, so there is no route.');
  String get routeNeedsLocation => _t('경로를 찾으려면 위치가 필요해요', 'We need your location for a route');
  String get mapUnavailable => _t('지도에 그릴 정보가 없어요', 'Nothing to draw on the map');
  String get me => _t('내 위치', 'You');
  String clearance(double m) => _t('위험 구역에서 ${distance(m)} 떨어져 지나가요', 'Stays ${distance(m)} from the danger zone');

  // ─────────────────────────── SOS ───────────────────────────
  String get sosTitle => _t('구조 요청', 'Request rescue');
  String get sosVirtual =>
      _t('시연용 가상 관제입니다. 실제 119에 신고되지 않습니다.', 'This is a virtual dispatch for the demo. It does not reach the real 119.');
  String get sosLocationGoes => _t('이 위치가 함께 가요', 'This location is sent');
  String get sosNoLocation => _t('위치 없이 보내요', 'Sent without location');
  String get sosProfileGoes => _t('기본 정보도 함께 가요', 'Your basic info is sent too');
  String get sosProfileNotSent => _t('기본 정보는 보내지 않아요 (동의 안 함)', 'Basic info is not sent (no consent)');
  String get situation => _t('지금 상황 (선택)', 'What is happening (optional)');
  String get situationHint => _t('어디에 있고 무엇이 어려운지 적어 주세요', 'Where are you and what is hard for you?');
  String quickNeed(QuickNeed q) => switch (q) {
        QuickNeed.walkDifficult => _t('혼자 이동이 어려워요', 'I cannot move alone'),
        QuickNeed.wheelchair => _t('휠체어를 써요', 'I use a wheelchair'),
        QuickNeed.visual => _t('앞이 잘 안 보여요', 'I cannot see well'),
        QuickNeed.hearing => _t('귀가 잘 안 들려요', 'I cannot hear well'),
        QuickNeed.injured => _t('다쳤어요', 'I am injured'),
      };
  String get holdToSend => _t('3초 길게 눌러 보내기', 'Hold 3 s to send');
  String get holdKeep => _t('계속 누르고 있으세요', 'Keep holding');
  String get holdSent => _t('보냈어요', 'Sent');
  String get holdHint => _t('3초 동안 누르면 가상 관제로 보내져요', 'Hold for 3 seconds to send to virtual dispatch');
  String get holdNote => _t('손을 떼면 취소돼요', 'Release to cancel');
  String get sending => _t('보내는 중이에요', 'Sending');
  String get unsentTitle => _t('아직 전송되지 않았어요', 'Not sent yet');
  String get unsentSub => _t('같은 요청으로 다시 보내요. 급하면 119에 전화하세요.', 'We resend the same request. If urgent, call 119.');
  String get resend => _t('다시 보내기', 'Send again');
  String get giveUp => _t('보내지 않기', 'Do not send');
  String get stepSent => _t('전송됨', 'Sent');
  String get stepAck => _t('관제 확인', 'Seen by dispatch');
  String get stepDispatched => _t('출동 중', 'On the way');
  String get stepClosed => _t('종료', 'Closed');
  String get sosLiveTitle => _t('가상 관제로 보냈어요', 'Sent to virtual dispatch');
  String get sosWait => _t('그 자리에서 기다려 주세요', 'Stay where you are');
  String get sosWaitSub => _t('휴대폰을 켜 두세요. 3초마다 상태를 확인해요.', 'Keep your phone on. We check every 3 s.');
  String agency(String name) => _t('배정: $name', 'Assigned: $name');
  String get noAgencyYet => _t('아직 배정된 기관이 없어요', 'No unit assigned yet');
  String get sentMessages => _t('보낸 설명', 'What you sent');
  String get addMore => _t('설명 더 보내기', 'Send more details');
  String get addMoreHint => _t('바뀐 상황을 적어 주세요', 'What changed?');
  String get send => _t('보내기', 'Send');
  String get sendFailed => _t('보내지 못했어요. 다시 눌러 주세요.', 'Not sent. Please try again.');
  String unsentMessage(String m) => _t('설명을 보내지 못했어요: $m', 'Your note was not sent: $m');
  String get cancelSos => _t('구조 요청 취소', 'Cancel request');
  String get cancelWhy => _t('왜 취소하나요?', 'Why are you cancelling?');
  List<String> get cancelReasons => ko
      ? const ['스스로 대피했어요', '잘못 눌렀어요', '주변 도움을 받았어요']
      : const ['I evacuated myself', 'Pressed by mistake', 'Someone nearby helped'];
  String get cancelOther => _t('직접 적기', 'Other reason');
  String get cancelConfirm => _t('취소하기', 'Cancel request');
  String get cancelledTitle => _t('구조 요청을 취소했어요', 'Request cancelled');
  String get closedTitle => _t('구조 요청이 종료됐어요', 'Request closed');
  String get resetTitle => _t('시연이 초기화됐어요', 'The demo was reset');
  String get resetSub => _t('보낸 구조 요청 기록이 지워졌어요.', 'Your rescue request record was cleared.');
  String get newRequest => _t('새로 요청하기', 'New request');
  String sentAt(String hhmm) => _t('$hhmm 보냄', 'Sent $hhmm');

  // ─────────────────────────── AI 상담 ───────────────────────────
  String get askTitle => _t('AI에게 묻기', 'Ask AI');
  String get askIntro =>
      _t('지금 받은 재난문자와 경로 안에서만 답해요. 공식 안내가 우선이에요.', 'Answers only from current alerts and your route. Official guidance comes first.');
  List<String> get suggested => ko
      ? const ['그래서 이게 무슨 일이야?', '나도 대상이야?', '어디로 가야 해?', '아까 안내랑 뭐가 달라?']
      : const ['So what is going on?', 'Am I affected?', 'Where should I go?', 'What changed from before?'];
  String get askHint => _t('질문을 입력하세요', 'Type a question');
  String get basicAnswer => _t('기본 안내', 'Basic answer');
  String get chatFailed => _t('답을 받지 못했어요. 다시 보내 주세요.', 'No answer. Please send again.');
  String basedOn(String where) => _t('$where 기준', 'Based on $where');
}
