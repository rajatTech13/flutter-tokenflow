# TokenFlow

> **5 requests. 1 refresh. Zero race conditions.**

[![CI](https://github.com/rajatTech13/flutter-tokenflow/actions/workflows/ci.yml/badge.svg)](https://github.com/rajatTech13/flutter-tokenflow/actions)
![Flutter](https://img.shields.io/badge/Flutter-3.x-blue)
![License](https://img.shields.io/badge/license-MIT-green)

Production-style **access token expiry and auto-refresh** for Flutter, built with a Dio interceptor and a **single-flight `Completer` lock**. Runs entirely on a built-in fake server, so you can clone it and try it in two minutes.

## UI preview

*Design previews, not device screenshots.*

| Login | Dashboard | Bug: logged out |
|:---:|:---:|:---:|
| <img src="docs/ui-preview/preview-01-login.png" width="220" alt="Login screen"> | <img src="docs/ui-preview/preview-02-dashboard.png" width="220" alt="Dashboard with token countdown"> | <img src="docs/ui-preview/preview-03-bug-logged-out.png" width="220" alt="Logged out after refresh race"> |

| Fix: 1 refresh | Scenario Lab | Scenario details |
|:---:|:---:|:---:|
| <img src="docs/ui-preview/preview-04-fix-one-refresh.png" width="220" alt="Parallel requests sharing one refresh"> | <img src="docs/ui-preview/preview-05-scenario-lab.png" width="220" alt="Scenario Lab"> | <img src="docs/ui-preview/preview-06-scenario-details.png" width="220" alt="Scenario checks and log"> |

## The problem

When an access token expires and several API calls fire at the same moment, a naive app calls the refresh endpoint once per request. With **refresh-token rotation** the second refresh uses an already-invalidated token, fails, and the user is logged out for no reason.

## The solution

| Mechanism | What it does |
|---|---|
| **Proactive expiry check** | Before each request, if the token is expired, refresh first |
| **401 retry (once)** | If the server rejects the token anyway, refresh and replay the request one time |
| **Completer lock** | The first request starts the refresh; every other request awaits the same `Future` |

```mermaid
flowchart LR
    A[Request] --> B{Token expired?}
    B -- No --> F[Send request]
    B -- Yes --> C{Refresh running?}
    C -- Yes --> D[Await same Completer]
    C -- No --> E[Start refresh, take lock]
    E --> D
    D --> F
    F --> G{401?}
    G -- Yes, first time --> E
    G -- No --> H[Done]
```

## Try the bug yourself

The playground has two switches:

| Switch | Effect |
|---|---|
| **Single-flight lock** | OFF reproduces the bug: every parallel request refreshes on its own |
| **Server rotates refresh tokens** | ON makes the server kill a refresh token after one use (realistic) |

Set lock **OFF** + rotation **ON**, tap **Expire token**, then **Hit 5 in parallel**.
The first refresh wins, the rest are rejected, and you are logged out.
Switch the lock **ON** and repeat: 5 requests, 1 refresh, still logged in.

## Scenario Lab: every token case

The **Scenario Lab** tab runs 24 scenarios, each on an isolated fake server, and shows
the problem, how it is handled, the expected result, live checks and a log.
The same scenarios run as unit tests (`flutter test`).

| Group | Cases |
|---|---|
| Basics | valid token, not signed in, wrong password |
| Expiry and refresh | proactive refresh, server rejects a valid-looking token, app restart (cold start), refresh token rotation |
| Concurrency | parallel requests (5 and 20), parallel 401s, parallel requests when refresh is rejected, late 401 after someone already refreshed, cancel while waiting, logout during refresh |
| Failures | network blip, offline, 503 from auth server, refresh hangs (timeout), multipart replay, refresh token expired or revoked, 403 forbidden, still 401 after refresh |
| Security | stolen refresh token replay, anti-pattern demo without the lock |

Not covered (out of scope for a fake-server demo): persistence in secure storage across
real restarts, token claims and clock-skew correction, and multi-isolate coordination.

## Design

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the request lifecycle, the
failure classification table, design decisions with trade-offs, and known limitations.

The interceptor is backend-agnostic: you give it a `RefreshCall` callback and an
`isAuthRequest` matcher, and it does the rest.

```dart
TokenInterceptor(
  store: store,
  log: log,
  refresh: (refreshToken) async { /* call your endpoint, return a TokenPair */ },
  retryDio: Dio(),
  onSessionExpired: () { /* navigate to login */ },
);
```

## Features

- Login screen and account dashboard (profile + balance)
- Parallel (3 / 5 / 10 / 20) or single request mode
- Dio interceptor architecture with injectable dependencies
- Safety margin so tokens never expire mid-request
- Refresh failure clears the session and notifies the UI
- No infinite retry loops (`retried` flag + separate Dio for refresh)
- Live in-app log and countdown
- Unit tests, including the concurrency guarantee

## Run it

```bash
flutter pub get
flutter run
```

Log in with `demo` / `demo123`, tap **Expire token**, then **Hit 5 in parallel**.
With the lock on, the result shows 5 requests and 1 refresh.

## Test it

```bash
flutter test
```

The key test fires five concurrent requests with an expired token and asserts `refreshCalls == 1`.

## Project structure

```
lib/
├── main.dart
├── home_page.dart              # account dashboard + playground
├── login_view.dart
├── scenarios/                  # scenario definitions (shared by app and tests)
├── ui/widgets.dart             # shared UI components
├── ui/scenario_lab.dart        # Scenario Lab screen
└── core/
    ├── api_client.dart         # wires Dio + interceptor + fake server
    ├── token_interceptor.dart  # expiry check, 401 retry, Completer lock
    ├── token_store.dart        # token + expiry storage
    ├── fake_server.dart        # in-app backend (HttpClientAdapter)
    └── app_log.dart
test/
├── token_interceptor_test.dart
└── scenarios_test.dart
```

## Trade-offs and what I'd do in production

- **Storage:** swap the in-memory `TokenStore` for `flutter_secure_storage` (same API).
- **Backend:** replace `FakeServer` with the real proxy and set `baseUrl`.
- **Logging:** never log `Authorization` headers or tokens.
- **TLS:** use certificate pinning for sensitive APIs and never ship `badCertificateCallback => true`.
- **Clock skew:** the 401 retry covers cases where device and server clocks disagree.
- **Multi-isolate apps:** the lock is per isolate; background isolates need their own coordination.

## Author

Built by Rajat Kumar, Flutter developer with 7 years of experience in mobile apps.

## License

MIT
