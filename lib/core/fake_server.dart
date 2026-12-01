import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'app_log.dart';

/// A fake backend implemented as a Dio HttpClientAdapter.
/// It supports fault injection so every token edge case can be reproduced.
class FakeServer implements HttpClientAdapter {
  FakeServer({
    this.tokenLifetime = 60,
    this.latency = const Duration(milliseconds: 600),
    this.refreshDelay = Duration.zero,
    AppLog? log,
  }) : _log = log ?? AppLog();

  final int tokenLifetime; // seconds
  final Duration latency;
  final AppLog _log;

  /// Extra time the refresh endpoint takes (widens race windows).
  Duration refreshDelay;

  /// Every refresh invalidates the old refresh token and issues a new one.
  /// Re-using an old one is treated as theft: the whole session is revoked.
  bool rotateRefreshTokens = true;

  /// Fault injection: next N refresh calls fail like a dropped connection.
  int failRefreshNetwork = 0;

  /// Fault injection: next N refresh calls answer 503.
  int failRefreshServerError = 0;

  final Map<String, DateTime> _validTokens = {};
  final Set<String> _validRefresh = {};
  final Set<String> _usedRefresh = {};
  int _counter = 0;

  // ---- Counters (used by the scenario checks) ----
  int totalRequests = 0;
  int refreshCalls = 0; // every attempt, including injected failures
  int apiCalls = 0; // protected requests answered with 200
  int unauthorizedCount = 0; // protected requests answered with 401

  /// The server forgets all access tokens (client will get 401).
  void revokeAccessTokens() => _validTokens.clear();

  /// Session ended server-side: expired, revoked, "log out everywhere".
  void revokeAllSessions() {
    _validTokens.clear();
    _validRefresh.clear();
  }

  String _newToken() {
    final t = 'tok_${++_counter}';
    _validTokens[t] = DateTime.now().add(Duration(seconds: tokenLifetime));
    return t;
  }

  String _newRefresh() {
    final r = 'refresh_${++_counter}';
    _validRefresh.add(r);
    return r;
  }

  ResponseBody _json(int status, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    totalRequests++;
    await Future.delayed(latency);
    final path = options.path;

    // ---------------------------------------------------------------- login
    if (path == '/auth/login') {
      final d = options.data as Map;
      if (d['username'] == 'demo' && d['password'] == 'demo123') {
        return _json(200, {
          'access_token': _newToken(),
          'refresh_token': _newRefresh(),
          'expires_in': tokenLifetime,
        });
      }
      return _json(401, {'error': 'Invalid username or password'});
    }

    // --------------------------------------------------------------- logout
    if (path == '/auth/logout') {
      final r = (options.data as Map?)?['refresh_token'];
      _validRefresh.remove(r);
      _log.add('SERVER: refresh token revoked on logout');
      return _json(200, {'ok': true});
    }

    // -------------------------------------------------------------- refresh
    if (path == '/auth/refresh') {
      refreshCalls++;
      _log.add('SERVER: refresh endpoint hit (#$refreshCalls)');
      if (refreshDelay > Duration.zero) await Future.delayed(refreshDelay);

      if (failRefreshNetwork > 0) {
        failRefreshNetwork--;
        _log.add('SERVER: (simulated) connection dropped');
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: 'Simulated network failure',
        );
      }
      if (failRefreshServerError > 0) {
        failRefreshServerError--;
        _log.add('SERVER: (simulated) 503 service unavailable');
        return _json(503, {'error': 'Service unavailable'});
      }

      final r = (options.data as Map)['refresh_token'];

      if (r != null && _usedRefresh.contains(r)) {
        _log.add('SERVER: refresh token REUSE detected, revoking all sessions');
        _validRefresh.clear();
        _validTokens.clear();
        return _json(401, {
          'error': 'Refresh token reuse detected',
          'code': 'reuse_detected',
        });
      }

      if (r == null || !_validRefresh.contains(r)) {
        _log.add('SERVER: refresh token rejected (invalid or revoked)');
        return _json(401, {'error': 'Invalid refresh token'});
      }

      if (rotateRefreshTokens) {
        _validRefresh.remove(r);
        _usedRefresh.add(r);
        return _json(200, {
          'access_token': _newToken(),
          'refresh_token': _newRefresh(),
          'expires_in': tokenLifetime,
        });
      }
      return _json(200, {
        'access_token': _newToken(),
        'expires_in': tokenLifetime,
      });
    }

    // ------------------------------------------------------- protected API
    // A deliberately slow endpoint: its token check happens late, which lets
    // tests create a "401 arrives after someone else already refreshed" case.
    if (path.startsWith('/api/slow')) {
      await Future.delayed(const Duration(milliseconds: 200));
    }

    final auth = options.headers['Authorization']?.toString() ?? '';
    final token = auth.replaceFirst('Bearer ', '');
    final exp = _validTokens[token];
    if (exp == null || DateTime.now().isAfter(exp)) {
      unauthorizedCount++;
      return _json(401, {'error': 'Token expired'});
    }

    // Valid token, but the user has no permission.
    if (path.startsWith('/api/admin')) {
      return _json(403, {'error': 'Forbidden'});
    }

    // A broken endpoint that always answers 401 (tests retry-loop protection).
    if (path == '/api/broken') {
      unauthorizedCount++;
      return _json(401, {'error': 'Unauthorized (broken endpoint)'});
    }

    apiCalls++;

    if (path == '/api/profile') {
      return _json(200, {
        'name': 'Demo User',
        'email': 'demo@tokenflow.dev',
        'account': '\u2022\u2022\u2022\u2022 4821',
        'plan': 'Premium',
        'balance': 48250.75,
      });
    }

    return _json(200, {'path': path, 'data': 'Secret data for $path'});
  }

  @override
  void close({bool force = false}) {}
}
