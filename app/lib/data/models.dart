/// 화면에서 쓰는 데이터 모양. 모두 더미 데이터로 채워요.
library;

/// 위치 기준: 실제 GPS 또는 시연용 위치 두 곳.
enum LocationBasis { gps, venue, seowon }

class BasisOption {
  const BasisOption({
    required this.basis,
    required this.name,
    required this.desc,
    required this.pillLabel,
    required this.sosLocation,
    this.demo = false,
  });

  final LocationBasis basis;
  final String name;
  final String desc;

  /// 홈 위쪽 위치 알약에 보이는 글
  final String pillLabel;

  /// SOS 화면에서 함께 보내는 위치 글
  final String sosLocation;
  final bool demo;
}

/// 위급도는 빨강의 양으로: 꽉 찬 빨강 > 빨간 테두리 > 회색 채움 > 회색 테두리 > 글자만
enum BadgeKind { now, check, info, notMine, past }

class AlertListItem {
  const AlertListItem({
    required this.badge,
    required this.badgeText,
    required this.time,
    required this.text,
    this.muted = false,
  });

  final BadgeKind badge;
  final String badgeText;
  final String time;
  final String text;

  /// 이전 안내처럼 흐리게 보여 줄 줄
  final bool muted;
}

/// 홈 맨 위 "지금 할 일" 카드
class NowAction {
  const NowAction({
    required this.alertId,
    required this.title,
    required this.meta,
    required this.note,
  });

  final String alertId;
  final String title;
  final String meta;
  final String note;
}

class HomeScenario {
  const HomeScenario({this.now, this.unknownLocation = false, required this.others});

  final NowAction? now;

  /// 실제 GPS 기준일 때처럼 내 대상인지 판정할 수 없는 경우
  final bool unknownLocation;
  final List<AlertListItem> others;
}

class TimelineStep {
  const TimelineStep({required this.place, required this.time, required this.current});

  final String place;
  final String time;
  final bool current;
}

class AlertDetail {
  const AlertDetail({
    required this.id,
    required this.title,
    required this.routeInfo,
    required this.level,
    required this.region,
    required this.time,
    required this.summary,
    required this.why,
    required this.timeline,
    required this.original,
    required this.destination,
    this.routeIsExample = false,
  });

  final String id;
  final String title;
  final String routeInfo;
  final String level;
  final String region;
  final String time;
  final String summary;
  final List<(String, String)> why;
  final List<TimelineStep> timeline;
  final String original;

  /// 지도 자리에 찍을 목적지 이름
  final String destination;

  /// 거리·시간이 시연용 예시 값이면 [예시] 표시
  final bool routeIsExample;
}

class SosProfile {
  const SosProfile({
    required this.name,
    required this.age,
    required this.height,
    required this.nation,
    required this.language,
    this.disability = '',
  });

  final String name;
  final String age;
  final String height;
  final String nation;
  final String language;
  final String disability;
}

class ChatMessage {
  const ChatMessage({required this.mine, required this.text});

  final bool mine;
  final String text;
}

class SosReport {
  const SosReport({
    required this.location,
    required this.situation,
    required this.quick,
    required this.voiceLength,
    required this.sentAt,
    required this.station,
    required this.withProfile,
  });

  final String location;
  final String situation;
  final List<String> quick;

  /// 음성 길이 글(예: 0:12). 없으면 null.
  final String? voiceLength;
  final String sentAt;
  final String station;
  final bool withProfile;
}
