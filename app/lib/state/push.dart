import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// 휴대폰 푸시. 화면이 꺼졌거나 앱이 뒤에 있을 때는 시스템이 알림을 띄우고,
/// 앱이 켜져 있을 때는 소켓으로 받은 문자를 앱 안 배너로 보여 줘요.
abstract interface class PushService {
  /// 알림 권한을 묻고 기기 토큰을 받아요. 푸시를 쓸 수 없으면 null.
  Future<String?> enable();

  /// 토큰이 바뀌면 새 값
  Stream<String> get tokens;

  /// 사용자가 누른 알림의 문자 id. 꺼져 있던 앱을 알림으로 켠 경우도 포함해요.
  Stream<String> get opened;
}

class FirebasePush implements PushService {
  FirebasePush._(this._fcm);

  final FirebaseMessaging _fcm;

  /// Firebase 설정 파일(google-services.json) 없이 빌드했거나 iOS면 null. 앱은 푸시 없이 그대로 돌아요.
  static Future<FirebasePush?> create() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      await Firebase.initializeApp();
      return FirebasePush._(FirebaseMessaging.instance);
    } on Object catch (e) {
      debugPrint('[push] 사용 안 함: $e');
      return null;
    }
  }

  @override
  Future<String?> enable() async {
    try {
      await _fcm.requestPermission();
      // 서버가 기기 토큰으로 보내요. 새 방식(FID)은 서버도 함께 바꿔야 해서 쓰지 않아요.
      // ignore: deprecated_member_use
      return await _fcm.getToken();
    } on Object catch (e) {
      debugPrint('[push] 토큰을 받지 못함: $e');
      return null;
    }
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokens => _fcm.onTokenRefresh;

  @override
  Stream<String> get opened async* {
    final first = await _fcm.getInitialMessage();
    if (_alertId(first) case final id?) yield id;
    yield* FirebaseMessaging.onMessageOpenedApp.map(_alertId).where((id) => id != null).cast<String>();
  }

  static String? _alertId(RemoteMessage? m) => m?.data['alertId'] as String?;
}
