import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated gradient progress ring with any widget in the middle.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    this.size = 120,
    this.strokeWidth = 12,
    this.child,
    this.semanticsLabel,
  });

  /// 0.0 - 1.0 (values outside are clamped).
  final double value;
  final Color color;
  final double size;
  final double strokeWidth;
  final Widget? child;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Semantics(
      label: semanticsLabel,
      value: '${(value.clamp(0.0, 1.0) * 100).round()} percent',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _RingPainter(progress: v, color: color, track: track, strokeWidth: strokeWidth),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, required this.track, required this.strokeWidth});

  final double progress;
  final Color color;
  final Color track;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(strokeWidth / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(arcRect, 0, 2 * math.pi, false, base..color = track);
    if (progress <= 0) return;

    final sweep = 2 * math.pi * progress;
    final gradient = SweepGradient(
      startAngle: 0,
      endAngle: 2 * math.pi,
      colors: [color.withValues(alpha: 0.55), color],
      stops: [0, progress.clamp(0.01, 1.0)],
      transform: const GradientRotation(-math.pi / 2),
    );
    canvas.drawArc(arcRect, -math.pi / 2, sweep, false,
        base..shader = gradient.createShader(rect));

    // Small dot at the head of the arc for a finished look.
    if (progress < 1) {
      final angle = -math.pi / 2 + sweep;
      final r = arcRect.width / 2;
      final head = Offset(rect.center.dx + r * math.cos(angle), rect.center.dy + r * math.sin(angle));
      canvas.drawCircle(head, strokeWidth / 4, Paint()..color = Colors.white.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track || old.strokeWidth != strokeWidth;
}
