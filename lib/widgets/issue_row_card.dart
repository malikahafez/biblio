import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'reading_progress_ring.dart';

class IssueRowCard extends StatelessWidget {
  final int issueNumber;
  final String title;
  final double progress; // 0.0 to 1.0
  final bool isLocked;
  final VoidCallback onTap;

  const IssueRowCard({
    super.key,
    required this.issueNumber,
    required this.title,
    required this.progress,
    this.isLocked = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: isLocked ? 0.65 : 1.0,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              ReadingProgressRing(
                progress: progress,
                size: 46,
                strokeWidth: 4.5,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Issue $issueNumber — $title',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 6,
                      width: 145,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isLocked ? Icons.lock_outline : Icons.chevron_right,
                color: colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}