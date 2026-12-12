import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/dummy_data.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/pickers.dart';

/// A-0 온보딩 1/3 · 언어 선택
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return AppPage(
      progress: const OnboardingProgress(step: 1),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        children: [
          const Center(child: Icon3d(Icons3d.globe, size: 96)),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '언어를 선택하세요\n', style: TextStyle(color: c.text)),
                  const TextSpan(text: 'Choose your language\n请选择语言'),
                ],
              ),
              style: AppType.title.copyWith(height: 1.45, color: c.text2),
            ),
          ),
          const SizedBox(height: 24),
          Semantics(
            container: true,
            label: '언어 선택',
            child: Column(
              children: [
                for (final (code, native, english) in Dummy.languages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SelectPill(
                      label: native,
                      sub: english,
                      selected: s.language == code,
                      onTap: () => s.setLanguage(code),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      foot: PillButton(
        label: '다음',
        trailingIcon: AppIconKind.right,
        onPressed: () => context.push('/start'),
      ),
    );
  }
}

/// A-1 온보딩 2/3 · 권한과 SOS 정보 제공 동의
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.c;
    return AppPage(
      progress: const OnboardingProgress(step: 2),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        children: [
          const Center(child: Icon3d(Icons3d.phonePin, size: 112)),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text('문자가 오면, 갈 곳만 알려 드려요', style: AppType.title.copyWith(color: c.text)),
          ),
          const SizedBox(height: 18),
          _Step(
            first: true,
            title: const TextSpan(text: '알림'),
            desc: '앱이 꺼져 있어도 재난문자를 받아요',
            trailing: PillToggle(label: '알림', value: s.notifyOn, onChanged: s.setNotify),
          ),
          _Step(
            title: const TextSpan(text: '위치'),
            desc: '문자가 내 지역 대상인지 판정해요',
            trailing: PillToggle(label: '위치', value: s.locationOn, onChanged: s.setLocation),
          ),
          _Step(
            title: TextSpan(
              text: 'SOS 정보 제공 ',
              children: [TextSpan(text: '(선택)', style: AppType.sub.copyWith(color: c.text2))],
            ),
            desc: 'SOS를 누를 때만 위치, 글·음성, 기본 정보(이름, 나이, 신장, 국적, 언어, 적은 경우 장애 상황)를 소방서로 보내요.',
          ),
        ],
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PillButton(
            label: '동의하고 기본 정보 등록',
            onPressed: () {
              s.setSosConsent(true);
              context.push('/profile');
            },
          ),
          PillButton(
            label: 'SOS 없이 시작',
            variant: PillVariant.ghost,
            onPressed: () {
              s.setSosConsent(false);
              context.go('/home');
            },
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.desc, this.trailing, this.first = false});

  final InlineSpan title;
  final String desc;
  final Widget? trailing;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.rule))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(title, style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text)),
                Text(desc, style: AppType.sub.copyWith(color: c.text2)),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            Transform.translate(offset: const Offset(0, -6), child: trailing),
          ],
        ],
      ),
    );
  }
}

/// 기본 정보 항목. 한 화면에 하나씩 물어요.
enum _Field { name, age, height, nation, language, disability }

extension on _Field {
  String get label => switch (this) {
        _Field.name => '이름',
        _Field.age => '나이',
        _Field.height => '대략적인 신장',
        _Field.nation => '국적',
        _Field.language => '사용하는 언어',
        _Field.disability => '장애 상황 (선택)',
      };

  String get question => switch (this) {
        _Field.name => '이름을 알려 주세요',
        _Field.age => '나이를 알려 주세요',
        _Field.height => '대략적인 신장을 알려 주세요',
        _Field.nation => '국적을 알려 주세요',
        _Field.language => '사용하는 언어를 알려 주세요',
        _Field.disability => '구조대가 알아야 할 장애 상황이 있나요?',
      };
}

/// A-1b 온보딩 3/3 · SOS 기본 정보
/// 한 항목씩 묻고, 답한 항목은 새 질문 아래로 쌓여요.
/// 나이와 신장은 아래에서 올라오는 휠, 국적과 언어는 아래에서 올라오는 목록에서 골라요.
/// [editing]이 true면 설정에서 고치러 들어온 경우라 모든 항목을 한 번에 보여 줘요.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.editing = false});

  final bool editing;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final SosProfile _initial = AppScope.read(context).profile;
  late final _name = TextEditingController(text: _initial.name);
  late final _disability = TextEditingController(text: _initial.disability);
  late int _age = int.tryParse(_initial.age) ?? 30;
  late int _height = int.tryParse(_initial.height) ?? 170;
  late String _nation = _initial.nation;
  late String _language = _initial.language;

  late int _step = widget.editing ? _Field.values.length - 1 : 0;

  bool get _last => _step == _Field.values.length - 1;

  @override
  void dispose() {
    _name.dispose();
    _disability.dispose();
    super.dispose();
  }

  void _back() {
    if (!widget.editing && _step > 0) {
      setState(() => _step--);
    } else {
      context.pop();
    }
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (!_last) {
      setState(() => _step++);
      return;
    }
    final s = AppScope.read(context);
    s.setProfile(
      SosProfile(
        name: _name.text.trim(),
        age: '$_age',
        height: '$_height',
        nation: _nation,
        language: _language,
        disability: _disability.text.trim(),
      ),
    );
    if (widget.editing) {
      s.setSosConsent(true);
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Widget _fieldFor(_Field f, {required bool current}) {
    return switch (f) {
      _Field.name => FieldBlock(
          label: f.label,
          child: TextField(
            controller: _name,
            autofocus: current && !widget.editing,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.done,
            onSubmitted: current ? (_) => _next() : null,
          ),
        ),
      _Field.age => FieldBlock(
          label: f.label,
          child: PickField(
            label: f.label,
            value: '$_age',
            unit: '세',
            onTap: () async {
              final v = await showWheelSheet(
                context,
                title: '나이',
                min: Dummy.ageRange.min,
                max: Dummy.ageRange.max,
                value: _age,
                unit: '세',
              );
              if (v != null) setState(() => _age = v);
            },
          ),
        ),
      _Field.height => FieldBlock(
          label: f.label,
          child: PickField(
            label: f.label,
            value: '$_height',
            unit: 'cm',
            onTap: () async {
              final v = await showWheelSheet(
                context,
                title: '대략적인 신장',
                min: Dummy.heightRange.min,
                max: Dummy.heightRange.max,
                value: _height,
                unit: 'cm',
              );
              if (v != null) setState(() => _height = v);
            },
          ),
        ),
      _Field.nation => FieldBlock(
          label: f.label,
          child: PickField(
            label: f.label,
            value: _nation,
            arrow: true,
            onTap: () async {
              final v = await showListSheet(context, title: '국적', items: Dummy.nations, value: _nation);
              if (v != null) setState(() => _nation = v);
            },
          ),
        ),
      _Field.language => FieldBlock(
          label: f.label,
          child: PickField(
            label: f.label,
            value: _language,
            arrow: true,
            onTap: () async {
              final v = await showListSheet(context, title: '사용하는 언어', items: Dummy.sosLanguages, value: _language);
              if (v != null) setState(() => _language = v);
            },
          ),
        ),
      _Field.disability => FieldBlock(
          label: f.label,
          child: TextField(
            controller: _disability,
            minLines: 3,
            maxLines: 5,
            decoration: areaDecoration(context, hint: '예: 휠체어를 사용해요, 청각장애가 있어 글로 소통해요'),
          ),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final current = _Field.values[_step];
    // 지금 묻는 항목이 맨 위, 답한 항목은 최근 것부터 아래로 쌓여요.
    final fields = widget.editing
        ? _Field.values
        : [for (var i = _step; i >= 0; i--) _Field.values[i]];
    return PopScope(
      canPop: widget.editing || _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: AppPage(
        progress: widget.editing ? null : const OnboardingProgress(step: 3),
        nav: NavBar(
          leading: CircleIconButton(icon: AppIconKind.back, label: '뒤로', onTap: _back),
          title: widget.editing ? '기본 정보' : null,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            if (!widget.editing) ...[
              const Center(child: Icon3d(Icons3d.idCard, size: 88)),
              const SizedBox(height: 4),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(current.question, style: AppType.title.copyWith(color: c.text)),
              ),
              const SizedBox(height: 18),
            ],
            for (final (i, f) in fields.indexed) ...[
              if (i > 0) const SizedBox(height: 14),
              KeyedSubtree(key: ValueKey(f), child: _fieldFor(f, current: f == current)),
            ],
            const SizedBox(height: 14),
            Text(
              widget.editing ? 'SOS를 보낼 때만 함께 전달돼요.' : 'SOS를 보낼 때만 함께 전달돼요. 입력값은 예시예요.',
              style: AppType.sub.copyWith(color: c.text2),
            ),
          ],
        ),
        foot: PillButton(
          label: widget.editing ? '저장' : (_last ? '저장하고 시작' : '다음'),
          onPressed: _next,
        ),
      ),
    );
  }
}
