// HTTP + WebSocket client for the dashboard server (backend/dashboard/server.ts).
// Mutations are `POST /api/<action>` answering `{ok, result}` or `{ok:false, error}`.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(String baseUrl, {this.token = ''}) : base = Uri.parse(baseUrl.replaceAll(RegExp(r'/+$'), ''));

  final Uri base;
  final String token;
  final http.Client _http = http.Client();

  Map<String, String> get _headers => {'Content-Type': 'application/json', if (token.isNotEmpty) 'Authorization': 'Bearer $token'};

  Uri url(String path, [Map<String, Object?>? query]) {
    final q = <String, List<String>>{};
    query?.forEach((k, v) {
      if (v == null) return;
      q[k] = v is List ? [for (final x in v) '$x'] : ['$v'];
    });
    if (token.isNotEmpty) q['token'] = [token];
    return base.replace(path: '${base.path}$path', queryParameters: q.isEmpty ? null : q);
  }

  /// A file URL that also works outside this client (browser, web view): the token rides in the query.
  Uri fsUrl(String op, String sessionId, Map<String, Object?> params) => url('/api/fs/$op', {'session_id': sessionId, ...params});

  Future<dynamic> _decode(http.Response res) async {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = {'ok': false, 'error': 'HTTP ${res.statusCode}'};
    }
    if (res.statusCode >= 400 || (data is Map && data['ok'] == false)) {
      throw ApiException(data is Map ? '${data['error'] ?? 'HTTP ${res.statusCode}'}' : 'HTTP ${res.statusCode}', res.statusCode);
    }
    return data is Map && data.containsKey('result') ? data['result'] : data;
  }

  /// POST a control action with a JSON body.
  Future<dynamic> post(String action, [Json body = const {}]) async {
    try {
      final res = await _http.post(url('/api/$action'), headers: _headers, body: jsonEncode(body)).timeout(const Duration(minutes: 3));
      return await _decode(res);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Dashboard server unreachable');
    }
  }

  Future<dynamic> get(String path, [Map<String, Object?>? query]) async {
    try {
      final res = await _http.get(url(path, query), headers: _headers).timeout(const Duration(seconds: 60));
      return await _decode(res);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Dashboard server unreachable');
    }
  }

  Future<String> getText(Uri u) async {
    final res = await _http.get(u, headers: _headers).timeout(const Duration(seconds: 60));
    if (res.statusCode >= 400) {
      try {
        throw ApiException('${jsonDecode(res.body)['error']}', res.statusCode);
      } on FormatException {
        throw ApiException('HTTP ${res.statusCode}', res.statusCode);
      }
    }
    return utf8.decode(res.bodyBytes, allowMalformed: true);
  }

  Future<List<int>> getBytes(Uri u) async {
    final res = await _http.get(u, headers: _headers).timeout(const Duration(seconds: 60));
    if (res.statusCode >= 400) throw ApiException('HTTP ${res.statusCode}', res.statusCode);
    return res.bodyBytes;
  }

  /// Is a dashboard server answering here?
  Future<bool> ping() async {
    try {
      final res = await _http.get(url('/api/broker'), headers: _headers).timeout(const Duration(seconds: 3));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  WebSocketChannel openSocket() {
    final ws = url('/ws').replace(scheme: base.scheme == 'https' ? 'wss' : 'ws');
    return WebSocketChannel.connect(ws);
  }

  void close() => _http.close();
}
