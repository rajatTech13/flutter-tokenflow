import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'app_log.dart';
import 'auth_exceptions.dart';
import 'token_pair.dart';
import 'token_store.dart';

typedef RefreshCall = Future<TokenPair> Function(String refreshToken);

typedef AuthRequestMatcher = bool Function(RequestOptions options);

bool defaultIsAuthRequest(RequestOptions o) => o.path.startsWith('/auth');

/// What happened when we tried to get a fresh access token.
enum RefreshOutcome {
  ok,
  rejected,
  unavailable,
  notSignedIn,
}

class TokenInterceptor extends Interceptor {
  TokenInterceptor({
    required this.store,
    required this.log,
    required this.refresh,
    required this.retryDio,
    required this.onSessionExpired,
    this.isAuthRequest = defaultIsAuthRequest,
    this.maxRefreshRetries = 2,
    this.retryDelay = const Duration(milliseconds: 400),
    this.refreshTimeout = const Duration(seconds: 10),
    this.jitter = 0.2,
    Random? random,
  }) : _random = random ?? Random();

  final TokenStore store;
  final AppLog log;
  final RefreshCall refresh;

  final Dio retryDio;

  final void Function() onSessionExpired;
  final AuthRequestMatcher isAuthRequest;

  final int maxRefreshRetries;

  final Duration retryDelay;

  Duration refreshTimeout;

  final double jitter;

  final Random _random;


  bool useLock = true;

  static const _sentTokenKey = 'tokenflow.sentToken';
  static const _retriedKey = 'tokenflow.retried';

  Completer<RefreshOutcome>? _refreshCompleter;

  DioException _refreshError(RequestOptions o, RefreshOutcome outcome) {
    switch (outcome) {
      case RefreshOutcome.unavailable:
        return DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
          error: const RefreshUnavailableException(),
        );
      case RefreshOutcome.notSignedIn:
        return DioException(
          requestOptions: o,
          type: DioExceptionType.unknown,
          error: const NotSignedInException(),
        );
      case RefreshOutcome.rejected:
      case RefreshOutcome.ok:
        return DioException(
          requestOptions: o,
          type: DioExceptionType.unknown,
          error: const SessionExpiredException(),
        );
    }
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (isAuthRequest(options)) return handler.next(options);

    if (store.isExpired) {
      log.add('${options.path}: token expired, need refresh');
      final outcome = await _refresh();
      if (outcome != RefreshOutcome.ok) {
        return handler.reject(_refreshError(options, outcome));
      }
      // The caller may have given up while we waited for the refresh.
      if (options.cancelToken?.isCancelled ?? false) {
        log.add('${options.path}: cancelled while waiting for refresh');
        return handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
            error: 'Cancelled while waiting for refresh',
          ),
        );
      }
    }

    final token = store.accessToken;
    if (token == null) {
      return handler.reject(
        _refreshError(options, RefreshOutcome.notSignedIn),
      );
    }
    options.headers['Authorization'] = 'Bearer $token';
    options.extra[_sentTokenKey] = token; // remember which token we used
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    final status = err.response?.statusCode;

    if (isAuthRequest(req)) return handler.next(err);

    if (status == 403) {
      log.add('${req.path}: 403 forbidden, NOT refreshing '
          '(token is fine, permission is missing)');
      return handler.next(err);
    }

    if (status != 401) return handler.next(err);

    if (req.extra[_retriedKey] == true) {
      log.add('${req.path}: still 401, giving up (no loop)');
      return handler.next(err);
    }

    final sent = req.extra[_sentTokenKey];
    final current = store.accessToken;
    if (sent != null &&
        current != null &&
        sent != current &&
        !store.isExpired) {
      log.add('${req.path}: 401 was for an older token, newer one exists, '
          'replaying without refresh');
      return _replay(req, handler);
    }

    log.add('${req.path}: got 401, refreshing then retrying once');
    final outcome = await _refresh();
    if (outcome != RefreshOutcome.ok) {
      return handler.next(_refreshError(req, outcome));
    }
    return _replay(req, handler);
  }

  /// Sends the request again, exactly once, with the current token.
  Future<void> _replay(
    RequestOptions req,
    ErrorInterceptorHandler handler,
  ) async {
    try {
      final data = req.data;
      final retry = req.copyWith(
        // A FormData can be finalized only once, so send a fresh copy.
        data: data is FormData ? data.clone() : data,
        headers: {...req.headers, 'Authorization': 'Bearer ${store.accessToken}'},
        extra: {...req.extra, _retriedKey: true},
      );
      final response = await retryDio.fetch<dynamic>(retry);
      handler.resolve(response);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        log.add('${req.path}: still 401 after refresh, giving up (no loop)');
      }
      handler.next(e);
    }
  }

  Future<RefreshOutcome> _refresh() async {
    if (store.refreshToken == null) {
      log.add('no refresh token: not signed in');
      return RefreshOutcome.notSignedIn;
    }

    // Bug mode: every caller refreshes independently.
    if (!useLock) return _doRefresh();

    // A refresh is already running: wait for its result instead of starting another.
    if (_refreshCompleter != null) {
      log.add('refresh already running, waiting...');
      return _refreshCompleter!.future;
    }

    final completer = _refreshCompleter = Completer<RefreshOutcome>();
    try {
      completer.complete(await _doRefresh());
    } catch (_) {
      completer.complete(RefreshOutcome.unavailable);
    } finally {
      _refreshCompleter = null; // release the lock
    }
    return completer.future;
  }

  Duration _backoff(int attempt) {
    final base = retryDelay.inMilliseconds * (1 << attempt);
    final spread = (base * jitter * (_random.nextDouble() * 2 - 1)).round();
    return Duration(milliseconds: base + spread);
  }

  /// Performs the refresh call with timeout and retries. Never throws.
  Future<RefreshOutcome> _doRefresh() async {
    final epoch = store.epoch;
    final refreshToken = store.refreshToken!;

    for (var attempt = 0;; attempt++) {
      log.add(attempt == 0 ? 'REFRESH started' : 'REFRESH retry #$attempt');
      var failure = '';
      try {
        final pair = await refresh(refreshToken).timeout(refreshTimeout);
        if (store.epoch != epoch) {
          log.add('REFRESH result discarded: session ended meanwhile');
          return RefreshOutcome.notSignedIn;
        }
        store.save(
          access: pair.access,
          expiresIn: pair.expiresIn,
          refresh: pair.refresh, // null if the server does not rotate
        );
        log.add('REFRESH success');
        return RefreshOutcome.ok;
      } on DioException catch (e) {
        if (store.epoch != epoch) {
          log.add('REFRESH result discarded: session ended meanwhile');
          return RefreshOutcome.notSignedIn;
        }
        final code = e.response?.statusCode;
        if (code == 400 || code == 401 || code == 403) {
          log.add('REFRESH rejected by server ($code): session is over, '
              'logging out');
          store.clear();
          onSessionExpired();
          return RefreshOutcome.rejected;
        }
        failure = code == null ? 'no connection' : 'HTTP $code';
      } on TimeoutException {
        if (store.epoch != epoch) {
          log.add('REFRESH result discarded: session ended meanwhile');
          return RefreshOutcome.notSignedIn;
        }
        failure = 'timeout after ${refreshTimeout.inMilliseconds}ms';
      } catch (_) {
        log.add('REFRESH failed: unexpected response. Session kept.');
        return RefreshOutcome.unavailable;
      }

      if (attempt >= maxRefreshRetries) {
        log.add('REFRESH failed after ${attempt + 1} attempts '
            '($failure). Session kept.');
        return RefreshOutcome.unavailable;
      }
      final wait = _backoff(attempt);
      log.add('REFRESH failed ($failure), retrying in ${wait.inMilliseconds}ms');
      await Future.delayed(wait);
    }
  }
}
