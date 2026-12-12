/// 빌드 때 --dart-define 으로 바꿀 수 있는 값.
abstract final class Config {
  static const baseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'https://irrationalistic-audrie-radioscopical.ngrok-free.dev',
  );

  /// MAP=vector 면 카카오 지도를 건너뛰고 앱이 직접 그린 지도만 써요.
  static const forceVectorMap = String.fromEnvironment('MAP') == 'vector';

  static const requestTimeout = Duration(seconds: 15);

  /// 서버 경로 탐색 제한이 12초라 여유를 둬요 (API_SPEC §3-5).
  static const routeTimeout = Duration(seconds: 20);
}
