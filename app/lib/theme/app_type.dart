import 'package:material_ui/material_ui.dart';

/// 글자 단계: 22 / 19 / 15 / 13 / 12, 굵기는 400·600·700만.
/// 폰트 파일(assets/fonts)이 없으면 Flutter 기본 폰트로 떨어져요.
abstract final class AppType {
  static const head = 'Paperlogy';
  static const body = 'Pretendard';
  static const _fallback = <String>['Pretendard', 'Apple SD Gothic Neo', 'Noto Sans KR'];

  /// 화면 제목, 대피 장소 이름 (페이퍼로지 600, 대피 장소만 700)
  static const title = TextStyle(
    fontFamily: head,
    fontFamilyFallback: _fallback,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.22,
  );

  /// 상태 제목 (페이퍼로지 600)
  /// 홈 대피 카드의 장소 이름. 이 자리만 한 단계 더 커요(28 / 700).
  static const nowTitle = TextStyle(
    fontFamily: head,
    fontFamilyFallback: _fallback,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.25,
    letterSpacing: -0.56,
  );

  static const heading = TextStyle(
    fontFamily: head,
    fontFamilyFallback: _fallback,
    fontSize: 19,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: -0.1,
  );

  /// 본문, 목록 (프리텐다드 400)
  static const text = TextStyle(
    fontFamily: body,
    fontFamilyFallback: _fallback,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.55,
  );

  /// 보조 설명
  static const sub = TextStyle(
    fontFamily: body,
    fontFamilyFallback: _fallback,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  /// 항목 이름
  static const label = TextStyle(
    fontFamily: body,
    fontFamilyFallback: _fallback,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );

  /// 배지
  static const tag = TextStyle(
    fontFamily: body,
    fontFamilyFallback: _fallback,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  /// 버튼 16px 600
  static const button = TextStyle(
    fontFamily: body,
    fontFamilyFallback: _fallback,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );

  /// 입력칸 16px (iOS 확대 방지 크기와 맞춤)
  static const input = TextStyle(
    fontFamily: body,
    fontFamilyFallback: _fallback,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );
}
