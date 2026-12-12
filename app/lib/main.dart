import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'router.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

void main() => runApp(SowhereApp(state: SowhereState()));

/// 그래서, 어디로? (sowhere) 화면 초안 v28을 옮긴 Flutter 앱. 라이트 모드만 지원해요.
class SowhereApp extends StatefulWidget {
  const SowhereApp({super.key, required this.state});

  final SowhereState state;

  @override
  State<SowhereApp> createState() => _SowhereAppState();
}

class _SowhereAppState extends State<SowhereApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: MaterialApp.router(
        title: '그래서, 어디로?',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        themeMode: ThemeMode.light,
        routerConfig: _router,
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko'), Locale('en')],
        // Material·Cupertino·Widgets 한국어 문구를 한 번에 등록
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: child!,
        ),
      ),
    );
  }
}
