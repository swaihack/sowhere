import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api.dart';
import '../api/contracts.dart';
import '../api/json.dart';

/// 만든 SOS를 다시 찾는 데 필요한 값. 앱을 다시 켜도 이어서 조회하려고 저장해요.
class SosRef {
  const SosRef({required this.id, required this.accessKey, required this.clientRequestId});

  static SosRef? fromJson(Json? j) {
    if (j == null) return null;
    try {
      return SosRef(id: j.str('id'), accessKey: j.str('accessKey'), clientRequestId: j.str('clientRequestId'));
    } on FormatException {
      return null;
    }
  }

  final String id;
  final String accessKey;
  final String clientRequestId;

  Json toJson() => {'id': id, 'accessKey': accessKey, 'clientRequestId': clientRequestId};
}

sealed class SosState {
  const SosState();
}

final class SosIdle extends SosState {
  const SosIdle();
}

final class SosSending extends SosState {
  const SosSending(this.request);
  final SosCreateRequest request;
}

/// 전송 실패. 다시 보낼 때 같은 clientRequestId를 써서 서버가 중복으로 만들지 않아요.
final class SosUnsent extends SosState {
  const SosUnsent(this.request, this.error);
  final SosCreateRequest request;
  final ApiException error;
}

/// 앱을 다시 켜서 저장한 SOS를 조회하는 중
final class SosRestoring extends SosState {
  const SosRestoring(this.ref);
  final SosRef ref;
}

final class SosLive extends SosState {
  const SosLive(this.ref, this.view);
  final SosRef ref;
  final SosView view;
}

/// CLOSED 또는 CANCELLED
final class SosEnded extends SosState {
  const SosEnded(this.view);
  final SosView view;
}

/// 조회가 404: 시연이 초기화돼 기록이 지워졌어요.
final class SosReset extends SosState {
  const SosReset();
}

class SosSession extends ChangeNotifier {
  SosSession({required this.api, required this.persist, this.pollEvery = const Duration(seconds: 3)});

  final SowhereApi api;
  final void Function(SosRef?) persist;
  final Duration pollEvery;

  SosState _state = const SosIdle();
  SosState get state => _state;

  /// 전송 전에 적은 현장 설명. 만든 직후 MESSAGE로 보내요.
  String? _firstMessage;

  /// 보내지 못한 설명. 화면에서 다시 보낼 수 있어요.
  String? unsentMessage;
  Timer? _timer;
  Timer? _retryTimer;
  bool _polling = false;
  bool _disposed = false;

  bool get isOpen => _state is! SosIdle;

  Future<void> send(SosCreateRequest req, {String? firstMessage}) async {
    if (_state is SosSending || _state is SosLive || _state is SosRestoring) return;
    _firstMessage = (firstMessage?.trim().isEmpty ?? true) ? null : firstMessage!.trim();
    _set(SosSending(req));
    try {
      final res = await api.sosCreate(req);
      if (_disposed) return;
      final ref = SosRef(id: res.sos.id, accessKey: res.accessKey, clientRequestId: req.clientRequestId);
      persist(ref);
      _accept(ref, res.sos);
      _startPolling(ref);
      final msg = _firstMessage;
      _firstMessage = null;
      if (msg != null && !await addMessage(msg)) unsentMessage = msg;
      _notify();
    } on ApiException catch (e) {
      _set(SosUnsent(req, e));
      // 같은 clientRequestId라 서버가 중복을 막아요 (PROJECT_PLAN §5-5). 잘못된 요청은 다시 보내도 같아요.
      if (e.failure != ApiFailure.badRequest) {
        _retryTimer?.cancel();
        _retryTimer = Timer(pollEvery, retry);
      }
    }
  }

  Future<void> retry() async {
    if (_state case SosUnsent(:final request)) await send(request, firstMessage: _firstMessage);
  }

  void restore(SosRef ref) {
    _set(SosRestoring(ref));
    _startPolling(ref);
    _poll(ref);
  }

  Future<bool> addMessage(String text) async {
    final ref = _ref;
    final t = text.trim();
    if (ref == null || t.isEmpty) return false;
    try {
      _accept(ref, await api.sosPatch(ref.id, ref.accessKey, SosAddMessage(t)));
      if (unsentMessage == t) unsentMessage = null;
      _notify();
      return true;
    } on ApiException catch (e) {
      _onPollError(e);
      return false;
    }
  }

  Future<bool> cancel(String reason) async {
    final ref = _ref;
    if (ref == null || reason.trim().isEmpty) return false;
    try {
      _accept(ref, await api.sosPatch(ref.id, ref.accessKey, SosCancel(reason.trim())));
      return true;
    } on ApiException catch (e) {
      _onPollError(e);
      return false;
    }
  }

  /// 끝났거나 초기화됐거나 보내기를 그만둔 뒤 새 SOS를 보낼 수 있게 해요.
  void dismiss() {
    if (_state is SosLive || _state is SosSending || _state is SosRestoring) return;
    _retryTimer?.cancel();
    unsentMessage = null;
    _firstMessage = null;
    _set(const SosIdle());
  }

  /// 서버가 SOS 기록을 지웠을 때(START·RESET) 보내는 중이 아니면 처음 상태로 돌아가요.
  void forget() {
    if (_state is SosSending) return;
    _retryTimer?.cancel();
    _stop();
    unsentMessage = null;
    _firstMessage = null;
    _set(const SosIdle());
  }

  SosRef? get _ref => switch (_state) {
        SosLive(:final ref) || SosRestoring(:final ref) => ref,
        _ => null,
      };

  void _startPolling(SosRef ref) {
    _timer?.cancel();
    _timer = Timer.periodic(pollEvery, (_) => _poll(ref));
  }

  Future<void> _poll(SosRef ref) async {
    if (_polling) return;
    _polling = true;
    try {
      final view = await api.sosGet(ref.id, ref.accessKey);
      if (_ref?.id == ref.id) _accept(ref, view);
    } on ApiException catch (e) {
      _onPollError(e);
    } finally {
      _polling = false;
    }
  }

  void _accept(SosRef ref, SosView view) {
    if (view.status.isFinal) {
      _stop();
      _set(SosEnded(view));
    } else {
      _set(SosLive(ref, view));
    }
  }

  /// 네트워크 오류는 다음 조회에서 다시 시도해요. 404만 초기화로 봐요.
  void _onPollError(ApiException e) {
    if (e.failure != ApiFailure.notFound) return;
    _stop();
    _set(const SosReset());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    persist(null);
  }

  void _set(SosState s) {
    _state = s;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
