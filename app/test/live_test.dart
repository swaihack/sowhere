@Tags(['live'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sowhere/api/api.dart';
import 'package:sowhere/api/contracts.dart';
import 'package:sowhere/api/http_api.dart';

/// 실행 중인 서버의 실제 응답을 계약대로 읽는지 확인해요. 시나리오 진행은 바꾸지 않아요.
/// LIVE_BASE_URL=http://localhost:3000 flutter test --tags live
void main() {
  final base = Platform.environment['LIVE_BASE_URL'];
  final skip = base == null ? 'LIVE_BASE_URL not set' : null;
  const preset = PresetInput('manhyujeong');

  test('scenario, judge, route, chat and SOS parse against the live server', () async {
    final api = HttpApi(baseUrl: base!);
    addTearDown(api.dispose);

    final s = await api.scenario();
    printOnFailure('version ${s.version} stage ${s.stageIndex}');
    await api.registerDevice(
      const DeviceRegisterRequest(
        token: 'local-live-test',
        platform: 'ios',
        lang: Lang.ko,
        riskThreshold: RiskLevel.low,
        location: preset,
      ),
    );
    final j = await api.judge(preset);
    expect(j.stateVersion, s.version);
    expect(j.cards.length, s.alerts.length);

    if (s.started) {
      final r = await api.route(const RouteRequest(location: preset, mode: TravelMode.car));
      expect(r.stateVersion, s.version);
      // ignore: avoid_print
      print('stage ${s.stageIndex}: ${r.status.wire} ${r.destination?.name} ${r.route?.distanceM} ${r.decidedBy.wire}');
    }

    final chat = await api.chat(
      const ChatRequest(messages: [ChatMessage(ChatRole.user, '어디로 가야 해?')], lang: Lang.ko),
    );
    expect(chat.reply, isNotEmpty);

    final sosReq = SosCreateRequest(
      clientRequestId: 'live-test-${DateTime.now().microsecondsSinceEpoch}',
      lang: Lang.ko,
      location: preset,
      mode: TravelMode.car,
    );
    final created = await api.sosCreate(sosReq);
    final again = await api.sosCreate(sosReq);
    expect(again.sos.id, created.sos.id, reason: 'same clientRequestId must not create a second SOS');
    final got = await api.sosGet(created.sos.id, created.accessKey);
    expect(got.status, isNot(SosStatus.cancelled));
    await api.sosPatch(created.sos.id, created.accessKey, const SosAddMessage('live test'));
    final cancelled = await api.sosPatch(created.sos.id, created.accessKey, const SosCancel('live test'));
    expect(cancelled.status, SosStatus.cancelled);
    await expectLater(
      api.sosGet('00000000-0000-4000-8000-00000000dead', created.accessKey),
      throwsA(isA<ApiException>().having((e) => e.failure, 'failure', ApiFailure.notFound)),
    );

    final first = Completer<ScenarioState>();
    api.live.listen((e) {
      if (e is LiveScenario && !first.isCompleted) first.complete(e.state);
    });
    api.connect();
    final pushed = await first.future.timeout(const Duration(seconds: 10));
    expect(pushed.version, s.version);
  }, skip: skip, timeout: const Timeout(Duration(seconds: 60)));
}
