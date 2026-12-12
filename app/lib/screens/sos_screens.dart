import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/dummy_data.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/hold_to_send.dart';

/// A-6 SOS 구조 요청 · 위치 + 글·음성을 소방서로
/// 실제 전송은 하지 않아요. 보낸 내용은 앱 상태에만 남아요.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  late final SosReport? _last = AppScope.read(context).lastReport;
  late final _text = TextEditingController(text: _last?.situation ?? Dummy.sosText);
  late final Set<String> _quick = {...(_last?.quick ?? Dummy.sosQuickInitial)};
  late bool _voice = _last?.voiceLength != null;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _onSent() {
    final s = AppScope.read(context);
    final now = TimeOfDay.now();
    s.setReport(
      SosReport(
        location: s.basisOption.sosLocation,
        situation: _text.text.trim(),
        quick: Dummy.sosQuick.where(_quick.contains).toList(),
        voiceLength: _voice ? '0:12' : null,
        sentAt: '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
        station: Dummy.sosStation,
        withProfile: s.sosConsent,
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) context.go('/home/sos/sent');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context);
    return AppPage(
      nav: NavBar(
        leading: CircleIconButton(icon: AppIconKind.close, label: '닫기', onTap: () => context.pop()),
        title: '구조 요청',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          // SOS 화면 3D 아이콘은 아직 없어요. 생기면 Icons3d.sos에 경로를 넣으면 여기에 나와요.
          if (Icons3d.sos case final icon?) ...[
            Center(child: Icon3d(icon, size: 88)),
            const SizedBox(height: 12),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: WherePill(label: s.basisOption.sosLocation, showArrow: false),
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(text: '이 위치가 함께 가요 ', children: [demoSpan(text: '예시')]),
            style: AppType.sub.copyWith(color: c.text2),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('지금 상황', style: AppType.label.copyWith(color: c.text2)),
          ),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            decoration: areaDecoration(context, hint: '어디에 있고 무엇이 어려운지 적어 주세요'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              for (final q in Dummy.sosQuick)
                ChipPill(
                  label: q,
                  small: true,
                  selected: _quick.contains(q),
                  onTap: () => setState(() => _quick.contains(q) ? _quick.remove(q) : _quick.add(q)),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _MicButton(recorded: _voice, onTap: () => setState(() => _voice = !_voice)),
        ],
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HoldToSendButton(onSent: _onSent),
          const SizedBox(height: 8),
          Text(
            '2초 누르면 보내져요',
            textAlign: TextAlign.center,
            style: AppType.sub.copyWith(color: c.text2),
          ),
        ],
      ),
    );
  }
}

/// 음성 입력 자리. 누르면 "녹음했다"는 상태만 바뀌어요.
class _MicButton extends StatelessWidget {
  const _MicButton({required this.recorded, required this.onTap});

  final bool recorded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      toggled: recorded,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.fromLTRB(6, 6, 18, 6),
          decoration: ShapeDecoration(color: c.raised, shape: const StadiumBorder()),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: c.inkBtn, shape: BoxShape.circle),
                child: Center(child: AppIcon(AppIconKind.mic, size: 22, color: c.onInkBtn)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  recorded ? '음성 0:12 녹음됨' : '말로 입력하기',
                  style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A-7 구조 요청 보낸 뒤 · 보낸 내용 확인
class SosSentScreen extends StatelessWidget {
  const SosSentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = AppScope.of(context).lastReport;
    if (r == null) {
      return AppPage(
        nav: NavBar(leading: CircleIconButton(icon: AppIconKind.close, label: '홈으로', onTap: () => context.go('/home'))),
        body: const Center(child: Text('보낸 구조 요청이 없어요.')),
      );
    }
    final situation = [r.situation, if (r.quick.isNotEmpty) r.quick.join(', ')].where((e) => e.isNotEmpty).join('\n');
    return AppPage(
      nav: NavBar(
        leading: CircleIconButton(icon: AppIconKind.close, label: '홈으로', onTap: () => context.go('/home')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        children: [
          const Center(child: Icon3d(Icons3d.firetruck, size: 144)),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text('소방서로 보냈어요', style: AppType.title.copyWith(color: c.text)),
          ),
          Text.rich(
            TextSpan(text: '${r.sentAt} · ${r.station} ', children: [demoSpan(text: '예시')]),
            style: AppType.sub.copyWith(color: c.text2),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(AppRadius.card)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('그 자리에서 기다려 주세요', style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text)),
                const SizedBox(height: 2),
                Text(
                  '휴대폰을 켜 두세요.',
                  style: AppType.sub.copyWith(color: c.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionLabel('보낸 내용'),
          InfoCard(
            rows: [
              ('위치', r.location.split(' · ').first),
              ('음성', r.voiceLength ?? '없음'),
              ('상황', situation.isEmpty ? '없음' : situation),
            ],
          ),
        ],
      ),
      foot: Row(
        children: [
          Expanded(
            child: PillButton(
              label: '내용 더 보내기',
              variant: PillVariant.soft,
              fontSize: 15,
              onPressed: () => context.go('/home/sos'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PillButton(
              label: '119에 전화하기',
              variant: PillVariant.red,
              fontSize: 15,
              onPressed: () => showDemoSnack(context, '시연 버전이라 실제로 전화를 걸지 않아요.'),
            ),
          ),
        ],
      ),
    );
  }
}
