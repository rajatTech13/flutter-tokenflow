
class TokenStore {
  TokenStore({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  String? accessToken;
  String? refreshToken;
  DateTime? expiresAt;

  int epoch = 0;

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

  void forceExpire() => expiresAt = _now().subtract(const Duration(seconds: 1));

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
