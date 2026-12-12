import 'package:flutter_test/flutter_test.dart';
import 'package:sowhere/main.dart';
import 'package:sowhere/state/app_state.dart';

void main() {
  testWidgets('언어 선택 → 시작 → SOS 없이 홈', (tester) async {
    await tester.pumpWidget(SowhereApp(state: SowhereState()));
    await tester.pumpAndSettle();
    expect(find.textContaining('언어를 선택하세요', findRichText: true), findsOneWidget);

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.text('문자가 오면, 갈 곳만 알려 드려요'), findsOneWidget);

    await tester.tap(find.text('SOS 없이 시작'));
    await tester.pumpAndSettle();
    expect(find.text('평상시입니다'), findsOneWidget);
  });

  testWidgets('산불 시나리오: 홈 → 상세(원문 창) → AI 상담', (tester) async {
    final state = SowhereState()..setWildfire(true);
    await tester.pumpWidget(SowhereApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SOS 없이 시작'));
    await tester.pumpAndSettle();
    expect(find.text('안동체육관으로 이동'), findsOneWidget);

    await tester.tap(find.text('대피 경로 보기'));
    await tester.pumpAndSettle();
    expect(find.text('안동체육관으로 대피'), findsOneWidget);
    expect(find.text('왜 나에게 해당하나요'), findsOneWidget);
    // 지도 위에 SOS는 없어요.
    expect(find.text('SOS'), findsNothing);

    // 원문 칩 → 원문 창 → 닫기
    await tester.tap(find.text('원문'));
    await tester.pumpAndSettle();
    expect(find.text('문자 원문'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('문자 원문'), findsNothing);

    await tester.tap(find.text('AI에게 묻기'));
    await tester.pumpAndSettle();
    expect(find.text('도산면 동부리 기준'), findsOneWidget);
    await tester.tap(find.text('얼마나 걸려?'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('18km'), findsOneWidget);
  });

  testWidgets('SOS 길게 누르기: 2초 채우면 보낸 뒤 화면', (tester) async {
    final state = SowhereState();
    await tester.pumpWidget(SowhereApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SOS 없이 시작'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('구조 요청').first);
    await tester.pumpAndSettle();

    final hold = find.text('길게 눌러 소방서로 보내기');
    // 1초만 누르고 떼면 취소
    var g = await tester.startGesture(tester.getCenter(hold));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(state.lastReport, isNull);

    g = await tester.startGesture(tester.getCenter(find.text('길게 눌러 소방서로 보내기')));
    for (var i = 0; i < 22; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    // 보낸 뒤 0.35초 있다가 다음 화면으로 넘어가요.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(state.lastReport, isNotNull);
    expect(find.text('소방서로 보냈어요'), findsOneWidget);
  });

  testWidgets('기본 정보: 한 항목씩 묻고, 나이는 휠에서 고름', (tester) async {
    final state = SowhereState();
    await tester.pumpWidget(SowhereApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 기본 정보 등록'));
    await tester.pumpAndSettle();
    expect(find.text('이름을 알려 주세요'), findsOneWidget);

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.text('나이를 알려 주세요'), findsOneWidget);
    // 답한 이름 칸은 아래에 남아 있어요.
    expect(find.text('이름'), findsOneWidget);

    // 나이 칸 → 휠 시트 → 한 칸(36px) 위로 굴려 35세 → 확인
    // (드래그는 처음 18px을 손떨림으로 보고 빼서, 18px을 더 끌어요)
    await tester.tap(find.text('34'));
    await tester.pumpAndSettle();
    expect(find.text('확인'), findsOneWidget);
    await tester.drag(find.text('34세'), const Offset(0, -54));
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(find.text('35'), findsOneWidget);

    // 뒤로 가면 이전 항목(이름)으로
    await tester.tap(find.bySemanticsLabel('뒤로'));
    await tester.pumpAndSettle();
    expect(find.text('이름을 알려 주세요'), findsOneWidget);

    // 나머지 항목을 지나 저장
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();
    }
    expect(find.text('구조대가 알아야 할 장애 상황이 있나요?'), findsOneWidget);
    await tester.tap(find.text('저장하고 시작'));
    await tester.pumpAndSettle();
    expect(find.text('평상시입니다'), findsOneWidget);
    expect(state.profile.age, '35');
    expect(state.sosConsent, isTrue);
  });

  testWidgets('위치 기준: 알약 아래 목록에서 도산서원 고르기', (tester) async {
    final state = SowhereState()..setWildfire(true);
    await tester.pumpWidget(SowhereApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SOS 없이 시작'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('도산면 동부리 · 행사장'));
    await tester.pumpAndSettle();
    expect(find.text('어느 위치를 기준으로 볼까요?'), findsOneWidget);
    await tester.tap(find.text('도산서원'));
    await tester.pumpAndSettle();
    expect(find.text('어느 위치를 기준으로 볼까요?'), findsNothing);
    expect(find.text('도산면 토계리 · 도산서원'), findsOneWidget);
    expect(find.text('도산면 행정복지센터로 이동'), findsOneWidget);
  });
}
