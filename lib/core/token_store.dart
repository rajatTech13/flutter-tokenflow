/// In-memory token storage for the demo.
/// In production keep the same API but back it with flutter_secure_storage.
class TokenStore {
  /// [now] can be replaced in tests to control time.
  TokenStore({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  String? accessToken;
  String? refreshToken;
  DateTime? expiresAt;

  /// Incremented every time the session ends (logout or forced logout).
  /// Lets in-flight refreshes detect that they are stale.
  int epoch = 0;

  /// How many times the refresh token was replaced (rotation counter).
  int rotations = 0;

  bool get hasSession => refreshToken != null;

  bool get isExpired => expiresAt == null || _now().isAfter(expiresAt!);

  void save({
    required String access,
    required int expiresIn,
    String? refresh,
  }) {
    accessToken = access;
    // Safety margin so a token never expires mid-request.
    expiresAt = _now().add(Duration(seconds: expiresIn - 3));
    if (refresh != null) {
      if (refreshToken != null && refreshToken != refresh) rotations++;
      refreshToken = refresh;
    }
  }

  /// Demo/test hook: pretend time has passed.
  void forceExpire() => expiresAt = _now().subtract(const Duration(seconds: 1));

  /// Demo/test hook: only the refresh token survived an app restart.
  void dropAccessToken() {
    accessToken = null;
    expiresAt = null;
  }

  void clear() {
    accessToken = null;
    refreshToken = null;
    expiresAt = null;
    rotations = 0;
    epoch++;
  }
}
