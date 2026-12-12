import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sowhere/api/api.dart';
import 'package:sowhere/api/contracts.dart';
import 'package:sowhere/api/http_api.dart';
import 'package:sowhere/api/json.dart';

Json fixture(String name) => asJson(jsonDecode(File('test/fixtures/$name.json').readAsStringSync()));

void main() {
  group('fixture parsing', () {
    test('every server fixture has a parse test', () {
      final files = Directory('test/fixtures').listSync().whereType<File>().map((f) => f.uri.pathSegments.last).toSet();
      expect(files, {
        'judge-G3.json',
        'route-G3-CAR.json',
        'route-G4-CAR.json',
        'sos-sample.json',
        'state-wildfire-G3.json',
      });
    });

    test('state-wildfire-G3', () {
      final s = ScenarioState.fromJson(fixture('state-wildfire-G3'));
      expect(s.version, 3);
      expect(s.stageIndex, 2);
      expect(s.alerts.map((a) => a.id), ['G3', 'G2', 'G1']);
      final g3 = s.alerts.first;
      expect(g3.isCorrection, isTrue);
      expect(g3.officialLevel, OfficialLevel.emergency);
      expect(g3.instructions.single.destination!.name, '안동체육관');
      expect(g3.instructions.single.mode, InstructionMode.order);
      expect(g3.summarySource, TextSource.fallback);
      expect(g3.extraction, isNull);
      final g2 = s.alerts[1];
      expect(g2.status, AlertStatus.past);
      expect(g2.instructions.single.supersededByAlertId, 'G3');
      expect(s.presets.single.id, 'manhyujeong');
      expect(s.shelters.map((e) => e.capacity), [300, 1000]);
      expect(s.hazards.single.center, (lat: 36.41, lng: 128.868));
      expect(s.hazards.single.radiusM, 2500);
      expect(s.occupancies.firstWhere((o) => o.placeId == 'S2').current, 410);
    });

    test('judge-G3', () {
      final j = JudgeResponse.fromJson(fixture('judge-G3'));
      expect(j.stateVersion, 3);
      expect(j.primaryAlertId, 'G3');
      expect(j.cards.map((c) => c.badge), [AlertBadge.now, AlertBadge.notMine, AlertBadge.past]);
      expect(j.cards.first.riskLevel, RiskLevel.high);
      expect(j.cards[1].instructionId, isNull);
      expect(j.region.ri, '묵계리');
    });

    test('route-G3-CAR', () {
      final r = RouteResponse.fromJson(fixture('route-G3-CAR'));
      expect(r.status, RouteStatus.ok);
      expect(r.destination!.capacity, 1000);
      expect(r.route!.durationMin, 34);
      expect(r.route!.polyline.length, greaterThan(10));
      expect(r.route!.hazardClearanceM, 1250);
      expect(r.decidedBy, DecidedBy.rule);
      expect(r.isAlternative, isFalse);
    });

    test('route-G4-CAR', () {
      final r = RouteResponse.fromJson(fixture('route-G4-CAR'));
      expect(r.status, RouteStatus.noSafeRoute);
      expect(r.route, isNull);
      expect(r.destination, isNull);
      expect(r.official!.id, 'S2');
      expect(r.notices.map((n) => n.code), [RouteNoticeCode.officialUnreachable, RouteNoticeCode.noSafeRoute]);
    });

    test('sos-sample', () {
      final v = SosView.fromJson(fixture('sos-sample').obj('sos'));
      expect(v.status, SosStatus.sent);
      expect(v.profile!.companions, 1);
      expect(v.messages.single.text, startsWith('Road is blocked'));
      expect(v.agency, isNull);
    });

    test('live-captured stages G0-G5 parse', () {
      for (var i = 0; i <= 5; i++) {
        final s = ScenarioState.fromJson(fixture('stages/state-G$i'));
        expect(s.stageIndex, i - 1);
        if (i == 0) continue;
        expect(s.alerts.first.extraction, isNotNull);
        final j = JudgeResponse.fromJson(fixture('stages/judge-G$i'));
        expect(j.stateVersion, s.version);
        RouteResponse.fromJson(fixture('stages/route-G$i-CAR'));
      }
      final g4 = JudgeResponse.fromJson(fixture('stages/judge-G4'));
      expect(g4.cards.map((c) => '${c.alertId}:${c.badge.wire}'), ['G4:NOW', 'G3:NOW', 'G1:NOT_MINE', 'G2:PAST']);
    });

    test('unknown enum value is a FormatException', () {
      final j = fixture('judge-G3');
      (j['cards'] as List).first['badge'] = 'MAYBE_LATER';
      expect(() => JudgeResponse.fromJson(j), throwsFormatException);
    });
  });

  group('HttpApi', () {
    test('sends the ngrok header on every request', () async {
      final seen = <String, String?>{};
      final client = MockClient((req) async {
        seen['${req.method} ${req.url.path}'] = req.headers['ngrok-skip-browser-warning'];
        final body = switch (req.url.path) {
          '/api/scenario' => fixture('state-wildfire-G3'),
          '/api/devices' => {'ok': true, 'devices': 1},
          '/api/judge' => fixture('judge-G3'),
          '/api/routes' => fixture('route-G3-CAR'),
          '/api/chat' => {'reply': 'hi', 'source': 'AI', 'referencedAlertIds': <String>[]},
          '/api/sos' => {...fixture('sos-sample'), 'accessKey': 'k'},
          _ => fixture('sos-sample'),
        };
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      });
      final api = HttpApi(baseUrl: 'https://example.test', client: client);
      const preset = PresetInput('manhyujeong');
      await api.scenario();
      await api.registerDevice(
        const DeviceRegisterRequest(token: 't', platform: 'ios', lang: Lang.ko, riskThreshold: RiskLevel.low),
      );
      await api.judge(preset);
      await api.route(const RouteRequest(location: preset, mode: TravelMode.car));
      await api.chat(const ChatRequest(messages: [ChatMessage(ChatRole.user, 'q')], lang: Lang.ko));
      await api.sosCreate(const SosCreateRequest(clientRequestId: 'c', lang: Lang.ko));
      await api.sosGet('id', 'k');
      await api.sosPatch('id', 'k', const SosAddMessage('x'));
      expect(seen.length, 8);
      expect(seen.values, everyElement('true'));
    });

    test('maps 404 to notFound and bad JSON to contract', () async {
      final api = HttpApi(
        baseUrl: 'https://example.test',
        client: MockClient((req) async => req.url.path == '/api/scenario'
            ? http.Response('{"version":"x"}', 200)
            : http.Response('{"error":{"code":"NOT_FOUND","message":"gone"}}', 404)),
      );
      await expectLater(
        api.sosGet('id', 'k'),
        throwsA(isA<ApiException>().having((e) => e.failure, 'failure', ApiFailure.notFound)),
      );
      await expectLater(
        api.scenario(),
        throwsA(isA<ApiException>().having((e) => e.failure, 'failure', ApiFailure.contract)),
      );
    });

    test('request bodies match the contract', () {
      expect(const RouteRequest(location: PointInput((lat: 1, lng: 2)), mode: TravelMode.walk, retry: true).toJson(), {
        'lat': 1,
        'lng': 2,
        'mode': 'WALK',
        'retry': true,
      });
      expect(
        const SosCreateRequest(
          clientRequestId: 'c',
          lang: Lang.en,
          location: PresetInput('manhyujeong'),
          mode: TravelMode.car,
          profile: SosProfile(mobility: [Mobility.wheelchair]),
        ).toJson(),
        {
          'clientRequestId': 'c',
          'lang': 'en',
          'usePreset': 'manhyujeong',
          'mode': 'CAR',
          'profile': {'mobility': ['WHEELCHAIR']},
        },
      );
    });
  });
}
