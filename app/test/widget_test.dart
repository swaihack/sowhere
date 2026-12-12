import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sowhere/api/contracts.dart';
import 'package:sowhere/main.dart';
import 'package:sowhere/map/vector_map_view.dart';
import 'package:sowhere/state/app_store.dart';

import 'fake_api.dart';

const _onboarded = <String, Object>{'onboarded': true, 'lang': 'ko'};

/// 앱을 띄우고 첫 상태·판정까지 기다려요. 끝나면 화면을 내린 뒤 store를 정리해요(폴링 타이머).
Future<AppStore> pumpApp(WidgetTester tester, FakeApi api, {Map<String, Object> prefs = _onboarded}) async {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final store = await makeStore(api, prefs: prefs);
  await tester.pumpWidget(SowhereApp(store: store));
  await store.start();
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  return store;
}

Future<void> openRoute(WidgetTester tester) async {
  await tester.tap(find.text('대피 경로 보기'));
  await tester.pumpAndSettle();
  expect(find.text('어떻게 이동할까요?'), findsOneWidget);
  await tester.tap(find.text('차로'));
  await tester.pumpAndSettle();
}

Future<void> holdSos(WidgetTester tester) async {
  final g = await tester.startGesture(tester.getCenter(find.text('3초 길게 눌러 보내기')));
  for (var i = 0; i < 32; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await g.up();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

class _ReviewApi extends FakeApi {
  _ReviewApi(this.status) : super(stage: 2);
  final String status;

  @override
  ScenarioState get state {
    final data = readFixture('stages/state-G2');
    final alert = (data['alerts'] as List).first as Map;
    final extraction = alert['extraction'] as Map;
    if (status == 'FAILED') {
      alert['extraction'] = null;
      alert['text'] = '집결장소 변경 안내';
    } else if (status == 'MISMATCH') {
      extraction['matchesReviewed'] = false;
      ((extraction['instructions'] as List).first as Map)['mode'] = '권고';
    }
    alert['validation'] = {
      'status': status, 'needsReview': status != 'MATCH', 'originalText': alert['text'],
      'correctionSignal': status == 'FAILED', 'correction': status == 'FAILED' ? 'UNRESOLVED' : 'MATCH',
      'instructions': [
        {
          'aiIndex': status == 'FAILED' ? null : 0, 'reviewedId': 'G2-1',
          'fields': {
            for (final k in ['targets', 'targetGroups', 'action', 'mode', 'destinationName', 'destinationVague'])
              k: status == 'MISMATCH' && k == 'mode' ? 'MISMATCH' : 'MATCH',
          },
        },
      ],
    };
    return ScenarioState.fromJson(data);
  }
}

void main() {
  for (final status in ['FAILED', 'MISMATCH', 'MATCH']) {
    testWidgets('alert validation: $status', (tester) async {
      await pumpApp(tester, _ReviewApi(status));
      await tester.tap(find.text('길안중학교로 대피'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(375 * 3, 812 * 3);
      await tester.pumpAndSettle();
      final list = find.byType(Scrollable).last;
      if (status == 'FAILED') {
        await tester.scrollUntilVisible(find.text('AI 분석 결과가 없어요. 원문을 확인하세요.'), 120, scrollable: list);
      }
      final expected = switch (status) {
        'FAILED' => '집결장소 변경 안내',
        'MISMATCH' => '불일치 · 검수: 명령\nAI: 권고',
        _ => '명령 · 일치',
      };
      await tester.scrollUntilVisible(find.text(expected), 160, scrollable: list);
      if (status == 'FAILED') {
        expect(find.text('원문에 정정·변경 표현이 있어요.'), findsOneWidget);
      }
      if (status == 'MISMATCH') {
        final platform = tester.platformDispatcher;
        platform.platformBrightnessTestValue = Brightness.dark;
        platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        platform.textScaleFactorTestValue = 2.0;
        addTearDown(platform.clearAllTestValues);
        tester.view.physicalSize = const Size(1024 * 3, 768 * 3);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(expected), 160, scrollable: list);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('first run: language → start → home is calm before START', (tester) async {
    final api = FakeApi(stage: 0);
    final store = await pumpApp(tester, api, prefs: const {});
    expect(find.textContaining('언어를 선택하세요', findRichText: true), findsOneWidget);

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.text('문자가 오면, 갈 곳만 알려 드려요'), findsOneWidget);

    await tester.tap(find.text('SOS 정보 없이 시작'));
    await tester.pumpAndSettle();
    expect(find.text('평상시입니다'), findsOneWidget);
    expect(store.prefs.onboarded, isTrue);
  });

  testWidgets('English UI shows English strings and server English text', (tester) async {
    await pumpApp(tester, FakeApi(stage: 3), prefs: const {'onboarded': true, 'lang': 'ja'});
    expect(find.text('Evacuate to Andong Gymnasium (안동체육관)'), findsOneWidget);
    expect(find.text('Act now'), findsOneWidget);
    expect(find.textContaining('For Giran-myeon Mukgye-ri', findRichText: true), findsOneWidget);
  });

  testWidgets('G2 home: NOW card from primaryAlertId above the NOT_MINE row', (tester) async {
    await pumpApp(tester, FakeApi(stage: 2));
    expect(find.text('길안중학교로 대피'), findsOneWidget);
    expect(find.text('지금 할 일'), findsOneWidget);
    expect(find.text('다른 문자 1'), findsOneWidget);
    final notMine = find.text('내 대상 아님');
    expect(notMine, findsOneWidget);
    expect(tester.getTopLeft(notMine).dy, greaterThan(tester.getTopLeft(find.text('길안중학교로 대피')).dy));
    expect(find.text('대피 권고'), findsOneWidget);
  });

  testWidgets('a new alert over the socket shows the in-app banner', (tester) async {
    final api = FakeApi(stage: 1);
    await pumpApp(tester, api);
    expect(find.text('새 재난문자'), findsNothing);
    api.emitStage(2);
    await tester.pumpAndSettle();
    expect(find.text('새 재난문자'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('새 재난문자'), findsNothing);

    // 이후 단계도 새 문자마다 배너가 떠요(G5 해제 포함).
    for (final stage in [3, 4, 5]) {
      api.emitStage(stage);
      await tester.pumpAndSettle();
      expect(find.text('새 재난문자'), findsOneWidget, reason: 'G$stage');
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('route found, then a version bump marks it stale without another route call', (tester) async {
    final api = FakeApi(stage: 2);
    await pumpApp(tester, api);
    await openRoute(tester);
    expect(find.text('길안중학교'), findsWidgets);
    expect(find.text('AI 추천 이유'), findsOneWidget);
    expect(find.text('대피 정보가 바뀌었어요'), findsNothing);

    api.emitStage(3);
    await tester.pumpAndSettle();
    expect(find.text('대피 정보가 바뀌었어요'), findsOneWidget);
    expect(find.textContaining('이전 경로'), findsWidgets);
    expect(tester.widget<VectorMapView>(find.byType(VectorMapView)).scene.routeStale, isTrue);
    expect(api.calls.where((c) => c == 'route'), hasLength(1));

    await tester.tap(find.text('다시 찾기').first);
    await tester.pumpAndSettle();
    expect(api.calls.where((c) => c == 'route'), hasLength(2));
    expect(api.routeRequests.last.retry, isTrue);
    expect(find.text('대피 정보가 바뀌었어요'), findsNothing);
    expect(find.text('안동체육관'), findsWidgets);
  });

  testWidgets('SOS and 119 stay reachable while the route is loading', (tester) async {
    final api = FakeApi(stage: 3)..routeGate = Completer<void>();
    await pumpApp(tester, api);
    await tester.tap(find.text('대피 경로 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차로'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('위험 구역을 피하는 길을 찾고 있어요'), findsOneWidget);
    expect(find.text('구조 요청'), findsOneWidget);
    expect(find.text('119 전화'), findsOneWidget);
    api.routeGate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('G4: NO_SAFE_ROUTE shows 119 and no route line', (tester) async {
    await pumpApp(tester, FakeApi(stage: 4));
    expect(find.text('충효로 일부 구간 통행 금지'), findsOneWidget);
    await openRoute(tester);
    expect(find.text('안전한 길을 찾지 못했어요'), findsOneWidget);
    expect(find.text('공식 안내를 따르세요'), findsOneWidget);
    expect(find.text('119 전화'), findsNWidgets(2));
    final scene = tester.widget<VectorMapView>(find.byType(VectorMapView)).scene;
    expect(scene.route, isNull);
    expect(scene.official!.label, '안동체육관');
  });

  testWidgets('alert detail: AI summary, what AI read, history, original text', (tester) async {
    await pumpApp(tester, FakeApi(stage: 3));
    await tester.tap(find.text('안동체육관으로 대피'));
    await tester.pumpAndSettle();
    expect(find.text('AI 요약'), findsOneWidget);
    expect(find.text('길 안내 시작'), findsOneWidget);

    await tester.tap(find.text('원문'));
    await tester.pumpAndSettle();
    expect(find.text('문자 원문'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('AI가 읽은 결과'), 200, scrollable: list);
    await tester.scrollUntilVisible(find.text('안내가 바뀐 순서'), 200, scrollable: list);
    await tester.scrollUntilVisible(find.text('대피 명령 · 길안중학교'), 200, scrollable: list);
    expect(find.text('대피장소 변경 · 안동체육관'), findsOneWidget);
  });

  testWidgets('G5 lift: detail says it was lifted and hides the route button', (tester) async {
    await pumpApp(tester, FakeApi(stage: 5));
    await tester.tap(find.text('대피·통제 해제'));
    await tester.pumpAndSettle();
    expect(find.text('대피가 해제됐어요'), findsWidgets);
    expect(find.text('길 안내 시작'), findsNothing);
    expect(find.text('그래도 대피 경로 찾기'), findsNothing);
    expect(find.text('AI에게 묻기'), findsOneWidget);
  });

  testWidgets('NOT_MINE detail offers "find a route anyway"', (tester) async {
    await pumpApp(tester, FakeApi(stage: 2));
    await tester.tap(find.text('대피 권고'));
    await tester.pumpAndSettle();
    expect(find.text('그래도 대피 경로 찾기'), findsOneWidget);
    expect(find.text('길 안내 시작'), findsNothing);
  });

  testWidgets('ask AI sends the question with context and shows a FALLBACK label', (tester) async {
    final api = FakeApi(stage: 3);
    await pumpApp(tester, api);
    await tester.tap(find.text('안동체육관으로 대피'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI에게 묻기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('어디로 가야 해?'));
    await tester.pumpAndSettle();
    expect(find.text('안동체육관으로 가세요.'), findsOneWidget);
    expect(find.text('기본 안내'), findsOneWidget);
    final req = api.chatRequests.single;
    expect(req.messages.single.content, '어디로 가야 해?');
    expect(req.cards, isNotEmpty);
    expect(req.lang, Lang.ko);
  });

  testWidgets('settings blur the screen behind; full reset asks first, then restarts setup', (tester) async {
    final api = FakeApi(stage: 2);
    final store = await pumpApp(tester, api, prefs: const {'onboarded': true, 'lang': 'en', 'riskThreshold': 'HIGH'});
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);

    await tester.ensureVisible(find.text('Reset everything'));
    await tester.tap(find.text('Reset everything'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(store.onboarded, isTrue);
    expect(store.prefs.languageCode, 'en');

    await tester.tap(find.text('Reset everything'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete everything'));
    await tester.pumpAndSettle();
    expect(find.textContaining('언어를 선택하세요', findRichText: true), findsOneWidget);
    expect(store.onboarded, isFalse);
    expect(store.prefs.languageCode, isNull);
    expect(store.prefs.riskThreshold, isNull);
  });

  testWidgets('SOS send failure: "not sent yet", retry reuses the clientRequestId', (tester) async {
    final api = FakeApi(stage: 4)..failSosCreates = 1000;
    await pumpApp(tester, api);
    await tester.tap(find.text('구조 요청'));
    await tester.pumpAndSettle();
    expect(find.textContaining('실제 119에 신고되지 않습니다', findRichText: true), findsOneWidget);
    await tester.tap(find.text('휠체어를 써요'));
    await tester.pump();
    await holdSos(tester);
    expect(find.text('아직 전송되지 않았어요'), findsOneWidget);
    expect(find.text('119 전화'), findsWidgets);

    api.failSosCreates = 0;
    await tester.tap(find.text('다시 보내기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('가상 관제로 보냈어요'), findsOneWidget);
    expect(api.sosRequests.length, greaterThan(2), reason: 'retried by itself while offline');
    expect(api.sosRequests.map((r) => r.clientRequestId).toSet(), hasLength(1));
    expect(api.sosRequests.first.profile!.mobility, [Mobility.wheelchair]);
    expect(api.calls, contains('sosPatch:MESSAGE'));
  });

  testWidgets('SOS poll 404 shows that the demo was reset', (tester) async {
    final api = FakeApi(stage: 4);
    await pumpApp(tester, api);
    await tester.tap(find.text('구조 요청'));
    await tester.pumpAndSettle();
    await holdSos(tester);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('가상 관제로 보냈어요'), findsOneWidget);
    expect(find.text('전송됨'), findsOneWidget);

    api.sosGone = true;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('시연이 초기화됐어요'), findsOneWidget);
    expect(find.textContaining('실제 119에 신고되지 않습니다', findRichText: true), findsWidgets);
  });
}
