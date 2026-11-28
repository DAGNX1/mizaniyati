import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

class GroupedBars extends StatelessWidget {
  final List<(double, double)> data; // (income, expense) per group
  final List<String> labels;
  final double height;

  const GroupedBars({
    super.key,
    required this.data,
    required this.labels,
    this.height = 180,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _BarsPainter(data: data, labels: labels),
        size: Size.infinite,
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<(double, double)> data;
  final List<String> labels;

  _BarsPainter({required this.data, required this.labels});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    var maxV = 0.0;
    for (final g in data) {
      maxV = math.max(maxV, math.max(g.$1, g.$2));
    }
    if (maxV <= 0) maxV = 1;

    const labelSpace = 22.0;
    final chartH = size.height - labelSpace;
    final groupW = size.width / data.length;
    const barW = 7.0;
    const gap = 4.0;

    final incomePaint = Paint()..color = AppColors.income;
    final expensePaint = Paint()..color = AppColors.primary;
    final bgPaint = Paint()..color = AppColors.track;

    for (var i = 0; i < data.length; i++) {
      final cx = groupW * i + groupW / 2;
      final totalW = barW * 2 + gap;
      final x1 = cx - totalW / 2;
      final x2 = x1 + barW + gap;

      for (final x in [x1, x2]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 0, barW, chartH),
              const Radius.circular(barW / 2)),
          bgPaint,
        );
      }

      final hInc = chartH * (data[i].$1 / maxV);
      final hExp = chartH * (data[i].$2 / maxV);
      if (hInc > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x1, chartH - hInc, barW, hInc),
              const Radius.circular(barW / 2)),
          incomePaint,
        );
      }
      if (hExp > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x2, chartH - hExp, barW, hExp),
              const Radius.circular(barW / 2)),
          expensePaint,
        );
      }

      if (i < labels.length && labels[i].isNotEmpty) {
        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10,
              color: AppColors.textMuted,
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: groupW);
        tp.paint(canvas, Offset(cx - tp.width / 2, chartH + 6));
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.data != data || old.labels != labels;
}
