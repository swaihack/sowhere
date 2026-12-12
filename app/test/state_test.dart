import 'package:flutter_test/flutter_test.dart';
import 'package:sowhere/api/contracts.dart';
import 'package:sowhere/state/app_store.dart';
import 'package:sowhere/state/location.dart';
import 'package:sowhere/state/profile.dart';
import 'package:sowhere/state/route_session.dart';
import 'package:sowhere/state/sos_session.dart';

import 'fake_api.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(FakeApi, AppStore)> started(int stage, {FakeLocation? location, Map<String, Object> prefs = const {}}) async {
    final api = FakeApi(stage: stage);
    final store = await makeStore(api, location: location, prefs: prefs);
    addTearDown(store.dispose);
    await store.start();
    await settle();
    return (api, store);
  }

  test('before START the home is calm and judge is not called', () async {
    final (api, store) = await started(0);
    expect(store.home, isA<HomeCalm>());
    expect(api.calls, isNot(contains('judge')));
    expect(api.calls, contains('devices'));
  });

  test('G2 home: NOW primary from primaryAlertId, others in server order', () async {
    final (_, store) = await started(2);
    final home = store.home as HomeReady;
    expect(home.primary!.card.alertId, 'G2');
    expect(home.primary!.card.badge, AlertBadge.now);
    expect(home.primary!.instruction!.destination!.name, '길안중학교');
    expect(home.others.map((c) => '${c.card.alertId}:${c.card.badge.wire}'), ['G1:NOT_MINE']);
  });

  test('alerts present on first connect do not raise a banner, new ones do', () async {
    final (api, store) = await started(1);
    expect(store.bannerAlertId, isNull);
    api.emitStage(2);
    await settle();
    expect(store.bannerAlertId, 'G2');
  });

  test('a more urgent new alert replaces a banner that is still showing', () async {
    final (api, store) = await started(0);
    api.emitStage(1);
    await settle();
    expect(store.bannerAlertId, 'G1');
    api.emitStage(2);
    await settle();
    expect(store.bannerAlertId, 'G2');
  });

  test('risk threshold HIGH hides a NOT_MINE MEDIUM alert but never an evacuation order', () async {
    final (api, store) = await started(0, prefs: {'riskThreshold': 'HIGH'});
    api.emitStage(1);
    await settle();
    expect(store.bannerAlertId, isNull, reason: 'G1 is NOT_MINE / MEDIUM');
    api.emitStage(2);
    await settle();
    expect(store.bannerAlertId, 'G2');
  });

  test('RESET (stage goes back) clears judge and last route', () async {
    final (api, store) = await started(3);
    store.rememberRoute(RouteResponse.fromJson(readFixture('stages/route-G3-CAR')));
    api.emitStage(0);
    await settle();
    expect(store.home, isA<HomeCalm>());
    expect(store.judge, isNull);
    expect(store.lastRoute, isNull);
  });

  test('GPS without a fix: no judge call, alerts shown as needing a check', () async {
    final (api, store) = await started(2, prefs: {'location': 'gps'});
    expect(store.location, isA<GpsUnavailable>());
    expect(store.home, isA<HomeNoLocation>());
    expect(api.calls, isNot(contains('judge')));
  });

  test('GPS fix sends coordinates to judge', () async {
    final (_, store) = await started(
      2,
      prefs: {'location': 'gps'},
      location: FakeLocation(const GpsFix((lat: 36.41, lng: 128.9), 12)),
    );
    expect(store.location, isA<GpsFix>());
    expect(store.home, isA<HomeReady>());
  });

  group('RouteSession', () {
    test('found at G2, version bump makes it stale without another route call', () async {
      final (api, store) = await started(2);
      final session = RouteSession(store: store, mode: TravelMode.car);
      addTearDown(session.dispose);
      await session.search();
      expect(session.state, isA<RouteFound>());
      expect((session.state as RouteFound).res.destination!.name, '길안중학교');
      expect(session.stale, isFalse);
      expect(store.lastRoute, isNotNull);

      api.emitStage(3);
      await settle();
      expect(session.stale, isTrue);
      expect(api.calls.where((c) => c == 'route'), hasLength(1));

      await session.search(retry: true);
      expect(api.routeRequests.last.retry, isTrue);
      expect(session.stale, isFalse);
      expect((session.state as RouteFound).res.destination!.name, '안동체육관');
    });

    test('G4 gives NO_SAFE_ROUTE', () async {
      final (_, store) = await started(4);
      final session = RouteSession(store: store, mode: TravelMode.car);
      addTearDown(session.dispose);
      await session.search();
      final res = (session.state as RouteNoSafe).res;
      expect(res.route, isNull);
      expect(res.official!.name, '안동체육관');
    });
  });

  test('full reset cancels an open SOS and clears everything on the phone', () async {
    final (api, store) = await started(4, prefs: {'onboarded': true, 'lang': 'en', 'sosConsent': true});
    await store.sos.send(store.sosRequest({}));
    final token = store.deviceToken;
    api.sosStatus = SosStatus.cancelled;
    expect(await store.resetAll(cancelReason: 'reset'), isTrue);
    expect(api.calls, contains('sosPatch:CANCEL'));
    expect(store.sos.state, isA<SosIdle>());
    expect(store.onboarded, isFalse);
    expect(store.sosConsent, isFalse);
    expect(store.lang, Lang.ko);
    expect(store.prefs.openSos, isNull);
    expect(store.deviceToken, isNot(token));
    await settle();
    expect(store.bannerAlertId, isNull);
  });

  group('SosSession', () {
    test('send failure then retry reuses the clientRequestId and sends the queued message', () async {
      final (api, store) = await started(4);
      api.failSosCreates = 1;
      final req = store.sosRequest({QuickNeed.wheelchair});
      await store.sos.send(req, firstMessage: '연기가 많아요');
      expect(store.sos.state, isA<SosUnsent>());

      await store.sos.retry();
      expect(store.sos.state, isA<SosLive>());
      expect(api.sosRequests.map((r) => r.clientRequestId).toSet(), {req.clientRequestId});
      expect(api.sosRequests, hasLength(2));
      expect(api.calls, contains('sosPatch:MESSAGE'));
      expect(req.profile!.mobility, contains(Mobility.wheelchair));
      expect(store.prefs.openSos, isNotNull);
    });

    test('send failure retries by itself with the same clientRequestId', () async {
      final (api, store) = await started(4);
      api.failSosCreates = 1;
      final req = store.sosRequest({});
      await store.sos.send(req);
      expect(store.sos.state, isA<SosUnsent>());
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.sos.state, isA<SosLive>());
      expect(api.sosRequests.map((r) => r.clientRequestId).toList(), [req.clientRequestId, req.clientRequestId]);
    });

    test('RESET forgets the open SOS so a new one can be sent right away', () async {
      final (api, store) = await started(4);
      await store.sos.send(store.sosRequest({}));
      expect(store.sos.state, isA<SosLive>());
      api.emitStage(0);
      await settle();
      expect(store.sos.state, isA<SosIdle>());
      expect(store.prefs.openSos, isNull);
    });

    test('poll 404 means the demo was reset; polling stops', () async {
      final (api, store) = await started(4);
      await store.sos.send(store.sosRequest({}));
      api.sosGone = true;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.sos.state, isA<SosReset>());
      final polls = api.calls.where((c) => c == 'sosGet').length;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(api.calls.where((c) => c == 'sosGet'), hasLength(polls));
      expect(store.prefs.openSos, isNull);
    });

    test('poll stops at CLOSED', () async {
      final (api, store) = await started(4);
      await store.sos.send(store.sosRequest({}));
      api.sosStatus = SosStatus.closed;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(store.sos.state, isA<SosEnded>());
      final polls = api.calls.where((c) => c == 'sosGet').length;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(api.calls.where((c) => c == 'sosGet'), hasLength(polls));
    });

    test('profile goes out only with consent', () async {
      final (_, store) = await started(4);
      expect(store.sosRequest({}).profile, isNull);
      store.setSosConsent(true);
      final p = store.sosRequest({}).profile!;
      expect(p.name, UserProfile.demo.name);
      expect(p.note, contains('34세'));
    });
  });

  test('chat request keeps the last 10 messages and trims long content', () async {
    final (_, store) = await started(3);
    final history = [
      for (var i = 0; i < 12; i++) ChatMessage(i.isEven ? ChatRole.user : ChatRole.assistant, 'm$i' * 300),
      const ChatMessage(ChatRole.user, 'q'),
    ];
    final req = store.chatRequest(history);
    expect(req.messages, hasLength(10));
    expect(req.messages.last.content, 'q');
    expect(req.messages.every((m) => m.content.length <= 500), isTrue);
    expect(req.cards.map((c) => c.alertId), ['G3', 'G1', 'G2']);
  });
}
