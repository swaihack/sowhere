import 'package:geolocator/geolocator.dart';

import '../api/contracts.dart';

/// 판정·경로·SOS의 기준 위치. 서버 프리셋(만휴정) 또는 휴대폰 GPS.
sealed class LocationChoice {
  const LocationChoice();

  /// 서버로 보낼 위치. GPS를 못 잡았으면 null이라 판정·경로를 부르지 않아요.
  LocationInput? get input;
  bool get isGps => this is! PresetChoice;

  String get persisted => switch (this) {
        PresetChoice(:final presetId) => 'preset:$presetId',
        _ => 'gps',
      };

  static LocationChoice fromPersisted(String? v) => switch (v) {
        'gps' => const GpsLocating(),
        final String s when s.startsWith('preset:') => PresetChoice(s.substring(7)),
        _ => const PresetChoice(defaultPresetId),
      };

  /// 시작 전에는 presets가 []라 id로만 정해 둬요. 서버는 시작 전에도 이 id로 판정해요.
  static const defaultPresetId = 'manhyujeong';
}

final class PresetChoice extends LocationChoice {
  const PresetChoice(this.presetId);
  final String presetId;
  @override
  LocationInput get input => PresetInput(presetId);
}

final class GpsLocating extends LocationChoice {
  const GpsLocating();
  @override
  LocationInput? get input => null;
}

final class GpsFix extends LocationChoice {
  const GpsFix(this.point, this.accuracyM);
  final LatLng point;
  final double accuracyM;
  @override
  LocationInput get input => PointInput(point);
}

final class GpsUnavailable extends LocationChoice {
  const GpsUnavailable();
  @override
  LocationInput? get input => null;
}

abstract interface class LocationService {
  /// 권한을 묻고 한 번 위치를 읽어요. 못 읽으면 null.
  Future<GpsFix?> current();
}

class DeviceLocationService implements LocationService {
  @override
  Future<GpsFix?> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)),
      );
      return GpsFix((lat: p.latitude, lng: p.longitude), p.accuracy);
    } on Object {
      return null;
    }
  }
}
