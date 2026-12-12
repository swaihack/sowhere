import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../map/map_scene.dart';
import '../map/map_view.dart';
import '../state/app_store.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/sheets.dart';

/// A-3 알림 상세 · 지도를 위에 깔고 내용이 올라와요.
/// 문자 원문은 제목 옆 "원문" 칩으로 창을 열어 봐요.
class AlertDetailScreen extends StatelessWidget {
  const AlertDetailScreen({super.key, required this.alertId});

  final String alertId;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = S.of(context);
    final c = context.c;
    final a = store.alert(alertId);
    if (a == null) {
      return AppPage(
        nav: NavBar(leading: CircleIconButton(icon: AppIconKind.back, label: s.toHome, onTap: () => context.go('/home'))),
        body: Center(child: Text(s.alertGone, style: AppType.text.copyWith(color: c.text2))),
      );
    }
    final vm = store.cardVm(alertId);
    final instruction = vm?.instruction ?? a.instructions.firstOrNull;
    final badge = vm?.card.badge ?? (a.status == AlertStatus.past ? AlertBadge.past : AlertBadge.check);
    final isLift = instruction?.action == AlertAction.lift;
    final top = MediaQuery.paddingOf(context).top;
    final mapH = 250 + top;
    final routeLine = _routeLine(store, s, instruction);

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: mapH,
                  child: MapView(
                    scene: MapScene.forAlert(
                      alert: a,
                      instruction: instruction,
                      state: store.scenario,
                      me: store.myPoint,
                      s: s,
                    ),
                    padding: EdgeInsets.fromLTRB(36, top + 56, 36, 40),
                  ),
                ),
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
                                  child: Text(s.actionTitle(a, instruction), style: AppType.title.copyWith(color: c.text)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              ChipPill(
                                label: s.original,
                                small: true,
                                toggleable: false,
                                onTap: () => showOriginalText(context, a),
                              ),
                            ],
                          ),
                          if (routeLine != null) ...[
                            const SizedBox(height: 4),
                            Text(routeLine, style: AppType.sub.copyWith(color: c.text2)),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppBadge(badge),
                              if (vm != null) Text(s.risk(vm.card.riskLevel), style: AppType.label.copyWith(color: c.text)),
                              Text(
                                '${s.official(a.officialLevel)} · ${a.sender} · ${s.time(a.issuedAt)}',
                                style: AppType.sub.copyWith(color: c.text2),
                              ),
                              const DemoTag(),
                            ],
                          ),
                          if (isLift) _LiftedBox(),
                          _Summary(alert: a),
                          if (a.validation case final review? when review.needsReview)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(s.reviewTitle(review.status),
                                  style: AppType.text.copyWith(color: c.primaryText, fontWeight: FontWeight.w600)),
                            ),
                          if (a.validation == null && a.extraction != null)
                            _AiRead(alert: a, extraction: a.extraction!),
                          _Block(label: s.whyMe, child: InfoCard(rows: _whyRows(store, s, a, vm, instruction))),
                          if (_history(a, store.scenario?.alerts ?? const []) case final h when h.length > 1)
                            _Block(label: s.history, child: _Timeline(steps: h, current: a.id)),
                          if (a.validation case final review?) _AiReview(alert: a, review: review),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: top + 2,
                  left: 12,
                  child: CircleIconButton(icon: AppIconKind.back, label: s.back, onTap: () => context.pop()),
                ),
              ],
            ),
          ),
          Foot(child: _Actions(alertId: a.id, badge: badge, isLift: isLift)),
        ],
      ),
    );
  }

  /// 이 문자의 집결지로 이미 찾은 경로가 있으면 "차로 28.2km · 34분"
  static String? _routeLine(AppStore store, S s, InstructionView? i) {
    final r = store.lastRoute;
    final dest = i?.destination;
    if (r == null || r.route == null || dest == null || r.destination?.id != dest.id) return null;
    if (r.stateVersion != store.scenario?.version) return null;
    return '${s.byMode(r.mode)} ${s.distance(r.route!.distanceM)} · ${s.minutes(r.route!.durationMin)}';
  }

  static List<(String, String)> _whyRows(AppStore store, S s, AlertView a, AlertCardVm? vm, InstructionView? i) {
    final region = store.judge?.region;
    final here = [?region?.eupmyeon, ?region?.ri].join(' ');
    return [
      if (i != null) (s.whyTarget, i.targets.map((t) => t.label(s.lang)).join(', ')),
      if (i != null && i.targetGroups.isNotEmpty) (s.whyGroups, i.targetGroups.join(', ')),
      (s.whyMyPlace, here.isEmpty ? s.locationUnknown : here),
      (s.whyJudgement, vm?.card.reason.of(s.lang) ?? s.locationCheckNeeded),
    ];
  }

  /// supersedes 관계로 이어진 문자들(앞뒤로), 최신이 위
  static List<AlertView> _history(AlertView a, List<AlertView> all) {
    final byId = {for (final x in all) x.id: x};
    final out = <String>{a.id};
    void back(String id) {
      for (final x in all) {
        if (!out.contains(x.id) && x.instructions.any((i) => i.supersededByAlertId == id)) {
          out.add(x.id);
          back(x.id);
        }
      }
    }

    void forward(AlertView x) {
      for (final i in x.instructions) {
        final next = byId[i.supersededByAlertId];
        if (next != null && out.add(next.id)) forward(next);
      }
    }

    back(a.id);
    forward(a);
    return [for (final x in all) if (out.contains(x.id)) x]..sort((p, q) => q.issuedAt.compareTo(p.issuedAt));
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.alertId, required this.badge, required this.isLift});

  final String alertId;
  final AlertBadge badge;
  final bool isLift;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ask = PillButton(
      label: s.askAi,
      variant: PillVariant.soft,
      fontSize: 15,
      onPressed: () => context.push('/home/alert/$alertId/ask'),
    );
    if (isLift) return ask;
    final urgent = badge == AlertBadge.now || badge == AlertBadge.check;
    return Row(
      children: [
        Expanded(child: ask),
        const SizedBox(width: 8),
        Expanded(
          child: PillButton(
            label: urgent ? s.startRoute : s.findRouteAnyway,
            icon: urgent ? AppIconKind.go : null,
            variant: urgent ? PillVariant.red : PillVariant.soft,
            fontSize: 15,
            onPressed: () => startRouteFlow(context),
          ),
        ),
      ],
    );
  }
}

class _LiftedBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: c.infoBg, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.lifted, style: AppType.heading.copyWith(color: c.text)),
          const SizedBox(height: 2),
          Text(s.liftedSub, style: AppType.sub.copyWith(color: c.text2)),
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

/// 요약: 연한 레드 카드. AI가 만든 요약일 때만 "AI 요약"이라고 써요.
class _Summary extends StatelessWidget {
  const _Summary({required this.alert});

  final AlertView alert;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: c.primaryTint, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(alert.summarySource == TextSource.ai ? s.aiSummary : s.summary,
              style: AppType.label.copyWith(color: c.primaryText)),
          const SizedBox(height: 6),
          Text(alert.summary.of(s.lang), style: AppType.text.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _AiReview extends StatelessWidget {
  const _AiReview({required this.alert, required this.review});

  final AlertView alert;
  final ExtractionValidation review;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final extraction = alert.extraction;
    final original = alert.text.isEmpty ? review.originalText : alert.text;
    final evidence = extraction?.instructions.map((i) => i.evidence).toList() ?? <String>[];
    String flag(bool value) => value ? s.yes : s.reviewNo;
    final originalBox = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Text.rich(highlighted(original, evidence, c), style: AppType.text.copyWith(color: c.text, height: 1.6)),
    );
    return _Block(
      label: s.aiRead,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!review.needsReview)
          Text(s.reviewTitle(review.status), style: AppType.text.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        if (review.needsReview && review.correctionSignal)
          Text(s.reviewChange, style: AppType.text.copyWith(color: c.text)),
        const SizedBox(height: 6),
        Text(s.reviewBasis, style: AppType.sub.copyWith(color: c.text2)),
        if (review.needsReview) ...[const SizedBox(height: 12), originalBox],
        if (extraction != null && review.status != 'FAILED') ...[
          for (final row in review.instructions) ...[
            const SizedBox(height: 12),
            _instruction(s, row, extraction),
          ],
          const SizedBox(height: 12),
          InfoCard(rows: [(s.aiReadCorrection, _value(s, review.correction,
              flag(extraction.isCorrection), flag(alert.isCorrection)))]),
        ],
        if (!review.needsReview) ...[
          const SizedBox(height: 14),
          Text(s.aiEvidence, style: AppType.label.copyWith(color: c.text2)),
          const SizedBox(height: 6),
          originalBox,
        ],
      ]),
    );
  }

  String _value(S s, String? status, String? ai, String? checked) {
    if (ai == null) return checked == null ? s.reviewUnpaired : s.reviewedOnly(checked);
    if (checked == null) return 'AI: $ai';
    return switch (status) {
      'MATCH' => s.reviewMatch(checked),
      'MISMATCH' => s.reviewPair(checked, ai),
      _ => s.reviewUnpaired,
    };
  }

  Widget _instruction(S s, InstructionReview row, Extraction extraction) {
    final index = row.aiIndex;
    final ai = index == null || index < 0 ? null : extraction.instructions.elementAtOrNull(index);
    final gold = alert.instructions.where((i) => i.id == row.reviewedId).firstOrNull;
    String area(List<Target> targets) => targets.map((t) => t.label(s.lang)).join(', ');
    String flag(bool value) => value ? s.yes : s.reviewNo;
    (String, String) field(String key, String label, String? value, String? checked) => (
      label,
      _value(s, row.fields[key], ai == null ? null : _display(s, value), gold == null ? null : _display(s, checked)),
    );
    return InfoCard(rows: [
      field('targets', s.whyTarget, ai == null ? null : area(ai.targets), gold == null ? null : area(gold.targets)),
      field('targetGroups', s.whyGroups, ai?.targetGroups.join(', '), gold?.targetGroups.join(', ')),
      field('action', s.aiReadAction, ai == null ? null : s.actionName(ai.action), gold == null ? null : s.actionName(gold.action)),
      field('mode', s.reviewMode, ai == null ? null : s.modeName(ai.mode), gold == null ? null : s.modeName(gold.mode)),
      field('destinationName', s.aiReadDestination, ai?.destinationName, gold?.destination?.name),
      field('destinationVague', s.reviewVague, ai == null ? null : flag(ai.destinationVague), gold == null ? null : flag(gold.destinationVague)),
    ]);
  }

  String _display(S s, String? value) => value == null || value.isEmpty ? s.reviewMissing : value;
}

/// AI가 원문에서 읽은 대상·행동·집결지·정정 여부와 근거 문장
class _AiRead extends StatelessWidget {
  const _AiRead({required this.alert, required this.extraction});

  final AlertView alert;
  final Extraction extraction;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final rows = <(String, String)>[
      for (final i in extraction.instructions) ...[
        (s.aiReadTargets, [...i.targets.map((t) => t.label(s.lang)), ...i.targetGroups].join(', ')),
        (s.aiReadAction, '${s.actionName(i.action)} · ${s.modeName(i.mode)}'),
        if (i.destinationName != null) (s.aiReadDestination, i.destinationName!),
      ],
      if (extraction.isCorrection) (s.aiReadCorrection, s.yes),
    ];
    return _Block(
      label: s.aiRead,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InfoCard(rows: rows),
          if (extraction.matchesReviewed case final m?)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
              child: Text(m ? s.aiMatches : s.aiDiffers,
                  style: AppType.sub.copyWith(color: m ? c.text2 : c.primaryText, fontWeight: m ? null : FontWeight.w600)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
            child: Text(s.aiEvidence, style: AppType.label.copyWith(color: c.text2)),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(AppRadius.card)),
            child: Text.rich(
              highlighted(alert.text, [for (final i in extraction.instructions) i.evidence], c),
              style: AppType.text.copyWith(color: c.text2, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }
}

/// 원문에서 근거 문장을 굵게, 연한 빨강 바탕으로 표시해요.
TextSpan highlighted(String text, List<String> needles, AppColors c) {
  final marks = <(int, int)>[];
  for (final n in needles) {
    final i = n.isEmpty ? -1 : text.indexOf(n);
    if (i >= 0) marks.add((i, i + n.length));
  }
  marks.sort((a, b) => a.$1.compareTo(b.$1));
  final spans = <TextSpan>[];
  var at = 0;
  for (final (start, end) in marks) {
    if (start < at) continue;
    spans
      ..add(TextSpan(text: text.substring(at, start)))
      ..add(TextSpan(
        text: text.substring(start, end),
        style: TextStyle(color: c.text, fontWeight: FontWeight.w600, backgroundColor: c.primaryTint),
      ));
    at = end;
  }
  spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(children: spans);
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps, required this.current});

  final List<AlertView> steps;
  final String current;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Column(
      children: [
        for (final a in steps)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: a.status == AlertStatus.past ? c.muteLine : c.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    s.actionPhrase(a, a.instructions.firstOrNull),
                    style: a.status == AlertStatus.past
                        ? AppType.text.copyWith(
                            color: c.text2,
                            decoration: TextDecoration.lineThrough,
                            decorationColor: c.text2,
                          )
                        : AppType.text.copyWith(fontWeight: a.id == current ? FontWeight.w600 : null, color: c.text),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${s.time(a.issuedAt)} · ${a.status == AlertStatus.past ? s.historyVoid : s.historyNow}',
                  style: AppType.sub.copyWith(color: c.text2),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 문자 원문 창. 화면 가운데에 뜨고, 닫기·바깥 누르기·뒤로 가기로 닫혀요.
Future<void> showOriginalText(BuildContext context, AlertView a) {
  final c = context.c;
  final s = S.of(context);
  final evidence = [for (final i in a.instructions) i.evidence];
  return showDialog<void>(
    context: context,
    barrierColor: c.scrimModal,
    barrierLabel: s.close,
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
            Semantics(header: true, child: Text(s.originalTitle, style: AppType.heading.copyWith(color: c.text))),
            const SizedBox(height: 6),
            Text('${s.official(a.officialLevel)} · ${a.sender} · ${s.time(a.issuedAt)}',
                style: AppType.sub.copyWith(color: c.text2)),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Text.rich(highlighted(a.text, evidence, c), style: AppType.text.copyWith(color: c.text, height: 1.6)),
              ),
            ),
            if (!s.ko) ...[
              const SizedBox(height: 8),
              Text(s.originalKoNote, style: AppType.sub.copyWith(color: c.text2)),
            ],
            const SizedBox(height: 20),
            PillButton(label: s.close, onPressed: () => Navigator.of(ctx).pop()),
          ],
        ),
      ),
    ),
  );
}
