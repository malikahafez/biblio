import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class MonthlyIssuePoint {
  final String label; // e.g., "Jan" or "Jan 2025"
  final int issuesRead;

  const MonthlyIssuePoint({
    required this.label,
    required this.issuesRead,
  });
}

class MonthlyIssuesChart extends StatelessWidget {
  final List<MonthlyIssuePoint> points;
  final double height;

  const MonthlyIssuesChart({
    super.key,
    required this.points,
    this.height = 180,
  });

  List<MonthlyIssuePoint> _effectivePoints() {
    if (points.isNotEmpty) return points;

    const monthNames = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final now = DateTime.now();
    return List.generate(6, (index) {
      final dt = DateTime(now.year, now.month - (5 - index), 1);
      return MonthlyIssuePoint(
        label: monthNames[dt.month - 1],
        issuesRead: 0,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final muted = context.appColors.textMuted;
    final displayPoints = _effectivePoints();

    final maxValRaw = displayPoints
        .map((p) => p.issuesRead)
        .reduce((a, b) => a > b ? a : b);
    final maxAxisVal =
        maxValRaw == 0 ? 10 : ((maxValRaw / 10).ceil() * 10).clamp(10, 1000);
    const steps = 4;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 340;
        final yAxisWidth = isCompact ? 24.0 : 28.0;

        return SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Y-Axis Labels
              SizedBox(
                width: yAxisWidth,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(steps + 1, (i) {
                    final val = ((maxAxisVal / steps) * (steps - i)).round();
                    return Text(
                      '$val',
                      style: TextStyle(fontSize: 10, color: muted),
                    );
                  }),
                ),
              ),
              const SizedBox(width: 8),
              // Plot Area + X-Axis Labels
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: CustomPaint(
                          painter: _LineChartPainter(
                            points: displayPoints,
                            maxValue: maxAxisVal.toDouble(),
                            steps: steps,
                            lineColor: colorScheme.primary,
                            gridColor: colorScheme.outlineVariant,
                            pointBorderColor: colorScheme.surface,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _axisTickLabels(
                        displayPoints,
                        maxLabels: isCompact ? 4 : 6,
                      ).map((lbl) {
                        return Text(
                          lbl,
                          style: TextStyle(fontSize: 9, color: muted),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<String> _axisTickLabels(
    List<MonthlyIssuePoint> items, {
    int maxLabels = 6,
  }) {
    if (items.length <= maxLabels) {
      return items.map((e) => e.label).toList();
    }
    final indices = <int>{
      0,
      (items.length * 0.25).round(),
      (items.length * 0.5).round(),
      (items.length * 0.75).round(),
      items.length - 1,
    }.toList()
      ..sort();
    return indices.map((i) => items[i].label).toList();
  }
}

class _LineChartPainter extends CustomPainter {
  final List<MonthlyIssuePoint> points;
  final double maxValue;
  final int steps;
  final Color lineColor;
  final Color gridColor;
  final Color pointBorderColor;

  _LineChartPainter({
    required this.points,
    required this.maxValue,
    required this.steps,
    required this.lineColor,
    required this.gridColor,
    required this.pointBorderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.55)
      ..strokeWidth = 1;

    for (int i = 0; i <= steps; i++) {
      final y = (size.height / steps) * i;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (points.isEmpty || maxValue <= 0) return;

    final dx = points.length == 1
        ? size.width / 2
        : size.width / (points.length - 1);

    final offsets = List.generate(points.length, (i) {
      final x = points.length == 1 ? dx : dx * i;
      final normalizedY = (points[i].issuesRead / maxValue).clamp(0.0, 1.0);
      final y = size.height - (normalizedY * size.height);
      return Offset(x, y);
    });

    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (int i = 1; i < offsets.length; i++) {
      final prev = offsets[i - 1];
      final curr = offsets[i];
      final midX = (prev.dx + curr.dx) / 2;
      linePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    }

    // Subtle gradient fill beneath the curve
    if (offsets.length > 1) {
      final fillPath = Path.from(linePath)
        ..lineTo(offsets.last.dx, size.height)
        ..lineTo(offsets.first.dx, size.height)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.18),
            lineColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.fill;

      canvas.drawPath(fillPath, fillPaint);
    }

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(linePath, linePaint);

    final dotFill = Paint()
      ..color = lineColor
      ..style = PaintingStyle.fill;
    final dotStroke = Paint()
      ..color = pointBorderColor
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    for (final pt in offsets) {
      canvas.drawCircle(pt, 4, dotFill);
      canvas.drawCircle(pt, 4, dotStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.lineColor != lineColor;
  }
}