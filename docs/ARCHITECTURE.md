# TokenFlow architecture

## Goal
A small, backend-agnostic Dio interceptor that keeps a user signed in across
token expiry, concurrency, and failure, without ever logging them out by mistake.

## Request lifecycle

```mermaid
flowchart TD
    A[Request] --> B{Auth endpoint?}
    B -- yes --> Z[Send untouched]
    B -- no --> C{Token expired locally?}
    C -- yes --> R[Refresh via single-flight lock]
    C -- no --> S[Attach token and send]
    R -- ok --> S
    R -- rejected --> X1[SessionExpiredException]
    R -- unavailable --> X2[RefreshUnavailableException]
    R -- notSignedIn --> X3[NotSignedInException]
    S --> D{Response}
    D -- 2xx --> OK[Done]
    D -- 403 --> F[Fail, never refresh]
    D -- 401 --> E{Already replayed?}
    E -- yes --> F
    E -- no --> G{Newer token exists?}
    G -- yes --> P[Replay once]
    G -- no --> R2[Refresh via lock] --> P
```

## Refresh outcomes

| Outcome | Cause | Action |
|---|---|---|
| `ok` | New tokens received | Save, continue |
| `rejected` | 400 / 401 / 403 from the refresh endpoint | Clear session, notify UI, **never retry** |
| `unavailable` | Offline, timeout, 5xx | Retry with jittered exponential backoff, **keep session** |
| `notSignedIn` | No refresh token, or the user logged out meanwhile | Fail the request quietly |

## Key decisions

| Decision | Why | Trade-off |
|---|---|---|
| Single-flight `Completer` lock | N concurrent requests must cause one refresh | One slow refresh delays every waiting request, hence the timeout |
| Separate Dio for refresh and replay | The refresh call must not pass through the interceptor, or it could deadlock | Two extra Dio instances to configure |
| Session `epoch` counter | A refresh that finishes after logout must not sign the user back in | One more field to keep in sync |
| Remember the token each request used | A late 401 for an old token should not trigger another refresh | Needs a little bookkeeping in `extra` |
| Only auth rejections log out | Offline or 5xx is not proof the session is invalid | The user may see errors instead of a login screen during outages |
| Typed exceptions in `DioException.error` | UI can branch on type instead of parsing strings | Callers must know to look in `.error` |
| Interceptor takes a `RefreshCall` callback | No URLs or JSON shapes inside the interceptor | The app wires the callback once |
| Clone `FormData` before replay | A multipart body can be sent only once | Slightly more memory for large uploads |

## Known limitations

- **Lost response after rotation.** If the server rotates the refresh token and the
  response never reaches the device, the retry reuses the old token. Strict servers
  treat that as theft and revoke the session. Mitigate server-side with a short
  grace window for the previous refresh token.
- **Multiple isolates.** The lock lives in one isolate. Background isolates need
  their own coordination (for example a shared storage lock).
- **Storage.** The demo store is in memory. Use secure storage in production and
  keep the same synchronous cache in front of it.
- **Expiry source.** Expiry comes from `expires_in`. Reading the JWT `exp` claim and
  correcting for clock skew is a possible extension.
- **Logging.** Logs are strings for readability. Production code should emit
  structured events and never log tokens.
