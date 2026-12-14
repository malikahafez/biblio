import 'package:biblio/widgets/biblio_network_image.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ClubSummaryCard extends StatelessWidget {
  final String clubName;
  final String bookTitle;
  final String? coverUrl;
  final int rating; // 0 to 5
  final bool isPrivate;
  final VoidCallback onTap;

  const ClubSummaryCard({
    super.key,
    required this.clubName,
    required this.bookTitle,
    this.coverUrl,
    this.rating = 0,
    this.isPrivate = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 82,
                height: 82,
                color: colorScheme.surfaceContainerHighest,
                child: (coverUrl != null && coverUrl!.isNotEmpty)
                    ? BiblioNetworkImage(
                              imageUrl: coverUrl,
                              fallbackIcon: Icons.auto_stories_rounded,
                              fallbackLabel: bookTitle,
                            )
                    : Icon(
                        Icons.image_outlined,
                        size: 32,
                        color: colorScheme.primary,
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          clubName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (isPrivate)
                        Icon(
                          Icons.lock_outline,
                          size: 15,
                          color: colors.textMuted,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 10,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bookTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: List.generate(5, (idx) {
                      final filled = idx < rating;
                      return Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          filled ? Icons.star : Icons.star_border,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}