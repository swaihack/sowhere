import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:sowhere/main.dart';
import 'package:sowhere/screens/alert_detail_screen.dart';

import 'fake_api.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the push token replaces the local one and survives a token refresh and a full reset', () async {
    final api = FakeApi(stage: 1);
    final push = FakePush('fcm-1');
    final store = await makeStore(api, prefs: {'onboarded': true}, push: push);
    addTearDown(store.dispose);
    await store.start();
    await settle();
    expect(api.deviceTokens.first, startsWith('local-'));
    expect(api.deviceTokens.last, 'fcm-1');
    push.refreshed.add('fcm-2');
    await settle();
    expect(api.deviceTokens.last, 'fcm-2');
    await store.resetAll(cancelReason: 'test');
    await settle();
    expect(api.deviceTokens.last, 'fcm-2');
  });

  test('notification permission is asked only after onboarding', () async {
    final push = FakePush('fcm-1');
    final store = await makeStore(FakeApi(), push: push);
    addTearDown(store.dispose);
    await store.start();
    await settle();
    expect(push.enabled, 0);
    store.completeOnboarding();
    await settle();
    expect(push.enabled, 1);
    expect(store.deviceToken, 'fcm-1');
  });

  test('without a token the app keeps working with the local id', () async {
    final api = FakeApi(stage: 1);
    final store = await makeStore(api, prefs: {'onboarded': true}, push: FakePush(null));
    addTearDown(store.dispose);
    await store.start();
    await settle();
    expect(api.deviceTokens, everyElement(startsWith('local-')));
  });

  testWidgets('tapping a notification opens that alert', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final push = FakePush('fcm-1');
    final store = await makeStore(FakeApi(stage: 2), prefs: {'onboarded': true}, push: push);
    await tester.pumpWidget(SowhereApp(store: store));
    await store.start();
    await tester.pumpAndSettle();
    push.taps.add('G2');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
