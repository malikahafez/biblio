import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class BookItemCard extends StatelessWidget {
  final String title;
  final String author;
  final String? coverUrl;
  final String? subtitleTag;
  final VoidCallback onTap;
  final Widget? trailing;
  final double? rating;

  const BookItemCard({
    super.key,
    required this.title,
    required this.author,
    this.coverUrl,
    this.subtitleTag,
    required this.onTap,
    this.trailing,
    this.rating,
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
            CircleAvatar(
              radius: 26,
              backgroundColor: colorScheme.surfaceContainerHighest,
              backgroundImage: (coverUrl != null && coverUrl!.isNotEmpty)
                  ? NetworkImage(coverUrl!)
                  : null,
              child: (coverUrl == null || coverUrl!.isEmpty)
                  ? Icon(Icons.book, color: colors.textMuted)
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 5,
                    width: 110,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
