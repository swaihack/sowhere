import 'dart:ui';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../state/app_store.dart';
import '../state/location.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import 'controls.dart';

/// 뒤 화면을 흐리게 하는 바텀시트. showModalBottomSheet에는 흐림 옵션이 없어요.
class BlurredSheetRoute<T> extends ModalBottomSheetRoute<T> {
  BlurredSheetRoute({required super.builder, super.capturedThemes, super.barrierLabel, super.modalBarrierColor})
      : super(isScrollControlled: true);

  static const sigma = 8.0;

  @override
  Widget buildModalBarrier() => AnimatedBuilder(
        animation: animation!,
        builder: (_, barrier) => BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma * animation!.value, sigmaY: sigma * animation!.value),
          child: barrier,
        ),
        child: super.buildModalBarrier(),
      );
}

Future<T?> showBlurredSheet<T>(BuildContext context, WidgetBuilder builder) {
  final navigator = Navigator.of(context);
  return navigator.push(BlurredSheetRoute<T>(
    builder: builder,
    capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierLabel: MaterialLocalizations.of(context).scrimLabel,
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
  ));
}

/// 아래에서 올라오는 시트의 공통 틀(손잡이 + 여백)
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, required this.children});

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

/// 위치 알약에 보이는 글
String locationLabel(AppStore store, S s) => switch (store.location) {
      GpsFix() => s.gpsPill,
      GpsLocating() => s.gpsLocating,
      GpsUnavailable() => s.gpsFailedPill,
      PresetChoice() => switch (store.preset) {
          final p? => s.presetPill(p.label(s.lang), p.region),
          null => s.ko ? '만휴정 · ${s.demo}' : 'Manhyujeong · ${s.demo}',
        },
    };

/// 위치 기준 목록: 실제 GPS + 서버 프리셋. 고르면 바로 바뀌어요.
class LocationOptions extends StatelessWidget {
  const LocationOptions({super.key, required this.onPicked});

  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = S.of(context);
    final presets = store.scenario?.presets ?? const <Preset>[];
    final selectedPreset = switch (store.location) {
      PresetChoice(:final presetId) => presetId,
      _ => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectPill(
          label: s.gpsName,
          sub: s.gpsDesc,
          subBelow: true,
          minHeight: 60,
          selected: store.location.isGps,
          onTap: () {
            store.useGps();
            onPicked();
          },
        ),
        for (final p in presets.isEmpty ? [null] : presets) ...[
          const SizedBox(height: 8),
          SelectPill(
            label: p?.label(s.lang) ?? (s.ko ? '만휴정' : 'Manhyujeong'),
            sub: p == null ? s.demo : [?p.region.eupmyeon, ?p.region.ri].join(' '),
            subBelow: true,
            demo: p != null,
            minHeight: 60,
            selected: selectedPreset == (p?.id ?? LocationChoice.defaultPresetId),
            onTap: () {
              store.usePreset(p?.id ?? LocationChoice.defaultPresetId);
              onPicked();
            },
          ),
        ],
      ],
    );
  }
}

Future<void> showLocationSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SheetBody(
        children: [
          Text(S.of(ctx).whichLocation, style: AppType.heading.copyWith(color: ctx.c.text)),
          const SizedBox(height: 12),
          LocationOptions(onPicked: () => Navigator.of(ctx).pop()),
        ],
      ),
    );

/// A-4 이동수단 고르기 → A-5 경로. 위치가 없으면 위치 기준부터 열어요.
Future<void> startRouteFlow(BuildContext context) async {
  final store = AppScope.read(context);
  if (store.location.input == null) {
    await showLocationSheet(context);
    return;
  }
  final mode = await showModalBottomSheet<TravelMode>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const ModeSheet(),
  );
  if (mode != null && context.mounted) context.push('/home/route?mode=${mode.wire}');
}

class ModeSheet extends StatelessWidget {
  const ModeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.c;
    return SheetBody(
      children: [
        Semantics(header: true, child: Text(s.howToGo, style: AppType.title.copyWith(color: c.text))),
        const SizedBox(height: 4),
        Text(s.howToGoSub, style: AppType.sub.copyWith(color: c.text2)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _ModeTile(label: s.walkTile, sub: s.walkTileSub, mode: TravelMode.walk)),
            const SizedBox(width: 10),
            Expanded(child: _ModeTile(label: s.carTile, sub: s.carTileSub, mode: TravelMode.car)),
          ],
        ),
      ],
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.label, required this.sub, required this.mode});

  final String label;
  final String sub;
  final TravelMode mode;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      child: Pressable(
        onTap: () => Navigator.of(context).pop(mode),
        child: Container(
          height: 148,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(AppRadius.card)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(mode == TravelMode.walk ? Icons.directions_walk_rounded : Icons.directions_car_rounded,
                  size: 40, color: c.text),
              const Spacer(),
              Text(label, style: AppType.heading.copyWith(color: c.text)),
              Text(sub, style: AppType.sub.copyWith(color: c.text2)),
            ],
          ),
        ),
      ),
    );
  }
}
