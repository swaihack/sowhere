import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../api/json.dart';

/// 휴대폰에 남기는 값. 언어, 온보딩 완료, 내 정보, 기준 위치, 알림 위험도, 진행 중인 SOS.
class Prefs {
  Prefs(this._p);

  static Future<Prefs> load() async => Prefs(await SharedPreferences.getInstance());

  final SharedPreferences _p;

  /// 휴대폰에 저장한 것을 모두 지워요.
  Future<void> clear() => _p.clear();

  String? get languageCode => _p.getString('lang');
  set languageCode(String? v) => _str('lang', v);

  bool get onboarded => _p.getBool('onboarded') ?? false;
  set onboarded(bool v) => _p.setBool('onboarded', v);

  bool get sosConsent => _p.getBool('sosConsent') ?? false;
  set sosConsent(bool v) => _p.setBool('sosConsent', v);

  Json? get profile => _json('profile');
  set profile(Json? v) => _str('profile', v == null ? null : jsonEncode(v));

  String? get deviceToken => _p.getString('deviceToken');
  set deviceToken(String? v) => _str('deviceToken', v);

  String? get location => _p.getString('location');
  set location(String? v) => _str('location', v);

  String? get riskThreshold => _p.getString('riskThreshold');
  set riskThreshold(String? v) => _str('riskThreshold', v);

  Json? get openSos => _json('openSos');
  set openSos(Json? v) => _str('openSos', v == null ? null : jsonEncode(v));

  Json? _json(String k) {
    final s = _p.getString(k);
    if (s == null) return null;
    try {
      return asJson(jsonDecode(s));
    } on Object {
      return null;
    }
  }

  void _str(String k, String? v) => v == null ? _p.remove(k) : _p.setString(k, v);
}
