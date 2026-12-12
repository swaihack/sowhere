/// JSON 읽기 도우미. 서버 응답은 HTTP·소켓 경계에서만 이 함수들로 읽어요.
/// 형식이 다르면 FormatException을 던져 계약이 어긋난 것을 바로 알 수 있게 해요.
library;

typedef Json = Map<String, Object?>;

/// 서버 enum 문자열과 1:1로 맞는 Dart enum이 구현해요.
abstract interface class WireEnum {
  String get wire;
}

T parseWire<T extends WireEnum>(List<T> values, Object? raw) {
  for (final v in values) {
    if (v.wire == raw) return v;
  }
  throw FormatException('unknown ${T.toString()} value', raw);
}

extension JsonRead on Json {
  Object? _req(String k) {
    if (!containsKey(k)) throw FormatException('missing "$k"', this);
    return this[k];
  }

  String str(String k) => _cast<String>(k, _req(k));
  String? strOrNull(String k) => _cast<String?>(k, this[k]);
  bool boolean(String k) => _cast<bool>(k, _req(k));
  bool? boolOrNull(String k) => _cast<bool?>(k, this[k]);
  int integer(String k) => _cast<num>(k, _req(k)).toInt();
  int? intOrNull(String k) => _cast<num?>(k, this[k])?.toInt();
  double number(String k) => _cast<num>(k, _req(k)).toDouble();
  double? numberOrNull(String k) => _cast<num?>(k, this[k])?.toDouble();
  Json obj(String k) => asJson(_req(k));
  Json? objOrNull(String k) => this[k] == null ? null : asJson(this[k]);

  T wire<T extends WireEnum>(String k, List<T> values) => parseWire(values, _req(k));
  T? wireOrNull<T extends WireEnum>(String k, List<T> values) => this[k] == null ? null : parseWire(values, this[k]);

  List<T> list<T>(String k, T Function(Json) f) => _cast<List<Object?>>(k, _req(k)).map((e) => f(asJson(e))).toList();
  List<String> strings(String k) => _cast<List<Object?>>(k, _req(k)).map((e) => e as String).toList();

  T _cast<T>(String k, Object? v) {
    if (v is T) return v;
    throw FormatException('"$k" is not $T', v);
  }
}

Json asJson(Object? v) {
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('not an object', v);
}
