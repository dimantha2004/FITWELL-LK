import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Bottle that fills with animated water as [fraction] changes.
class WaterBottle extends StatefulWidget {
  const WaterBottle({super.key, required this.fraction, this.width = 120, this.height = 190});

  final double fraction;
  final double width;
  final double height;

  @override
  State<WaterBottle> createState() => _WaterBottleState();
}

class _WaterBottleState extends State<WaterBottle> with SingleTickerProviderStateMixin {
  late final AnimationController _wave =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outlineVariant;
    return Semantics(
      label: 'Water bottle ${(widget.fraction.clamp(0.0, 1.0) * 100).round()} percent full',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: widget.fraction.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (context, level, _) => AnimatedBuilder(
          animation: _wave,
          builder: (context, _) => CustomPaint(
            size: Size(widget.width, widget.height),
            painter: _BottlePainter(level: level, phase: _wave.value * 2 * math.pi, outline: outline),
          ),
        ),
      ),
    );
  }
}

class _BottlePainter extends CustomPainter {
  _BottlePainter({required this.level, required this.phase, required this.outline});

  final double level;
  final double phase;
  final Color outline;

  Path _bottle(Size s) {
    final w = s.width, h = s.height;
    final neckW = w * 0.38, neckH = h * 0.14, shoulder = h * 0.24;
    final left = (w - neckW) / 2, right = left + neckW;
    return Path()
      ..moveTo(left, 0)
      ..lineTo(right, 0)
      ..lineTo(right, neckH)
      ..quadraticBezierTo(w, neckH + h * 0.02, w, shoulder)
      ..lineTo(w, h - 18)
      ..quadraticBezierTo(w, h, w - 18, h)
      ..lineTo(18, h)
      ..quadraticBezierTo(0, h, 0, h - 18)
      ..lineTo(0, shoulder)
      ..quadraticBezierTo(0, neckH + h * 0.02, left, neckH)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final body = _bottle(size);

    canvas.drawPath(body, Paint()..color = AppColors.water.withValues(alpha: 0.08));

    if (level > 0) {
      canvas.save();
      canvas.clipPath(body);
      // Fill height is measured over the body below the neck so a full bottle looks full.
      final top = size.height * 0.14;
      final waterY = size.height - (size.height - top) * level;
      final amp = level >= 1 ? 0.0 : 5.0;

      Path wave(double shift, double a) {
        final p = Path()..moveTo(0, size.height);
        for (double x = 0; x <= size.width; x += 2) {
          p.lineTo(x, waterY + math.sin(x / size.width * 2 * math.pi + phase + shift) * a);
        }
        return p
          ..lineTo(size.width, size.height)
          ..close();
      }

      canvas.drawPath(wave(math.pi, amp * 0.8), Paint()..color = AppColors.water.withValues(alpha: 0.35));
      canvas.drawPath(
        wave(0, amp),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.water.withValues(alpha: 0.85), const Color(0xFF0369A1)],
          ).createShader(Rect.fromLTWH(0, waterY, size.width, size.height - waterY)),
      );
      canvas.restore();
    }

    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = outline,
    );
    // Highlight stripe on the glass.
    canvas.drawLine(
      Offset(size.width * 0.16, size.height * 0.32),
      Offset(size.width * 0.16, size.height * 0.8),
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(_BottlePainter old) => old.level != level || old.phase != phase || old.outline != outline;
}
