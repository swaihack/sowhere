import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../state/app_store.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';
import 'controls.dart';

/// 앱이 켜져 있을 때 새 재난문자가 오면 화면 위에 잠깐 띄우는 배너.
/// FCM이 없는 시연 빌드라 소켓 → 판정 결과로 띄우고, 알림 위험도 설정을 지켜요.
class AlertBanner extends StatefulWidget {
  const AlertBanner({super.key, required this.child, required this.onOpen});

  final Widget child;
  final void Function(String alertId) onOpen;

  @override
  State<AlertBanner> createState() => _AlertBannerState();
}

class _AlertBannerState extends State<AlertBanner> {
  Timer? _hide;
  String? _shownFor;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final id = store.bannerAlertId;
    if (id != _shownFor) {
      _shownFor = id;
      _hide?.cancel();
      if (id != null) _hide = Timer(const Duration(seconds: 8), store.dismissBanner);
    }
    final alert = id == null ? null : store.alert(id);
    return Stack(
      children: [
        widget.child,
        if (alert != null)
          Positioned(
            left: 12,
            right: 12,
            top: MediaQuery.paddingOf(context).top + 6,
            child: _Banner(
              alert: alert,
              vm: store.cardVm(alert.id),
              onTap: () {
                store.dismissBanner();
                widget.onOpen(alert.id);
              },
              onClose: store.dismissBanner,
            ),
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.alert, required this.vm, required this.onTap, required this.onClose});

  final AlertView alert;
  final AlertCardVm? vm;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final vm = this.vm;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: Colors.transparent,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              boxShadow: [BoxShadow(color: c.dropShadow, blurRadius: 24, offset: const Offset(0, 8))],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(s.newAlert, style: AppType.label.copyWith(color: c.primaryText)),
                          if (vm != null) AppBadge(vm.card.badge) else AppBadge(AlertBadge.check),
                          Text('${s.official(alert.officialLevel)} · ${s.time(alert.issuedAt)}',
                              style: AppType.sub.copyWith(color: c.text2)),
                          const DemoTag(),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.actionPhrase(alert, vm?.instruction ?? alert.instructions.firstOrNull),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.text.copyWith(color: c.text, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: s.close,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClose,
                    child: SizedBox.square(
                      dimension: 40,
                      child: Center(child: AppIcon(AppIconKind.close, size: 18, color: c.text2)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
