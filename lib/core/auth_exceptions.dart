/// Typed reasons a request failed because of authentication.
/// They travel inside `DioException.error`, so callers can write:
///
///     if (e.error is SessionExpiredException) { ...go to login... }
sealed class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The server ended the session. The user must sign in again.
final class SessionExpiredException extends AuthException {
  const SessionExpiredException() : super('Session expired');
}

/// There is no session on this device.
final class NotSignedInException extends AuthException {
  const NotSignedInException() : super('Not signed in');
}

/// Network or server trouble while refreshing. The session is still valid.
final class RefreshUnavailableException extends AuthException {
  const RefreshUnavailableException()
      : super(
          'Could not refresh token (network or server problem). '
          'Session kept, try again.',
        );
}
