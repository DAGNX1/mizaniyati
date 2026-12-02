import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// A ring chart of category totals. The centre shows the total.
class DonutChart extends StatelessWidget {
  final List<MapEntry<String, double>> data;
  final String centerLabel;
  final String centerValue;
  final double size;

  const DonutChart({
    super.key,
    required this.data,
    required this.centerLabel,
    required this.centerValue,
    this.size = 170,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _DonutPainter(
              [for (final e in data) (e.value, categoryColor(e.key))],
              AppColors.track,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(centerLabel,
                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              Text(centerValue,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<(double, Color)> parts;
  final Color track;
  _DonutPainter(this.parts, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 22.0;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = track);
    final total = parts.fold<double>(0, (a, b) => a + b.$1);
    if (total <= 0) return;
    var start = -math.pi / 2;
    const gap = 0.025;
    for (final p in parts) {
      final sweep = p.$1 / total * math.pi * 2;
      if (sweep <= 0) continue;
      final s = sweep > gap * 2 ? sweep - gap : sweep;
      canvas.drawArc(
          rect,
          start + (sweep - s) / 2,
          s,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..color = p.$2);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}
