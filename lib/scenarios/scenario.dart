import 'package:dio/dio.dart';
import '../core/api_client.dart';
import '../core/app_log.dart';
import '../core/fake_server.dart';
import '../core/token_store.dart';

enum ScenarioCategory {
  basics('BASICS'),
  expiry('EXPIRY & REFRESH'),
  concurrency('CONCURRENCY'),
  failures('FAILURES & EDGE CASES'),
  security('SECURITY');

  const ScenarioCategory(this.title);
  final String title;
}

class Check {
  const Check(this.label, this.passed, this.detail);
  final String label;
  final bool passed;
  final String detail;
}

class ScenarioResult {
  const ScenarioResult({
    required this.checks,
    required this.log,
    required this.took,
  });

  final List<Check> checks;
  final List<String> log;
  final Duration took;

  bool get passed => checks.isNotEmpty && checks.every((c) => c.passed);
}

class ReqOutcome {
  const ReqOutcome({required this.ok, this.status, this.type, this.error});

  final bool ok;
  final int? status;
  final DioExceptionType? type;
  final String? error;

  String get describe =>
      ok ? 'OK ($status)' : 'FAILED: ${error ?? status ?? type}';
}

/// One isolated run: its own fake server, store and log.
class ScenarioRun {
  ScenarioRun() : log = AppLog() {
    api = ApiClient(
      server: FakeServer(latency: const Duration(milliseconds: 40), log: log),
      log: log,
      maxRefreshRetries: 2,
      refreshRetryDelay: const Duration(milliseconds: 40),
    );
    api.onSessionExpired = () => sessionExpiredCalls++;
  }

  final AppLog log;
  late final ApiClient api;
  final List<Check> checks = [];
  int sessionExpiredCalls = 0;

  FakeServer get server => api.server;
  TokenStore get store => api.store;

  void step(String message) => log.add('--- $message');

  void check(String label, bool ok, [String detail = '']) =>
      checks.add(Check(label, ok, detail));

  void expectEq(String label, Object? actual, Object? expected) => check(
        label,
        actual == expected,
        'expected $expected, got $actual',
      );

  Future<void> login() => api.login('demo', 'demo123');

  void expireToken() {
    store.forceExpire();
    step('Token expired locally');
  }

  Future<ReqOutcome> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      return ReqOutcome(ok: true, status: res.statusCode);
    } on DioException catch (e) {
      return ReqOutcome(
        ok: false,
        status: e.response?.statusCode,
        type: e.type,
        error: e.error?.toString() ?? e.message,
      );
    }
  }

  Future<ReqOutcome> get(String path, {CancelToken? cancelToken}) =>
      _send(() => api.dio.get<dynamic>(path, cancelToken: cancelToken));

  Future<ReqOutcome> post(String path, Object data) =>
      _send(() => api.dio.post<dynamic>(path, data: data));

  Future<List<ReqOutcome>> getMany(int n) => Future.wait([
        for (var i = 1; i <= n; i++) get('/api/data/$i'),
      ]);

  ScenarioResult finish(Duration took) => ScenarioResult(
        checks: List.of(checks),
        log: log.lines.reversed.toList(),
        took: took,
      );
}

class Scenario {
  Scenario({
    required this.id,
    required this.title,
    required this.category,
    required this.problem,
    required this.solution,
    required this.expected,
    required this.body,
    this.antiPattern = false,
  });

  final String id;
  final String title;
  final ScenarioCategory category;
  final String problem;
  final String solution;
  final String expected;
  final Future<void> Function(ScenarioRun r) body;

  /// Anti-pattern demos "pass" when they successfully reproduce the bug.
  final bool antiPattern;

  Future<ScenarioResult> execute() async {
    final sw = Stopwatch()..start();
    final r = ScenarioRun();
    try {
      await body(r);
    } catch (e) {
      r.check('Scenario ran without crashing', false, '$e');
    }
    sw.stop();
    return r.finish(sw.elapsed);
  }
}
