import '../api/contracts.dart';
import '../api/json.dart';
import '../i18n/strings.dart';

class MapPin {
  const MapPin(this.point, this.label);
  final LatLng point;
  final String label;

  Json toJson() => {'lat': point.lat, 'lng': point.lng, 'label': label};
}

class MapHazard {
  const MapHazard({required this.center, required this.radiusM, required this.bufferM, required this.label});
  final LatLng center;
  final double radiusM;
  final double bufferM;
  final String label;
}

/// 지도 하나에 그릴 것. 카카오 지도(WebView)와 앱이 직접 그리는 지도가 같은 값을 받아요.
/// 필드 이름은 서버 /map 페이지 계약(window.sowhereRender)과 같아요.
class MapScene {
  const MapScene({
    this.me,
    this.destination,
    this.official,
    this.route,
    this.routeStale = false,
    this.others = const [],
    this.hazards = const [],
    this.closedRoads = const [],
    this.congested = const [],
  });

  /// 알림 상세: 내 위치, 문자가 정한 집결지, 위험 구역, 통제 도로
  factory MapScene.forAlert({required AlertView alert, InstructionView? instruction, ScenarioState? state, LatLng? me, required S s}) {
    final dest = instruction?.destination ?? alert.instructions.map((i) => i.destination).nonNulls.firstOrNull;
    final pin = dest == null ? null : MapPin(dest.point, dest.label(s.lang));
    final active = alert.status != AlertStatus.past;
    return MapScene(
      me: me == null ? null : MapPin(me, s.me),
      destination: active ? pin : null,
      official: active ? null : pin,
      hazards: _hazards(state, s),
      closedRoads: [
        ..._roads(state, RoadKind.closed),
        for (final i in alert.instructions) ?i.roadControl?.polyline,
      ],
      congested: _roads(state, RoadKind.congested),
    );
  }

  /// 경로를 아직 모를 때: 내 위치와 위험 구역만
  factory MapScene.around({ScenarioState? state, LatLng? me, required S s}) => MapScene(
        me: me == null ? null : MapPin(me, s.me),
        hazards: _hazards(state, s),
        closedRoads: _roads(state, RoadKind.closed),
        congested: _roads(state, RoadKind.congested),
      );

  /// 경로 화면: 안내하는 곳은 빨강, 공식 집결지가 다르면 회색으로 함께 그려요.
  factory MapScene.forRoute({required RouteResponse res, ScenarioState? state, LatLng? me, required bool stale, required S s}) {
    final dest = res.destination;
    final official = res.official;
    return MapScene(
      me: me == null ? null : MapPin(me, s.me),
      destination: dest == null ? null : MapPin(dest.point, dest.label(s.lang)),
      official: official == null || official.id == dest?.id ? null : MapPin(official.point, official.label(s.lang)),
      route: res.route?.polyline,
      routeStale: stale,
      others: stale ? const [] : [for (final o in res.others) o.polyline],
      hazards: _hazards(state, s),
      closedRoads: _roads(state, RoadKind.closed),
      congested: [..._roads(state, RoadKind.congested), for (final c in res.route?.congested ?? const <CongestedPart>[]) c.polyline],
    );
  }

  static List<MapHazard> _hazards(ScenarioState? state, S s) => [
        for (final h in state?.hazards ?? const <HazardZone>[])
          MapHazard(center: h.center, radiusM: h.radiusM, bufferM: h.bufferM, label: h.name.of(s.lang)),
      ];

  static List<List<LatLng>> _roads(ScenarioState? state, RoadKind kind) => [
        for (final r in state?.roadConditions ?? const <RoadCondition>[])
          if (r.kind == kind) r.polyline,
      ];

  final MapPin? me;
  final MapPin? destination;
  final MapPin? official;
  final List<LatLng>? route;
  final bool routeStale;
  final List<List<LatLng>> others;
  final List<MapHazard> hazards;
  final List<List<LatLng>> closedRoads;
  final List<List<LatLng>> congested;

  bool get isEmpty =>
      me == null && destination == null && official == null && (route?.isEmpty ?? true) && hazards.isEmpty;

  static List<double> _t(LatLng p) => [p.lat, p.lng];

  Json toJson() => {
        'me': me?.toJson(),
        'destination': destination?.toJson(),
        'official': official?.toJson(),
        'route': route?.map(_t).toList(),
        'routeStale': routeStale,
        'others': [for (final o in others) o.map(_t).toList()],
        'hazards': [
          for (final h in hazards) {'center': _t(h.center), 'radiusM': h.radiusM, 'bufferM': h.bufferM, 'label': h.label},
        ],
        'closedRoads': [for (final r in closedRoads) r.map(_t).toList()],
        'congested': [for (final r in congested) r.map(_t).toList()],
        'fit': true,
      };
}
