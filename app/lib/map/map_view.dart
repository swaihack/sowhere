import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../api/http_api.dart';
import '../config.dart';
import '../state/app_store.dart';
import '../theme/tokens.dart';
import 'map_scene.dart';
import 'vector_map_view.dart';

/// 카카오 지도를 먼저 쓰고, 실패하면 이번 실행 동안은 앱이 그린 지도로 바꿔요.
class MapView extends StatelessWidget {
  const MapView({super.key, required this.scene, this.padding = const EdgeInsets.all(36)});

  final MapScene scene;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    return switch (store.mapBackend) {
      MapBackend.vector => VectorMapView(scene: scene, padding: padding),
      MapBackend.kakao => KakaoMapView(scene: scene, lang: store.lang.wire, onFailed: store.useVectorMap),
    };
  }
}

/// 서버 GET /map (Kakao Maps JS SDK)을 WebView로 띄워요.
/// Kakao JS 키는 서버에만 있고, 이 도메인이 Kakao Developers에 등록돼 있어야 지도가 떠요.
class KakaoMapView extends StatefulWidget {
  const KakaoMapView({super.key, required this.scene, required this.lang, required this.onFailed});

  final MapScene scene;
  final String lang;
  final VoidCallback onFailed;

  @override
  State<KakaoMapView> createState() => _KakaoMapViewState();
}

class _KakaoMapViewState extends State<KakaoMapView> {
  late final WebViewController _web;
  Timer? _timeout;
  bool _ready = false;
  String? _drawn;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFF2F2F2))
      ..addJavaScriptChannel('SowhereMap', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(NavigationDelegate(onWebResourceError: (e) {
        if (e.isForMainFrame ?? false) _fail();
      }))
      ..loadRequest(Uri.parse('${Config.baseUrl}/map?lang=${widget.lang}'), headers: ngrokHeaders);
    // 페이지는 6초 안에 ready나 error를 보내기로 했어요. 네트워크까지 감안해 여유를 둬요.
    _timeout = Timer(const Duration(seconds: 10), () {
      if (!_ready) _fail();
    });
  }

  void _onMessage(String m) {
    if (m == 'ready') {
      _ready = true;
      _timeout?.cancel();
      _render();
    } else if (m.startsWith('error')) {
      _fail();
    }
  }

  void _fail() {
    _timeout?.cancel();
    if (mounted) widget.onFailed();
  }

  void _render() {
    final json = jsonEncode(widget.scene.toJson());
    if (!_ready || json == _drawn) return;
    _drawn = json;
    _web.runJavaScript('window.sowhereRender($json)');
  }

  @override
  void didUpdateWidget(KakaoMapView old) {
    super.didUpdateWidget(old);
    _render();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.c.raised,
        child: WebViewWidget(
          controller: _web,
          gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
        ),
      );
}
