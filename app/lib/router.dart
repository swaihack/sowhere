import 'package:go_router/go_router.dart';

import 'api/contracts.dart';
import 'screens/alert_detail_screen.dart';
import 'screens/ask_ai_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screens.dart';
import 'screens/route_screen.dart';
import 'screens/sos_screens.dart';
import 'state/app_store.dart';
import 'state/sos_session.dart';

/// 화면 이동 지도
///  /                         A-0 언어 선택
///  /start                    A-1 시작
///  /profile(?edit=1)         A-1b 기본 정보
///  /home                     A-2 홈 (위치 기준·설정은 홈 안의 시트)
///  /home/alert/:id           A-3 알림 상세
///  /home/alert/:id/ask       AI에게 묻기 (문자 맥락)
///  /home/ask                 AI에게 묻기
///  /home/route?mode=CAR      A-5 대피 경로 (A-4 이동수단은 시트)
///  /home/sos                 A-6 SOS 길게 눌러 보내기
///  /home/sos/status          A-7 보낸 뒤 상태
GoRouter buildRouter(AppStore store) => GoRouter(
      initialLocation: store.onboarded ? '/home' : '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const LanguageScreen()),
        GoRoute(path: '/start', builder: (_, _) => const StartScreen()),
        GoRoute(
          path: '/profile',
          builder: (_, state) => ProfileScreen(editing: state.uri.queryParameters['edit'] == '1'),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const HomeScreen(),
          routes: [
            GoRoute(
              path: 'alert/:id',
              builder: (_, state) => AlertDetailScreen(alertId: state.pathParameters['id']!),
              routes: [
                GoRoute(path: 'ask', builder: (_, state) => AskAiScreen(alertId: state.pathParameters['id'])),
              ],
            ),
            GoRoute(path: 'ask', builder: (_, _) => const AskAiScreen()),
            GoRoute(
              path: 'route',
              builder: (_, state) => RouteScreen(
                mode: state.uri.queryParameters['mode'] == 'WALK' ? TravelMode.walk : TravelMode.car,
              ),
            ),
            GoRoute(
              path: 'sos',
              // 보낸 SOS가 있으면 새로 보내지 않고 상태 화면으로 가요.
              redirect: (_, _) => store.sos.state is SosIdle ? null : '/home/sos/status',
              builder: (_, _) => const SosScreen(),
            ),
            GoRoute(path: 'sos/status', builder: (_, _) => const SosStatusScreen()),
          ],
        ),
      ],
    );
