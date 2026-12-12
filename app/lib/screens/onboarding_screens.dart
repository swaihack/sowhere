import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/strings.dart';
import '../state/app_store.dart';
import '../state/profile.dart';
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
    final store = AppScope.of(context);
    final s = S.of(context);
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
            label: s.chooseLanguage,
            child: Column(
              children: [
                for (final (code, native, english) in _languages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SelectPill(
                      label: native,
                      sub: english == null ? null : '$english ${s.englishUiNote}',
                      selected: store.languageCode == code,
                      onTap: () => store.setLanguage(code),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      foot: PillButton(
        label: s.next,
        trailingIcon: AppIconKind.right,
        onPressed: () => store.onboarded ? context.go('/home') : context.push('/start'),
      ),
    );
  }
}

/// 화면 글자는 한국어·영어만 있어요. 나머지 언어는 영어 화면을 써요.
const _languages = <(String code, String native, String? english)>[
  ('ko', '한국어', null),
  ('en', 'English', null),
  ('zh', '中文', 'Chinese'),
  ('ja', '日本語', 'Japanese'),
  ('vi', 'Tiếng Việt', 'Vietnamese'),
];

/// A-1 온보딩 2/3 · 권한과 SOS 정보 제공 동의
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = S.of(context);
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
            child: Text(s.startTitle, style: AppType.title.copyWith(color: c.text)),
          ),
          const SizedBox(height: 18),
          _Step(first: true, title: TextSpan(text: s.alertsRow), desc: s.alertsRowDesc),
          _Step(title: TextSpan(text: s.locationRow), desc: s.locationRowDesc),
          _Step(
            title: TextSpan(
              text: s.sosInfoRow,
              children: [TextSpan(text: s.optional, style: AppType.sub.copyWith(color: c.text2))],
            ),
            desc: s.sosInfoRowDesc,
          ),
        ],
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PillButton(
            label: s.agreeAndRegister,
            onPressed: () {
              store.setSosConsent(true);
              context.push('/profile');
            },
          ),
          PillButton(
            label: s.startWithoutSos,
            variant: PillVariant.ghost,
            onPressed: () {
              store.setSosConsent(false);
              store.completeOnboarding();
              context.go('/home');
            },
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.desc, this.first = false});

  final InlineSpan title;
  final String desc;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.rule))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(title, style: AppType.text.copyWith(fontWeight: FontWeight.w600, color: c.text)),
          Text(desc, style: AppType.sub.copyWith(color: c.text2)),
        ],
      ),
    );
  }
}

/// 기본 정보 항목. 한 화면에 하나씩 물어요.
enum _Field { name, age, height, nation, language, disability }

extension on _Field {
  String label(S s) => switch (this) {
        _Field.name => s.fieldName,
        _Field.age => s.fieldAge,
        _Field.height => s.fieldHeight,
        _Field.nation => s.fieldNation,
        _Field.language => s.fieldLanguage,
        _Field.disability => s.fieldDisability,
      };

  String question(S s) => switch (this) {
        _Field.name => s.askName,
        _Field.age => s.askAge,
        _Field.height => s.askHeight,
        _Field.nation => s.askNation,
        _Field.language => s.askLanguage,
        _Field.disability => s.askDisability,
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
  late final UserProfile _initial = AppScope.read(context).profile;
  late final _name = TextEditingController(text: _initial.name);
  late final _disability = TextEditingController(text: _initial.disability);
  late int _age = _initial.age;
  late int _height = _initial.height;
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
    final store = AppScope.read(context);
    store
      ..setProfile(
        UserProfile(
          name: _name.text.trim(),
          age: _age,
          height: _height,
          nation: _nation,
          language: _language,
          disability: _disability.text.trim(),
        ),
      )
      ..setSosConsent(true);
    if (widget.editing) {
      context.pop();
    } else {
      store.completeOnboarding();
      context.go('/home');
    }
  }

  Widget _fieldFor(_Field f, S s, {required bool current}) {
    final label = f.label(s);
    return FieldBlock(
      label: label,
      child: switch (f) {
        _Field.name => TextField(
            controller: _name,
            autofocus: current && !widget.editing,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.done,
            onSubmitted: current ? (_) => _next() : null,
          ),
        _Field.age => PickField(
            label: label,
            value: '$_age',
            unit: s.unitAge,
            onTap: () async {
              final v = await showWheelSheet(
                context,
                title: label,
                min: UserProfile.ageRange.min,
                max: UserProfile.ageRange.max,
                value: _age,
                unit: s.unitAge,
              );
              if (v != null) setState(() => _age = v);
            },
          ),
        _Field.height => PickField(
            label: label,
            value: '$_height',
            unit: 'cm',
            onTap: () async {
              final v = await showWheelSheet(
                context,
                title: label,
                min: UserProfile.heightRange.min,
                max: UserProfile.heightRange.max,
                value: _height,
                unit: 'cm',
              );
              if (v != null) setState(() => _height = v);
            },
          ),
        _Field.nation => PickField(
            label: label,
            value: _nation,
            arrow: true,
            onTap: () async {
              final v = await showListSheet(context, title: label, items: s.nations, value: _nation);
              if (v != null) setState(() => _nation = v);
            },
          ),
        _Field.language => PickField(
            label: label,
            value: _language,
            arrow: true,
            onTap: () async {
              final v = await showListSheet(context, title: label, items: S.sosLanguages, value: _language);
              if (v != null) setState(() => _language = v);
            },
          ),
        _Field.disability => TextField(
            controller: _disability,
            minLines: 3,
            maxLines: 5,
            decoration: areaDecoration(context, hint: s.disabilityHint),
          ),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final current = _Field.values[_step];
    // 지금 묻는 항목이 맨 위, 답한 항목은 최근 것부터 아래로 쌓여요.
    final fields = widget.editing ? _Field.values : [for (var i = _step; i >= 0; i--) _Field.values[i]];
    return PopScope(
      canPop: widget.editing || _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: AppPage(
        progress: widget.editing ? null : const OnboardingProgress(step: 3),
        nav: NavBar(
          leading: CircleIconButton(icon: AppIconKind.back, label: s.back, onTap: _back),
          title: widget.editing ? s.profileTitle : null,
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
                child: Text(current.question(s), style: AppType.title.copyWith(color: c.text)),
              ),
              const SizedBox(height: 18),
            ],
            for (final (i, f) in fields.indexed) ...[
              if (i > 0) const SizedBox(height: 14),
              KeyedSubtree(key: ValueKey(f), child: _fieldFor(f, s, current: f == current)),
            ],
            const SizedBox(height: 14),
            Text(widget.editing ? s.profileNoteEdit : s.profileNote, style: AppType.sub.copyWith(color: c.text2)),
          ],
        ),
        foot: PillButton(
          label: widget.editing ? s.save : (_last ? s.saveAndStart : s.next),
          onPressed: _next,
        ),
      ),
    );
  }
}
