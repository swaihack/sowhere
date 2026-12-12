import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../config.dart';
import 'api.dart';
import 'contracts.dart';
import 'json.dart';

/// ngrok 무료 도메인은 이 헤더가 없으면 경고 HTML을 돌려줘요 (API_SPEC §0).
const ngrokHeaders = {'ngrok-skip-browser-warning': 'true'};

class HttpApi implements SowhereApi {
  HttpApi({required this.baseUrl, http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final _live = StreamController<LiveEvent>.broadcast();
  io.Socket? _socket;

  @override
  Stream<LiveEvent> get live => _live.stream;

  @override
  void connect() {
    if (_socket != null) return;
    final socket = io.io(
      baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setExtraHeaders(ngrokHeaders)
          .enableReconnection()
          .disableAutoConnect()
          .build(),
    );
    socket
      ..onConnect((_) => _live.add(const LiveConnected()))
      ..onDisconnect((_) => _live.add(const LiveDisconnected()))
      ..on('scenario:update', (data) {
        try {
          _live.add(LiveScenario(ScenarioState.fromJson(asJson(data))));
        } on Object catch (e) {
          // 계약이 어긋난 상태 하나 때문에 소켓 전체를 끊지 않아요.
          _live.addError(ApiException(ApiFailure.contract, '$e'));
        }
      })
      ..connect();
    _socket = socket;
  }

  @override
  void dispose() {
    _socket?.dispose();
    _socket = null;
    _live.close();
    _client.close();
  }

  @override
  Future<ScenarioState> scenario() => _send('GET', '/api/scenario', parse: ScenarioState.fromJson);

  @override
  Future<void> registerDevice(DeviceRegisterRequest req) =>
      _send('POST', '/api/devices', body: req.toJson(), parse: (_) {});

  @override
  Future<JudgeResponse> judge(LocationInput location) =>
      _send('POST', '/api/judge', body: location.toJson(), parse: JudgeResponse.fromJson);

  @override
  Future<RouteResponse> route(RouteRequest req) => _send(
        'POST',
        '/api/routes',
        body: req.toJson(),
        parse: RouteResponse.fromJson,
        timeout: Config.routeTimeout,
      );

  @override
  Future<ChatResponse> chat(ChatRequest req) =>
      _send('POST', '/api/chat', body: req.toJson(), parse: ChatResponse.fromJson);

  @override
  Future<SosCreateResponse> sosCreate(SosCreateRequest req) =>
      _send('POST', '/api/sos', body: req.toJson(), parse: SosCreateResponse.fromJson);

  @override
  Future<SosView> sosGet(String id, String accessKey) => _send(
        'GET',
        '/api/sos/${Uri.encodeComponent(id)}',
        headers: {'x-sos-key': accessKey},
        parse: (j) => SosView.fromJson(j.obj('sos')),
      );

  @override
  Future<SosView> sosPatch(String id, String accessKey, SosPatch patch) => _send(
        'PATCH',
        '/api/sos/${Uri.encodeComponent(id)}',
        headers: {'x-sos-key': accessKey},
        body: patch.toJson(),
        parse: (j) => SosView.fromJson(j.obj('sos')),
      );

  Future<T> _send<T>(
    String method,
    String path, {
    Json? body,
    Map<String, String> headers = const {},
    required T Function(Json) parse,
    Duration timeout = Config.requestTimeout,
  }) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll({...ngrokHeaders, ...headers});
    if (body != null) {
      req.headers['content-type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(timeout));
    } on Object catch (e) {
      debugPrint('[api] $method $path network: $e');
      throw ApiException(ApiFailure.network, '$e');
    }
    if (res.statusCode >= 400) {
      throw ApiException(switch (res.statusCode) {
        404 => ApiFailure.notFound,
        409 => ApiFailure.conflict,
        400 || 401 => ApiFailure.badRequest,
        _ => ApiFailure.server,
      }, '${res.statusCode} ${_errorMessage(res)}');
    }
    try {
      return parse(asJson(jsonDecode(utf8.decode(res.bodyBytes))));
    } on Object catch (e) {
      throw ApiException(ApiFailure.contract, '$method $path: $e');
    }
  }

  static String _errorMessage(http.Response res) {
    try {
      return asJson(asJson(jsonDecode(utf8.decode(res.bodyBytes)))['error']).str('message');
    } on Object {
      return '';
    }
  }
}
