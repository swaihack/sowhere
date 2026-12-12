import 'package:flutter/foundation.dart';

import '../api/api.dart';
import '../api/contracts.dart';
import 'app_store.dart';

sealed class RouteState {
  const RouteState();
}

/// 찾는 중. 다시 찾기라면 이전 결과를 회색으로 남겨 둬요.
final class RouteSearching extends RouteState {
  const RouteSearching([this.previous]);
  final RouteResponse? previous;
}

final class RouteFound extends RouteState {
  const RouteFound(this.res);
  final RouteResponse res;
}

/// 위험 구역을 피하는 길이 없어요. 경로선 없이 공식 집결지, 119, SOS만 보여 줘요 (API_SPEC §7-8).
final class RouteNoSafe extends RouteState {
  const RouteNoSafe(this.res);
  final RouteResponse res;
}

final class RouteNoLocation extends RouteState {
  const RouteNoLocation();
}

final class RouteFailed extends RouteState {
  const RouteFailed(this.error);
  final ApiException error;
}

/// 경로 화면 하나가 가진 탐색. 화면을 닫으면 같이 사라져요.
/// 새 문자가 와도 스스로 다시 찾지 않아요. 사용자가 "다시 찾기"를 눌러야 해요 (API_SPEC §7-7).
class RouteSession extends ChangeNotifier {
  RouteSession({required this.store, required this.mode});

  final AppStore store;
  final TravelMode mode;

  RouteState _state = const RouteSearching();
  RouteState get state => _state;
  int _seq = 0;
  bool _disposed = false;

  RouteResponse? get result => switch (_state) {
        RouteFound(:final res) || RouteNoSafe(:final res) => res,
        RouteSearching(:final previous) => previous,
        _ => null,
      };

  /// 결과를 계산한 뒤 시나리오가 바뀌었으면 이전 경로예요.
  bool get stale {
    final r = result;
    final v = store.scenario?.version;
    return r != null && v != null && r.stateVersion != v;
  }

  Future<void> search({bool retry = false}) async {
    final location = store.location.input;
    if (location == null) {
      _set(const RouteNoLocation());
      return;
    }
    final seq = ++_seq;
    _set(RouteSearching(result));
    try {
      final res = await store.api.route(RouteRequest(location: location, mode: mode, retry: retry));
      if (_disposed || seq != _seq) return;
      store.rememberRoute(res);
      _set(res.status == RouteStatus.ok && res.route != null ? RouteFound(res) : RouteNoSafe(res));
    } on ApiException catch (e) {
      if (_disposed || seq != _seq) return;
      _set(RouteFailed(e));
    }
  }

  void _set(RouteState s) {
    _state = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
