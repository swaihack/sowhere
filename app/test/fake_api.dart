import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sowhere/api/api.dart';
import 'package:sowhere/api/contracts.dart';
import 'package:sowhere/api/json.dart';
import 'package:sowhere/state/app_store.dart';
import 'package:sowhere/state/location.dart';
import 'package:sowhere/state/prefs.dart';
import 'package:sowhere/state/push.dart';

Json readFixture(String name) => asJson(jsonDecode(File('test/fixtures/$name.json').readAsStringSync()));

/// 실제 서버에서 받아 둔 G0~G5 응답(test/fixtures/stages)을 돌려주는 가짜 서버.
class FakeApi implements SowhereApi {
  FakeApi({this.stage = 0});

  int stage;
  final calls = <String>[];
  final routeRequests = <RouteRequest>[];
  final sosRequests = <SosCreateRequest>[];
  final chatRequests = <ChatRequest>[];
  final deviceTokens = <String>[];

  /// 다음 SOS 생성 몇 번을 네트워크 오류로 실패시켜요.
  int failSosCreates = 0;

  /// SOS 조회가 404(시연 초기화)를 돌려줘요.
  bool sosGone = false;
  SosStatus sosStatus = SosStatus.sent;

  /// route()가 이 Completer를 기다려요. null이면 바로 답해요.
  Completer<void>? routeGate;

  final _live = StreamController<LiveEvent>.broadcast();

  ScenarioState get state => ScenarioState.fromJson(readFixture('stages/state-G$stage'));

  void emitStage(int n) {
    stage = n;
    _live.add(LiveScenario(state));
  }

  @override
  Stream<LiveEvent> get live => _live.stream;

  @override
  void connect() => _live.add(const LiveConnected());

  @override
  void dispose() => _live.close();

  @override
  Future<ScenarioState> scenario() async {
    calls.add('scenario');
    return state;
  }

  @override
  Future<void> registerDevice(DeviceRegisterRequest req) async {
    calls.add('devices');
    deviceTokens.add(req.token);
  }

  @override
  Future<JudgeResponse> judge(LocationInput location) async {
    calls.add('judge');
    return JudgeResponse.fromJson(readFixture('stages/judge-G$stage'));
  }

  @override
  Future<RouteResponse> route(RouteRequest req) async {
    calls.add('route');
    routeRequests.add(req);
    final at = stage;
    await routeGate?.future;
    return RouteResponse.fromJson(readFixture('stages/route-G$at-CAR'));
  }

  @override
  Future<ChatResponse> chat(ChatRequest req) async {
    calls.add('chat');
    chatRequests.add(req);
    return const ChatResponse(reply: '안동체육관으로 가세요.', source: TextSource.fallback);
  }

  @override
  Future<SosCreateResponse> sosCreate(SosCreateRequest req) async {
    calls.add('sosCreate');
    sosRequests.add(req);
    if (failSosCreates > 0) {
      failSosCreates--;
      throw const ApiException(ApiFailure.network, 'offline');
    }
    return SosCreateResponse(sos: _view(), accessKey: 'key');
  }

  @override
  Future<SosView> sosGet(String id, String accessKey) async {
    calls.add('sosGet');
    if (sosGone) throw const ApiException(ApiFailure.notFound);
    return _view();
  }

  @override
  Future<SosView> sosPatch(String id, String accessKey, SosPatch patch) async {
    calls.add('sosPatch:${patch.toJson()['action']}');
    if (sosGone) throw const ApiException(ApiFailure.notFound);
    if (patch is SosCancel) sosStatus = SosStatus.cancelled;
    return _view();
  }

  SosView _view() {
    final j = readFixture('sos-sample').obj('sos');
    j['status'] = sosStatus.wire;
    return SosView.fromJson(j);
  }
}

class FakeLocation implements LocationService {
  FakeLocation([this.fix]);
  GpsFix? fix;
  @override
  Future<GpsFix?> current() async => fix;
}

class FakePush implements PushService {
  FakePush(this.token);
  String? token;
  int enabled = 0;
  final refreshed = StreamController<String>.broadcast();
  final taps = StreamController<String>.broadcast();

  @override
  Future<String?> enable() async {
    enabled++;
    return token;
  }

  @override
  Stream<String> get tokens => refreshed.stream;

  @override
  Stream<String> get opened => taps.stream;
}

Future<AppStore> makeStore(FakeApi api, {Map<String, Object> prefs = const {}, FakeLocation? location, FakePush? push}) async {
  SharedPreferences.setMockInitialValues(prefs);
  return AppStore(
    api: api,
    prefs: await Prefs.load(),
    locationService: location ?? FakeLocation(),
    platform: 'ios',
    push: push,
    mapBackend: MapBackend.vector,
    judgeDebounce: Duration.zero,
    sosPollEvery: const Duration(milliseconds: 20),
  );
}
