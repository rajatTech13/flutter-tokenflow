import 'package:dio/dio.dart';
import 'app_log.dart';
import 'fake_server.dart';
import 'token_interceptor.dart';
import 'token_pair.dart';
import 'token_store.dart';

class ApiClient {
  ApiClient({
    FakeServer? server,
    TokenStore? store,
    AppLog? log,
    int maxRefreshRetries = 2,
    Duration refreshRetryDelay = const Duration(milliseconds: 400),
  })  : log = log ?? AppLog(),
        store = store ?? TokenStore() {
    this.server = server ?? FakeServer(log: this.log);

    dio.httpClientAdapter = this.server;
    refreshDio.httpClientAdapter = this.server;
    retryDio.httpClientAdapter = this.server;

    _interceptor = TokenInterceptor(
      store: this.store,
      log: this.log,
      refresh: _callRefreshEndpoint,
      retryDio: retryDio,
      onSessionExpired: () => onSessionExpired?.call(),
      maxRefreshRetries: maxRefreshRetries,
      retryDelay: refreshRetryDelay,
    );
    dio.interceptors.add(_interceptor);
  }

  final AppLog log;
  final TokenStore store;
  late final FakeServer server;
  late final TokenInterceptor _interceptor;

  final Dio dio = Dio(BaseOptions(baseUrl: 'https://fake.api'));
  final Dio refreshDio = Dio(BaseOptions(baseUrl: 'https://fake.api'));
  final Dio retryDio = Dio(BaseOptions(baseUrl: 'https://fake.api'));

  /// Set by the UI so it can react when the session dies.
  void Function()? onSessionExpired;

  /// Single-flight lock on/off (off = reproduces the race condition).
  bool get useLock => _interceptor.useLock;
  set useLock(bool v) => _interceptor.useLock = v;

  /// Upper bound for a single refresh attempt.
  Duration get refreshTimeout => _interceptor.refreshTimeout;
  set refreshTimeout(Duration v) => _interceptor.refreshTimeout = v;

  /// The only place that knows the refresh URL and JSON shape.
  Future<TokenPair> _callRefreshEndpoint(String refreshToken) async {
    final res = await refreshDio.post<Map<String, dynamic>>(
      '/auth/refresh',
      data: {'refresh_token': refreshToken},
    );
    return TokenPair.fromJson(res.data!);
  }

  Future<void> login(String username, String password) async {
    final res = await refreshDio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'username': username, 'password': password},
    );
    final pair = TokenPair.fromJson(res.data!);
    store.save(
      access: pair.access,
      expiresIn: pair.expiresIn,
      refresh: pair.refresh,
    );
    log.add('LOGIN ok, token valid ${pair.expiresIn}s');
  }

  Future<Map<String, dynamic>> fetchProfile() async {
    final res = await dio.get<Map<String, dynamic>>('/api/profile');
    return res.data!;
  }

  /// Signs out locally FIRST (never blocked by the network), then tells the
  /// server to revoke the refresh token on a best-effort basis.
  Future<void> logout() async {
    final refresh = store.refreshToken;
    store.clear();
    log.add('Logged out');
    if (refresh == null) return;
    try {
      await refreshDio.post<void>(
        '/auth/logout',
        data: {'refresh_token': refresh},
      );
    } catch (_) {
      log.add('Server logout failed (ignored, already signed out locally)');
    }
  }

  /// Demo helper: only the refresh token survives an app restart.
  void simulateAppRestart() {
    store.dropAccessToken();
    log.add('App restarted: only the refresh token survived');
  }
}
