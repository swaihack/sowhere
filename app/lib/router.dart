import 'package:go_router/go_router.dart';

import 'screens/alert_detail_screen.dart';
import 'screens/ask_ai_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screens.dart';
import 'screens/sos_screens.dart';

/// 화면 이동 지도
///  /                       A-0 언어 선택
///  /start                  A-1 시작
///  /profile(?edit=1)       A-1b 기본 정보
///  /home                   A-2 홈 (A-2a 위치 기준 시트는 홈 안에서 열림)
///  /home/alert/:id         A-3 알림 상세
///  /home/alert/:id/ask     A-5 AI에게 묻기
///  /home/sos               A-6 SOS 구조 요청
///  /home/sos/sent          A-7 보낸 뒤
GoRouter buildRouter() => GoRouter(
      initialLocation: '/',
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
              routes: [GoRoute(path: 'ask', builder: (_, _) => const AskAiScreen())],
            ),
            GoRoute(
              path: 'sos',
              builder: (_, _) => const SosScreen(),
              routes: [GoRoute(path: 'sent', builder: (_, _) => const SosSentScreen())],
            ),
          ],
        ),
      ],
    );
