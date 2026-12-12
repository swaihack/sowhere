import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 카카오맵 자리. 화면 초안의 SVG(340×250, slice)와 같은 그림을 그려요.
/// 실제 지도 SDK를 붙일 때 이 위젯만 바꾸면 돼요.
class MapPlaceholder extends StatelessWidget {
  const MapPlaceholder({super.key, required this.destination});

  final String destination;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      image: true,
      label: '지도 자리: 내 위치에서 $destination까지 경로, 이전 집결지는 회색',
      child: ColoredBox(
        color: c.raised,
        child: LayoutBuilder(
          builder: (context, box) {
            // preserveAspectRatio="xMidYMid slice"와 같은 배율로 3D 핀 자리를 맞춰요.
            final size = box.biggest;
            final scale = math.max(size.width / 340, size.height / 250);
            final dx = (size.width - 340 * scale) / 2;
            final dy = (size.height - 250 * scale) / 2;
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(child: CustomPaint(painter: _MapPainter(c, destination))),
                // 도착지: 3D 위치 핀. 핀 끝이 경로 끝(276, 90)에 닿아요.
                Positioned(
                  left: dx + 252 * scale,
                  top: dy + 43 * scale,
                  width: 48 * scale,
                  height: 48 * scale,
                  child: Image.asset('assets/icons/a3-dest-pin.png', fit: BoxFit.contain),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.c, this.destination);

  final AppColors c;
  final String destination;

  @override
  void paint(Canvas canvas, Size size) {
    // preserveAspectRatio="xMidYMid slice"
    final s = math.max(size.width / 340, size.height / 250);
    canvas.save();
    canvas.translate((size.width - 340 * s) / 2, (size.height - 250 * s) / 2);
    canvas.scale(s);

    final road = Paint()
      ..color = c.rule
      ..strokeWidth = 9
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(0, 150), const Offset(340, 128), road);
    canvas.drawLine(const Offset(120, 0), const Offset(150, 250), road);
    canvas.drawLine(const Offset(0, 70), const Offset(340, 104), road);
    canvas.drawLine(const Offset(250, 0), const Offset(230, 250), road);

    // 경로: M66 196 C116 176,126 124,182 124 S256 102,276 90
    final route = Path()
      ..moveTo(66, 196)
      ..cubicTo(116, 176, 126, 124, 182, 124)
      ..cubicTo(238, 124, 256, 102, 276, 90);
    canvas.drawPath(
      route,
      Paint()
        ..color = c.primary
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    // 내 위치
    canvas.drawCircle(const Offset(66, 196), 12, Paint()..color = c.text.withValues(alpha: 0.14));
    canvas.drawCircle(const Offset(66, 196), 6.5, Paint()..color = c.text);
    canvas.drawCircle(
      const Offset(66, 196),
      6.5,
      Paint()
        ..color = c.surface
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );

    // 이전 집결지 (회색 X)
    canvas.drawCircle(const Offset(158, 208), 8, Paint()..color = c.muteLine);
    final x = Paint()
      ..color = c.surface
      ..strokeWidth = 1.8;
    canvas.drawLine(const Offset(154.5, 204.5), const Offset(161.5, 211.5), x);
    canvas.drawLine(const Offset(161.5, 204.5), const Offset(154.5, 211.5), x);

    _text(canvas, '내 위치', const Offset(80, 216), c.text, FontWeight.w600);
    _text(canvas, '이전 집결지', const Offset(172, 228), c.text2, FontWeight.w400);
    _text(canvas, destination, const Offset(200, 112), c.text, FontWeight.w600);
    canvas.restore();
  }

  void _text(Canvas canvas, String t, Offset baseline, Color color, FontWeight w) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 12, fontWeight: w, color: color, fontFamily: 'Pretendard')),
      textDirection: TextDirection.ltr,
    )..layout();
    final ascent = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.paint(canvas, Offset(baseline.dx, baseline.dy - ascent));
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.c != c || old.destination != destination;
}
