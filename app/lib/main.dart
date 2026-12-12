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
import 'theme/app_theme.dart';
import 'widgets/alert_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore(
    api: HttpApi(baseUrl: Config.baseUrl),
    prefs: await Prefs.load(),
    locationService: DeviceLocationService(),
    platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    mapBackend: Config.forceVectorMap ? MapBackend.vector : MapBackend.kakao,
  );
  runApp(SowhereApp(store: store));
  await store.start();
}

/// 그래서, 어디로? (sowhere). 라이트 모드만 지원해요.
class SowhereApp extends StatefulWidget {
  const SowhereApp({super.key, required this.store});

  final AppStore store;

  @override
  State<SowhereApp> createState() => _SowhereAppState();
}

class _SowhereAppState extends State<SowhereApp> {
  late final GoRouter _router = buildRouter(widget.store);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: widget.store,
      child: MaterialApp.router(
        title: '그래서, 어디로?',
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
