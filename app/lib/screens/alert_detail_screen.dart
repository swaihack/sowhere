import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/dummy_data.dart';
import '../data/models.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/map_placeholder.dart';

/// A-3 알림 상세 · 지도를 위에 깔고 내용이 올라옴.
/// 지도 위에는 SOS를 두지 않고, 문자 원문은 제목 옆 "원문" 칩으로 창을 열어 봐요.
class AlertDetailScreen extends StatelessWidget {
  const AlertDetailScreen({super.key, required this.alertId});

  final String alertId;

  @override
  Widget build(BuildContext context) {
    final a = Dummy.alerts[alertId] ?? Dummy.alerts.values.first;
    final c = context.c;
    final top = MediaQuery.paddingOf(context).top;
    final mapH = 250 + top;

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned(top: 0, left: 0, right: 0, height: mapH, child: MapPlaceholder(destination: a.destination)),
                Positioned.fill(
                  top: mapH - 18,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                    child: ColoredBox(
                      color: c.canvas,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
                        children: [
                          Row(
                            children: [
                              const Icon3d(Icons3d.shelter, size: 44),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(a.title, style: AppType.title.copyWith(color: c.text)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              ChipPill(
                                label: '원문',
                                small: true,
                                toggleable: false,
                                onTap: () => showOriginalText(context, a),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              text: a.routeInfo,
                              children: [if (a.routeIsExample) ...[const TextSpan(text: ' '), demoSpan(text: '예시')]],
                            ),
                            style: AppType.sub.copyWith(color: c.text2),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const AppBadge('지금 할 일', kind: BadgeKind.now),
                              Text('${a.level} · ${a.region} · ${a.time}', style: AppType.sub.copyWith(color: c.text2)),
                              const DemoTag(),
                            ],
                          ),
                          _AiSummary(text: a.summary),
                          _Block(label: '왜 나에게 해당하나요', child: InfoCard(rows: a.why)),
                          _Block(label: '안내가 바뀐 순서', child: _Timeline(steps: a.timeline)),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: top + 2,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      CircleIconButton(icon: AppIconKind.back, label: '홈으로', onTap: () => context.pop()),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Foot(
            child: Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: 'AI에게 묻기',
                    variant: PillVariant.soft,
                    fontSize: 15,
                    onPressed: () => context.push('/home/alert/${a.id}/ask'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PillButton(
                    label: '길 안내 시작',
                    icon: AppIconKind.go,
                    variant: PillVariant.red,
                    fontSize: 15,
                    onPressed: () => showDemoSnack(context, '카카오맵 길 안내를 붙일 자리예요.'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SectionLabel(label), child]),
      );
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps});

  final List<TimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      children: [
        for (final s in steps)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: s.current ? c.primary : c.muteLine, shape: BoxShape.circle),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    s.place,
                    style: s.current
                        ? AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text)
                        : AppType.text.copyWith(
                            color: c.text2,
                            decoration: TextDecoration.lineThrough,
                            decorationColor: c.text2,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(s.time, style: AppType.sub.copyWith(color: c.text2)),
              ],
            ),
          ),
      ],
    );
  }
}

/// AI 요약: 연한 레드 카드
class _AiSummary extends StatelessWidget {
  const _AiSummary({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: c.primaryTint, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AI 요약', style: AppType.label.copyWith(color: c.primaryText)),
          const SizedBox(height: 6),
          Text(text, style: AppType.text.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// 문자 원문 창. 화면 가운데에 뜨고, 닫기·바깥 누르기·뒤로 가기로 닫혀요.
Future<void> showOriginalText(BuildContext context, AlertDetail a) {
  final c = context.c;
  return showDialog<void>(
    context: context,
    barrierColor: c.scrimModal,
    barrierLabel: '닫기',
    builder: (ctx) => Dialog(
      backgroundColor: c.surface,
      elevation: 0,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('문자 원문', style: AppType.heading.copyWith(color: c.text))),
            const SizedBox(height: 6),
            Text('${a.level} · ${a.region} · ${a.time}', style: AppType.sub.copyWith(color: c.text2)),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Text(a.original, style: AppType.text.copyWith(color: c.text, height: 1.6)),
              ),
            ),
            const SizedBox(height: 20),
            PillButton(label: '닫기', onPressed: () => Navigator.of(ctx).pop()),
          ],
        ),
      ),
    ),
  );
}
