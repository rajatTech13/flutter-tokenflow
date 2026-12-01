import 'package:dio/dio.dart';
import 'scenario.dart';

final List<Scenario> allScenarios = [
  // ======================================================== BASICS
  Scenario(
    id: 'valid-token',
    title: 'Valid token',
    category: ScenarioCategory.basics,
    problem: 'The happy path: the token is still fresh.',
    solution: 'Attach the token and send. Never refresh when you do not have to.',
    expected: 'Request succeeds with 0 refresh calls.',
    body: (r) async {
      await r.login();
      final o = await r.get('/api/data/1');
      r.check('Request succeeded', o.ok, o.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 0);
    },
  ),
  Scenario(
    id: 'not-signed-in',
    title: 'Not signed in',
    category: ScenarioCategory.basics,
    problem: 'The app calls a protected API before any login.',
    solution: 'Fail fast on the device. No network call, no logout loop.',
    expected: 'Rejected locally. 0 requests reach the server.',
    body: (r) async {
      final o = await r.get('/api/data/1');
      r.check('Request rejected', !o.ok, o.describe);
      r.expectEq('Requests that reached the server', r.server.totalRequests, 0);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 0);
    },
  ),
  Scenario(
    id: 'wrong-password',
    title: 'Wrong password',
    category: ScenarioCategory.basics,
    problem: 'A 401 from the login endpoint looks just like an expired token.',
    solution: 'Auth endpoints are excluded from the refresh logic.',
    expected: 'Login fails with 401 and no refresh is attempted.',
    body: (r) async {
      try {
        await r.api.login('demo', 'wrong');
        r.check('Login rejected', false, 'login unexpectedly succeeded');
      } on DioException catch (e) {
        r.expectEq('Login status', e.response?.statusCode, 401);
      }
      r.expectEq('Refresh calls', r.server.refreshCalls, 0);
      r.check('No session created', !r.store.hasSession);
    },
  ),

  // ======================================================== EXPIRY & REFRESH
  Scenario(
    id: 'expired-proactive',
    title: 'Expired token (proactive refresh)',
    category: ScenarioCategory.expiry,
    problem: 'Sending an expired token wastes a round trip and earns a 401.',
    solution: 'Check expiry before the request and refresh first.',
    expected: '1 refresh, request succeeds, 0 wasted 401 responses.',
    body: (r) async {
      await r.login();
      r.expireToken();
      final o = await r.get('/api/data/1');
      r.check('Request succeeded', o.ok, o.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('Wasted 401 responses', r.server.unauthorizedCount, 0);
    },
  ),
  Scenario(
    id: 'server-401',
    title: 'Server rejects a "valid" token',
    category: ScenarioCategory.expiry,
    problem: 'Clock drift, mid-flight expiry or server-side revocation: the '
        'client thinks the token is fine, the server disagrees.',
    solution: 'On 401, refresh once and replay the request once.',
    expected: '1 refresh, 1 replay, request succeeds.',
    body: (r) async {
      await r.login();
      r.server.revokeAccessTokens();
      r.step('Server forgot the access token (client still trusts it)');
      final o = await r.get('/api/data/1');
      r.check('Request succeeded', o.ok, o.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('401 responses seen', r.server.unauthorizedCount, 1);
    },
  ),
  Scenario(
    id: 'cold-start',
    title: 'App restart (cold start)',
    category: ScenarioCategory.expiry,
    problem: 'After a restart only the refresh token survives. The access '
        'token is gone.',
    solution: 'Treat a missing access token as expired and refresh silently.',
    expected: 'Request succeeds after one silent refresh, user stays signed in.',
    body: (r) async {
      await r.login();
      r.api.simulateAppRestart();
      final o = await r.get('/api/data/1');
      r.check('Request succeeded', o.ok, o.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.check('Still signed in', r.store.hasSession);
    },
  ),
  Scenario(
    id: 'rotation',
    title: 'Refresh token rotation',
    category: ScenarioCategory.expiry,
    problem: 'The server issues a new refresh token on every refresh and kills '
        'the old one. Forget to store it and the next refresh fails.',
    solution: 'Always save the new refresh token from the refresh response.',
    expected: '3 refreshes in a row all succeed. Session stays alive.',
    body: (r) async {
      r.server.rotateRefreshTokens = true;
      await r.login();
      for (var i = 1; i <= 3; i++) {
        r.expireToken();
        final o = await r.get('/api/data/$i');
        r.check('Round $i succeeded', o.ok, o.describe);
      }
      r.expectEq('Refresh calls', r.server.refreshCalls, 3);
      r.expectEq('Rotated refresh tokens stored', r.store.rotations, 3);
      r.check('Session alive', r.store.hasSession);
    },
  ),

  // ======================================================== CONCURRENCY
  Scenario(
    id: 'parallel-5',
    title: 'Parallel requests, expired token',
    category: ScenarioCategory.concurrency,
    problem: 'Five requests see the expired token at the same moment and each '
        'starts its own refresh.',
    solution: 'Single-flight lock: the first starts the refresh, the others '
        'await the same Future.',
    expected: '5 requests succeed with exactly 1 refresh.',
    body: (r) async {
      await r.login();
      r.expireToken();
      final outs = await r.getMany(5);
      r.check('All 5 succeeded', outs.every((o) => o.ok));
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
    },
  ),
  Scenario(
    id: 'parallel-20',
    title: 'Heavy burst (20 requests) with rotation',
    category: ScenarioCategory.concurrency,
    problem: 'The bigger the burst, the likelier a stampede, and rotation '
        'turns a stampede into a logout.',
    solution: 'The same lock works for any burst size.',
    expected: '20 requests, 1 refresh, session alive.',
    body: (r) async {
      r.server.rotateRefreshTokens = true;
      await r.login();
      r.expireToken();
      final outs = await r.getMany(20);
      r.check('All 20 succeeded', outs.every((o) => o.ok));
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.check('Session alive', r.store.hasSession);
    },
  ),
  Scenario(
    id: 'parallel-401',
    title: 'Parallel 401s',
    category: ScenarioCategory.concurrency,
    problem: 'Five in-flight requests all come back 401 together because the '
        'server revoked the token.',
    solution: 'The lock also covers the 401 path, so five failures cause one '
        'refresh.',
    expected: 'All succeed after replay. 1 refresh, 5 rejected calls.',
    body: (r) async {
      await r.login();
      r.server.revokeAccessTokens();
      final outs = await r.getMany(5);
      r.check('All 5 succeeded after replay', outs.every((o) => o.ok));
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('401 responses seen', r.server.unauthorizedCount, 5);
    },
  ),
  Scenario(
    id: 'parallel-refresh-fails',
    title: 'Parallel requests, refresh rejected',
    category: ScenarioCategory.concurrency,
    problem: 'The refresh token is dead and five requests are waiting on it.',
    solution: 'One refresh attempt, one logout. Every waiting request fails '
        'the same way.',
    expected: 'All 5 fail, 1 refresh attempt, 1 session-expired event.',
    body: (r) async {
      await r.login();
      r.server.revokeAllSessions();
      r.expireToken();
      final outs = await r.getMany(5);
      r.check('All 5 failed', outs.every((o) => !o.ok));
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 1);
      r.check('Signed out', !r.store.hasSession);
    },
  ),
  Scenario(
    id: 'stale-401',
    title: 'Late 401 after the token was already refreshed',
    category: ScenarioCategory.concurrency,
    problem: 'A slow request was sent with the OLD token. Its 401 arrives after '
        'another request already refreshed. A naive client refreshes again '
        'for nothing, and with rotation that can cost the session.',
    solution: 'Remember which token each request used. If a newer token '
        'exists, replay with it and skip the refresh.',
    expected: 'Both requests succeed with exactly 1 refresh.',
    body: (r) async {
      await r.login();
      r.server.revokeAccessTokens();
      r.step('Server forgot the token. One slow and one fast request in flight');
      final outs = await Future.wait([
        r.get('/api/slow/1'),
        r.get('/api/data/2'),
      ]);
      r.check('Both succeeded', outs.every((o) => o.ok));
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('401 responses seen', r.server.unauthorizedCount, 2);
    },
  ),
  Scenario(
    id: 'cancel-waiting',
    title: 'Request cancelled while waiting',
    category: ScenarioCategory.concurrency,
    problem: 'A screen closes and cancels its request while a refresh is in '
        'progress.',
    solution: 'The cancelled request drops out. The shared refresh keeps '
        'going for everyone else.',
    expected: 'One request cancelled, the other succeeds, 1 refresh.',
    body: (r) async {
      await r.login();
      r.server.refreshDelay = const Duration(milliseconds: 300);
      r.expireToken();
      final cancel = CancelToken();
      final a = r.get('/api/data/1', cancelToken: cancel);
      final b = r.get('/api/data/2');
      await Future.delayed(const Duration(milliseconds: 80));
      r.step('User leaves the screen: request #1 cancelled');
      cancel.cancel('user left the screen');
      final oa = await a;
      final ob = await b;
      r.check('Request #1 was cancelled', oa.type == DioExceptionType.cancel,
          oa.describe);
      r.check('Request #2 succeeded', ob.ok, ob.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.check('Session alive', r.store.hasSession);
    },
  ),
  Scenario(
    id: 'logout-in-flight',
    title: 'Logout during a refresh',
    category: ScenarioCategory.concurrency,
    problem: 'The user logs out while a refresh is in flight. A late response '
        'could silently sign them back in.',
    solution: 'A session epoch: refresh results that arrive after logout are '
        'discarded.',
    expected: 'All requests fail, user stays signed out, no "session expired" '
        'event.',
    body: (r) async {
      await r.login();
      r.server.refreshDelay = const Duration(milliseconds: 300);
      r.expireToken();
      final pending = r.getMany(3);
      await Future.delayed(const Duration(milliseconds: 80));
      r.step('User taps Logout while the refresh is running');
      r.api.logout();
      final outs = await pending;
      r.check('All 3 requests failed', outs.every((o) => !o.ok));
      r.check('User stayed signed out', !r.store.hasSession);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 0);
    },
  ),

  // ======================================================== FAILURES
  Scenario(
    id: 'network-blip',
    title: 'Network blip during refresh',
    category: ScenarioCategory.failures,
    problem: 'One dropped packet while refreshing should not log anyone out.',
    solution: 'Retry transient failures with exponential backoff.',
    expected: 'Second attempt succeeds, request succeeds, session kept.',
    body: (r) async {
      await r.login();
      r.server.failRefreshNetwork = 1;
      r.expireToken();
      final o = await r.get('/api/data/1');
      r.check('Request succeeded', o.ok, o.describe);
      r.expectEq('Refresh attempts', r.server.refreshCalls, 2);
      r.check('Session kept', r.store.hasSession);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 0);
    },
  ),
  Scenario(
    id: 'network-down',
    title: 'Offline during refresh',
    category: ScenarioCategory.failures,
    problem: 'The phone is offline. Treating that as an invalid session would '
        'log the user out of a perfectly good account.',
    solution: 'Only auth rejections (401/403) end the session. Network errors '
        'keep it.',
    expected: 'Connection error, session kept, works again when back online.',
    body: (r) async {
      await r.login();
      r.server.failRefreshNetwork = 99;
      r.expireToken();
      final o = await r.get('/api/data/1');
      r.check('Failed with a connection error',
          !o.ok && o.type == DioExceptionType.connectionError, o.describe);
      r.expectEq('Refresh attempts (1 + 2 retries)', r.server.refreshCalls, 3);
      r.check('Session kept', r.store.hasSession);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 0);

      r.server.failRefreshNetwork = 0;
      r.step('Network is back');
      final o2 = await r.get('/api/data/2');
      r.check('Next request succeeded', o2.ok, o2.describe);
    },
  ),
  Scenario(
    id: 'refresh-503',
    title: 'Server error (503) during refresh',
    category: ScenarioCategory.failures,
    problem: 'The auth server is having a bad day.',
    solution: 'Same as offline: retry with backoff, keep the session, surface '
        'an error.',
    expected: '3 attempts, request fails, session kept, recovers later.',
    body: (r) async {
      await r.login();
      r.server.failRefreshServerError = 99;
      r.expireToken();
      final o = await r.get('/api/data/1');
      r.check('Request failed', !o.ok, o.describe);
      r.expectEq('Refresh attempts', r.server.refreshCalls, 3);
      r.check('Session kept', r.store.hasSession);

      r.server.failRefreshServerError = 0;
      r.step('Server recovered');
      final o2 = await r.get('/api/data/2');
      r.check('Next request succeeded', o2.ok, o2.describe);
    },
  ),
  Scenario(
    id: 'replay-multipart',
    title: 'Replaying an upload (multipart)',
    category: ScenarioCategory.failures,
    problem: 'A FormData body can only be sent once. Replaying it after a 401 '
        'fails with "already finalized".',
    solution: 'Clone the FormData before the replay.',
    expected: 'Upload succeeds after one refresh and one replay.',
    body: (r) async {
      await r.login();
      r.server.revokeAccessTokens();
      final form = FormData.fromMap({
        'note': 'hello',
        'file': MultipartFile.fromString('file contents', filename: 'a.txt'),
      });
      final o = await r.post('/api/upload', form);
      r.check('Upload succeeded', o.ok, o.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('401 responses seen', r.server.unauthorizedCount, 1);
    },
  ),
  Scenario(
    id: 'refresh-timeout',
    title: 'Refresh hangs (timeout)',
    category: ScenarioCategory.failures,
    problem: 'The auth server accepts the connection but never answers. '
        'Without a timeout every request waiting on the lock freezes.',
    solution: 'Each refresh attempt has a timeout and is treated like any '
        'other temporary failure.',
    expected: '3 timed-out attempts, request fails with a connection error, '
        'session kept.',
    body: (r) async {
      r.server.rotateRefreshTokens = false;
      await r.login();
      r.api.refreshTimeout = const Duration(milliseconds: 100);
      r.server.refreshDelay = const Duration(milliseconds: 600);
      r.expireToken();
      final o = await r.get('/api/data/1');
      r.check('Failed with a connection error',
          !o.ok && o.type == DioExceptionType.connectionError, o.describe);
      r.expectEq('Refresh attempts', r.server.refreshCalls, 3);
      r.check('Session kept', r.store.hasSession);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 0);
    },
  ),
  Scenario(
    id: 'refresh-expired',
    title: 'Refresh token expired or revoked',
    category: ScenarioCategory.failures,
    problem: 'The session ended on the server: expired, revoked, or '
        '"log out everywhere".',
    solution: 'Never retry an auth rejection. Clear the session and send the '
        'user to login.',
    expected: '1 refresh attempt, user signed out, 1 session-expired event.',
    body: (r) async {
      await r.login();
      r.server.revokeAllSessions();
      r.expireToken();
      final o = await r.get('/api/data/1');
      r.check('Request failed', !o.ok, o.describe);
      r.expectEq('Refresh attempts (no pointless retries)',
          r.server.refreshCalls, 1);
      r.check('Signed out', !r.store.hasSession);
      r.expectEq('Session-expired events', r.sessionExpiredCalls, 1);
    },
  ),
  Scenario(
    id: 'forbidden-403',
    title: '403 Forbidden',
    category: ScenarioCategory.failures,
    problem: 'The token is valid but the user lacks permission. Refreshing '
        'cannot fix that.',
    solution: 'Only 401 triggers a refresh. 403 goes straight to the caller.',
    expected: 'Fails with 403, 0 refresh calls, session intact.',
    body: (r) async {
      await r.login();
      final o = await r.get('/api/admin/users');
      r.expectEq('Status', o.status, 403);
      r.expectEq('Refresh calls', r.server.refreshCalls, 0);
      r.check('Session intact', r.store.hasSession);
    },
  ),
  Scenario(
    id: 'still-401',
    title: 'Still 401 after refresh (no infinite loop)',
    category: ScenarioCategory.failures,
    problem: 'A broken endpoint always answers 401. A naive retry loops '
        'forever.',
    solution: 'Mark the replayed request and retry exactly once.',
    expected: '1 refresh, 1 replay, then a clean failure.',
    body: (r) async {
      await r.login();
      final o = await r.get('/api/broken');
      r.check('Request failed cleanly', !o.ok, o.describe);
      r.expectEq('Refresh calls', r.server.refreshCalls, 1);
      r.expectEq('401 responses (original + 1 replay)',
          r.server.unauthorizedCount, 2);
      r.check('Session intact', r.store.hasSession);
    },
  ),

  // ======================================================== SECURITY
  Scenario(
    id: 'reuse-detection',
    title: 'Stolen refresh token replay',
    category: ScenarioCategory.security,
    problem: 'An attacker replays an old, already-used refresh token.',
    solution: 'The server detects reuse and revokes the whole session family. '
        'The client treats the next 401 as a logout.',
    expected: 'Replay rejected, all sessions revoked, user must sign in again.',
    body: (r) async {
      r.server.rotateRefreshTokens = true;
      await r.login();
      final stolen = r.store.refreshToken!;
      r.expireToken();
      final o1 = await r.get('/api/data/1');
      r.check('Legit refresh succeeded (token rotated)', o1.ok, o1.describe);

      r.step('Attacker replays the OLD refresh token');
      int? status;
      try {
        await r.api.refreshDio
            .post('/auth/refresh', data: {'refresh_token': stolen});
      } on DioException catch (e) {
        status = e.response?.statusCode;
      }
      r.expectEq('Replay rejected with', status, 401);

      r.expireToken();
      final o2 = await r.get('/api/data/2');
      r.check('Legit client locked out too (safe by design)',
          !o2.ok && !r.store.hasSession, o2.describe);
    },
  ),
  Scenario(
    id: 'lock-off-bug',
    title: 'Anti-pattern: no lock',
    category: ScenarioCategory.security,
    antiPattern: true,
    problem: 'Lock off plus rotation on: the classic production bug.',
    solution: 'This is what happens without the single-flight lock. Passing '
        'here means the bug was reproduced.',
    expected: 'Several refresh calls, failed requests and a lost session.',
    body: (r) async {
      r.api.useLock = false;
      r.server.rotateRefreshTokens = true;
      await r.login();
      r.expireToken();
      final outs = await r.getMany(5);
      r.check('Refresh stampede (more than 1 refresh)',
          r.server.refreshCalls > 1, 'refresh calls: ${r.server.refreshCalls}');
      r.check('Some requests failed', outs.any((o) => !o.ok));
      r.check('User got logged out by the bug', !r.store.hasSession);
    },
  ),
];
