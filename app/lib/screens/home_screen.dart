import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/dummy_data.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';

/// A-2 홈. 평상시와 산불 진행 중 두 상태를 한 화면에서 그려요.
/// 위치 알약을 누르면 A-2a 위치 기준 목록이 알약 바로 아래로 펼쳐지고,
/// 설정 버튼은 시연 설정 시트를 열어요.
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
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const DemoSettingsSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    final scenario = s.scenario;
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
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    children: [if (scenario == null) const _Calm() else ..._active(context, scenario)],
                  ),
                ),
                Foot(
                  child: SosBar(
                    subtitle: scenario == null ? '내 위치와 함께 소방서로' : '혼자 대피가 어려울 때',
                    onTap: () => context.push('/home/sos'),
                  ),
                ),
              ],
            ),
            if (_ddOpen) ...[
              Positioned.fill(
                child: Semantics(
                  label: '위치 기준 닫기',
                  button: true,
                  child: GestureDetector(onTap: _closeBasis, child: ColoredBox(color: c.scrimLight)),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                top: top + 56,
                child: _BasisDropdown(onPicked: _closeBasis),
              ),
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
                      child: WherePill(label: s.basisOption.pillLabel, expanded: _ddOpen, onTap: _toggleBasis),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CircleIconButton(icon: AppIconKind.settings, label: '설정', onTap: _openSettings),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _active(BuildContext context, HomeScenario sc) {
    final c = context.c;
    return [
      if (sc.now != null) _NowCard(action: sc.now!),
      if (sc.unknownLocation)
        _UnknownCard(onChangeBasis: () => setState(() => _ddOpen = true)),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 24, 2, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                sc.unknownLocation ? '받은 문자 ${sc.others.length}' : '다른 문자 ${sc.others.length}',
                style: AppType.label.copyWith(color: c.text2),
              ),
            ),
            const DemoTag(),
          ],
        ),
      ),
      for (var i = 0; i < sc.others.length; i++) _AlertRow(item: sc.others[i], first: i == 0),
    ];
  }
}

class _Calm extends StatelessWidget {
  const _Calm();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 56, 4, 0),
      child: Column(
        children: [
          const Icon3d(Icons3d.houseShield, size: 120),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text('평상시입니다', textAlign: TextAlign.center, style: AppType.heading.copyWith(color: c.text)),
          ),
          const SizedBox(height: 6),
          Text('받은 재난문자가 없어요.', textAlign: TextAlign.center, style: AppType.text.copyWith(color: c.text2)),
        ],
      ),
    );
  }
}

/// 지금 할 일: 프라이머리 레드의 14px 카드. 아래쪽 SOS 알약과 모양·위치로 갈려요.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.action});

  final NowAction action;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon3d(Icons3d.fireSignpost, size: 48),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(action.title, style: AppType.nowTitle.copyWith(color: c.onPrimary)),
          ),
          const SizedBox(height: 4),
          Text(action.meta, style: AppType.sub.copyWith(color: c.onPrimary2)),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(text: '${action.note} ', children: [demoSpan(onRed: true)]),
            style: AppType.sub.copyWith(color: c.onPrimary2),
          ),
          const SizedBox(height: 14),
          PillButton(
            label: '대피 경로 보기',
            icon: AppIconKind.go,
            variant: PillVariant.onRed,
            onPressed: () => context.push('/home/alert/${action.alertId}'),
          ),
        ],
      ),
    );
  }
}

/// 실제 GPS 기준일 때: 위치 연동 전이라 내 대상인지 판정할 수 없어요.
class _UnknownCard extends StatelessWidget {
  const _UnknownCard({required this.onChangeBasis});

  final VoidCallback onChangeBasis;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppBadge('확인 필요', kind: BadgeKind.check),
          const SizedBox(height: 8),
          Text('내 위치로 판정할 수 없어요', style: AppType.heading.copyWith(color: c.text)),
          const SizedBox(height: 4),
          Text(
            '실제 GPS는 아직 연결 전이에요. 위치 기준을 행사장이나 도산서원으로 바꿔 보세요.',
            style: AppType.sub.copyWith(color: c.text2),
          ),
          const SizedBox(height: 14),
          PillButton(label: '위치 기준 바꾸기', variant: PillVariant.soft, onPressed: onChangeBasis),
        ],
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.item, required this.first});

  final AlertListItem item;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.rule))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(item.badgeText, kind: item.badge),
              const Spacer(),
              Text(item.time, style: AppType.sub.copyWith(color: c.text2)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            item.text,
            style: item.muted ? AppType.sub.copyWith(color: c.text2) : AppType.text.copyWith(color: c.text),
          ),
        ],
      ),
    );
  }
}

/// A-2a 위치 기준 고르기. 위치 알약 바로 아래로 펼쳐지고, 고르면 바로 바뀌어요.
class _BasisDropdown extends StatelessWidget {
  const _BasisDropdown({required this.onPicked});

  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: '위치 기준',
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
                    child: Text(
                      '어느 위치를 기준으로 볼까요?',
                      style: AppType.heading.copyWith(fontSize: 15, color: c.text),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final (i, o) in Dummy.basisOptions.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              SelectPill(
                label: o.name,
                sub: o.desc,
                subBelow: true,
                demo: o.demo,
                minHeight: 60,
                selected: s.basis == o.basis,
                onTap: () {
                  s.setBasis(o.basis);
                  onPicked();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 설정 버튼: 시연을 위한 상태 바꾸기(산불 시나리오)와 정보 고치기
class DemoSettingsSheet extends StatelessWidget {
  const DemoSettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return _SheetBody(
      children: [
        Text.rich(
          TextSpan(text: '설정 ', children: [demoSpan()]),
          style: AppType.heading.copyWith(color: c.text),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('산불 시나리오', style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text)),
                  Text('켜면 W4 산불 문자를 받은 상태가 돼요', style: AppType.sub.copyWith(color: c.text2)),
                ],
              ),
            ),
            PillToggle(label: '산불 시나리오', value: s.wildfireActive, onChanged: s.setWildfire),
          ],
        ),
        const SizedBox(height: 20),
        PillButton(
          label: 'SOS 기본 정보 고치기',
          variant: PillVariant.soft,
          onPressed: () {
            Navigator.of(context).pop();
            context.push('/profile?edit=1');
          },
        ),
        const SizedBox(height: 8),
        PillButton(
          label: '언어 다시 고르기',
          variant: PillVariant.soft,
          onPressed: () {
            Navigator.of(context).pop();
            context.go('/');
          },
        ),
      ],
    );
  }
}

class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 28 + bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 5,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: ShapeDecoration(color: context.c.rule, shape: const StadiumBorder()),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}
