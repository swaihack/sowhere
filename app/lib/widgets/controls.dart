import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';

// ─────────────────────────── 눌림 ───────────────────────────

/// 눌림 표시: 색을 바꾸지 않고 살짝 작아지고(97%) 옅어져요(88%).
/// 빨간 버튼도 누를 때 같은 빨강을 써요.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 120),
        child: AnimatedOpacity(
          opacity: _down ? 0.88 : 1,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      ),
    );
  }
}

// ─────────────────────────── 3D 아이콘 ───────────────────────────

/// 화면마다 들어가는 3D 아이콘(꾸밈용이라 화면 읽기 프로그램은 건너뛰어요).
abstract final class Icons3d {
  static const globe = 'assets/icons/a0-globe.png';
  static const phonePin = 'assets/icons/a1-phone-pin.png';
  static const idCard = 'assets/icons/a1b-id-card.png';
  static const fireSignpost = 'assets/icons/a2-fire-signpost.png';
  static const houseShield = 'assets/icons/a2-house-shield.png';
  static const mapPin = 'assets/icons/a2a-map-pin.png';
  static const destPin = 'assets/icons/a3-dest-pin.png';
  static const shelter = 'assets/icons/a3-shelter.png';
  static const question = 'assets/icons/a5-question.png';
  static const firetruck = 'assets/icons/a7-firetruck.png';

  /// SOS 구조 요청(A-6) 아이콘은 아직 없어요. 생기면 여기에 경로를 넣으세요.
  static const String? sos = null;
}

class Icon3d extends StatelessWidget {
  const Icon3d(this.asset, {super.key, required this.size});

  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Image.asset(asset, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
      );
}

// ─────────────────────────── 온보딩 진행 ───────────────────────────

/// 상태 표시줄 바로 아래 같은 길이의 회색 막대 3개. 지금·지난 단계는 검정.
class OnboardingProgress extends StatelessWidget {
  const OnboardingProgress({super.key, required this.step, this.total = 3});

  /// 1부터 시작
  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Semantics(
      label: s.onboardingProgress,
      value: s.onboardingStep(step, total),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: Row(
          children: [
            for (var i = 1; i <= total; i++) ...[
              if (i > 1) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: ShapeDecoration(color: i <= step ? c.text : c.rule, shape: const StadiumBorder()),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── 화면 뼈대 ───────────────────────────

/// 휴대폰 한 화면: 진행 막대(선택) + 위 내비(선택) + 스크롤 본문 + 아래 고정 영역(선택)
class AppPage extends StatelessWidget {
  const AppPage({super.key, this.progress, this.nav, required this.body, this.foot});

  /// 온보딩 진행 막대(선택)
  final Widget? progress;
  final Widget? nav;
  final Widget body;
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ?progress,
            ?nav,
            Expanded(child: body),
            if (foot != null) Foot(child: foot!),
          ],
        ),
      ),
    );
  }
}

class Foot extends StatelessWidget {
  const Foot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottom = math.max(20.0, MediaQuery.paddingOf(context).bottom);
    return ColoredBox(
      color: context.c.canvas,
      child: Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, bottom), child: child),
    );
  }
}

class NavBar extends StatelessWidget {
  const NavBar({super.key, this.leading, this.title, this.trailing});

  final Widget? leading;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            leading ?? const SizedBox(width: 44),
            Expanded(
              child: title == null
                  ? const SizedBox()
                  : Text(
                      title!,
                      textAlign: TextAlign.center,
                      style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: context.c.text),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            trailing ?? const SizedBox(width: 44),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── 버튼 ───────────────────────────

/// 누르는 것은 채움(테두리 없음). 평소 버튼은 잉크색, 빨강은 대피 행동·SOS·119·고른 항목에만.
enum PillVariant { ink, red, soft, onRed, ghost }

class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = PillVariant.ink,
    this.icon,
    this.trailingIcon,
    this.fontSize = 16,
  });

  final String label;
  final VoidCallback? onPressed;
  final PillVariant variant;
  final AppIconKind? icon;
  final AppIconKind? trailingIcon;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (bg, fg) = switch (variant) {
      PillVariant.ink => (c.inkBtn, c.onInkBtn),
      PillVariant.red => (c.primary, c.onPrimary),
      PillVariant.soft => (c.raised, c.text),
      PillVariant.onRed => (c.onPrimary, c.onPrimaryBtn),
      PillVariant.ghost => (Colors.transparent, c.text2),
    };
    final height = variant == PillVariant.ghost ? 44.0 : 52.0;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Pressable(
        onTap: onPressed,
        child: DecoratedBox(
          decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[AppIcon(icon!, size: 18, color: fg), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.button.copyWith(color: fg, fontSize: fontSize),
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 8),
                    AppIcon(trailingIcon!, size: 18, color: fg),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.label, required this.onTap});

  final AppIconKind icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: context.c.fill, shape: BoxShape.circle),
          child: Center(child: AppIcon(icon, size: 20, color: context.c.text)),
        ),
      ),
    );
  }
}

// ─────────────────────────── 배지와 표시 ───────────────────────────

/// 위급도는 빨강의 양으로: 꽉 찬 빨강(지금 할 일) > 빨간 테두리(확인 필요) > 회색 채움(참고)
/// > 회색 테두리(내 대상 아님) > 취소선 글자(이전 안내). 초록은 쓰지 않아요.
class AppBadge extends StatelessWidget {
  const AppBadge(this.kind, {super.key, this.onRed = false});

  final AlertBadge kind;

  /// 빨간 카드 위에 놓일 때
  final bool onRed;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final text = S.of(context).badge(kind);
    if (onRed) {
      return DecoratedBox(
        decoration: ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: c.onPrimary2, width: 1.5))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          child: Text(text, style: AppType.tag.copyWith(color: c.onPrimary)),
        ),
      );
    }
    if (kind == AlertBadge.past) {
      return Text(
        text,
        style: AppType.tag.copyWith(
          color: c.text2,
          decoration: TextDecoration.lineThrough,
          decorationColor: c.text2,
        ),
      );
    }
    final (bg, fg, side) = switch (kind) {
      AlertBadge.now => (c.primary, c.onPrimary, BorderSide.none),
      AlertBadge.check => (Colors.transparent, c.primaryText, BorderSide(color: c.primaryLine, width: 1.5)),
      AlertBadge.info => (c.infoBg, c.text, BorderSide.none),
      _ => (Colors.transparent, c.text2, BorderSide(color: c.muteLine)),
    };
    return DecoratedBox(
      decoration: ShapeDecoration(color: bg, shape: StadiumBorder(side: side)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        child: Text(text, style: AppType.tag.copyWith(color: fg)),
      ),
    );
  }
}

/// "시연", "예시" 표시. 점선 알약.
class DemoTag extends StatelessWidget {
  const DemoTag({super.key, this.text, this.onRed = false});

  /// 비우면 "시연"
  final String? text;

  /// 빨간 면 위에 놓일 때
  final bool onRed;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = onRed ? c.onPrimary2 : c.text2;
    return CustomPaint(
      painter: _DashedStadiumPainter(onRed ? c.onPrimary2 : c.muteLine),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: Text(text ?? S.of(context).demo, style: AppType.tag.copyWith(color: fg, height: 1.3)),
      ),
    );
  }
}

class _DashedStadiumPainter extends CustomPainter {
  _DashedStadiumPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(size.height / 2)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 5) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedStadiumPainter old) => old.color != color;
}

/// 문장 안에 시연 표시를 넣을 때 쓰는 조각
InlineSpan demoSpan({String? text, bool onRed = false}) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: DemoTag(text: text, onRed: onRed),
    );

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
        child: Text(text, style: AppType.label.copyWith(color: context.c.text2)),
      );
}

// ─────────────────────────── 고르는 것 ───────────────────────────

/// 언어·위치 기준 한 줄(14px 모서리). 비선택은 그레이 채움, 선택은 레드 + 흰 글자.
class SelectPill extends StatelessWidget {
  const SelectPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.sub,
    this.subBelow = false,
    this.demo = false,
    this.minHeight = 52,
  });

  final String label;
  final String? sub;
  final bool subBelow;
  final bool demo;
  final bool selected;
  final VoidCallback onTap;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bg = selected ? c.primary : c.raised;
    final fg = selected ? c.onPrimary : c.text;
    final subColor = selected ? c.onPrimary2 : c.text2;
    final labelStyle = AppType.input.copyWith(
      color: fg,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
    );
    final subStyle = AppType.sub.copyWith(color: subColor, fontWeight: FontWeight.w400);

    final Widget text = subBelow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: labelStyle),
              if (sub != null)
                Text.rich(
                  TextSpan(
                    text: sub,
                    children: [
                      if (demo) const TextSpan(text: ' '),
                      if (demo) demoSpan(onRed: selected),
                    ],
                  ),
                  style: subStyle,
                ),
            ],
          )
        : Text.rich(
            TextSpan(
              text: label,
              children: [if (sub != null) TextSpan(text: '  $sub', style: subStyle)],
            ),
            style: labelStyle,
          );

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.card)),
          child: Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 12),
              SizedBox.square(
                dimension: 20,
                child: selected
                    ? DecoratedBox(
                        decoration: BoxDecoration(color: c.onPrimary, shape: BoxShape.circle),
                        child: Center(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 고르는 칩. 기본은 44px, small은 보이는 높이 32px(누르는 범위는 44px 유지).
class ChipPill extends StatelessWidget {
  const ChipPill({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.toggleable = true,
    this.small = false,
  });

  final String label;
  final bool selected;
  final bool toggleable;
  final bool small;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final style = (small ? AppType.sub : AppType.text).copyWith(
      height: 1.3,
      color: selected ? c.onPrimary : c.text,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
    );
    final chip = Container(
      constraints: BoxConstraints(minHeight: small ? 32 : 44),
      padding: EdgeInsets.symmetric(horizontal: small ? 12 : 16, vertical: small ? 6 : 8),
      decoration: ShapeDecoration(color: selected ? c.primary : c.raised, shape: const StadiumBorder()),
      child: Text(label, style: style),
    );
    return Semantics(
      toggled: toggleable ? selected : null,
      button: true,
      child: Pressable(
        onTap: onTap,
        child: small
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(widthFactor: 1, heightFactor: 1, child: chip),
              )
            : chip,
      ),
    );
  }
}

class PillToggle extends StatelessWidget {
  const PillToggle({super.key, required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      toggled: value,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: SizedBox(
          width: 52,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 48,
              height: 30,
              padding: const EdgeInsets.all(3),
              decoration: ShapeDecoration(color: value ? c.inkBtn : c.muteLine, shape: const StadiumBorder()),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 150),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: value ? c.onInkBtn : c.onPrimary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 홈 위쪽 위치 알약. 누르면 위치 기준 시트가 열려요.
class WherePill extends StatelessWidget {
  const WherePill({super.key, required this.label, this.onTap, this.expanded = false, this.showArrow = true});

  final String label;
  final VoidCallback? onTap;
  final bool expanded;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: onTap != null,
      expanded: showArrow ? expanded : null,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
          decoration: ShapeDecoration(color: c.fill, shape: const StadiumBorder()),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(AppIconKind.pin, size: 16, color: c.text),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text, height: 1.3),
                ),
              ),
              if (showArrow) ...[
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: AppIcon(AppIconKind.down, size: 16, color: c.text2),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── 입력칸 ───────────────────────────

class FieldBlock extends StatelessWidget {
  const FieldBlock({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(label, style: AppType.label.copyWith(color: context.c.text2)),
          ),
          child,
        ],
      );
}

/// 여러 줄 입력칸은 카드와 같은 14px 모서리
InputDecoration areaDecoration(BuildContext context, {String? hint}) {
  final c = context.c;
  final r = BorderRadius.circular(AppRadius.card);
  return InputDecoration(
    hintText: hint,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    border: OutlineInputBorder(borderRadius: r, borderSide: BorderSide(color: c.muteLine)),
    enabledBorder: OutlineInputBorder(borderRadius: r, borderSide: BorderSide(color: c.muteLine)),
    focusedBorder: OutlineInputBorder(borderRadius: r, borderSide: BorderSide(color: c.text, width: 2)),
  );
}

// ─────────────────────────── 카드 ───────────────────────────

class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: ColoredBox(
        color: c.fill,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++)
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  border: i == 0 ? null : Border(top: BorderSide(color: c.rule)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 72,
                      child: Text(rows[i].$1, style: AppType.sub.copyWith(color: c.text2, height: 1.6)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        rows[i].$2,
                        textAlign: rows[i].$2.length > 24 ? TextAlign.left : TextAlign.right,
                        style: AppType.text.copyWith(color: c.text, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── SOS ───────────────────────────

class SosMark extends StatelessWidget {
  const SosMark({super.key, this.size = 44, this.inverted = false});

  final double size;

  /// SOS 막대 안에서는 색을 뒤집어요
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: inverted ? c.onSos : c.sos, shape: BoxShape.circle),
      child: Text(
        'SOS',
        style: AppType.tag.copyWith(color: inverted ? c.sos : c.onSos, fontWeight: FontWeight.w700, letterSpacing: 0.24),
      ),
    );
  }
}

/// 홈 아래 SOS 막대. 프라이머리 레드(#D0121C)로 꽉 채워요.
class SosBar extends StatelessWidget {
  const SosBar({super.key, required this.subtitle, required this.onTap});

  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final title = S.of(context).sosBarTitle;
    return Semantics(
      button: true,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.fromLTRB(7, 7, 18, 7),
          decoration: ShapeDecoration(color: c.sos, shape: const StadiumBorder()),
          child: Row(
            children: [
              const SosMark(inverted: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: AppType.button.copyWith(color: c.onSos, fontWeight: FontWeight.w700)),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.sub.copyWith(color: c.onSos),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 119는 전화 앱만 열고 자동으로 걸지 않아요 (PROJECT_PLAN §5-5).
Future<void> call119(BuildContext context) async {
  final failed = S.of(context).cannotOpenDialer;
  final ok = await launchUrl(Uri(scheme: 'tel', path: '119')).catchError((_) => false);
  if (!ok && context.mounted) showSnack(context, failed);
}

/// 경로·SOS 화면 아래: 119 전화와 SOS를 늘 누를 수 있게 둬요.
class EmergencyFoot extends StatelessWidget {
  const EmergencyFoot({super.key, required this.sosSubtitle, required this.onSos});

  final String sosSubtitle;
  final VoidCallback onSos;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Row(
      children: [
        SizedBox(
          width: 118,
          child: PillButton(label: s.call119, variant: PillVariant.soft, fontSize: 15, onPressed: () => call119(context)),
        ),
        const SizedBox(width: 8),
        Expanded(child: SosBar(subtitle: sosSubtitle, onTap: onSos)),
      ],
    );
  }
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
