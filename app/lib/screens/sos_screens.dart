import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../state/app_store.dart';
import '../state/profile.dart';
import '../state/sos_session.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/hold_to_send.dart';
import '../widgets/sheets.dart';

/// 실제 119가 아니라는 안내. SOS 화면마다 늘 보여 줘요 (PROJECT_PLAN §5-5 안전 규칙).
class _VirtualNotice extends StatelessWidget {
  const _VirtualNotice();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: c.infoBg, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Text.rich(
        TextSpan(text: '${S.of(context).sosVirtual} ', children: [demoSpan()]),
        style: AppType.sub.copyWith(color: c.text, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A-6 SOS 구조 요청 · 3초 길게 누르면 위치와 정보를 바로 보내요.
/// 적은 설명과 고른 항목은 만든 직후 MESSAGE로 이어 보내요.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  final _text = TextEditingController();
  final Set<QuickNeed> _needs = {};

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _onSent() {
    final store = AppScope.read(context);
    final s = S.of(context);
    final first = [
      for (final q in QuickNeed.values)
        if (_needs.contains(q)) s.quickNeed(q),
      if (_text.text.trim().isNotEmpty) _text.text.trim(),
    ].join(' / ');
    store.sos.send(store.sosRequest(_needs), firstMessage: first.length > 500 ? first.substring(0, 500) : first);
    context.pushReplacement('/home/sos/status');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final store = AppScope.of(context);
    return AppPage(
      nav: NavBar(
        leading: CircleIconButton(icon: AppIconKind.close, label: s.close, onTap: () => context.pop()),
        title: s.sosTitle,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          const _VirtualNotice(),
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerLeft, child: WherePill(label: locationLabel(store, s), showArrow: false)),
          const SizedBox(height: 6),
          Text(
            store.location.input == null ? s.sosNoLocation : s.sosLocationGoes,
            style: AppType.sub.copyWith(color: c.text2),
          ),
          Text(
            store.sosConsent ? s.sosProfileGoes : s.sosProfileNotSent,
            style: AppType.sub.copyWith(color: c.text2),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(s.situation, style: AppType.label.copyWith(color: c.text2)),
          ),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            maxLength: 400,
            decoration: areaDecoration(context, hint: s.situationHint),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final q in QuickNeed.values)
                ChipPill(
                  label: s.quickNeed(q),
                  small: true,
                  selected: _needs.contains(q),
                  onTap: () => setState(() => _needs.contains(q) ? _needs.remove(q) : _needs.add(q)),
                ),
            ],
          ),
        ],
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HoldToSendButton(onSent: _onSent),
          const SizedBox(height: 6),
          Text(s.holdNote, textAlign: TextAlign.center, style: AppType.sub.copyWith(color: c.text2)),
          const SizedBox(height: 6),
          PillButton(label: s.call119, variant: PillVariant.soft, onPressed: () => call119(context)),
        ],
      ),
    );
  }
}

/// A-7 보낸 뒤 · 전송됨 → 관제 확인 → 출동 중 → 종료
class SosStatusScreen extends StatelessWidget {
  const SosStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final sos = AppScope.of(context).sos;
    final state = sos.state;
    void home() => context.go('/home');
    return AppPage(
      nav: NavBar(
        leading: CircleIconButton(icon: AppIconKind.close, label: s.toHome, onTap: home),
        title: s.sosTitle,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        children: [
          const _VirtualNotice(),
          const SizedBox(height: 16),
          ...switch (state) {
            SosIdle() => [Text(s.notStarted, style: AppType.text.copyWith(color: c.text2))],
            SosSending() || SosRestoring() => [
                Row(
                  children: [
                    SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.primary)),
                    const SizedBox(width: 12),
                    Text(s.sending, style: AppType.heading.copyWith(color: c.text)),
                  ],
                ),
              ],
            SosUnsent() => [
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(s.unsentTitle, style: AppType.title.copyWith(color: c.primaryText)),
                ),
                const SizedBox(height: 4),
                Text(s.unsentSub, style: AppType.text.copyWith(color: c.text2)),
                const SizedBox(height: 16),
                PillButton(label: s.call119, variant: PillVariant.red, onPressed: () => call119(context)),
                const SizedBox(height: 8),
                PillButton(label: s.resend, variant: PillVariant.ink, onPressed: sos.retry),
                PillButton(
                  label: s.giveUp,
                  variant: PillVariant.ghost,
                  onPressed: () {
                    sos.dismiss();
                    home();
                  },
                ),
              ],
            SosLive(:final view) => [
                const Center(child: Icon3d(Icons3d.firetruck, size: 120)),
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(s.sosLiveTitle, style: AppType.title.copyWith(color: c.text)),
                ),
                Text(s.sentAt(s.time(view.createdAt)), style: AppType.sub.copyWith(color: c.text2)),
                const SizedBox(height: 16),
                _Steps(status: view.status),
                const SizedBox(height: 12),
                Text(
                  view.agency == null ? s.noAgencyYet : s.agency(view.agency!.name),
                  style: AppType.text.copyWith(color: c.text, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(AppRadius.card)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.sosWait, style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text)),
                      const SizedBox(height: 2),
                      Text(s.sosWaitSub, style: AppType.sub.copyWith(color: c.text2)),
                    ],
                  ),
                ),
                if (sos.unsentMessage case final m?) ...[
                  const SizedBox(height: 12),
                  Text(s.unsentMessage(m), style: AppType.sub.copyWith(color: c.primaryText)),
                  PillButton(label: s.resend, variant: PillVariant.soft, onPressed: () => sos.addMessage(m)),
                ],
                if (view.messages.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  SectionLabel(s.sentMessages),
                  InfoCard(rows: [for (final m in view.messages) (s.time(m.at), m.text)]),
                ],
                const SizedBox(height: 22),
                const _AddMore(),
                const SizedBox(height: 16),
                PillButton(label: s.cancelSos, variant: PillVariant.ghost, onPressed: () => _cancel(context)),
              ],
            SosEnded(:final view) => [
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    view.status == SosStatus.cancelled ? s.cancelledTitle : s.closedTitle,
                    style: AppType.title.copyWith(color: c.text),
                  ),
                ),
                if (view.cancelReason case final r?) Text(r, style: AppType.sub.copyWith(color: c.text2)),
                if (view.status == SosStatus.closed) ...[const SizedBox(height: 16), _Steps(status: view.status)],
                if (view.agency case final a?) ...[
                  const SizedBox(height: 8),
                  Text(s.agency(a.name), style: AppType.text.copyWith(color: c.text)),
                ],
                const SizedBox(height: 20),
                PillButton(
                  label: s.newRequest,
                  variant: PillVariant.soft,
                  onPressed: () {
                    sos.dismiss();
                    context.go('/home/sos');
                  },
                ),
              ],
            SosReset() => [
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(s.resetTitle, style: AppType.title.copyWith(color: c.text)),
                ),
                const SizedBox(height: 4),
                Text(s.resetSub, style: AppType.text.copyWith(color: c.text2)),
                const SizedBox(height: 20),
                PillButton(
                  label: s.newRequest,
                  variant: PillVariant.soft,
                  onPressed: () {
                    sos.dismiss();
                    context.go('/home/sos');
                  },
                ),
              ],
          },
        ],
      ),
      foot: state is SosUnsent
          ? null
          : PillButton(label: s.call119, variant: PillVariant.red, onPressed: () => call119(context)),
    );
  }

  Future<void> _cancel(BuildContext context) async {
    final sos = AppScope.read(context).sos;
    final s = S.of(context);
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CancelSheet(),
    );
    if (reason == null || !context.mounted) return;
    if (!await sos.cancel(reason) && context.mounted) showSnack(context, s.sendFailed);
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.status});

  final SosStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final labels = [s.stepSent, s.stepAck, s.stepDispatched, s.stepClosed];
    final at = switch (status) {
      SosStatus.sent => 0,
      SosStatus.acknowledged => 1,
      SosStatus.dispatched => 2,
      SosStatus.closed || SosStatus.cancelled => 3,
    };
    return Semantics(
      label: labels.take(at + 1).join(' → '),
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0)
              Expanded(child: Container(height: 2, margin: const EdgeInsets.only(bottom: 22), color: i <= at ? c.primary : c.rule)),
            Column(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: i <= at ? c.primary : c.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: i <= at ? c.primary : c.muteLine, width: 2),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  labels[i],
                  style: AppType.tag.copyWith(
                    color: i == at ? c.text : c.text2,
                    fontWeight: i == at ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AddMore extends StatefulWidget {
  const _AddMore();

  @override
  State<_AddMore> createState() => _AddMoreState();
}

class _AddMoreState extends State<_AddMore> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    final s = S.of(context);
    setState(() => _sending = true);
    final ok = await AppScope.read(context).sos.addMessage(t);
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _text.clear();
    } else {
      showSnack(context, s.sendFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(s.addMore),
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: areaDecoration(context, hint: s.addMoreHint),
        ),
        PillButton(label: s.send, variant: PillVariant.ink, onPressed: _sending ? null : _send),
      ],
    );
  }
}

class _CancelSheet extends StatefulWidget {
  const _CancelSheet();

  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> {
  final _text = TextEditingController();
  String? _picked;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _reason => (_picked ?? _text.text).trim();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetBody(
        children: [
          Text(s.cancelWhy, style: AppType.heading.copyWith(color: c.text)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            children: [
              for (final r in s.cancelReasons)
                ChipPill(
                  label: r,
                  small: true,
                  selected: _picked == r,
                  onTap: () => setState(() => _picked = _picked == r ? null : r),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            maxLength: 200,
            onChanged: (_) => setState(() => _picked = null),
            decoration: areaDecoration(context, hint: s.cancelOther),
          ),
          const SizedBox(height: 4),
          PillButton(
            label: s.cancelConfirm,
            variant: PillVariant.ink,
            onPressed: _reason.isEmpty ? null : () => Navigator.of(context).pop(_reason),
          ),
        ],
      ),
    );
  }
}
