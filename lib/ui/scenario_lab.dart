import 'package:flutter/material.dart';
import '../scenarios/scenario.dart';
import '../scenarios/scenarios.dart';
import 'widgets.dart';

/// Runs every token scenario against an isolated fake server and shows
/// the checks and the log, so each case can be understood step by step.
class ScenarioLab extends StatefulWidget {
  const ScenarioLab({super.key});

  @override
  State<ScenarioLab> createState() => _ScenarioLabState();
}

class _ScenarioLabState extends State<ScenarioLab> {
  final Map<String, ScenarioResult> _results = {};
  final Set<String> _running = {};
  final Set<String> _expanded = {};
  bool _runningAll = false;

  int get _passed => _results.values.where((r) => r.passed).length;
  int get _failed => _results.values.where((r) => !r.passed).length;

  Future<void> _run(Scenario s) async {
    setState(() => _running.add(s.id));
    final res = await s.execute();
    if (!mounted) return;
    setState(() {
      _running.remove(s.id);
      _results[s.id] = res;
    });
  }

  Future<void> _runAll() async {
    setState(() {
      _runningAll = true;
      _results.clear();
    });
    for (final s in allScenarios) {
      if (!mounted) return;
      await _run(s);
    }
    if (mounted) setState(() => _runningAll = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _header(),
        const SizedBox(height: 14),
        _summary(),
        for (final cat in ScenarioCategory.values) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 0, 8),
            child: SectionTitle(cat.title),
          ),
          for (final s in allScenarios.where((s) => s.category == cat))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _card(s),
            ),
        ],
      ],
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(colors: [kViolet, kCyan]),
          ),
          child: const Icon(Icons.science_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Scenario Lab',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Every token case, one by one',
                style: TextStyle(color: kGrey, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summary() {
    final total = allScenarios.length;
    final done = _results.length;
    final allGood = done == total && _failed == 0;
    final color = done == 0
        ? kGrey
        : (_failed > 0 ? kRed : (allGood ? kGreen : kAmber));

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                done == 0 ? '--' : '$_passed / $total',
                style: TextStyle(
                  color: color,
                  fontSize: 38,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  done == 0
                      ? 'scenarios not run yet'
                      : (_runningAll
                          ? 'running... ($done of $total)'
                          : 'scenarios passed'),
                  style: const TextStyle(color: kGrey, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Each scenario runs on its own isolated fake server, so results '
            'never affect each other or your session.',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.3),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: _runningAll ? 'Running all...' : 'Run all ${allScenarios.length} scenarios',
            icon: Icons.play_circle_fill_rounded,
            loading: _runningAll,
            onTap: _runningAll ? null : _runAll,
          ),
        ],
      ),
    );
  }

  Widget _card(Scenario s) {
    final res = _results[s.id];
    final running = _running.contains(s.id);
    final open = _expanded.contains(s.id);

    final Color color = running
        ? kViolet
        : res == null
            ? kGrey
            : (res.passed ? kGreen : kRed);

    final Widget statusIcon = running
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: kViolet),
          )
        : Icon(
            res == null
                ? Icons.radio_button_unchecked_rounded
                : (res.passed
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded),
            color: color,
          );

    String subtitle;
    if (running) {
      subtitle = 'running...';
    } else if (res == null) {
      subtitle = s.antiPattern ? 'ANTI-PATTERN DEMO' : 'tap for details';
    } else if (s.antiPattern) {
      subtitle = res.passed ? 'bug reproduced' : 'bug NOT reproduced';
    } else {
      subtitle = res.passed
          ? 'passed in ${res.took.inMilliseconds} ms'
          : 'FAILED';
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              if (!_expanded.add(s.id)) _expanded.remove(s.id);
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
              child: Row(
                children: [
                  statusIcon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: s.antiPattern && res == null ? kAmber : color,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Run',
                    onPressed: running || _runningAll ? null : () => _run(s),
                    icon: const Icon(Icons.play_arrow_rounded, color: kCyan),
                  ),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: kGrey,
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _details(s, res),
            ),
        ],
      ),
    );
  }

  Widget _block(String title, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title),
          const SizedBox(height: 4),
          Text(
            text,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _details(Scenario s, ScenarioResult? res) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: kGlassBorder, height: 1),
        const SizedBox(height: 12),
        _block('THE PROBLEM', s.problem),
        _block('HOW IT IS HANDLED', s.solution),
        _block('EXPECTED RESULT', s.expected),
        if (res != null) ...[
          const SectionTitle('CHECKS'),
          const SizedBox(height: 6),
          for (final c in res.checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    c.passed ? Icons.check_rounded : Icons.close_rounded,
                    size: 16,
                    color: c.passed ? kGreen : kRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: c.label,
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                          if (c.detail.isNotEmpty)
                            TextSpan(
                              text: '   ${c.detail}',
                              style: const TextStyle(color: kGrey, fontSize: 11),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          const SectionTitle('LOG'),
          const SizedBox(height: 6),
          Container(
            height: 190,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF070A16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListView(
              children: [for (final line in res.log) LogLine(line)],
            ),
          ),
        ],
      ],
    );
  }
}
