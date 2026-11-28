import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Flat, stylised street map used behind the pin and tracking screens.
class MapBackdrop extends StatelessWidget {
  const MapBackdrop({
    super.key,
    this.showRoute = false,
    this.showLabels = true,
    this.routeColor = AppColors.ink,
    this.cityLabel = 'Buea',
    this.neighbourhoodLabels = const ['Bong’s Hostel', 'Molyko', 'Mile 17 Rd'],
  });

  final bool showRoute;
  final bool showLabels;
  final Color routeColor;

  /// The city named on the map, so the pin screen can name the town the
  /// customer is ordering in.
  final String cityLabel;

  /// Decorative neighbourhood captions around the city name.
  final List<String> neighbourhoodLabels;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _MapPainter(
        showRoute: showRoute,
        showLabels: showLabels,
        routeColor: routeColor,
        cityLabel: cityLabel,
        neighbourhoodLabels: neighbourhoodLabels,
      ),
      size: Size.infinite,
    );
  }
}

class _MapPainter extends CustomPainter {
  const _MapPainter({
    required this.showRoute,
    required this.showLabels,
    required this.routeColor,
    required this.cityLabel,
    required this.neighbourhoodLabels,
  });

  final bool showRoute;
  final bool showLabels;
  final Color routeColor;
  final String cityLabel;
  final List<String> neighbourhoodLabels;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.mapBase,
    );

    // Parks / green patches.
    final park = Paint()..color = AppColors.mapPark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.02, h * 0.42, w * 0.28, h * 0.2),
        const Radius.circular(14),
      ),
      park,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.68, h * 0.68, w * 0.3, h * 0.18),
        const Radius.circular(16),
      ),
      park,
    );

    // City blocks.
    final block = Paint()..color = AppColors.mapBlock;
    final blocks = <Rect>[
      Rect.fromLTWH(w * 0.06, h * 0.06, w * 0.16, h * 0.09),
      Rect.fromLTWH(w * 0.34, h * 0.03, w * 0.14, h * 0.1),
      Rect.fromLTWH(w * 0.62, h * 0.06, w * 0.2, h * 0.12),
      Rect.fromLTWH(w * 0.05, h * 0.72, w * 0.2, h * 0.12),
      Rect.fromLTWH(w * 0.4, h * 0.78, w * 0.18, h * 0.1),
      Rect.fromLTWH(w * 0.76, h * 0.34, w * 0.18, h * 0.14),
      Rect.fromLTWH(w * 0.3, h * 0.36, w * 0.16, h * 0.14),
      Rect.fromLTWH(w * 0.62, h * 0.46, w * 0.14, h * 0.12),
    ];
    for (final rect in blocks) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        block,
      );
    }

    final roadWidth = w * 0.035 < 7 ? 7.0 : w * 0.035;
    final roadEdge = Paint()
      ..color = const Color(0xFFE4E8E2)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = roadWidth + 3;
    final road = Paint()
      ..color = AppColors.mapRoad
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = roadWidth;

    final roads = <List<Offset>>[
      [const Offset(0.0, 0.22), const Offset(0.3, 0.25), const Offset(0.55, 0.3), const Offset(1.0, 0.36)],
      [const Offset(0.18, 0.0), const Offset(0.24, 0.3), const Offset(0.3, 0.62), const Offset(0.32, 1.0)],
      [const Offset(0.0, 0.62), const Offset(0.28, 0.6), const Offset(0.62, 0.58), const Offset(1.0, 0.6)],
      [const Offset(0.6, 0.0), const Offset(0.6, 0.3), const Offset(0.62, 0.58), const Offset(0.66, 1.0)],
      [const Offset(0.82, 0.0), const Offset(0.84, 0.36), const Offset(0.86, 0.7)],
      [const Offset(0.0, 0.86), const Offset(0.4, 0.84), const Offset(0.72, 0.86), const Offset(1.0, 0.88)],
      [const Offset(0.42, 0.24), const Offset(0.46, 0.5), const Offset(0.48, 0.84)],
    ];

    for (final line in roads) {
      final path = _pathFor(size, line);
      canvas.drawPath(path, roadEdge);
      canvas.drawPath(path, road);
    }

    // Warm avenue crossing the map.
    final avenue = Paint()
      ..color = AppColors.mapAvenue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = roadWidth * 1.5;
    canvas.drawPath(
      _pathFor(size, const [
        Offset(-0.05, 1.05),
        Offset(0.22, 0.72),
        Offset(0.42, 0.5),
        Offset(0.62, 0.28),
        Offset(0.78, 0.02),
      ]),
      avenue,
    );

    if (showRoute) {
      final routeShadow = Paint()
        ..color = const Color(0x33121417)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 9;
      final route = Paint()
        ..color = routeColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4.5;
      final routePath = _pathFor(size, const [
        Offset(0.3, 0.82),
        Offset(0.36, 0.7),
        Offset(0.44, 0.62),
        Offset(0.5, 0.5),
        Offset(0.56, 0.42),
        Offset(0.6, 0.34),
      ]);
      canvas.drawPath(routePath, routeShadow);
      canvas.drawPath(routePath, route);
    }

    if (showLabels) {
      const spots = [
        Offset(0.12, 0.16),
        Offset(0.62, 0.24),
        Offset(0.7, 0.74),
      ];
      for (var i = 0; i < neighbourhoodLabels.length && i < spots.length; i++) {
        _label(
          canvas,
          neighbourhoodLabels[i],
          Offset(w * spots[i].dx, h * spots[i].dy),
          w * 0.028,
        );
      }
      if (cityLabel.trim().isNotEmpty) {
        _label(canvas, cityLabel, Offset(w * 0.44, h * 0.53), w * 0.042,
            bold: true);
      }
    }
  }

  Path _pathFor(Size size, List<Offset> points) {
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final point = Offset(points[i].dx * size.width, points[i].dy * size.height);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path;
  }

  void _label(Canvas canvas, String text, Offset offset, double fontSize,
      {bool bold = false}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: const Color(0xFF8A938C),
          fontSize: fontSize.clamp(9.0, 14.0),
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0.1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) =>
          oldDelegate.showRoute != showRoute ||
        oldDelegate.showLabels != showLabels ||
        oldDelegate.routeColor != routeColor ||
        oldDelegate.cityLabel != cityLabel ||
        oldDelegate.neighbourhoodLabels != neighbourhoodLabels;
}
