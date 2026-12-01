import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/app_log.dart';
import 'core/token_store.dart';
import 'login_view.dart';
import 'ui/scenario_lab.dart';
import 'ui/widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {

  final _api = ApiClient();
  late final TokenStore _store = _api.store;
  late final AppLog _log = _api.log;
  late final TickLoop _ticker;

  bool _busy = false;
  int _parallel = 5;
  List<ReqStatus> _requests = List<ReqStatus>.filled(5, ReqStatus.idle);
  int _ok = 0;
  int _failed = 0;
  int? _lastRunRefreshes;
  int _lastRunSize = 0;
  Map<String, dynamic>? _profile;
  String? _notice;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _log.addListener(_rebuild);
    _api.onSessionExpired = _onSessionExpired;
    _ticker = TickLoop(_rebuild)..start();
  }

  @override
  void dispose() {
    _log.removeListener(_rebuild);
    _ticker.stop();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  // ---- Session -------------------------------------------------------------
  void _onSessionExpired() {
    if (!mounted) return;
    setState(() {
      _tab = 0;
      _profile = null;
      _notice = _api.useLock
          ? 'Your session expired and could not be refreshed. Please sign in again.'
          : 'You were logged out! Without the lock, parallel requests all used '
              'the SAME refresh token. The server accepted the first and rejected '
              'the rest. This is the bug the single-flight lock prevents.';
    });
  }

  Future<String?> _login(String user, String pass) async {
    try {
      await _api.login(user, pass);
      _notice = null;
      try {
        final p = await _api.fetchProfile();
        if (mounted) setState(() => _profile = p);
      } catch (_) {
        _log.add('Profile load failed');
      }
      if (mounted) {
        setState(() {
          _ok = 0;
          _failed = 0;
          _lastRunRefreshes = null;
          _requests = List<ReqStatus>.filled(_parallel, ReqStatus.idle);
        });
      }
      return null;
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['error'] != null) return data['error'].toString();
      return 'Network error';
    }
  }

  void _logout() {
    _api.logout();
    setState(() {
      _tab = 0;
      _profile = null;
      _notice = null;
    });
  }

  // ---- Requests ------------------------------------------------------------
  void _setReq(int i, ReqStatus s) {
    if (mounted && i < _requests.length) setState(() => _requests[i] = s);
  }

  Future<void> _call(int n, int lane) async {
    _setReq(lane, ReqStatus.pending);
    try {
      final res = await _api.dio.get('/api/data/$n');
      _log.add('request #$n OK: ${res.data['data']}');
      _ok++;
      _setReq(lane, ReqStatus.ok);
    } on DioException catch (e) {
      _log.add('request #$n FAILED: ${e.error ?? e.message}');
      _failed++;
      _setReq(lane, ReqStatus.failed);
    }
  }

  Future<void> _run(int count) async {
    final before = _api.server.refreshCalls;
    setState(() {
      _busy = true;
      _requests = List<ReqStatus>.filled(count, ReqStatus.idle);
      _lastRunRefreshes = null;
      _lastRunSize = count;
    });
    _log.add(
      count == 1
          ? '--- calling once ---'
          : '--- $count parallel requests | lock ${_api.useLock ? 'ON' : 'OFF'} ---',
    );
    await Future.wait([for (var i = 0; i < count; i++) _call(i + 1, i)]);
    final used = _api.server.refreshCalls - before;
    _log.add('--- done. refresh calls in this run: $used ---');
    if (mounted) {
      setState(() {
        _busy = false;
        _lastRunRefreshes = used;
      });
    }
  }

  void _clearAll() {
    _log.clear();
    setState(() {
      _ok = 0;
      _failed = 0;
      _lastRunRefreshes = null;
      _requests = List<ReqStatus>.filled(_parallel, ReqStatus.idle);
    });
  }

  // ---- Derived state -------------------------------------------------------
  bool get _loggedIn => _store.hasSession;
  bool get _expired => _loggedIn && _store.isExpired;

  double get _fraction {
    if (!_loggedIn || _store.isExpired) return 0;
    final total = (_api.server.tokenLifetime - 3) * 1000;
    final left = _store.expiresAt!.difference(DateTime.now()).inMilliseconds;
    return (left / total).clamp(0.0, 1.0).toDouble();
  }

  int get _secondsLeft {
    if (!_loggedIn || _store.isExpired) return 0;
    final left = _store.expiresAt!.difference(DateTime.now()).inMilliseconds;
    return (left / 1000).ceil();
  }

  Color get _ringColor {
    if (!_loggedIn) return kGrey;
    if (_expired) return kRed;
    final f = _fraction;
    if (f > 0.5) return kGreen;
    if (f > 0.2) return kAmber;
    return kRed;
  }

  String get _statusLabel {
    if (!_loggedIn) return 'OFFLINE';
    return _expired ? 'EXPIRED' : 'LIVE';
  }

  String get _ringHint {
    if (_expired) return 'Token expired. Now hit requests in parallel.';
    return 'Tap "Expire token", then hit requests.';
  }

  String get _modeHint {
    if (_api.useLock) {
      return 'Fix mode: all parallel requests share ONE refresh.';
    }
    if (_api.server.rotateRefreshTokens) {
      return 'Bug mode: each request refreshes alone. The server rejects the '
          'reused refresh token and you get logged out.';
    }
    return 'Wasteful mode: every request refreshes separately. No logout, '
        'because tokens are not rotated.';
  }

  Color get _modeColor {
    if (_api.useLock) return kGreen;
    return _api.server.rotateRefreshTokens ? kRed : kAmber;
  }

  String _money(num v) {
    final parts = v.toStringAsFixed(2).split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    return '\u20B9$whole.${parts[1]}';
  }

  // ---- UI ------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: _buildNavBar(),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [kBgTop, kBgBottom],
          ),
        ),
        child: SafeArea(
          child: _loggedIn
              ? (_tab == 0 ? _buildDashboard() : const ScenarioLab())
              : LoginView(onSubmit: _login, notice: _notice),
        ),
      ),
    );
  }

  Widget _buildDashboard() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _buildHeader(),
        const SizedBox(height: 16),
        _buildAccountCard(),
        const SizedBox(height: 12),
        _buildRingCard(),
        const SizedBox(height: 12),
        _buildInspector(),
        const SizedBox(height: 12),
        _buildPlayground(),
        const SizedBox(height: 12),
        _buildRequestsCard(),
        const SizedBox(height: 12),
        _buildStats(),
        const SizedBox(height: 12),
        _buildLog(),
      ],
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(colors: [kViolet, kCyan]),
          ),
          child: const Icon(Icons.verified_user_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TokenFlow',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Auto-refresh with single-flight lock',
                style: TextStyle(color: kGrey, fontSize: 12),
              ),
            ],
          ),
        ),
        StatusPill(label: _statusLabel, color: _ringColor),
      ],
    );
  }

  Widget _buildAccountCard() {
    final p = _profile;
    final name = p?['name']?.toString() ?? 'Loading...';
    final initials = name == 'Loading...'
        ? '..'
        : name
            .split(' ')
            .where((w) => w.isNotEmpty)
            .take(2)
            .map((w) => w[0])
            .join()
            .toUpperCase();
    final balance = p?['balance'];

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [kViolet, kCyan]),
                ),
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      p?['email']?.toString() ?? '',
                      style: const TextStyle(color: kGrey, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Logout',
                onPressed: _busy ? null : _logout,
                icon: const Icon(Icons.logout_rounded, color: kGrey),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: kGlassBorder, height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle('BALANCE'),
                    const SizedBox(height: 4),
                    Text(
                      balance is num ? _money(balance) : '--',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const SectionTitle('ACCOUNT'),
                  const SizedBox(height: 4),
                  Text(
                    p?['account']?.toString() ?? '--',
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p?['plan']?.toString() ?? '',
                    style: const TextStyle(
                      color: kCyan,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRingCard() {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      child: Column(
        children: [
          SizedBox(
            width: 170,
            height: 170,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(170, 170),
                  painter: RingPainter(_fraction, _ringColor),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _loggedIn ? '$_secondsLeft' : '--',
                      style: TextStyle(
                        color: _ringColor,
                        fontSize: 48,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _expired ? 'TOKEN EXPIRED' : 'SECONDS LEFT',
                      style: const TextStyle(
                        color: kGrey,
                        fontSize: 10,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _ringHint,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget? _buildNavBar() {
    if (!_loggedIn) return null;
    return NavigationBarTheme(
      data: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0E1330),
        indicatorColor: kViolet.withAlpha(90),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? Colors.white : kGrey,
          ),
        ),
      ),
      child: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_rounded),
            label: 'Playground',
          ),
          NavigationDestination(
            icon: Icon(Icons.science_rounded),
            label: 'Scenario Lab',
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: const TextStyle(color: kGrey, fontSize: 12)),
          ),
          Text(
            v,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspector() {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('TOKEN INSPECTOR'),
          const SizedBox(height: 8),
          _kv('Access token', _store.accessToken ?? '--'),
          _kv('Refresh token', _store.refreshToken ?? '--'),
          _kv('Refresh token rotations', '${_store.rotations}'),
          _kv('Session epoch', '${_store.epoch}'),
          _kv('Server refresh calls', '${_api.server.refreshCalls}'),
        ],
      ),
    );
  }

  Widget _buildPlayground() {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('PLAYGROUND'),
          const SizedBox(height: 12),
          ToggleRow(
            title: 'Single-flight lock',
            subtitle: _api.useLock
                ? 'ON: parallel requests share one refresh'
                : 'OFF: every request refreshes on its own',
            value: _api.useLock,
            activeColor: kGreen,
            onChanged: _busy ? null : (v) => setState(() => _api.useLock = v),
          ),
          const Divider(color: kGlassBorder, height: 24),
          ToggleRow(
            title: 'Server rotates refresh tokens',
            subtitle: 'Old refresh token dies after one use',
            value: _api.server.rotateRefreshTokens,
            activeColor: kAmber,
            onChanged: _busy
                ? null
                : (v) => setState(() => _api.server.rotateRefreshTokens = v),
          ),
          const Divider(color: kGlassBorder, height: 24),
          const SectionTitle('PARALLEL REQUESTS'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final n in const [3, 5, 10, 20])
                CountChip(
                  label: '$n',
                  selected: n == _parallel,
                  onTap: _busy
                      ? null
                      : () => setState(() {
                            _parallel = n;
                            _requests =
                                List<ReqStatus>.filled(n, ReqStatus.idle);
                            _lastRunRefreshes = null;
                          }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _modeColor.withAlpha(30),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _modeColor.withAlpha(100)),
            ),
            child: Text(
              _modeHint,
              style: TextStyle(color: _modeColor, fontSize: 12, height: 1.3),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SoftButton(
                  label: 'Expire token',
                  icon: Icons.timer_off_rounded,
                  color: kAmber,
                  onTap: () {
                    _store.forceExpire();
                    _log.add('Token force-expired (client side)');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SoftButton(
                  label: 'Revoke on server',
                  icon: Icons.gpp_bad_rounded,
                  color: kRed,
                  onTap: () {
                    _api.server.revokeAccessTokens();
                    _log.add('Server revoked tokens (next call = 401)');
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SoftButton(
                  label: 'Call once',
                  icon: Icons.touch_app_rounded,
                  onTap: _busy ? null : () => _run(1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GradientButton(
                  label: 'Hit $_parallel in parallel',
                  icon: Icons.bolt_rounded,
                  onTap: _busy ? null : () => _run(_parallel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRequestsCard() {
    final failedNow = _requests.where((r) => r == ReqStatus.failed).length;
    final used = _lastRunRefreshes;

    String? title;
    String? detail;
    Color color = kGreen;
    if (used != null) {
      title = '$_lastRunSize request${_lastRunSize == 1 ? '' : 's'}  \u2192  '
          '$used refresh${used == 1 ? '' : 'es'}';
      if (failedNow > 0) {
        color = kRed;
        detail = '$failedNow request${failedNow == 1 ? '' : 's'} failed. '
            '${_loggedIn ? '' : 'Session was lost.'}';
      } else if (used > 1) {
        color = kAmber;
        detail = 'Wasteful: one refresh would have been enough.';
      } else if (used == 1) {
        detail = 'All requests shared a single refresh.';
      } else {
        detail = 'Token was still valid, so no refresh was needed.';
      }
    }

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('REQUESTS'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _requests.length; i++)
                RequestDot(index: i + 1, status: _requests[i]),
            ],
          ),
          if (title != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withAlpha(30),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withAlpha(100)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: color,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStats() {
    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Refresh calls',
            value: '${_api.server.refreshCalls}',
            icon: Icons.sync_rounded,
            color: kAmber,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StatTile(
            label: 'Succeeded',
            value: '$_ok',
            icon: Icons.check_circle_rounded,
            color: kGreen,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StatTile(
            label: 'Failed',
            value: '$_failed',
            icon: Icons.error_rounded,
            color: kRed,
          ),
        ),
      ],
    );
  }

  Widget _buildLog() {
    final lines = _log.lines;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: kGreen,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                const SectionTitle('LIVE LOG'),
                const Spacer(),
                Text(
                  '${lines.length} events',
                  style: const TextStyle(color: kGrey, fontSize: 11),
                ),
                IconButton(
                  tooltip: 'Clear',
                  onPressed: _clearAll,
                  icon: const Icon(Icons.delete_sweep_rounded, color: kGrey),
                ),
              ],
            ),
          ),
          Container(
            height: 280,
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF070A16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: lines.isEmpty
                ? const Center(
                    child: Text(
                      'Nothing yet.',
                      style: TextStyle(color: kGrey, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    itemCount: lines.length,
                    itemBuilder: (_, i) => LogLine(lines[i]),
                  ),
          ),
        ],
      ),
    );
  }
}
