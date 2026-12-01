import 'dart:math' as math;
import 'package:flutter/material.dart';

// ---- Palette ---------------------------------------------------------------
const kBgTop = Color(0xFF0B1020);
const kBgBottom = Color(0xFF161B3D);
const kGlass = Color(0x0FFFFFFF);
const kGlassBorder = Color(0x1FFFFFFF);
const kViolet = Color(0xFF6C5CE7);
const kCyan = Color(0xFF00C2FF);
const kGreen = Color(0xFF2ECC71);
const kAmber = Color(0xFFFFB84D);
const kRed = Color(0xFFFF5C7A);
const kGrey = Color(0xFF8A90A8);

enum ReqStatus { idle, pending, ok, failed }

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: kGlass,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kGlassBorder),
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: kGrey,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.6,
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(40),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(120)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: kGrey, fontSize: 11)),
        ],
      ),
    );
  }
}

class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null && !loading ? 0.4 : 1,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(colors: [kViolet, kCyan]),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: loading ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Icon(icon, color: Colors.white),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.color = Colors.white,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: kGlass,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kGlassBorder),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.activeColor = kGreen,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: kGrey, fontSize: 11)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          value: value,
          onChanged: onChanged,
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : kGrey,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? activeColor
                : const Color(0x33FFFFFF),
          ),
          trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        ),
      ],
    );
  }
}

class CountChip extends StatelessWidget {
  const CountChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 56,
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: selected
                ? const LinearGradient(colors: [kViolet, kCyan])
                : null,
            color: selected ? null : kGlass,
            border: Border.all(color: selected ? Colors.transparent : kGlassBorder),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : kGrey,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class RequestDot extends StatelessWidget {
  const RequestDot({super.key, required this.index, required this.status});
  final int index;
  final ReqStatus status;

  @override
  Widget build(BuildContext context) {
    Color border;
    Color fill;
    Widget child;

    switch (status) {
      case ReqStatus.idle:
        border = kGlassBorder;
        fill = kGlass;
        child = Text(
          '$index',
          style: const TextStyle(color: kGrey, fontSize: 12, fontWeight: FontWeight.w600),
        );
      case ReqStatus.pending:
        border = kViolet;
        fill = kViolet.withAlpha(40);
        child = const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: kViolet),
        );
      case ReqStatus.ok:
        border = kGreen;
        fill = kGreen.withAlpha(40);
        child = const Icon(Icons.check_rounded, color: kGreen, size: 18);
      case ReqStatus.failed:
        border = kRed;
        fill = kRed.withAlpha(40);
        child = const Icon(Icons.close_rounded, color: kRed, size: 18);
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: child,
    );
  }
}

class LogLine extends StatelessWidget {
  const LogLine(this.raw, {super.key});
  final String raw;

  Color _colorFor(String msg) {
    if (msg.contains('FAILED') ||
        msg.contains('failed') ||
        msg.contains('rejected')) {
      return kRed;
    }
    if (msg.startsWith('SERVER')) return const Color(0xFFB794F6);
    if (msg.contains('REFRESH success') ||
        msg.contains(' OK') ||
        msg.contains('LOGIN ok')) {
      return const Color(0xFF5BE49B);
    }
    if (msg.contains('REFRESH started') ||
        msg.contains('waiting') ||
        msg.contains('need refresh') ||
        msg.contains('got 401') ||
        msg.contains('revoked') ||
        msg.contains('force-expired')) {
      return kAmber;
    }
    if (msg.startsWith('---')) return const Color(0xFF6CC5FF);
    return Colors.white70;
  }

  @override
  Widget build(BuildContext context) {
    final split = raw.indexOf(']');
    final time = split == -1 ? '' : raw.substring(0, split + 1);
    final msg = split == -1 ? raw : raw.substring(split + 1).trim();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$time ', style: const TextStyle(color: kGrey)),
            TextSpan(text: msg, style: TextStyle(color: _colorFor(msg))),
          ],
        ),
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.3),
      ),
    );
  }
}

class RingPainter extends CustomPainter {
  RingPainter(this.fraction, this.color);

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 14;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = const Color(0x14FFFFFF);
    canvas.drawCircle(center, radius, track);

    if (fraction <= 0) return;
    final sweep = 2 * math.pi * fraction;

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = color.withAlpha(90)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, glow);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arc);
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.fraction != fraction || old.color != color;
}

/// Calls [onTick] every 250 ms so the ring animates smoothly.
class TickLoop {
  TickLoop(this.onTick);
  final VoidCallback onTick;
  bool _running = false;

  Future<void> start() async {
    _running = true;
    while (_running) {
      await Future.delayed(const Duration(milliseconds: 250));
      if (_running) onTick();
    }
  }

  void stop() => _running = false;
}
