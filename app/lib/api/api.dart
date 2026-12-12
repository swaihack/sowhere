import 'contracts.dart';

/// 서버와 주고받는 모든 일. 화면과 상태는 이 인터페이스만 알아요.
/// 실제 구현은 http_api.dart, 테스트는 test/fake_api.dart.
abstract interface class SowhereApi {
  Future<ScenarioState> scenario();
  Future<void> registerDevice(DeviceRegisterRequest req);
  Future<JudgeResponse> judge(LocationInput location);
  Future<RouteResponse> route(RouteRequest req);
  Future<ChatResponse> chat(ChatRequest req);
  Future<SosCreateResponse> sosCreate(SosCreateRequest req);
  Future<SosView> sosGet(String id, String accessKey);
  Future<SosView> sosPatch(String id, String accessKey, SosPatch patch);

  /// 소켓 이벤트. 연결 직후 서버가 전체 상태를 한 번 보내요.
  Stream<LiveEvent> get live;
  void connect();
  void dispose();
}

sealed class LiveEvent {
  const LiveEvent();
}

final class LiveConnected extends LiveEvent {
  const LiveConnected();
}

final class LiveDisconnected extends LiveEvent {
  const LiveDisconnected();
}

final class LiveScenario extends LiveEvent {
  const LiveScenario(this.state);
  final ScenarioState state;
}

enum ApiFailure { network, notFound, conflict, badRequest, contract, server }

class ApiException implements Exception {
  const ApiException(this.failure, [this.detail]);

  final ApiFailure failure;
  final String? detail;

  @override
  String toString() => 'ApiException(${failure.name}${detail == null ? '' : ': $detail'})';
}
