import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import 'map_scene.dart';

/// 카카오 지도를 쓸 수 없을 때 같은 MapScene을 앱이 직접 그려요.
/// 도로 바탕은 없고, 경로·위험 구역·통제 도로·핀만 화면에 맞춰 그려요.
class VectorMapView extends StatelessWidget {
  const VectorMapView({super.key, required this.scene, this.padding = const EdgeInsets.all(36)});

  final MapScene scene;

  /// 위에 겹치는 버튼이나 시트를 피해 그릴 여백
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Semantics(
      image: true,
      label: [
        ?scene.me?.label,
        if (scene.destination case final d?) '→ ${d.label}',
        if (scene.routeStale) s.previousRoute,
      ].join(' '),
      child: ColoredBox(
        color: c.raised,
        child: scene.isEmpty
            ? Center(child: Text(s.mapUnavailable, style: AppType.sub.copyWith(color: c.text2)))
            : Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: _ScenePainter(scene, c, padding, s.previousRoute)),
                  if (scene.hazards.isNotEmpty)
                    Positioned(left: 12, bottom: padding.bottom - 24, child: DemoTag(text: s.demoData)),
                ],
              ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.c, this.padding, this.staleLabel);

  final MapScene scene;
  final AppColors c;
  final EdgeInsets padding;
  final String staleLabel;

  static const _congestion = Color(0xFFE8890C);

  @override
  void paint(Canvas canvas, Size size) {
    final proj = _Projection.fit(scene, size, padding);
    if (proj == null) return;

    final grid = Paint()
      ..color = c.rule.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 56) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 56) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (final h in scene.hazards) {
      final center = proj(h.center);
      canvas.drawCircle(center, proj.meters(h.radiusM), Paint()..color = c.primary.withValues(alpha: 0.16));
      _dashedCircle(canvas, center, proj.meters(h.radiusM + h.bufferM),
          Paint()
            ..color = c.primary.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }

    for (final r in scene.congested) {
      _line(canvas, proj, r, Paint()..color = _congestion..strokeWidth = 5);
    }
    for (final r in scene.closedRoads) {
      _line(canvas, proj, r, Paint()..color = c.text..strokeWidth = 4, dashed: true);
    }
    for (final o in scene.others) {
      _line(canvas, proj, o, Paint()..color = c.muteLine.withValues(alpha: 0.7)..strokeWidth = 3);
    }
    if (scene.route case final route?) {
      _line(
        canvas,
        proj,
        route,
        Paint()
          ..color = scene.routeStale ? c.muteLine : c.primary
          ..strokeWidth = 5,
        dashed: scene.routeStale,
      );
      if (scene.routeStale && route.isNotEmpty) {
        _label(canvas, proj(route[route.length ~/ 2]) + const Offset(8, -8), staleLabel, c.text2, FontWeight.w600);
      }
    }

    if (scene.official case final o?) _pin(canvas, proj(o.point), o.label, c.muteLine, c.text2);
    if (scene.destination case final d?) _pin(canvas, proj(d.point), d.label, c.primary, c.text);
    if (scene.me case final m?) {
      final p = proj(m.point);
      canvas.drawCircle(p, 13, Paint()..color = c.text.withValues(alpha: 0.14));
      canvas.drawCircle(p, 7, Paint()..color = c.text);
      canvas.drawCircle(p, 7, Paint()..color = c.surface..style = PaintingStyle.stroke..strokeWidth = 2.5);
      _label(canvas, p + const Offset(12, 4), m.label, c.text, FontWeight.w600);
    }
  }

  void _line(Canvas canvas, _Projection proj, List<LatLng> pts, Paint paint, {bool dashed = false}) {
    if (pts.length < 2) return;
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(proj(pts.first).dx, proj(pts.first).dy);
    for (final p in pts.skip(1)) {
      final o = proj(p);
      path.lineTo(o.dx, o.dy);
    }
    if (!dashed) {
      canvas.drawPath(path, paint);
      return;
    }
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), paint);
      }
    }
  }

  void _dashedCircle(Canvas canvas, Offset center, double r, Paint paint) {
    final path = Path()..addOval(Rect.fromCircle(center: center, radius: r));
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
      }
    }
  }

  void _pin(Canvas canvas, Offset p, String label, Color fill, Color text) {
    canvas.drawCircle(p, 10, Paint()..color = c.surface);
    canvas.drawCircle(p, 7.5, Paint()..color = fill);
    _label(canvas, p + const Offset(13, 4), label, text, FontWeight.w600);
  }

  void _label(Canvas canvas, Offset baseline, String t, Color color, FontWeight w) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: AppType.tag.copyWith(color: color, fontWeight: w, backgroundColor: c.surface.withValues(alpha: 0.85)),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 180);
    tp.paint(canvas, Offset(baseline.dx, baseline.dy - tp.height + 2));
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene || old.c != c || old.padding != padding;
}

/// 위도·경도를 화면 좌표로. 10km 안팎이라 등장방형 투영으로 충분해요.
class _Projection {
  _Projection(this._minLat, this._minLng, this._scale, this._dx, this._dy, this._kx);

  final double _minLat, _minLng, _scale, _dx, _dy, _kx;
  static const _metersPerDegLat = 111320.0;

  static _Projection? fit(MapScene s, Size size, EdgeInsets pad) {
    final pts = <LatLng>[
      ?s.me?.point,
      ?s.destination?.point,
      ?s.official?.point,
      ...?s.route,
      for (final o in s.others) ...o,
      for (final r in s.closedRoads) ...r,
      for (final r in s.congested) ...r,
    ];
    for (final h in s.hazards) {
      final dLat = (h.radiusM + h.bufferM) / _metersPerDegLat;
      pts
        ..add((lat: h.center.lat - dLat, lng: h.center.lng))
        ..add((lat: h.center.lat + dLat, lng: h.center.lng));
    }
    if (pts.isEmpty) return null;
    var minLat = pts.first.lat, maxLat = minLat, minLng = pts.first.lng, maxLng = minLng;
    for (final p in pts) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    final kx = math.cos((minLat + maxLat) / 2 * math.pi / 180);
    // 점 하나뿐이면 1km 범위를 보여 줘요.
    final w = math.max((maxLng - minLng) * kx, 0.01);
    final h = math.max(maxLat - minLat, 0.01);
    final availW = math.max(size.width - pad.horizontal, 1.0);
    final availH = math.max(size.height - pad.vertical, 1.0);
    final scale = math.min(availW / w, availH / h);
    final dx = pad.left + (availW - (maxLng - minLng) * kx * scale) / 2;
    final dy = pad.top + (availH - (maxLat - minLat) * scale) / 2 + (maxLat - minLat) * scale;
    return _Projection(minLat, minLng, scale, dx, dy, kx);
  }

  Offset call(LatLng p) => Offset(_dx + (p.lng - _minLng) * _kx * _scale, _dy - (p.lat - _minLat) * _scale);

  double meters(double m) => m / _metersPerDegLat * _scale;
}
