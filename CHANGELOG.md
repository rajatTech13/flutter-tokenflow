# Changelog

## 1.3.0
- Interceptor decoupled from the backend: `RefreshCall` callback, `isAuthRequest` matcher, `TokenPair`
- Typed auth failures (`SessionExpiredException`, `NotSignedInException`, `RefreshUnavailableException`)
- Late 401 for an already-replaced token is replayed without another refresh
- Multipart (`FormData`) bodies are cloned before replay
- Refresh timeout and jittered exponential backoff
- Injectable clock in `TokenStore`
- 3 new scenarios (24 total), architecture document

## 1.2.0
- Scenario Lab: 21 token scenarios (basics, expiry, concurrency, failures, security), runnable in the app and as unit tests
- Transient refresh failures (offline, 5xx) retry with exponential backoff and keep the session
- Only auth rejections (400/401/403 from the refresh endpoint) log the user out
- Stale refresh results are discarded after logout (session epoch)
- Cancelled requests no longer disturb the shared refresh
- 403 never triggers a refresh; 401 replay is limited to one retry
- Server-side logout (refresh token revocation) and refresh token reuse detection in the fake server
- Token inspector card

## 1.1.0
- Login screen and account dashboard (profile, balance)
- Parallel request count selector and "Call once"
- Lock ON/OFF and refresh-token-rotation switches

## 1.0.0
- Proactive token expiry check, 401 retry, single-flight refresh
