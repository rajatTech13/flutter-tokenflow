import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tokenflow/core/api_client.dart';
import 'package:tokenflow/core/fake_server.dart';

ApiClient _client() => ApiClient(
      server: FakeServer(latency: const Duration(milliseconds: 20)),
    );

void main() {
  test('valid token: request succeeds with no refresh', () async {
    final c = _client();
    await c.login('demo', 'demo123');

    final res = await c.dio.get('/api/data/1');

    expect(res.statusCode, 200);
    expect(c.server.refreshCalls, 0);
  });

  test('profile endpoint returns account data', () async {
    final c = _client();
    await c.login('demo', 'demo123');

    final p = await c.fetchProfile();

    expect(p['name'], 'Demo User');
    expect(p['balance'], isA<num>());
  });

  test('expired token + 5 concurrent requests => exactly ONE refresh', () async {
    final c = _client();
    await c.login('demo', 'demo123');
    c.store.forceExpire();

    final results = await Future.wait([
      for (var i = 1; i <= 5; i++) c.dio.get('/api/data/$i'),
    ]);

    expect(results.every((r) => r.statusCode == 200), isTrue);
    expect(c.server.refreshCalls, 1);
  });

  test('works with 20 concurrent requests and token rotation', () async {
    final c = _client();
    c.server.rotateRefreshTokens = true;
    await c.login('demo', 'demo123');
    c.store.forceExpire();

    final results = await Future.wait([
      for (var i = 1; i <= 20; i++) c.dio.get('/api/data/$i'),
    ]);

    expect(results.length, 20);
    expect(c.server.refreshCalls, 1);
    expect(c.store.hasSession, isTrue);
  });

  test('server returns 401 => refresh once, retry once, succeed', () async {
    final c = _client();
    await c.login('demo', 'demo123');
    c.server.revokeAccessTokens(); // client thinks token is still valid

    final res = await c.dio.get('/api/data/1');

    expect(res.statusCode, 200);
    expect(c.server.refreshCalls, 1);
  });

  test('invalid refresh token => session cleared and request fails', () async {
    final c = _client();
    var loggedOut = false;
    c.onSessionExpired = () => loggedOut = true;

    await c.login('demo', 'demo123');
    c.store.refreshToken = 'bad_refresh_token';
    c.store.forceExpire();

    await expectLater(
      c.dio.get('/api/data/1'),
      throwsA(isA<DioException>()),
    );
    expect(loggedOut, isTrue);
    expect(c.store.hasSession, isFalse);
  });

  test('THE BUG: lock OFF + rotation => many refreshes and failures', () async {
    final c = _client();
    c.useLock = false;
    c.server.rotateRefreshTokens = true;
    await c.login('demo', 'demo123');
    c.store.forceExpire();

    var failures = 0;
    await Future.wait([
      for (var i = 1; i <= 5; i++)
        c.dio
            .get('/api/data/$i')
            .then<void>((_) {})
            .catchError((Object _) {
          failures++;
        }),
    ]);

    expect(c.server.refreshCalls, 5);
    expect(failures, greaterThan(0));
  });

  test('lock OFF but no rotation => wasteful refreshes, no failures', () async {
    final c = _client();
    c.useLock = false;
    c.server.rotateRefreshTokens = false;
    await c.login('demo', 'demo123');
    c.store.forceExpire();

    final results = await Future.wait([
      for (var i = 1; i <= 5; i++) c.dio.get('/api/data/$i'),
    ]);

    expect(results.every((r) => r.statusCode == 200), isTrue);
    expect(c.server.refreshCalls, 5);
  });
}
