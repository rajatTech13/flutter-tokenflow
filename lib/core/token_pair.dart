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

  final int expiresIn;

  final String? refresh;
}
