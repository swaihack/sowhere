import 'package:material_ui/material_ui.dart';

/// 화면 초안의 선 아이콘(24 그리드, 선 굵기 2.2)을 그대로 그려요.
/// 글자 기호(▼, ›) 대신 이 아이콘만 써요.
enum AppIconKind { pin, down, settings, go, check, back, close, right, mic, send }

class AppIcon extends StatelessWidget {
  const AppIcon(this.kind, {super.key, this.size = 20, this.color});

  final AppIconKind kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final col = color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color!;
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _IconPainter(kind, col)),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind, this.color);

  final AppIconKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Path line(List<Offset> pts) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final o in pts.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      return path;
    }

    switch (kind) {
      case AppIconKind.pin:
        final path = Path()
          ..moveTo(12, 21)
          ..cubicTo(12, 21, 5.5, 14.8, 5.5, 9.5)
          ..arcToPoint(const Offset(18.5, 9.5), radius: const Radius.circular(6.5))
          ..cubicTo(18.5, 14.8, 12, 21, 12, 21)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawCircle(const Offset(12, 9.5), 2.3, p);
      case AppIconKind.down:
        canvas.drawPath(line(const [Offset(6, 9), Offset(12, 15), Offset(18, 9)]), p);
      case AppIconKind.settings:
        canvas.drawLine(const Offset(4, 7), const Offset(13, 7), p);
        canvas.drawLine(const Offset(17, 7), const Offset(20, 7), p);
        canvas.drawLine(const Offset(4, 17), const Offset(7, 17), p);
        canvas.drawLine(const Offset(11, 17), const Offset(20, 17), p);
        canvas.drawCircle(const Offset(15, 7), 2.2, p);
        canvas.drawCircle(const Offset(9, 17), 2.2, p);
      case AppIconKind.go:
        canvas.drawPath(
          line(const [Offset(3, 11), Offset(21, 3), Offset(13, 21), Offset(11, 13)])..close(),
          p,
        );
      case AppIconKind.check:
        canvas.drawPath(line(const [Offset(5, 12.5), Offset(9.5, 17), Offset(19, 7.5)]), p);
      case AppIconKind.back:
        canvas.drawPath(line(const [Offset(15, 5), Offset(8, 12), Offset(15, 19)]), p);
      case AppIconKind.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), p);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), p);
      case AppIconKind.right:
        canvas.drawLine(const Offset(4, 12), const Offset(19, 12), p);
        canvas.drawPath(line(const [Offset(13, 6), Offset(19, 12), Offset(13, 18)]), p);
      case AppIconKind.mic:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(9, 3, 6, 11), const Radius.circular(3)),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5, 11)
            ..arcToPoint(const Offset(19, 11), radius: const Radius.circular(7), clockwise: false),
          p,
        );
        canvas.drawLine(const Offset(12, 18), const Offset(12, 21), p);
      case AppIconKind.send:
        canvas.drawLine(const Offset(12, 19), const Offset(12, 5), p);
        canvas.drawPath(line(const [Offset(5, 12), Offset(12, 5), Offset(19, 12)]), p);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.kind != kind || old.color != color;
}
