/// server/src/contracts.ts (docs/API_SPEC.md §2)의 Dart 판.
/// 앱이 읽는 필드만 옮겼고, 서버 계약은 바꾸지 않아요.
/// Flutter의 Badge·Action 위젯과 이름이 겹치지 않게 AlertBadge·AlertAction으로 불러요.
library;

import 'json.dart';

// ─────────────────────────── enum ───────────────────────────

enum Lang implements WireEnum {
  ko('ko'),
  en('en');

  const Lang(this.wire);
  @override
  final String wire;
}

enum OfficialLevel implements WireEnum {
  critical('위급재난'),
  emergency('긴급재난'),
  advisory('안전안내');

  const OfficialLevel(this.wire);
  @override
  final String wire;
}

enum AlertAction implements WireEnum {
  evacuate('EVACUATE'),
  gather('GATHER'),
  stayIndoor('STAY_INDOOR'),
  avoidRoad('AVOID_ROAD'),
  lift('LIFT'),
  info('INFO');

  const AlertAction(this.wire);
  @override
  final String wire;
}

enum InstructionMode implements WireEnum {
  order('명령'),
  advise('권고'),
  notice('안내');

  const InstructionMode(this.wire);
  @override
  final String wire;
}

enum Verdict implements WireEnum {
  target('TARGET'),
  maybe('MAYBE'),
  unknown('UNKNOWN'),
  notTarget('NOT_TARGET');

  const Verdict(this.wire);
  @override
  final String wire;
}

/// 선언 순서가 서버 BADGE_ORDER와 같아요.
enum AlertBadge implements WireEnum {
  now('NOW'),
  check('CHECK'),
  info('INFO'),
  notMine('NOT_MINE'),
  past('PAST');

  const AlertBadge(this.wire);
  @override
  final String wire;
}

/// 선언 순서가 서버 RISK_ORDER(낮음→높음)와 같아요.
enum RiskLevel implements WireEnum {
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH');

  const RiskLevel(this.wire);
  @override
  final String wire;
}

enum TravelMode implements WireEnum {
  walk('WALK'),
  car('CAR');

  const TravelMode(this.wire);
  @override
  final String wire;
}

enum SosStatus implements WireEnum {
  sent('SENT'),
  acknowledged('ACKNOWLEDGED'),
  dispatched('DISPATCHED'),
  closed('CLOSED'),
  cancelled('CANCELLED');

  const SosStatus(this.wire);
  @override
  final String wire;

  bool get isFinal => this == closed || this == cancelled;
}

enum Mobility implements WireEnum {
  wheelchair('WHEELCHAIR'),
  walkDifficult('WALK_DIFFICULT'),
  visual('VISUAL'),
  hearing('HEARING'),
  other('OTHER');

  const Mobility(this.wire);
  @override
  final String wire;
}

enum RouteNoticeCode implements WireEnum {
  officialFull('OFFICIAL_FULL'),
  officialUnreachable('OFFICIAL_UNREACHABLE'),
  walkTooFar('WALK_TOO_FAR'),
  noOfficial('NO_OFFICIAL'),
  noSafeRoute('NO_SAFE_ROUTE');

  const RouteNoticeCode(this.wire);
  @override
  final String wire;
}

enum InstructionStatus implements WireEnum {
  active('ACTIVE'),
  superseded('SUPERSEDED');

  const InstructionStatus(this.wire);
  @override
  final String wire;
}

enum AlertStatus implements WireEnum {
  active('ACTIVE'),
  partial('PARTIAL'),
  past('PAST');

  const AlertStatus(this.wire);
  @override
  final String wire;
}

enum TextSource implements WireEnum {
  ai('AI'),
  fallback('FALLBACK');

  const TextSource(this.wire);
  @override
  final String wire;
}

enum DecidedBy implements WireEnum {
  ai('AI'),
  rule('RULE');

  const DecidedBy(this.wire);
  @override
  final String wire;
}

enum RoadKind implements WireEnum {
  closed('CLOSED'),
  congested('CONGESTED');

  const RoadKind(this.wire);
  @override
  final String wire;
}

enum RouteStatus implements WireEnum {
  ok('OK'),
  noSafeRoute('NO_SAFE_ROUTE');

  const RouteStatus(this.wire);
  @override
  final String wire;
}

// ─────────────────────────── 공통 ───────────────────────────

typedef LatLng = ({double lat, double lng});

LatLng _tuple(Object? raw) {
  if (raw is List && raw.length == 2 && raw[0] is num && raw[1] is num) {
    return (lat: (raw[0] as num).toDouble(), lng: (raw[1] as num).toDouble());
  }
  throw FormatException('not a [lat, lng] tuple', raw);
}

List<LatLng> _polyline(Json j, String k) => (j[k] as List? ?? const []).map(_tuple).toList();

class LocalizedText {
  const LocalizedText(this.ko, this.en);
  factory LocalizedText.fromJson(Json j) => LocalizedText(j.str('ko'), j.str('en'));

  final String ko;
  final String en;

  String of(Lang lang) => lang == Lang.ko ? ko : en;
}

class Region {
  const Region({this.sigungu, this.eupmyeon, this.ri});
  factory Region.fromJson(Json j) =>
      Region(sigungu: j.strOrNull('sigungu'), eupmyeon: j.strOrNull('eupmyeon'), ri: j.strOrNull('ri'));

  final String? sigungu;
  final String? eupmyeon;
  final String? ri;

  Json toJson() => {'sigungu': sigungu, 'eupmyeon': eupmyeon, 'ri': ri};
}

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.address,
    required this.lat,
    required this.lng,
    this.note,
  });
  factory Place.fromJson(Json j) => Place(
        id: j.str('id'),
        name: j.str('name'),
        nameEn: j.str('nameEn'),
        address: j.str('address'),
        lat: j.number('lat'),
        lng: j.number('lng'),
        note: j.strOrNull('note'),
      );

  final String id;
  final String name;
  final String nameEn;
  final String address;
  final double lat;
  final double lng;
  final String? note;

  LatLng get point => (lat: lat, lng: lng);

  /// 영어에서도 한글 이름을 함께 써요. 표지판이 한글이라서요 (PROJECT_PLAN §6-6).
  String label(Lang lang) => lang == Lang.ko ? name : '$nameEn ($name)';
}

class Shelter extends Place {
  const Shelter({
    required super.id,
    required super.name,
    required super.nameEn,
    required super.address,
    required super.lat,
    required super.lng,
    super.note,
    this.capacity,
    required this.registered,
  });
  factory Shelter.fromJson(Json j) {
    final p = Place.fromJson(j);
    return Shelter(
      id: p.id,
      name: p.name,
      nameEn: p.nameEn,
      address: p.address,
      lat: p.lat,
      lng: p.lng,
      note: p.note,
      capacity: j.intOrNull('capacity'),
      registered: j.boolean('registered'),
    );
  }

  final int? capacity;
  final bool registered;
}

class Preset {
  const Preset({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.lat,
    required this.lng,
    required this.region,
  });
  factory Preset.fromJson(Json j) => Preset(
        id: j.str('id'),
        name: j.str('name'),
        nameEn: j.str('nameEn'),
        lat: j.number('lat'),
        lng: j.number('lng'),
        region: Region.fromJson(j.obj('region')),
      );

  final String id;
  final String name;
  final String nameEn;
  final double lat;
  final double lng;
  final Region region;

  LatLng get point => (lat: lat, lng: lng);
  String label(Lang lang) => lang == Lang.ko ? name : nameEn;
}

class Target {
  const Target({required this.sigungu, this.eupmyeon, this.ri});
  factory Target.fromJson(Json j) =>
      Target(sigungu: j.str('sigungu'), eupmyeon: j.strOrNull('eupmyeon'), ri: j.strOrNull('ri'));

  final String sigungu;
  final String? eupmyeon;
  final String? ri;

  /// "길안면 묵계리", "길안면", "안동시 전체"
  String label(Lang lang) => switch ((eupmyeon, ri)) {
        (final e?, final r?) => '$e $r',
        (null, final r?) => r,
        (final e?, null) => e,
        (null, null) => lang == Lang.ko ? '$sigungu 전체' : 'All of $sigungu',
      };
}

class RoadControl {
  const RoadControl({required this.id, required this.name, required this.polyline});
  factory RoadControl.fromJson(Json j) =>
      RoadControl(id: j.str('id'), name: j.str('name'), polyline: _polyline(j, 'polyline'));

  final String id;
  final String name;
  final List<LatLng> polyline;
}

class HazardZone {
  const HazardZone({
    required this.id,
    required this.name,
    required this.center,
    required this.radiusM,
    required this.bufferM,
  });
  factory HazardZone.fromJson(Json j) => HazardZone(
        id: j.str('id'),
        name: LocalizedText.fromJson(j.obj('name')),
        center: _tuple(j['center']),
        radiusM: j.number('radiusM'),
        bufferM: j.number('bufferM'),
      );

  final String id;
  final LocalizedText name;
  final LatLng center;
  final double radiusM;
  final double bufferM;
}

class RoadCondition {
  const RoadCondition({required this.id, required this.name, required this.kind, required this.polyline});
  factory RoadCondition.fromJson(Json j) => RoadCondition(
        id: j.str('id'),
        name: LocalizedText.fromJson(j.obj('name')),
        kind: j.wire('kind', RoadKind.values),
        polyline: _polyline(j, 'polyline'),
      );

  final String id;
  final LocalizedText name;
  final RoadKind kind;
  final List<LatLng> polyline;
}

class Occupancy {
  const Occupancy({required this.placeId, required this.current});
  factory Occupancy.fromJson(Json j) => Occupancy(placeId: j.str('placeId'), current: j.integer('current'));

  final String placeId;
  final int current;
}

// ─────────────────────────── 문자 ───────────────────────────

class InstructionView {
  const InstructionView({
    required this.id,
    required this.targets,
    required this.targetGroups,
    required this.action,
    required this.mode,
    this.destination,
    required this.destinationVague,
    this.roadControl,
    required this.evidence,
    required this.status,
    this.supersededByAlertId,
  });
  factory InstructionView.fromJson(Json j) => InstructionView(
        id: j.str('id'),
        targets: j.list('targets', Target.fromJson),
        targetGroups: j.strings('targetGroups'),
        action: j.wire('action', AlertAction.values),
        mode: j.wire('mode', InstructionMode.values),
        destination: j.objOrNull('destination').let(Place.fromJson),
        destinationVague: j.boolean('destinationVague'),
        roadControl: j.objOrNull('roadControl').let(RoadControl.fromJson),
        evidence: j.str('evidence'),
        status: j.wire('status', InstructionStatus.values),
        supersededByAlertId: j.strOrNull('supersededByAlertId'),
      );

  final String id;
  final List<Target> targets;
  final List<String> targetGroups;
  final AlertAction action;
  final InstructionMode mode;
  final Place? destination;
  final bool destinationVague;
  final RoadControl? roadControl;
  final String evidence;
  final InstructionStatus status;
  final String? supersededByAlertId;
}

class ExtractedInstruction {
  const ExtractedInstruction({
    required this.targets,
    required this.targetGroups,
    required this.action,
    required this.mode,
    this.destinationName,
    this.destinationVague = false,
    required this.evidence,
  });
  factory ExtractedInstruction.fromJson(Json j) => ExtractedInstruction(
        targets: j.list('targets', Target.fromJson),
        targetGroups: j.strings('targetGroups'),
        action: j.wire('action', AlertAction.values),
        mode: j.wire('mode', InstructionMode.values),
        destinationName: j.strOrNull('destinationName'),
        destinationVague: j.boolOrNull('destinationVague') ?? false,
        evidence: j.str('evidence'),
      );

  final List<Target> targets;
  final List<String> targetGroups;
  final AlertAction action;
  final InstructionMode mode;
  final String? destinationName;
  final bool destinationVague;
  final String evidence;
}

class Extraction {
  const Extraction({required this.isCorrection, required this.instructions, this.matchesReviewed});
  factory Extraction.fromJson(Json j) => Extraction(
        isCorrection: j.boolean('isCorrection'),
        instructions: j.list('instructions', ExtractedInstruction.fromJson),
        matchesReviewed: j.boolOrNull('matchesReviewed'),
      );

  final bool isCorrection;
  final List<ExtractedInstruction> instructions;
  final bool? matchesReviewed;
}

class InstructionReview {
  InstructionReview.fromJson(Json j)
      : aiIndex = j.intOrNull('aiIndex'),
        reviewedId = j.strOrNull('reviewedId'),
        fields = j.obj('fields').cast<String, String>();

  final int? aiIndex;
  final String? reviewedId;
  final Map<String, String> fields;
}

class ExtractionValidation {
  ExtractionValidation.fromJson(Json j)
      : status = j.str('status'),
        needsReview = j.boolean('needsReview'),
        originalText = j.str('originalText'),
        correctionSignal = j.boolean('correctionSignal'),
        correction = j.str('correction'),
        instructions = j.list('instructions', InstructionReview.fromJson);

  final String status;
  final bool needsReview;
  final String originalText;
  final bool correctionSignal;
  final String correction;
  final List<InstructionReview> instructions;
}

class AlertView {
  const AlertView({
    required this.id,
    required this.sender,
    required this.officialLevel,
    required this.disasterType,
    required this.text,
    required this.isVirtual,
    required this.isCorrection,
    required this.instructions,
    required this.status,
    required this.issuedAt,
    required this.summary,
    required this.summarySource,
    this.extraction,
    this.validation,
  });
  factory AlertView.fromJson(Json j) => AlertView(
        id: j.str('id'),
        sender: j.str('sender'),
        officialLevel: j.wire('officialLevel', OfficialLevel.values),
        disasterType: j.str('disasterType'),
        text: j.str('text'),
        isVirtual: j.boolean('isVirtual'),
        isCorrection: j.boolean('isCorrection'),
        instructions: j.list('instructions', InstructionView.fromJson),
        status: j.wire('status', AlertStatus.values),
        issuedAt: DateTime.parse(j.str('issuedAt')),
        summary: LocalizedText.fromJson(j.obj('summary')),
        summarySource: j.wire('summarySource', TextSource.values),
        extraction: j.objOrNull('extraction').let(Extraction.fromJson),
        validation: j.objOrNull('validation').let(ExtractionValidation.fromJson),
      );

  final String id;
  final String sender;
  final OfficialLevel officialLevel;
  final String disasterType;
  final String text;
  final bool isVirtual;
  final bool isCorrection;
  final List<InstructionView> instructions;
  final AlertStatus status;
  final DateTime issuedAt;
  final LocalizedText summary;
  final TextSource summarySource;
  final Extraction? extraction;
  final ExtractionValidation? validation;
}

class ScenarioState {
  const ScenarioState({
    required this.version,
    this.scenarioTitle,
    required this.stageIndex,
    required this.alerts,
    required this.presets,
    required this.shelters,
    required this.hazards,
    required this.roadConditions,
    required this.occupancies,
  });
  factory ScenarioState.fromJson(Json j) => ScenarioState(
        version: j.integer('version'),
        scenarioTitle: j.strOrNull('scenarioTitle'),
        stageIndex: j.integer('stageIndex'),
        alerts: j.list('alerts', AlertView.fromJson),
        presets: j.list('presets', Preset.fromJson),
        shelters: j.list('shelters', Shelter.fromJson),
        hazards: j.list('hazards', HazardZone.fromJson),
        roadConditions: j.list('roadConditions', RoadCondition.fromJson),
        occupancies: j.list('occupancies', Occupancy.fromJson),
      );

  final int version;
  final String? scenarioTitle;

  /// -1 = 시작 전
  final int stageIndex;

  /// 최신 발령이 앞
  final List<AlertView> alerts;
  final List<Preset> presets;
  final List<Shelter> shelters;
  final List<HazardZone> hazards;
  final List<RoadCondition> roadConditions;
  final List<Occupancy> occupancies;

  bool get started => stageIndex >= 0;
}

// ─────────────────────────── 기기·판정 ───────────────────────────

/// 위치는 프리셋 id 또는 좌표 중 하나. 둘 다 없으면 위치를 보내지 않아요.
sealed class LocationInput {
  const LocationInput();
  Json toJson();
}

final class PresetInput extends LocationInput {
  const PresetInput(this.presetId);
  final String presetId;
  @override
  Json toJson() => {'usePreset': presetId};
}

final class PointInput extends LocationInput {
  const PointInput(this.point);
  final LatLng point;
  @override
  Json toJson() => {'lat': point.lat, 'lng': point.lng};
}

class DeviceRegisterRequest {
  const DeviceRegisterRequest({
    required this.token,
    required this.platform,
    required this.lang,
    required this.riskThreshold,
    this.location,
  });

  final String token;

  /// "android" | "ios"
  final String platform;
  final Lang lang;
  final RiskLevel riskThreshold;
  final LocationInput? location;

  Json toJson() => {
        'token': token,
        'platform': platform,
        'lang': lang.wire,
        'riskThreshold': riskThreshold.wire,
        ...?location?.toJson(),
      };
}

class JudgeCard {
  const JudgeCard({
    required this.alertId,
    required this.badge,
    required this.riskLevel,
    required this.verdict,
    this.instructionId,
    required this.reason,
  });
  factory JudgeCard.fromJson(Json j) => JudgeCard(
        alertId: j.str('alertId'),
        badge: j.wire('badge', AlertBadge.values),
        riskLevel: j.wire('riskLevel', RiskLevel.values),
        verdict: j.wire('verdict', Verdict.values),
        instructionId: j.strOrNull('instructionId'),
        reason: LocalizedText.fromJson(j.obj('reason')),
      );

  final String alertId;
  final AlertBadge badge;
  final RiskLevel riskLevel;
  final Verdict verdict;
  final String? instructionId;
  final LocalizedText reason;
}

class JudgeResponse {
  const JudgeResponse({
    required this.stateVersion,
    required this.region,
    this.basePresetId,
    required this.cards,
    this.primaryAlertId,
  });
  factory JudgeResponse.fromJson(Json j) => JudgeResponse(
        stateVersion: j.integer('stateVersion'),
        region: Region.fromJson(j.obj('region')),
        basePresetId: j.strOrNull('basePresetId'),
        cards: j.list('cards', JudgeCard.fromJson),
        primaryAlertId: j.strOrNull('primaryAlertId'),
      );

  final int stateVersion;
  final Region region;
  final String? basePresetId;

  /// 서버가 BADGE_ORDER → 최신순으로 정렬해 줘요.
  final List<JudgeCard> cards;
  final String? primaryAlertId;
}

// ─────────────────────────── 경로 ───────────────────────────

class RouteRequest {
  const RouteRequest({required this.location, required this.mode, this.retry = false});

  final LocationInput location;
  final TravelMode mode;
  final bool retry;

  Json toJson() => {...location.toJson(), 'mode': mode.wire, if (retry) 'retry': true};
}

class CongestedPart {
  const CongestedPart({required this.polyline, this.speedKmh});
  factory CongestedPart.fromJson(Json j) =>
      CongestedPart(polyline: _polyline(j, 'polyline'), speedKmh: j.numberOrNull('speedKmh'));

  final List<LatLng> polyline;
  final double? speedKmh;
}

class NavRoute {
  const NavRoute({
    required this.id,
    required this.mode,
    required this.placeId,
    required this.distanceM,
    required this.durationMin,
    required this.polyline,
    required this.congested,
    this.hazardClearanceM,
  });
  factory NavRoute.fromJson(Json j) => NavRoute(
        id: j.str('id'),
        mode: j.wire('mode', TravelMode.values),
        placeId: j.str('placeId'),
        distanceM: j.number('distanceM'),
        durationMin: j.integer('durationMin'),
        polyline: _polyline(j, 'polyline'),
        congested: j.list('congested', CongestedPart.fromJson),
        hazardClearanceM: j.numberOrNull('hazardClearanceM'),
      );

  final String id;
  final TravelMode mode;
  final String placeId;
  final double distanceM;
  final int durationMin;
  final List<LatLng> polyline;
  final List<CongestedPart> congested;
  final double? hazardClearanceM;
}

class RouteNotice {
  const RouteNotice({required this.code, required this.text});
  factory RouteNotice.fromJson(Json j) =>
      RouteNotice(code: j.wire('code', RouteNoticeCode.values), text: LocalizedText.fromJson(j.obj('text')));

  final RouteNoticeCode code;
  final LocalizedText text;
}

class RouteResponse {
  const RouteResponse({
    required this.stateVersion,
    required this.status,
    required this.mode,
    this.official,
    this.destination,
    required this.isAlternative,
    required this.notices,
    this.route,
    required this.others,
    required this.reason,
    required this.decidedBy,
    required this.startsInHazard,
  });
  factory RouteResponse.fromJson(Json j) => RouteResponse(
        stateVersion: j.integer('stateVersion'),
        status: j.wire('status', RouteStatus.values),
        mode: j.wire('mode', TravelMode.values),
        official: j.objOrNull('official').let(Place.fromJson),
        destination: j.objOrNull('destination').let(Shelter.fromJson),
        isAlternative: j.boolean('isAlternative'),
        notices: j.list('notices', RouteNotice.fromJson),
        route: j.objOrNull('route').let(NavRoute.fromJson),
        others: j.list('others', NavRoute.fromJson),
        reason: LocalizedText.fromJson(j.obj('reason')),
        decidedBy: j.wire('decidedBy', DecidedBy.values),
        startsInHazard: j.boolean('startsInHazard'),
      );

  final int stateVersion;
  final RouteStatus status;
  final TravelMode mode;
  final Place? official;
  final Shelter? destination;
  final bool isAlternative;
  final List<RouteNotice> notices;
  final NavRoute? route;
  final List<NavRoute> others;
  final LocalizedText reason;

  final DecidedBy decidedBy;
  final bool startsInHazard;
}

// ─────────────────────────── 상담 ───────────────────────────

enum ChatRole implements WireEnum {
  user('user'),
  assistant('assistant');

  const ChatRole(this.wire);
  @override
  final String wire;
}

class ChatMessage {
  const ChatMessage(this.role, this.content);

  final ChatRole role;
  final String content;

  Json toJson() => {'role': role.wire, 'content': content};
}

class ChatRouteContext {
  const ChatRouteContext({
    required this.placeName,
    required this.mode,
    required this.distanceM,
    required this.durationMin,
    required this.isAlternative,
  });

  final String placeName;
  final TravelMode mode;
  final double distanceM;
  final int durationMin;
  final bool isAlternative;

  Json toJson() => {
        'placeName': placeName,
        'mode': mode.wire,
        'distanceM': distanceM,
        'durationMin': durationMin,
        'isAlternative': isAlternative,
      };
}

class ChatRequest {
  const ChatRequest({required this.messages, required this.lang, this.region, this.cards = const [], this.route});

  final List<ChatMessage> messages;
  final Lang lang;
  final Region? region;
  final List<JudgeCard> cards;
  final ChatRouteContext? route;

  Json toJson() => {
        'messages': [for (final m in messages) m.toJson()],
        'lang': lang.wire,
        'context': {
          if (region != null) 'region': region!.toJson(),
          if (cards.isNotEmpty)
            'cards': [
              for (final c in cards) {'alertId': c.alertId, 'badge': c.badge.wire, 'instructionId': c.instructionId},
            ],
          if (route != null) 'route': route!.toJson(),
        },
      };
}

class ChatResponse {
  const ChatResponse({required this.reply, required this.source});
  factory ChatResponse.fromJson(Json j) =>
      ChatResponse(reply: j.str('reply'), source: j.wire('source', TextSource.values));

  final String reply;
  final TextSource source;
}

// ─────────────────────────── SOS ───────────────────────────

class SosProfile {
  const SosProfile({this.name, required this.mobility, this.companions, this.note});
  factory SosProfile.fromJson(Json j) => SosProfile(
        name: j.strOrNull('name'),
        mobility: (j['mobility'] as List? ?? const []).map((e) => parseWire(Mobility.values, e)).toList(),
        companions: j.intOrNull('companions'),
        note: j.strOrNull('note'),
      );

  final String? name;
  final List<Mobility> mobility;
  final int? companions;
  final String? note;

  Json toJson() => {
        if (name != null && name!.isNotEmpty) 'name': name,
        'mobility': [for (final m in mobility) m.wire],
        'companions': ?companions,
        if (note != null && note!.isNotEmpty) 'note': note,
      };
}

class SosCreateRequest {
  const SosCreateRequest({
    required this.clientRequestId,
    required this.lang,
    this.location,
    this.accuracyM,
    this.mode,
    this.destinationPlaceId,
    this.profile,
  });

  final String clientRequestId;
  final Lang lang;
  final LocationInput? location;
  final double? accuracyM;
  final TravelMode? mode;
  final String? destinationPlaceId;
  final SosProfile? profile;

  Json toJson() => {
        'clientRequestId': clientRequestId,
        'lang': lang.wire,
        ...?location?.toJson(),
        'accuracyM': ?accuracyM,
        'mode': ?mode?.wire,
        'destinationPlaceId': ?destinationPlaceId,
        'profile': ?profile?.toJson(),
      };
}

class SosMessage {
  const SosMessage({required this.text, required this.at});
  factory SosMessage.fromJson(Json j) => SosMessage(text: j.str('text'), at: DateTime.parse(j.str('at')));

  final String text;
  final DateTime at;
}

class Agency {
  const Agency({required this.id, required this.name});
  factory Agency.fromJson(Json j) => Agency(id: j.str('id'), name: j.str('name'));

  final String id;
  final String name;
}

class SosView {
  const SosView({
    required this.id,
    required this.status,
    this.lat,
    this.lng,
    required this.region,
    this.profile,
    required this.messages,
    this.agency,
    this.cancelReason,
    required this.createdAt,
  });
  factory SosView.fromJson(Json j) => SosView(
        id: j.str('id'),
        status: j.wire('status', SosStatus.values),
        lat: j.numberOrNull('lat'),
        lng: j.numberOrNull('lng'),
        region: Region.fromJson(j.obj('region')),
        profile: j.objOrNull('profile').let(SosProfile.fromJson),
        messages: j.list('messages', SosMessage.fromJson),
        agency: j.objOrNull('agency').let(Agency.fromJson),
        cancelReason: j.strOrNull('cancelReason'),
        createdAt: DateTime.parse(j.str('createdAt')),
      );

  final String id;
  final SosStatus status;
  final double? lat;
  final double? lng;
  final Region region;
  final SosProfile? profile;
  final List<SosMessage> messages;
  final Agency? agency;
  final String? cancelReason;
  final DateTime createdAt;
}

class SosCreateResponse {
  const SosCreateResponse({required this.sos, required this.accessKey});
  factory SosCreateResponse.fromJson(Json j) =>
      SosCreateResponse(sos: SosView.fromJson(j.obj('sos')), accessKey: j.str('accessKey'));

  final SosView sos;
  final String accessKey;
}

sealed class SosPatch {
  const SosPatch();
  Json toJson();
}

final class SosAddMessage extends SosPatch {
  const SosAddMessage(this.text);
  final String text;
  @override
  Json toJson() => {'action': 'MESSAGE', 'text': text, 'via': 'TEXT'};
}

final class SosCancel extends SosPatch {
  const SosCancel(this.reason);
  final String reason;
  @override
  Json toJson() => {'action': 'CANCEL', 'reason': reason};
}

extension _Let on Json? {
  T? let<T>(T Function(Json) f) => this == null ? null : f(this!);
}
