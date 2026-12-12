import 'package:material_ui/material_ui.dart';

/// 디자인 토큰: 화면 초안 v28의 CSS 변수를 그대로 옮겼어요.
/// 레드 한 가지와 웜 그레이만 씁니다. 라이트 모드만 지원해요.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.canvas,
    required this.fill,
    required this.surface,
    required this.raised,
    required this.rule,
    required this.text,
    required this.text2,
    required this.muteLine,
    required this.primary,
    required this.primaryText,
    required this.primaryLine,
    required this.primaryTint,
    required this.inkBtn,
    required this.onInkBtn,
    required this.infoBg,
    required this.sos,
    required this.onSos,
    required this.onPrimary,
    required this.onPrimary2,
    required this.onPrimaryBtn,
    required this.holdFill,
    required this.sheetShadow,
    required this.dropShadow,
    required this.scrimLight,
    required this.scrim,
    required this.scrimModal,
  });

  /// 화면 바탕
  final Color canvas;

  /// 배경 위에 놓이는 면: 카드, 위치 알약, 아이콘 버튼, 답변 말풍선
  final Color fill;

  /// 입력칸, 시트, 모달
  final Color surface;

  /// 비선택 버튼·칩 채움(그레이)
  final Color raised;

  /// 구분선
  final Color rule;
  final Color text;
  final Color text2;

  /// 꺼진 토글, 회색 테두리 배지, 입력칸 테두리
  final Color muteLine;

  /// 프라이머리 레드 (#D0121C)
  final Color primary;
  final Color primaryText;
  final Color primaryLine;
  final Color primaryTint;

  /// 평소 버튼(다음, 저장, 동의) 색
  final Color inkBtn;
  final Color onInkBtn;
  final Color infoBg;

  /// SOS 색. 어느 화면에서나 프라이머리 레드 채움 + 흰 글자.
  final Color sos;
  final Color onSos;
  final Color onPrimary;
  final Color onPrimary2;
  final Color onPrimaryBtn;

  /// SOS 길게 누르기 진행 막대
  final Color holdFill;
  final Color sheetShadow;
  final Color dropShadow;
  final Color scrimLight;
  final Color scrim;
  final Color scrimModal;

  /// 라이트 모드만 지원. 레드는 #D0121C 하나(와인색 없음).
  static const light = AppColors(
    canvas: Color(0xFFFFFFFF),
    fill: Color(0xFFFAFAFA),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFF3F3F3),
    rule: Color(0xFFE0DBDA),
    text: Color(0xFF141110),
    text2: Color(0xFF655F5E),
    muteLine: Color(0xFF807A79),
    primary: Color(0xFFD0121C),
    primaryText: Color(0xFFD0121C),
    primaryLine: Color(0xFFD0121C),
    primaryTint: Color(0xFFFFF4F2),
    inkBtn: Color(0xFF141110),
    onInkBtn: Color(0xFFFFFFFF),
    infoBg: Color(0xFFEFECEB),
    sos: Color(0xFFD0121C),
    onSos: Color(0xFFFFFFFF),
    onPrimary: Color(0xFFFFFFFF),
    onPrimary2: Color(0xFFFFF4F2),
    onPrimaryBtn: Color(0xFFD0121C),
    holdFill: Color(0x61141110), // rgba(20,17,16,.38)
    sheetShadow: Color(0x2E141110), // rgba(20,17,16,.18)
    dropShadow: Color(0x33141110), // rgba(20,17,16,.2)
    scrimLight: Color(0x2E141110), // rgba(20,17,16,.18) 위치 드롭다운 뒤
    scrim: Color(0x52141110), // rgba(20,17,16,.32) 휠 시트 뒤
    scrimModal: Color(0x6B141110), // rgba(20,17,16,.42) 원문 모달 뒤
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return t < 0.5 ? this : other;
  }
}

/// 모서리: 카드·시트·넓은 입력칸·선택 목록은 14, 버튼·배지·칩·토글은 알약형(StadiumBorder).
abstract final class AppRadius {
  static const double card = 14;
}

extension AppColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}
