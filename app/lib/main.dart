import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'api/http_api.dart';
import 'config.dart';
import 'router.dart';
import 'state/app_store.dart';
import 'state/location.dart';
import 'state/prefs.dart';
import 'state/push.dart';
import 'theme/app_theme.dart';
import 'widgets/alert_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore(
    api: HttpApi(baseUrl: Config.baseUrl),
    prefs: await Prefs.load(),
    locationService: DeviceLocationService(),
    push: await FirebasePush.create(),
    platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    mapBackend: Config.forceVectorMap ? MapBackend.vector : MapBackend.kakao,
  );
  runApp(SowhereApp(store: store));
  await store.start();
}

/// 레벤 (sowhere). 라이트 모드만 지원해요.
class SowhereApp extends StatefulWidget {
  const SowhereApp({super.key, required this.store});

  final AppStore store;

  @override
  State<SowhereApp> createState() => _SowhereAppState();
}

class _SowhereAppState extends State<SowhereApp> {
  late final GoRouter _router = buildRouter(widget.store);
  StreamSubscription<String>? _openedSub;

  @override
  void initState() {
    super.initState();
    _openedSub = widget.store.push?.opened.listen(_openAlert, onError: (_) {});
  }

  /// 알림을 누르면 그 문자로 가요. 뒤로 가면 홈이에요.
  void _openAlert(String id) {
    if (!widget.store.onboarded) return;
    widget.store.dismissBanner();
    _router.go('/home/alert/${Uri.encodeComponent(id)}');
  }

  @override
  void dispose() {
    _openedSub?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: widget.store,
      child: MaterialApp.router(
        title: '레벤',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        themeMode: ThemeMode.light,
        routerConfig: _router,
        locale: Locale(widget.store.lang.wire),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: AlertBanner(onOpen: (id) => _router.push('/home/alert/$id'), child: child!),
        ),
      ),
    );
  }
}
