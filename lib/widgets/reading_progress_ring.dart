import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ReadingProgressRing extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final double size;
  final double strokeWidth;
  final bool showReadCaption;

  const ReadingProgressRing({
    super.key,
    required this.progress,
    this.size = 112,
    this.strokeWidth = 10,
    this.showReadCaption = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final muted = context.appColors.textMuted;
    final clamped = progress.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: clamped,
              strokeWidth: strokeWidth,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: size >= 90 ? 22 : 12,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              if (showReadCaption)
                Text(
                  'read',
                  style: TextStyle(
                    fontSize: 12,
                    color: muted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}