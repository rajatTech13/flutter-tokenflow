/// Result of a login or refresh call, independent of any HTTP library.
class TokenPair {
  const TokenPair({
    required this.access,
    required this.expiresIn,
    this.refresh,
  });

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
        access: json['access_token'] as String,
        expiresIn: json['expires_in'] as int,
        refresh: json['refresh_token'] as String?,
      );

  final String access;

  /// Lifetime of [access] in seconds.
  final int expiresIn;

  /// Present only when the server rotates refresh tokens.
  final String? refresh;
}
