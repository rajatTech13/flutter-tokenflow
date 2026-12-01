
sealed class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

final class SessionExpiredException extends AuthException {
  const SessionExpiredException() : super('Session expired');
}

final class NotSignedInException extends AuthException {
  const NotSignedInException() : super('Not signed in');
}

final class RefreshUnavailableException extends AuthException {
  const RefreshUnavailableException()
      : super(
          'Could not refresh token (network or server problem). '
          'Session kept, try again.',
        );
}
