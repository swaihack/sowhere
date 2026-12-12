import 'models.dart';

/// 시연용 더미 데이터. 화면 초안 v28의 산불 시나리오(W4)를 그대로 옮겼어요.
/// 실제 재난문자 수신, 위치, 길찾기, AI 답변은 연결하지 않았어요.
abstract final class Dummy {
  static const languages = <(String code, String native, String? english)>[
    ('ko', '한국어', null),
    ('en', 'English', null),
    ('zh', '中文', 'Chinese'),
    ('ja', '日本語', 'Japanese'),
    ('vi', 'Tiếng Việt', 'Vietnamese'),
  ];

  static const nations = ['대한민국', '미국', '중국', '일본', '베트남', '기타'];

  /// 기본 정보 휠 범위
  static const ageRange = (min: 1, max: 100);
  static const heightRange = (min: 100, max: 220);
  static const sosLanguages = ['한국어', 'English', '中文', '日本語', 'Tiếng Việt'];

  static const profile = SosProfile(
    name: '홍길동',
    age: '34',
    height: '175',
    nation: '대한민국',
    language: '한국어',
  );

  static const basisOptions = <BasisOption>[
    BasisOption(
      basis: LocationBasis.gps,
      name: '실제 GPS',
      desc: '지금 휴대폰 위치',
      pillLabel: '현재 위치 · GPS',
      sosLocation: '현재 위치 (GPS 연동 자리)',
    ),
    BasisOption(
      basis: LocationBasis.venue,
      name: '행사장',
      desc: '도산면 동부리',
      pillLabel: '도산면 동부리 · 행사장',
      sosLocation: '동부리 월천길 301 부근 · 약 15m',
      demo: true,
    ),
    BasisOption(
      basis: LocationBasis.seowon,
      name: '도산서원',
      desc: '도산면 토계리',
      pillLabel: '도산면 토계리 · 도산서원',
      sosLocation: '토계리 도산서원 부근 · 약 20m',
      demo: true,
    ),
  ];

  static BasisOption basis(LocationBasis b) => basisOptions.firstWhere((o) => o.basis == b);

  /// 산불 진행 중일 때 위치 기준별 홈 내용
  static HomeScenario wildfire(LocationBasis b) => switch (b) {
        LocationBasis.venue => const HomeScenario(
            now: NowAction(
              alertId: 'w4-1450',
              title: '안동체육관으로 이동',
              meta: '18km · 25분 · 긴급재난 14:50',
              note: '대피장소가 행정복지센터에서 바뀌었어요.',
            ),
            others: [
              AlertListItem(
                badge: BadgeKind.notMine,
                badgeText: '내 대상 아님',
                time: '14:31',
                text: '도산면 대피명령 (행정복지센터) · 토계리만 유지',
              ),
              AlertListItem(
                badge: BadgeKind.notMine,
                badgeText: '내 대상 아님',
                time: '14:02',
                text: '예안면 야산 산불 발생',
              ),
              AlertListItem(
                badge: BadgeKind.past,
                badgeText: '이전 안내',
                time: '14:31',
                text: '도산면 행정복지센터로 대피 · 지금은 무효',
                muted: true,
              ),
            ],
          ),
        LocationBasis.seowon => const HomeScenario(
            now: NowAction(
              alertId: 'w4-1431',
              title: '도산면 행정복지센터로 이동',
              meta: '긴급재난 14:31 · 토계리는 기존 대피장소 유지',
              note: '14:50 변경 문자는 동부리 대상이라 바뀌지 않았어요.',
            ),
            others: [
              AlertListItem(
                badge: BadgeKind.notMine,
                badgeText: '내 대상 아님',
                time: '14:50',
                text: '동부리 대피장소 변경 (안동체육관)',
              ),
              AlertListItem(
                badge: BadgeKind.notMine,
                badgeText: '내 대상 아님',
                time: '14:02',
                text: '예안면 야산 산불 발생',
              ),
            ],
          ),
        LocationBasis.gps => const HomeScenario(
            unknownLocation: true,
            others: [
              AlertListItem(
                badge: BadgeKind.check,
                badgeText: '확인 필요',
                time: '14:50',
                text: '동부리 대피장소 변경 (안동체육관)',
              ),
              AlertListItem(
                badge: BadgeKind.check,
                badgeText: '확인 필요',
                time: '14:31',
                text: '도산면 대피명령 (행정복지센터) · 토계리만 유지',
              ),
              AlertListItem(
                badge: BadgeKind.check,
                badgeText: '확인 필요',
                time: '14:02',
                text: '예안면 야산 산불 발생',
              ),
            ],
          ),
      };

  static const alerts = <String, AlertDetail>{
    'w4-1450': AlertDetail(
      id: 'w4-1450',
      title: '안동체육관으로 대피',
      routeInfo: '차로 약 18km · 25분',
      routeIsExample: true,
      level: '긴급재난',
      region: '안동시',
      time: '14:50',
      summary: '산불이 도산면 행정복지센터 쪽으로 번지고 있어요. 동부리 주민과 방문객은 안동체육관으로 대피해야 해요.',
      why: [
        ('대상 지역', '도산면 동부리'),
        ('대상자', '주민, 방문객'),
        ('내 위치', '동부리 · 대상'),
      ],
      timeline: [
        TimelineStep(place: '안동체육관', time: '14:50 · 지금', current: true),
        TimelineStep(place: '도산면 행정복지센터', time: '14:31 · 무효', current: false),
      ],
      original: '[시연] (대피장소 변경) 산불이 도산면 행정복지센터 방향으로 번지고 있습니다. '
          '도산면 동부리 주민과 방문객은 대피장소를 안동체육관으로 변경합니다. '
          '토계리는 기존 대피장소를 유지합니다. [안동시]',
      destination: '안동체육관',
    ),
    'w4-1431': AlertDetail(
      id: 'w4-1431',
      title: '도산면 행정복지센터로 대피',
      routeInfo: '거리·시간은 길찾기 연동 후 표시',
      level: '긴급재난',
      region: '안동시',
      time: '14:31',
      summary: '도산면 일대로 산불이 번지고 있어요. 토계리에 계신 분은 도산면 행정복지센터로 대피해야 해요.',
      why: [
        ('대상 지역', '도산면 (토계리 유지)'),
        ('대상자', '주민, 방문객'),
        ('내 위치', '토계리 · 대상'),
      ],
      timeline: [
        TimelineStep(place: '도산면 행정복지센터', time: '14:31 · 지금', current: true),
      ],
      original: '[시연] (대피명령) 산불이 도산면 방향으로 번지고 있습니다. '
          '도산면 주민과 방문객은 도산면 행정복지센터로 대피하시기 바랍니다. [안동시]',
      destination: '행정복지센터',
    ),
  };

  static const chatSeed = <ChatMessage>[
    ChatMessage(mine: true, text: '그래서 이게 무슨 일인 거야?'),
    ChatMessage(
      mine: false,
      text: '도산면 일대로 산불이 번지고 있어요. 동부리에 계신 분은 안동체육관으로 대피하라는 안내가 나왔어요.',
    ),
    ChatMessage(mine: true, text: '차로 가도 돼?'),
    ChatMessage(
      mine: false,
      text: '공식 문자에는 이동 수단이 따로 적혀 있지 않아요. 준비된 경로는 차량 기준이에요. 도로 상황은 공식 재난문자와 119 안내를 확인하세요.',
    ),
  ];

  static const quickQuestions = ['어디로 가야 해?', '얼마나 걸려?'];

  /// AI 호출 자리. 정해진 답만 돌려줘요.
  static String cannedAnswer(String q) {
    if (q.contains('어디')) return '안동체육관으로 가세요. 상세 화면의 길 안내 시작을 누르면 경로를 볼 수 있어요.';
    if (q.contains('얼마나') || q.contains('걸려')) return '차로 약 18km, 25분 걸리는 경로예요. 시연용 예시 값이에요.';
    return '시연 버전이라 정해진 답만 해요. 실제 버전에서는 지금 받은 재난문자 안에서만 답해요.';
  }

  static const sosText = '휠체어를 써서 혼자 이동이 어려워요. 컨벤션센터 1층 로비에 있어요.';
  static const sosQuick = ['혼자 이동이 어려워요', '휠체어를 써요', '앞이 잘 안 보여요', '다쳤어요'];
  static const sosQuickInitial = {'혼자 이동이 어려워요', '휠체어를 써요'};
  static const sosStation = '안동소방서';
}
