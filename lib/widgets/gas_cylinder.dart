import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Flat gas cylinder illustration, tinted per brand.
class GasCylinder extends StatelessWidget {
  const GasCylinder({super.key, required this.color, this.height = 84});

  /// Width-to-height ratio of the drawn cylinder, shared with the photo slot
  /// in [CylinderArt] so both occupy the same footprint.
  static const double aspectRatio = 0.78;

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: height * aspectRatio,
      height: height,
      child: CustomPaint(painter: _CylinderPainter(color)),
    );
  }
}

class _CylinderPainter extends CustomPainter {
  const _CylinderPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.98),
        width: w * 0.8,
        height: h * 0.07,
      ),
      Paint()..color = const Color(0x14121417),
    );

    // Collar ring behind the shoulders.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.24, h * 0.2, w * 0.52, h * 0.1),
        Radius.circular(w * 0.05),
      ),
      Paint()..color = _shade(color, -0.28),
    );

    // Valve.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.41, h * 0.02, w * 0.18, h * 0.11),
        Radius.circular(w * 0.035),
      ),
      Paint()..color = const Color(0xFF98A0A8),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.1, w * 0.34, h * 0.06),
        Radius.circular(w * 0.025),
      ),
      Paint()..color = _shade(color, -0.18),
    );

    final body = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.05, h * 0.24, w * 0.9, h * 0.7),
      topLeft: Radius.circular(w * 0.26),
      topRight: Radius.circular(w * 0.26),
      bottomLeft: Radius.circular(w * 0.12),
      bottomRight: Radius.circular(w * 0.12),
    );
    canvas.drawRRect(body, Paint()..color = color);

    // Label band.
    canvas.save();
    canvas.clipRRect(body);
    canvas.drawRect(
      Rect.fromLTWH(w * 0.05, h * 0.44, w * 0.9, h * 0.22),
      Paint()..color = AppColors.white.withValues(alpha: 0.92),
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.05, h * 0.44, w * 0.9, h * 0.028),
      Paint()..color = color,
    );
    // Brand stripe detail.
    canvas.drawRect(
      Rect.fromLTWH(w * 0.28, h * 0.52, w * 0.44, h * 0.035),
      Paint()..color = _shade(color, 0.05),
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.34, h * 0.585, w * 0.32, h * 0.022),
      Paint()..color = _shade(color, 0.28),
    );
    canvas.restore();

    // Highlight.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.14, h * 0.32, w * 0.1, h * 0.52),
        Radius.circular(w * 0.06),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );
  }

  Color _shade(Color base, double amount) {
    final hsl = HSLColor.fromColor(base);
    final lightness = (hsl.lightness + amount).clamp(0.0, 1.0);
    return hsl.withLightness(lightness).toColor();
  }

  @override
  bool shouldRepaint(_CylinderPainter oldDelegate) => oldDelegate.color != color;
}
