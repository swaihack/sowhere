import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../map/map_scene.dart';
import '../map/map_view.dart';
import '../state/app_store.dart';
import '../state/route_session.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/sheets.dart';

/// A-5 대피 경로 · 지도 위, 안내 아래. 119와 SOS는 찾는 동안에도 늘 아래에 있어요.
class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, required this.mode});

  final TravelMode mode;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  late final RouteSession _session = RouteSession(store: AppScope.read(context), mode: widget.mode)..search();

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = S.of(context);
    final c = context.c;
    final top = MediaQuery.paddingOf(context).top;
    final mapH = MediaQuery.sizeOf(context).height * 0.42;
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        final state = _session.state;
        final stale = _session.stale;
        final res = _session.result;
        final scene = res == null
            ? MapScene.around(state: store.scenario, me: store.myPoint, s: s)
            : MapScene.forRoute(res: res, state: store.scenario, me: store.myPoint, stale: stale || state is RouteSearching, s: s);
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
                      child: MapView(scene: scene, padding: EdgeInsets.fromLTRB(36, top + 56, 36, 40)),
                    ),
                    Positioned.fill(
                      top: mapH - 18,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                        child: ColoredBox(
                          color: c.canvas,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
                            children: switch (state) {
                              RouteSearching() => _searching(context),
                              RouteFound(:final res) => [
                                  if (stale) _StaleBlock(onRetry: () => _session.search(retry: true)),
                                  ..._found(context, store, res, stale),
                                ],
                              RouteNoSafe(:final res) => [
                                  if (stale) _StaleBlock(onRetry: () => _session.search(retry: true)),
                                  ..._noSafe(context, res, stale),
                                ],
                              RouteNoLocation() => _message(
                                  context,
                                  s.routeNeedsLocation,
                                  s.changeLocation,
                                  () async {
                                    await showLocationSheet(context);
                                    if (mounted) _session.search();
                                  },
                                ),
                              RouteFailed(:final error) => _message(
                                  context,
                                  error.failure == ApiFailure.conflict ? s.routeConflict : s.routeFailed,
                                  s.retry,
                                  _session.search,
                                ),
                            },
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
                          CircleIconButton(icon: AppIconKind.back, label: s.back, onTap: () => context.pop()),
                          const Spacer(),
                          DecoratedBox(
                            decoration: ShapeDecoration(color: c.fill, shape: const StadiumBorder()),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Text('${s.routeTitle} · ${s.travelMode(widget.mode)}',
                                  style: AppType.label.copyWith(color: c.text)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Foot(child: EmergencyFoot(sosSubtitle: s.sosBarActive, onSos: () => context.push('/home/sos'))),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _searching(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return [
      Row(
        children: [
          SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.primary)),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(s.searching, style: AppType.heading.copyWith(color: c.text)),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(s.searchingSub, style: AppType.sub.copyWith(color: c.text2)),
    ];
  }

  List<Widget> _message(BuildContext context, String text, String button, VoidCallback onTap) {
    final c = context.c;
    return [
      Text(text, style: AppType.heading.copyWith(color: c.text)),
      const SizedBox(height: 16),
      PillButton(label: button, variant: PillVariant.soft, onPressed: onTap),
    ];
  }

  List<Widget> _found(BuildContext context, AppStore store, RouteResponse res, bool stale) {
    final c = context.c;
    final s = S.of(context);
    final dest = res.destination!;
    final route = res.route!;
    final occupied = store.occupancy(dest.id);
    final notices = res.notices.where((n) => !res.isAlternative || n.code == RouteNoticeCode.noSafeRoute);
    return [
      if (res.startsInHazard) _Warn(text: s.startsInHazard),
      // 대안이면 목적지보다 먼저, 공식 집결지가 아니라는 것과 이유를 보여 줘요 (PROJECT_PLAN §5-4).
      if (res.isAlternative) _AlternativeBlock(res: res),
      Row(
        children: [
          const Icon3d(Icons3d.shelter, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                dest.label(s.lang),
                style: AppType.title.copyWith(color: stale ? c.text2 : c.text, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        '${s.byMode(route.mode)} ${s.distance(route.distanceM)} · ${s.minutes(route.durationMin)}'
        '${stale ? ' · ${s.previousRoute}' : ''}',
        style: AppType.sub.copyWith(color: c.text2),
      ),
      Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.primaryTint, borderRadius: BorderRadius.circular(AppRadius.card)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(res.decidedBy == DecidedBy.ai ? s.aiReason : s.ruleReason, style: AppType.label.copyWith(color: c.primaryText)),
            const SizedBox(height: 6),
            Text(res.reason.of(s.lang), style: AppType.text.copyWith(color: c.text, fontWeight: FontWeight.w600)),
            // 규칙 문구는 위험 구역까지의 거리를 이미 담고 있어요.
            if (res.decidedBy == DecidedBy.ai && route.hazardClearanceM != null) ...[
              const SizedBox(height: 4),
              Text(s.clearance(route.hazardClearanceM!), style: AppType.sub.copyWith(color: c.text2)),
            ],
          ],
        ),
      ),
      _Section(
        label: s.occupancy,
        demo: true,
        child: InfoCard(rows: [
          (dest.label(s.lang), occupied == null ? s.occupancyUnknown : s.occupancyValue(occupied, dest.capacity)),
        ]),
      ),
      if (notices.isNotEmpty) _Section(label: s.notices, child: _Notices(notices: notices.toList())),
      if (res.others.isNotEmpty && !stale)
        _Section(
          label: s.otherRoutes,
          child: InfoCard(rows: [
            for (final (i, o) in res.others.indexed)
              (s.routeNumber(i + 2), '${s.distance(o.distanceM)} · ${s.minutes(o.durationMin)}'),
          ]),
        ),
      if (!stale) ...[
        const SizedBox(height: 20),
        PillButton(label: s.research, variant: PillVariant.soft, onPressed: () => _session.search(retry: true)),
      ],
    ];
  }

  List<Widget> _noSafe(BuildContext context, RouteResponse res, bool stale) {
    final c = context.c;
    final s = S.of(context);
    final official = res.official;
    return [
      Semantics(
        header: true,
        liveRegion: true,
        child: Text(s.noSafeTitle, style: AppType.title.copyWith(color: c.text)),
      ),
      const SizedBox(height: 4),
      Text(s.followOfficial, style: AppType.heading.copyWith(color: c.primaryText)),
      if (res.startsInHazard) _Warn(text: s.startsInHazard),
      const SizedBox(height: 16),
      PillButton(label: s.call119, variant: PillVariant.red, onPressed: () => call119(context)),
      const SizedBox(height: 4),
      Center(child: Text(s.call119Hint, style: AppType.sub.copyWith(color: c.text2))),
      if (res.notices.isNotEmpty) _Section(label: s.notices, child: _Notices(notices: res.notices)),
      _Section(
        label: s.officialShelter,
        child: InfoCard(rows: [
          if (official != null) (s.officialShelter, official.label(s.lang)) else (s.officialShelter, s.noOfficial),
        ]),
      ),
      if (!stale) ...[
        const SizedBox(height: 20),
        PillButton(label: s.research, variant: PillVariant.soft, onPressed: () => _session.search(retry: true)),
      ],
    ];
  }
}

/// 새 문자로 상황이 바뀌었어요. 이전 경로는 회색으로 두고 다시 찾기를 크게 띄워요 (API_SPEC §7-7).
class _StaleBlock extends StatelessWidget {
  const _StaleBlock({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            header: true,
            child: Text(s.staleTitle, style: AppType.heading.copyWith(color: c.onPrimary)),
          ),
          const SizedBox(height: 4),
          Text(s.staleSub, style: AppType.sub.copyWith(color: c.onPrimary2)),
          const SizedBox(height: 14),
          PillButton(label: s.research, icon: AppIconKind.go, variant: PillVariant.onRed, onPressed: onRetry),
        ],
      ),
    );
  }
}

class _AlternativeBlock extends StatelessWidget {
  const _AlternativeBlock({required this.res});

  final RouteResponse res;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final reasons = res.notices.where((n) => n.code != RouteNoticeCode.noSafeRoute);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.primaryLine, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.notOfficial, style: AppType.heading.copyWith(color: c.primaryText)),
          for (final n in reasons) ...[
            const SizedBox(height: 4),
            Text(n.text.of(s.lang), style: AppType.text.copyWith(color: c.text)),
          ],
          if (res.official case final o?) ...[
            const SizedBox(height: 6),
            Text(s.officialIs(o.label(s.lang)), style: AppType.sub.copyWith(color: c.text2)),
          ],
        ],
      ),
    );
  }
}

class _Warn extends StatelessWidget {
  const _Warn({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Text(text, style: AppType.text.copyWith(color: context.c.primaryText, fontWeight: FontWeight.w600)),
      );
}

class _Notices extends StatelessWidget {
  const _Notices({required this.notices});

  final List<RouteNotice> notices;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final n in notices)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Text('· ${n.text.of(s.lang)}', style: AppType.text.copyWith(color: c.text)),
          ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.label, required this.child, this.demo = false});

  final String label;
  final Widget child;
  final bool demo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Expanded(child: SectionLabel(label)), if (demo) const Padding(padding: EdgeInsets.only(bottom: 8), child: DemoTag())]),
            child,
          ],
        ),
      );
}
