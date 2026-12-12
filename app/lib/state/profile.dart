import '../api/contracts.dart';
import '../api/json.dart';

/// 온보딩에서 받는 내 정보. 휴대폰에만 두고 SOS를 보낼 때만 서버 SosProfile로 바꿔 보내요.
class UserProfile {
  const UserProfile({
    required this.name,
    required this.age,
    required this.height,
    required this.nation,
    required this.language,
    this.disability = '',
  });

  factory UserProfile.fromJson(Json j) => UserProfile(
        name: j.str('name'),
        age: j.integer('age'),
        height: j.integer('height'),
        nation: j.str('nation'),
        language: j.str('language'),
        disability: j.str('disability'),
      );

  /// 시연에는 실제 개인정보 대신 가상 인물을 써요 (PROJECT_PLAN §6-5).
  static const demo = UserProfile(name: '홍길동', age: 34, height: 175, nation: '대한민국', language: '한국어');

  static const ageRange = (min: 1, max: 100);
  static const heightRange = (min: 100, max: 220);

  final String name;
  final int age;
  final int height;
  final String nation;
  final String language;
  final String disability;

  Json toJson() => {
        'name': name,
        'age': age,
        'height': height,
        'nation': nation,
        'language': language,
        'disability': disability,
      };

  /// 서버 SosProfile.note는 200자 이내
  String get note {
    final s = ['$age세', '${height}cm', nation, language, if (disability.isNotEmpty) disability].join(' · ');
    return s.length <= 200 ? s : s.substring(0, 200);
  }

  Set<Mobility> get mobility {
    final d = disability.toLowerCase();
    if (d.trim().isEmpty) return {};
    final out = <Mobility>{
      if (d.contains('휠체어') || d.contains('wheelchair')) Mobility.wheelchair,
      if (d.contains('보행') || d.contains('걷') || d.contains('walk')) Mobility.walkDifficult,
      if (d.contains('시각') || d.contains('앞이') || d.contains('blind') || d.contains('visual')) Mobility.visual,
      if (d.contains('청각') || d.contains('귀') || d.contains('deaf') || d.contains('hearing')) Mobility.hearing,
    };
    return out.isEmpty ? {Mobility.other} : out;
  }
}

/// SOS 화면의 빠른 선택. 이동 불편은 mobility로, 나머지는 설명 글로만 가요.
enum QuickNeed {
  walkDifficult(Mobility.walkDifficult),
  wheelchair(Mobility.wheelchair),
  visual(Mobility.visual),
  hearing(Mobility.hearing),
  injured(null);

  const QuickNeed(this.mobility);
  final Mobility? mobility;
}

/// 동의했으면 저장한 정보 전부, 아니면 지금 고른 이동 불편만 보내요.
SosProfile? sosProfileFor({required UserProfile profile, required bool consent, required Set<QuickNeed> needs}) {
  final mobility = {
    for (final n in needs) ?n.mobility,
    if (consent) ...profile.mobility,
  };
  if (!consent && mobility.isEmpty) return null;
  return SosProfile(
    name: consent ? profile.name : null,
    mobility: mobility.toList(),
    note: consent ? profile.note : null,
  );
}
