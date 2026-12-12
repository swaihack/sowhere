import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/contracts.dart';
import '../config.dart';
import '../i18n/strings.dart';
import '../state/app_store.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/sheets.dart';

/// A-2 홈. 평상시, 판정 결과(배지순 카드), 위치 확인 불가, 연결 실패를 한 화면에서 그려요.
/// 위치 알약을 누르면 위치 기준 목록이 알약 바로 아래로 펼쳐지고, 설정 버튼은 설정 시트를 열어요.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _ddOpen = false;

  /// 홈 위쪽 줄(위치 알약 + 설정) 높이: 위 4 + 44 + 아래 12
  static const _barHeight = 60.0;

  void _toggleBasis() => setState(() => _ddOpen = !_ddOpen);
  void _closeBasis() => setState(() => _ddOpen = false);

  Future<void> _openSettings() {
    _closeBasis();
    return showBlurredSheet<void>(context, (_) => const SettingsSheet());
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = S.of(context);
    final c = context.c;
    final home = store.home;
    final top = MediaQuery.paddingOf(context).top;
    return PopScope(
      canPop: !_ddOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeBasis();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Column(
              children: [
                SizedBox(height: top + _barHeight),
                if (!store.connected && store.scenario != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(s.disconnected, style: AppType.sub.copyWith(color: c.text2)),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    children: switch (home) {
                      HomeLoading() => [_Centered(child: Text(s.loading, style: AppType.sub.copyWith(color: c.text2)))],
                      HomeOffline() => [_Offline(onRetry: store.refresh)],
                      HomeCalm() => const [_Calm()],
                      HomeNoLocation(:final alerts) => [
                          _UnknownCard(onChange: () => setState(() => _ddOpen = true)),
                          _ListHeader(text: s.receivedCount(alerts.length)),
                          for (final (i, a) in alerts.indexed)
                            _AlertRow(
                              alertId: a.id,
                              badge: a.status == AlertStatus.past ? AlertBadge.past : AlertBadge.check,
                              time: s.time(a.issuedAt),
                              title: s.actionPhrase(a, a.instructions.firstOrNull),
                              reason: s.locationCheckNeeded,
                              first: i == 0,
                            ),
                        ],
                      HomeReady(:final primary, :final others) => [
                          if (primary != null) _NowCard(vm: primary),
                          if (others.isNotEmpty) ...[
                            _ListHeader(text: primary == null ? s.receivedCount(others.length) : s.othersCount(others.length)),
                            for (final (i, vm) in others.indexed)
                              _AlertRow(
                                alertId: vm.alert.id,
                                badge: vm.card.badge,
                                time: s.time(vm.alert.issuedAt),
                                title: s.actionPhrase(vm.alert, vm.instruction),
                                reason: vm.card.reason.of(s.lang),
                                first: i == 0,
                              ),
                          ],
                        ],
                    },
                  ),
                ),
                Foot(
                  child: SosBar(
                    subtitle: store.sos.isOpen
                        ? s.sosBarOpen
                        : home is HomeCalm
                            ? s.sosBarCalm
                            : s.sosBarActive,
                    onTap: () => context.push('/home/sos'),
                  ),
                ),
              ],
            ),
            if (_ddOpen) ...[
              Positioned.fill(
                child: Semantics(
                  label: s.close,
                  button: true,
                  child: GestureDetector(onTap: _closeBasis, child: ColoredBox(color: c.scrimLight)),
                ),
              ),
              Positioned(left: 12, right: 12, top: top + 56, child: _BasisDropdown(onPicked: _closeBasis)),
            ],
            // 위치 알약 줄은 흐린 막 위에 그대로 남아요.
            Positioned(
              left: 16,
              right: 16,
              top: top + 4,
              child: Row(
                children: [
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: WherePill(label: locationLabel(store, s), expanded: _ddOpen, onTap: _toggleBasis),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CircleIconButton(icon: AppIconKind.settings, label: s.settings, onTap: _openSettings),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 80), child: Center(child: child));
}

class _Offline extends StatelessWidget {
  const _Offline({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 56, 4, 0),
      child: Column(
        children: [
          Text(s.serverUnreachable, textAlign: TextAlign.center, style: AppType.heading.copyWith(color: c.text)),
          const SizedBox(height: 6),
          Text(s.serverUnreachableSub, textAlign: TextAlign.center, style: AppType.text.copyWith(color: c.text2)),
          const SizedBox(height: 16),
          PillButton(label: s.retry, variant: PillVariant.soft, onPressed: onRetry),
        ],
      ),
    );
  }
}

class _Calm extends StatelessWidget {
  const _Calm();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 56, 4, 0),
      child: Column(
        children: [
          const Icon3d(Icons3d.houseShield, size: 120),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(s.calmTitle, textAlign: TextAlign.center, style: AppType.heading.copyWith(color: c.text)),
          ),
          const SizedBox(height: 6),
          Text(s.calmSub, textAlign: TextAlign.center, style: AppType.text.copyWith(color: c.text2)),
        ],
      ),
    );
  }
}

/// 지금 할 일 / 확인 필요: 프라이머리 레드의 14px 카드. 아래쪽 SOS 알약과 모양·위치로 갈려요.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.vm});

  final AlertCardVm vm;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final a = vm.alert;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(AppRadius.card)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Pressable(
              onTap: () => context.push('/home/alert/${a.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon3d(Icons3d.fireSignpost, size: 48),
                      const Spacer(),
                      AppBadge(vm.card.badge, onRed: true),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Semantics(
                    header: true,
                    child: Text(s.actionTitle(a, vm.instruction), style: AppType.nowTitle.copyWith(color: c.onPrimary)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${s.risk(vm.card.riskLevel)} · ${s.official(a.officialLevel)} · ${a.sender} ${s.time(a.issuedAt)}',
                    style: AppType.sub.copyWith(color: c.onPrimary2),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(text: '${vm.card.reason.of(s.lang)} ', children: [demoSpan(onRed: true)]),
                    style: AppType.sub.copyWith(color: c.onPrimary2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PillButton(
              label: s.seeRoute,
              icon: AppIconKind.go,
              variant: PillVariant.onRed,
              onPressed: () => startRouteFlow(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnknownCard extends StatelessWidget {
  const _UnknownCard({required this.onChange});

  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppBadge(AlertBadge.check),
          const SizedBox(height: 8),
          Text(s.noLocationTitle, style: AppType.heading.copyWith(color: c.text)),
          const SizedBox(height: 4),
          Text(s.noLocationSub, style: AppType.sub.copyWith(color: c.text2)),
          const SizedBox(height: 14),
          PillButton(label: s.changeLocation, variant: PillVariant.soft, onPressed: onChange),
        ],
      ),
    );
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 24, 2, 4),
        child: Row(
          children: [
            Expanded(child: Text(text, style: AppType.label.copyWith(color: context.c.text2))),
            const DemoTag(),
          ],
        ),
      );
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({
    required this.alertId,
    required this.badge,
    required this.time,
    required this.title,
    required this.reason,
    required this.first,
  });

  final String alertId;
  final AlertBadge badge;
  final String time;
  final String title;
  final String reason;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final muted = badge == AlertBadge.past;
    return Semantics(
      button: true,
      child: Pressable(
        onTap: () => context.push('/home/alert/$alertId'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.rule))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppBadge(badge),
                  const Spacer(),
                  Text(time, style: AppType.sub.copyWith(color: c.text2)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: muted ? AppType.sub.copyWith(color: c.text2) : AppType.text.copyWith(color: c.text),
              ),
              Text(reason, style: AppType.sub.copyWith(color: c.text2)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 위치 기준 고르기. 위치 알약 바로 아래로 펼쳐지고, 고르면 바로 바뀌어요.
class _BasisDropdown extends StatelessWidget {
  const _BasisDropdown({required this.onPicked});

  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: s.settingsLocation,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: [BoxShadow(color: c.dropShadow, blurRadius: 28, offset: const Offset(0, 10))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon3d(Icons3d.mapPin, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(s.whichLocation, style: AppType.heading.copyWith(fontSize: 15, color: c.text)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LocationOptions(onPicked: onPicked),
          ],
        ),
      ),
    );
  }
}

/// 설정: 위치 기준, 알림 위험도, 내 정보, 언어, 연결 상태
class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = S.of(context);
    final c = context.c;
    return SheetBody(
      children: [
        Text.rich(TextSpan(text: '${s.settings} ', children: [demoSpan()]), style: AppType.heading.copyWith(color: c.text)),
        const SizedBox(height: 16),
        SectionLabel(s.settingsLocation),
        LocationOptions(onPicked: () {}),
        const SizedBox(height: 20),
        SectionLabel(s.alertRisk),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final r in RiskLevel.values)
              ChipPill(
                label: s.riskChoice(r),
                small: true,
                selected: store.riskThreshold == r,
                onTap: () => store.setRiskThreshold(r),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(s.alertRiskSub, style: AppType.sub.copyWith(color: c.text2)),
        const SizedBox(height: 20),
        PillButton(
          label: s.editProfile,
          variant: PillVariant.soft,
          onPressed: () {
            Navigator.of(context).pop();
            context.push('/profile?edit=1');
          },
        ),
        const SizedBox(height: 8),
        PillButton(
          label: s.chooseLanguageAgain,
          variant: PillVariant.soft,
          onPressed: () {
            Navigator.of(context).pop();
            context.go('/');
          },
        ),
        const SizedBox(height: 8),
        PillButton(
          label: s.clearProfile,
          variant: PillVariant.ghost,
          onPressed: () {
            store.clearProfile();
            showSnack(context, s.profileCleared);
            Navigator.of(context).pop();
          },
        ),
        PillButton(label: s.resetAll, variant: PillVariant.ghost, onPressed: () => _confirmReset(context)),
        const SizedBox(height: 12),
        Center(
          child: Text(
            s.connection(store.connected, Uri.parse(Config.baseUrl).host),
            textAlign: TextAlign.center,
            style: AppType.sub.copyWith(color: c.text2),
          ),
        ),
      ],
    );
  }
}

/// 되돌릴 수 없어서 한 번 더 물어요. 지우고 나면 언어 선택부터 다시 시작해요.
Future<void> _confirmReset(BuildContext context) async {
  final store = AppScope.read(context);
  final s = S.of(context);
  final c = context.c;
  final navigator = Navigator.of(context);
  final router = GoRouter.of(context);
  final yes = await showDialog<bool>(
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
            Semantics(header: true, child: Text(s.resetAllTitle, style: AppType.heading.copyWith(color: c.text))),
            const SizedBox(height: 8),
            Text(s.resetAllBody, style: AppType.text.copyWith(color: c.text2)),
            const SizedBox(height: 20),
            PillButton(label: s.resetAllConfirm, variant: PillVariant.red, onPressed: () => Navigator.of(ctx).pop(true)),
            const SizedBox(height: 8),
            PillButton(label: s.close, variant: PillVariant.soft, onPressed: () => Navigator.of(ctx).pop(false)),
          ],
        ),
      ),
    ),
  );
  if (yes != true) return;
  final done = await store.resetAll(cancelReason: s.resetAllCancelReason);
  if (!context.mounted) return;
  if (!done) {
    showSnack(context, s.resetAllFailed);
    return;
  }
  navigator.pop();
  router.go('/');
}
