import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../i18n/strings.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';

/// 3초 동안 누르면 보내지는 SOS 버튼 (PROJECT_PLAN §5-5). 중간에 떼거나 손가락이 벗어나면 취소돼요.
/// 화면 읽기 사용자는 길게 누르기(두 번 탭 후 유지) 동작으로 바로 보낼 수 있어요.
class HoldToSendButton extends StatefulWidget {
  const HoldToSendButton({super.key, required this.onSent, this.duration = const Duration(seconds: 3)});

  final VoidCallback onSent;
  final Duration duration;

  @override
  State<HoldToSendButton> createState() => _HoldToSendButtonState();
}

class _HoldToSendButtonState extends State<HoldToSendButton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener(_onStatus);
  bool _holding = false;
  bool _sent = false;

  void _onStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && !_sent) _complete();
  }

  void _complete() {
    HapticFeedback.heavyImpact();
    setState(() {
      _sent = true;
      _holding = false;
    });
    widget.onSent();
  }

  void _start() {
    if (_sent || _holding) return;
    HapticFeedback.selectionClick();
    setState(() => _holding = true);
    _ctrl.forward();
  }

  void _cancel() {
    if (_sent || !_holding) return;
    setState(() => _holding = false);
    _ctrl.animateBack(0, duration: const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final label = _sent
        ? s.holdSent
        : _holding
            ? s.holdKeep
            : s.holdToSend;
    return Semantics(
      button: true,
      label: label,
      hint: s.holdHint,
      onLongPress: _sent ? null : _complete,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _start(),
        onPointerUp: (_) => _cancel(),
        onPointerCancel: (_) => _cancel(),
        onPointerMove: (e) {
          final box = context.findRenderObject() as RenderBox?;
          if (box != null && !box.size.contains(e.localPosition)) _cancel();
        },
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: SizedBox(
            height: 58,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: c.sos),
                AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _ctrl.value,
                    child: ColoredBox(color: c.holdFill),
                  ),
                ),
                Center(
                  child: Text(label, style: AppType.button.copyWith(color: c.onSos, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
