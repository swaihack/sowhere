import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../api/api.dart';
import '../api/contracts.dart';
import 'location.dart';
import 'prefs.dart';
import 'profile.dart';
import 'push.dart';
import 'sos_session.dart';

enum MapBackend { kakao, vector }

/// 판정 카드와 그 문자를 한 번만 묶어 둔 것. 화면은 이것만 읽어요.
class AlertCardVm {
  const AlertCardVm(this.card, this.alert);

  final JudgeCard card;
  final AlertView alert;

  /// 대표 지시. 내 대상 아님(instructionId = null)이면 문자의 첫 지시로 제목을 만들어요.
  InstructionView? get instruction {
    for (final i in alert.instructions) {
      if (i.id == card.instructionId) return i;
    }
    return alert.instructions.firstOrNull;
  }
}

sealed class HomeState {
  const HomeState();
}

final class HomeLoading extends HomeState {
  const HomeLoading();
}

/// 서버에 한 번도 닿지 못했어요.
final class HomeOffline extends HomeState {
  const HomeOffline();
}

/// 시나리오 시작 전 = 평상시
final class HomeCalm extends HomeState {
  const HomeCalm();
}

/// GPS를 골랐지만 위치를 못 읽어 판정할 수 없어요. 문자는 모두 "확인 필요"로 보여요.
final class HomeNoLocation extends HomeState {
  const HomeNoLocation(this.alerts);
  final List<AlertView> alerts;
}

final class HomeReady extends HomeState {
  const HomeReady(this.primary, this.others);

  /// primaryAlertId 카드 (지금 할 일 / 확인 필요)
  final AlertCardVm? primary;

  /// 나머지, 서버가 정렬한 순서 그대로
  final List<AlertCardVm> others;
}

/// 앱 전체 상태 하나. 서버에서 온 상태(시나리오, 판정)와 휴대폰에 남기는 설정을 가져요.
/// 경로는 화면마다 RouteSession이, SOS는 앱을 나가도 살아 있어야 해서 여기 SosSession이 가져요.
class AppStore extends ChangeNotifier {
  AppStore({
    required this.api,
    required this.prefs,
    required this.locationService,
    required this.platform,
    this.push,
    MapBackend? mapBackend,
    this.judgeDebounce = const Duration(milliseconds: 500),
    Duration sosPollEvery = const Duration(seconds: 3),
  })  : mapBackend = mapBackend ?? MapBackend.kakao,
        languageCode = prefs.languageCode ?? 'ko',
        onboarded = prefs.onboarded,
        sosConsent = prefs.sosConsent,
        profile = _readProfile(prefs),
        location = LocationChoice.fromPersisted(prefs.location),
        riskThreshold = _readRisk(prefs.riskThreshold),
        deviceToken = prefs.deviceToken ?? 'local-${const Uuid().v4()}' {
    prefs.deviceToken = deviceToken;
    sos = SosSession(api: api, pollEvery: sosPollEvery, persist: (ref) => prefs.openSos = ref?.toJson())
      ..addListener(notifyListeners);
  }

  final SowhereApi api;
  final Prefs prefs;
  final LocationService locationService;

  /// 푸시를 쓸 수 없는 기기면 null
  final PushService? push;

  /// 서버 DeviceRegisterRequest.platform: "android" | "ios"
  final String platform;
  final Duration judgeDebounce;
  late final SosSession sos;

  String languageCode;
  bool onboarded;
  bool sosConsent;
  UserProfile profile;
  LocationChoice location;
  RiskLevel riskThreshold;
  String deviceToken;
  MapBackend mapBackend;

  ScenarioState? scenario;
  JudgeResponse? judge;
  bool connected = false;
  bool _loadFailed = false;

  /// 마지막으로 찾은 경로. AI 상담 맥락과 SOS의 이동수단·목적지로 써요.
  RouteResponse? lastRoute;

  /// 새로 도착한 문자 중 알림 위험도를 넘은 것. 앱 안 배너로 보여 줘요.
  String? bannerAlertId;

  /// 이미 본 문자 id. 처음 연결했을 때 있던 문자는 배너를 띄우지 않아요.
  Set<String>? _seenAlertIds;
  Timer? _judgeTimer;
  StreamSubscription<LiveEvent>? _sub;
  StreamSubscription<String>? _tokenSub;
  String? _pushToken;
  bool _disposed = false;

  /// 화면 글자는 한국어 또는 영어. 중국어·일본어·베트남어는 영어 화면을 써요.
  Lang get lang => languageCode == 'ko' ? Lang.ko : Lang.en;

  static UserProfile _readProfile(Prefs p) {
    final j = p.profile;
    if (j == null) return UserProfile.demo;
    try {
      return UserProfile.fromJson(j);
    } on FormatException {
      return UserProfile.demo;
    }
  }

  static RiskLevel _readRisk(String? v) =>
      RiskLevel.values.firstWhere((r) => r.wire == v, orElse: () => RiskLevel.low);

  // ─────────────────────────── 시작과 실시간 ───────────────────────────

  Future<void> start() async {
    _sub = api.live.listen(_onLive, onError: (_) {});
    if (SosRef.fromJson(prefs.openSos) case final ref?) sos.restore(ref);
    if (location.isGps) unawaited(_refreshGps());
    api.connect();
    try {
      _acceptScenario(await api.scenario());
    } on ApiException {
      _loadFailed = true;
      _notify();
    }
    unawaited(_register());
    if (onboarded) unawaited(_enablePush());
  }

  /// 온보딩에서 알림을 설명한 뒤에 권한을 물어요.
  Future<void> _enablePush() async {
    final p = push;
    if (p == null) return;
    _tokenSub ??= p.tokens.listen(_usePushToken, onError: (_) {});
    if (await p.enable() case final token?) _usePushToken(token);
  }

  void _usePushToken(String token) {
    if (_disposed || token == deviceToken) return;
    _pushToken = token;
    deviceToken = token;
    prefs.deviceToken = token;
    unawaited(_register());
  }

  void _onLive(LiveEvent e) {
    switch (e) {
      case LiveConnected():
        connected = true;
        _notify();
        // 서버가 다시 켜지면 기기 목록이 사라져요 (API_SPEC §3-3).
        unawaited(_register());
      case LiveDisconnected():
        connected = false;
        _notify();
      case LiveScenario(:final state):
        _acceptScenario(state);
    }
  }

  /// 소켓 상태는 항상 받아요. 서버 재시작이나 RESET이면 버전이 내려갈 수 있어요.
  void _acceptScenario(ScenarioState s) {
    final prev = scenario;
    final restarted = prev != null && (s.version < prev.version || s.stageIndex < prev.stageIndex);
    // START·RESET은 서버의 SOS 기록도 지워요 (API_SPEC §3-2). 앱도 새 요청을 받을 수 있게 비워요.
    if (prev != null && (restarted || (prev.started && !s.started))) sos.forget();
    if (restarted || !s.started) {
      judge = null;
      lastRoute = null;
      bannerAlertId = null;
      if (prev != null) _seenAlertIds = {};
    }
    scenario = s;
    _loadFailed = false;
    _seenAlertIds ??= {for (final a in s.alerts) a.id};
    if (s.started && location.input == null) _bannerForUnjudged(s);
    _notify();
    _judgeTimer?.cancel();
    if (s.started) _judgeTimer = Timer(judgeDebounce, _judgeNow);
  }

  Future<void> _judgeNow() async {
    final input = location.input;
    final s = scenario;
    if (input == null || s == null || !s.started) return;
    try {
      final res = await api.judge(input);
      if (_disposed) return;
      // 늦게 온 이전 버전 판정은 버려요. 새 판정이 곧 와요.
      if (res.stateVersion < (scenario?.version ?? 0)) return;
      judge = res;
      _loadFailed = false;
      _bannerFor(res);
      _notify();
    } on ApiException {
      // 이전 판정이 있으면 그대로 보여 줘요. 없으면 다시 시도 버튼을 보여 줘요.
      if (_disposed) return;
      _loadFailed = judge == null;
      _notify();
    }
  }

  /// 연결이 끊겼을 때 "다시 시도"
  Future<void> refresh() async {
    try {
      _acceptScenario(await api.scenario());
    } on ApiException {
      _loadFailed = true;
      _notify();
    }
  }

  Future<void> _register() async {
    try {
      await api.registerDevice(
        DeviceRegisterRequest(
          token: deviceToken,
          platform: platform,
          lang: lang,
          riskThreshold: riskThreshold,
          location: location.input,
        ),
      );
    } on ApiException {
      // 기기 등록은 푸시용이라 실패해도 화면은 계속 써요.
    }
  }

  // ─────────────────────────── 배너 (API_SPEC §6-6) ───────────────────────────

  void _bannerFor(JudgeResponse res) {
    final seen = _seenAlertIds ??= {};
    String? pick;
    for (final c in res.cards) {
      if (!seen.add(c.alertId)) continue;
      final vm = cardVm(c.alertId);
      if (pick == null && vm != null && _shouldNotify(vm)) pick = c.alertId;
    }
    // 카드는 급한 순서라 새 문자 중 첫 번째가 가장 급해요. 이전 배너가 남아 있어도 바꿔요.
    if (pick != null) bannerAlertId = pick;
  }

  void _bannerForUnjudged(ScenarioState s) {
    final seen = _seenAlertIds ??= {};
    for (final a in s.alerts) {
      if (seen.add(a.id)) {
        bannerAlertId = a.id;
        break;
      }
    }
  }

  bool _shouldNotify(AlertCardVm vm) {
    final badge = vm.card.badge;
    final i = vm.instruction;
    final urgent = badge == AlertBadge.now || badge == AlertBadge.check;
    if (urgent && i != null && i.mode == InstructionMode.order) {
      if (i.action == AlertAction.evacuate || i.action == AlertAction.gather) return true;
    }
    if (urgent && vm.alert.isCorrection) return true;
    if (i?.action == AlertAction.lift && vm.card.verdict != Verdict.notTarget) return true;
    return vm.card.riskLevel.index >= riskThreshold.index;
  }

  void dismissBanner() {
    bannerAlertId = null;
    _notify();
  }

  // ─────────────────────────── 읽기 ───────────────────────────

  HomeState get home {
    final s = scenario;
    if (s == null) return _loadFailed ? const HomeOffline() : const HomeLoading();
    if (!s.started) return const HomeCalm();
    if (location.input == null) {
      return location is GpsLocating ? const HomeLoading() : HomeNoLocation(s.alerts);
    }
    final j = judge;
    if (j == null) return _loadFailed ? const HomeOffline() : const HomeLoading();
    final cards = [for (final c in j.cards) ?cardVm(c.alertId)];
    final primary = cards.where((c) => c.card.alertId == j.primaryAlertId).firstOrNull;
    return HomeReady(primary, [for (final c in cards) if (c != primary) c]);
  }

  AlertView? alert(String id) => scenario?.alerts.where((a) => a.id == id).firstOrNull;

  JudgeCard? card(String id) => judge?.cards.where((c) => c.alertId == id).firstOrNull;

  AlertCardVm? cardVm(String id) {
    final a = alert(id);
    final c = card(id);
    return a == null || c == null ? null : AlertCardVm(c, a);
  }

  Preset? get preset => switch (location) {
        PresetChoice(:final presetId) => scenario?.presets.where((p) => p.id == presetId).firstOrNull,
        _ => null,
      };

  /// 지도에 찍을 내 위치
  LatLng? get myPoint => switch (location) {
        GpsFix(:final point) => point,
        PresetChoice() => preset?.point,
        _ => null,
      };

  Shelter? shelter(String id) => scenario?.shelters.where((s) => s.id == id).firstOrNull;

  int? occupancy(String placeId) =>
      scenario?.occupancies.where((o) => o.placeId == placeId).firstOrNull?.current;

  // ─────────────────────────── 바꾸기 ───────────────────────────

  void setLanguage(String code) {
    final langChanged = (code == 'ko') != (languageCode == 'ko');
    languageCode = code;
    prefs.languageCode = code;
    _notify();
    if (langChanged) unawaited(_register());
  }

  void setRiskThreshold(RiskLevel r) {
    riskThreshold = r;
    prefs.riskThreshold = r.wire;
    _notify();
    unawaited(_register());
  }

  void usePreset(String presetId) => _setLocation(PresetChoice(presetId));

  Future<void> useGps() async {
    _setLocation(const GpsLocating());
    await _refreshGps();
  }

  Future<void> _refreshGps() async {
    final fix = await locationService.current();
    if (_disposed || !location.isGps) return;
    _setLocation(fix ?? const GpsUnavailable());
  }

  void _setLocation(LocationChoice c) {
    location = c;
    prefs.location = c.persisted;
    judge = null;
    _notify();
    if (c.input != null) {
      _judgeTimer?.cancel();
      unawaited(_judgeNow());
      unawaited(_register());
    }
  }

  void setProfile(UserProfile p) {
    profile = p;
    prefs.profile = p.toJson();
    _notify();
  }

  void setSosConsent(bool v) {
    sosConsent = v;
    prefs.sosConsent = v;
    _notify();
  }

  /// 내 정보 지우기 (PROJECT_PLAN §6-5: 언제든 지울 수 있어요)
  void clearProfile() {
    profile = UserProfile.demo;
    prefs.profile = null;
    setSosConsent(false);
  }

  /// 휴대폰에 남긴 것을 모두 지우고 처음 설치한 상태로 돌아가요. 열린 SOS는 먼저 취소해요.
  /// SOS를 보내는 중이거나 취소하지 못하면 아무것도 지우지 않고 false를 돌려줘요.
  Future<bool> resetAll({required String cancelReason}) async {
    if (sos.state is SosSending) return false;
    if (sos.state is SosLive) {
      await sos.cancel(cancelReason);
      if (sos.state is SosLive) return false;
    }
    sos.forget();
    await prefs.clear();
    _judgeTimer?.cancel();
    languageCode = 'ko';
    onboarded = false;
    sosConsent = false;
    profile = UserProfile.demo;
    location = LocationChoice.fromPersisted(null);
    riskThreshold = _readRisk(null);
    deviceToken = _pushToken ?? 'local-${const Uuid().v4()}';
    prefs.deviceToken = deviceToken;
    judge = null;
    lastRoute = null;
    bannerAlertId = null;
    _seenAlertIds = {for (final a in scenario?.alerts ?? const <AlertView>[]) a.id};
    _notify();
    unawaited(_judgeNow());
    unawaited(_register());
    return true;
  }

  void completeOnboarding() {
    onboarded = true;
    prefs.onboarded = true;
    _notify();
    unawaited(_enablePush());
  }

  void rememberRoute(RouteResponse r) {
    lastRoute = r;
    _notify();
  }

  void useVectorMap() {
    if (mapBackend == MapBackend.vector) return;
    mapBackend = MapBackend.vector;
    _notify();
  }

  // ─────────────────────────── 요청 만들기 ───────────────────────────

  SosCreateRequest sosRequest(Set<QuickNeed> needs) {
    final r = lastRoute;
    return SosCreateRequest(
      clientRequestId: const Uuid().v4(),
      lang: lang,
      location: location.input,
      accuracyM: switch (location) {
        GpsFix(:final accuracyM) => accuracyM,
        _ => null,
      },
      mode: r?.mode,
      destinationPlaceId: r?.destination?.id ?? r?.official?.id,
      profile: sosProfileFor(profile: profile, consent: sosConsent, needs: needs),
    );
  }

  /// 서버 제한: 최근 10개, 마지막은 user, 글자 500자 이하 (API_SPEC §3-6)
  ChatRequest chatRequest(List<ChatMessage> history) {
    final recent = history.length > 10 ? history.sublist(history.length - 10) : history;
    final r = lastRoute;
    final dest = r?.destination;
    final route = r?.route;
    return ChatRequest(
      messages: [
        for (final m in recent)
          ChatMessage(m.role, m.content.length > 500 ? m.content.substring(0, 500) : m.content),
      ],
      lang: lang,
      region: judge?.region,
      cards: judge?.cards ?? const [],
      route: dest == null || route == null
          ? null
          : ChatRouteContext(
              placeName: dest.name,
              mode: r!.mode,
              distanceM: route.distanceM,
              durationMin: route.durationMin,
              isAlternative: r.isAlternative,
            ),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _judgeTimer?.cancel();
    _sub?.cancel();
    _tokenSub?.cancel();
    sos.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppStore> {
  const AppScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// 다시 그리지 않고 읽기만 할 때(버튼 콜백 등)
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
