import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/usage_survey.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Dark glass telemetry card that estimates what is left in the cylinder.
///
/// The ring, the percentage, the days counter and the decline curve are all
/// driven by one reveal animation, so a recalibration morphs every number
/// together instead of snapping between values.
class GasDepletionCard extends StatefulWidget {
  const GasDepletionCard({
    super.key,
    required this.depletion,
    required this.onRecalibrate,
    required this.onRefill,
    required this.onShowEstimateInfo,
  });

  final GasDepletion depletion;
  final VoidCallback onRecalibrate;
  final VoidCallback onRefill;

  /// Opens the estimation terms; the gauge is a model, never a sensor.
  final VoidCallback onShowEstimateInfo;

  @override
  State<GasDepletionCard> createState() => _GasDepletionCardState();
}

class _GasDepletionCardState extends State<GasDepletionCard>
    with TickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// Only runs in the urgent state, so a healthy card never keeps a ticker
  /// alive (and never keeps widget tests from settling).
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  double _from = 0;
  late double _to = widget.depletion.fraction;

  @override
  void initState() {
    super.initState();
    _reveal.forward();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant GasDepletionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.depletion.fraction != widget.depletion.fraction) {
      _from = _value;
      _to = widget.depletion.fraction;
      _reveal.forward(from: 0);
    }
    _syncPulse();
  }

  void _syncPulse() {
    if (widget.depletion.isLow) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  double get _value =>
      _lerp(_from, _to, Curves.easeOutCubic.transform(_reveal.value));

  @override
  void dispose() {
    _reveal.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final depletion = widget.depletion;

    return Container(
      key: const ValueKey('smart-gas-card'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1F25), Color(0xFF0E1114)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0E1114).withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            // Warm brand glow bleeding in from the top-right corner.
            Positioned(
              top: -62,
              right: -48,
              child: IgnorePointer(
                child: Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.flame.withValues(alpha: 0.26),
                        AppColors.flame.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: AnimatedBuilder(
                animation: Listenable.merge([_reveal, _pulse]),
                builder: (context, _) {
                  final value = _value;
                  final color = _gaugeColor(value);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Header(
                        depletion: depletion,
                        pulse: _pulse.value,
                        onRecalibrate: widget.onRecalibrate,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _Gauge(value: value, color: color),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _days(value, depletion).toStringAsFixed(0),
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: AppColors.white,
                                    fontSize: 26,
                                    height: 1,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.8,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  t.smartGasDaysLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 44,
                                  width: double.infinity,
                                  child: CustomPaint(
                                    key: const ValueKey('smart-gas-sparkline'),
                                    painter: _ProjectionPainter(
                                      projection: depletion.projection,
                                      color: color,
                                      progress: Curves.easeOutCubic
                                          .transform(_reveal.value),
                                      pulse: _pulse.value,
                                      low: depletion.isLow,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(
                                      t.smartGasToday,
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.38),
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      t.smartGasHorizon(
                                        GasDepletion.projectionDays,
                                      ),
                                      style: TextStyle(
                                        color: Colors.white
                                            .withValues(alpha: 0.38),
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Tooltip(
                            message: t.estimateDisclaimerReview,
                            child: InkWell(
                              key: const ValueKey('smart-gas-estimate-info'),
                              borderRadius: BorderRadius.circular(8),
                              onTap: widget.onShowEstimateInfo,
                              child: SizedBox(
                                width: 22,
                                height: 32,
                                child: Center(
                                  child: Icon(
                                    Icons.info_outline_rounded,
                                    size: 14,
                                    color:
                                        Colors.white.withValues(alpha: 0.45),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              t.smartGasSummary(
                                _kg(depletion.survey.sizeKg),
                                depletion.survey.householdSize,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 32,
                            child: FilledButton(
                              key: const ValueKey('smart-gas-refill'),
                              onPressed: widget.onRefill,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.flame,
                                foregroundColor: AppColors.white,
                                minimumSize: const Size(0, 32),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: Text(t.smartGasRefill),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Days remaining at the animated fraction, using the estimate's own rate.
  static double _days(double value, GasDepletion depletion) {
    if (value <= 0 || depletion.totalDays <= 0) return 0;
    return depletion.totalDays * value;
  }

  static String _kg(double size) =>
      size == size.roundToDouble() ? size.toStringAsFixed(0) : size.toStringAsFixed(1);
}

class _Header extends StatelessWidget {
  const _Header({
    required this.depletion,
    required this.pulse,
    required this.onRecalibrate,
  });

  final GasDepletion depletion;
  final double pulse;
  final VoidCallback onRecalibrate;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final level = depletion.level;

    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppColors.flame.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.local_fire_department_rounded,
            size: 14,
            color: AppColors.flame,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t.smartGasTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.1,
            ),
          ),
        ),
        if (level != GasLevel.healthy) ...[
          _LowBadge(
            urgent: level == GasLevel.urgent,
            pulse: pulse,
            label: level == GasLevel.urgent
                ? t.smartGasRunningLow
                : t.smartGasLowSoon,
          ),
          const SizedBox(width: 2),
        ],
        IconButton(
          key: const ValueKey('smart-gas-recalibrate'),
          onPressed: onRecalibrate,
          tooltip: t.smartGasRecalibrate,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          icon: Icon(
            Icons.tune_rounded,
            size: 16,
            color: Colors.white.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}

class _LowBadge extends StatelessWidget {
  const _LowBadge({
    required this.urgent,
    required this.pulse,
    required this.label,
  });

  final bool urgent;
  final double pulse;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = urgent ? const Color(0xFFFF6A3D) : const Color(0xFFFFB224);
    return Container(
      key: const ValueKey('smart-gas-low-badge'),
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14 + pulse * 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.55 + pulse * 0.45),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: color,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return SizedBox(
      width: 116,
      height: 116,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            key: const ValueKey('smart-gas-gauge'),
            painter: _GaugePainter(value: value, color: color),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${(value * 100).round()}%',
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 22,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  t.smartGasRemainingLabel.toUpperCase(),
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.42),
                    fontSize: 7.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color _gaugeColor(double fraction) {
  const urgent = Color(0xFFFF4B2E);
  const warning = Color(0xFFFFB224);
  const healthy = Color(0xFF2ED8B0);
  if (fraction >= 0.5) return healthy;
  if (fraction >= 0.25) {
    return Color.lerp(warning, healthy, (fraction - 0.25) / 0.25)!;
  }
  return Color.lerp(urgent, warning, fraction / 0.25)!;
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// 270° ring with clock ticks, a soft track and a glowing tip.
class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.value, required this.color});

  final double value;
  final Color color;

  static const double _start = math.pi * 0.75;
  static const double _sweep = math.pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 9;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.08);
    canvas.drawArc(rect, _start, _sweep, false, track);

    // Clock ticks: a quiet nod to a dial without adding noise to the card.
    final tick = Paint()
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.1);
    for (var i = 0; i < 24; i++) {
      final angle = _start + _sweep * i / 23;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * (radius - 6),
        center + direction * (radius - 2.5),
        tick,
      );
    }

    final clamped = value.clamp(0.0, 1.0);
    if (clamped <= 0.001) return;

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: _start,
        endAngle: _start + _sweep,
        colors: [color.withValues(alpha: 0.35), color],
      ).createShader(rect);
    canvas.drawArc(rect, _start, _sweep * clamped, false, arc);

    final tipAngle = _start + _sweep * clamped;
    final tip = center +
        Offset(math.cos(tipAngle), math.sin(tipAngle)) * radius;
    canvas.drawCircle(
      tip,
      8,
      Paint()..color = color.withValues(alpha: 0.18),
    );
    canvas.drawCircle(tip, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

/// Area + line for the projected decline, revealed left to right.
class _ProjectionPainter extends CustomPainter {
  _ProjectionPainter({
    required this.projection,
    required this.color,
    required this.progress,
    required this.pulse,
    required this.low,
  });

  final List<double> projection;
  final Color color;
  final double progress;
  final double pulse;
  final bool low;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || projection.isEmpty) return;
    final width = size.width;
    final height = size.height;

    double y(double value) => 3 + (1 - value) * (height - 6);

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (final level in [0.0, 0.5, 1.0]) {
      _dashedLine(canvas, Offset(0, y(level)), width, grid);
    }

    // The 25% line marks where the card switches to its alert state.
    _dashedLine(
      canvas,
      Offset(0, y(0.25)),
      width,
      Paint()
        ..color = color.withValues(alpha: 0.28)
        ..strokeWidth = 1,
    );

    final points = <Offset>[
      for (var i = 0; i < projection.length; i++)
        Offset(width * i / (projection.length - 1), y(projection[i])),
    ];

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      final midX = (previous.dx + current.dx) / 2;
      line.cubicTo(midX, previous.dy, midX, current.dy, current.dx, current.dy);
    }

    final area = Path.from(line)
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, width * progress.clamp(0.0, 1.0), height));
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.30),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, 0, width, height)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    canvas.drawCircle(points.first, 2.6, Paint()..color = color);
    if (low) {
      canvas.drawCircle(
        points.first,
        4 + pulse * 4,
        Paint()..color = color.withValues(alpha: 0.18 * (1 - pulse)),
      );
    }
    canvas.restore();
  }

  void _dashedLine(Canvas canvas, Offset start, double width, Paint paint) {
    const dash = 3.0;
    const gap = 4.0;
    var x = start.dx;
    while (x < width) {
      canvas.drawLine(
        Offset(x, start.dy),
        Offset(math.min(x + dash, width), start.dy),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _ProjectionPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.pulse != pulse ||
      oldDelegate.low != low ||
      oldDelegate.projection != projection;
}
