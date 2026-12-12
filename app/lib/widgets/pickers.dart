import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_type.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';
import 'controls.dart';

/// 눌러서 고르는 입력칸(14px 모서리, 테두리). 숫자는 휠, 국적·언어는 목록 시트를 열어요.
class PickField extends StatelessWidget {
  const PickField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.unit,
    this.arrow = false,
  });

  final String label;
  final String value;
  final String? unit;
  final bool arrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: label,
      value: unit == null ? value : '$value$unit',
      hint: '눌러서 고르기',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: c.muteLine),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.input.copyWith(color: c.text),
                ),
              ),
              if (unit != null) Text(unit!, style: AppType.sub.copyWith(color: c.text2)),
              if (arrow) AppIcon(AppIconKind.down, size: 16, color: c.text2),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: ShapeDecoration(color: c.rule, shape: const StadiumBorder()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Semantics(header: true, child: Text(title, style: AppType.heading.copyWith(color: c.text))),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// 아래에서 올라오는 숫자 휠. 확인을 누르면 고른 값을, 닫으면 null을 돌려줘요.
Future<int?> showWheelSheet(
  BuildContext context, {
  required String title,
  required int min,
  required int max,
  required int value,
  required String unit,
}) {
  return showModalBottomSheet<int>(
    context: context,
    barrierColor: context.c.scrim,
    elevation: 0,
    builder: (_) => _WheelSheet(title: title, min: min, max: max, value: value.clamp(min, max), unit: unit),
  );
}

class _WheelSheet extends StatefulWidget {
  const _WheelSheet({required this.title, required this.min, required this.max, required this.value, required this.unit});

  final String title;
  final int min;
  final int max;
  final int value;
  final String unit;

  @override
  State<_WheelSheet> createState() => _WheelSheetState();
}

class _WheelSheetState extends State<_WheelSheet> {
  late final _ctrl = FixedExtentScrollController(initialItem: widget.value - widget.min);
  late int _cur = widget.value;

  static const _item = 36.0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _move(int delta) {
    final next = (_cur + delta).clamp(widget.min, widget.max);
    _ctrl.animateToItem(next - widget.min, duration: const Duration(milliseconds: 150), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _SheetFrame(
      title: widget.title,
      children: [
        Semantics(
          label: widget.title,
          value: '$_cur${widget.unit}',
          increasedValue: '${(_cur + 1).clamp(widget.min, widget.max)}${widget.unit}',
          decreasedValue: '${(_cur - 1).clamp(widget.min, widget.max)}${widget.unit}',
          onIncrease: () => _move(1),
          onDecrease: () => _move(-1),
          child: SizedBox(
            height: 180,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: _item,
                  decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(AppRadius.card)),
                ),
                ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                    stops: [0, 0.3, 0.7, 1],
                  ).createShader(r),
                  child: ExcludeSemantics(
                    child: ListWheelScrollView.useDelegate(
                      controller: _ctrl,
                      itemExtent: _item,
                      diameterRatio: 100,
                      physics: const FixedExtentScrollPhysics(),
                      onSelectedItemChanged: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => _cur = widget.min + i);
                      },
                      childDelegate: ListWheelChildBuilderDelegate(
                        childCount: widget.max - widget.min + 1,
                        builder: (_, i) {
                          final v = widget.min + i;
                          final sel = v == _cur;
                          return Center(
                            child: Text(
                              '$v${widget.unit}',
                              style: sel
                                  ? AppType.text.copyWith(fontSize: 20, fontWeight: FontWeight.w700, color: c.text, height: 1)
                                  : AppType.text.copyWith(fontSize: 17, color: c.text2, height: 1),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        PillButton(label: '확인', onPressed: () => Navigator.of(context).pop(_cur)),
      ],
    );
  }
}

/// 아래에서 올라오는 목록. 고르면 바로 닫히고 고른 값을 돌려줘요.
Future<String?> showListSheet(
  BuildContext context, {
  required String title,
  required List<String> items,
  required String value,
}) {
  return showModalBottomSheet<String>(
    context: context,
    barrierColor: context.c.scrim,
    elevation: 0,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
      child: _SheetFrame(
        title: title,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final i in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SelectPill(
                        label: i,
                        selected: i == value,
                        onTap: () => Navigator.of(ctx).pop(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
