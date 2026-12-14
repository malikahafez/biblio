import 'package:biblio/widgets/biblio_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class CurrentSerialCard extends StatelessWidget {
  final String? bookTitle;
  final String? coverUrl;
  final double progress;
  final VoidCallback onTap;
  final VoidCallback onAddNewSerial;

  const CurrentSerialCard({
    super.key,
    this.bookTitle,
    this.coverUrl,
    this.progress = 0.0,
    required this.onTap,
    required this.onAddNewSerial,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final hasActiveSerial = bookTitle != null && bookTitle!.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: hasActiveSerial
          ? InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Column(
                children: [
                  Text(
                    'Current Serial',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      height: 120,
                      width: double.infinity,
                      color: colorScheme.surfaceContainerHighest,
                      child: (coverUrl != null && coverUrl!.isNotEmpty)
                          ? BiblioNetworkImage(
                              imageUrl: coverUrl,
                              fallbackIcon: Icons.auto_stories_rounded,
                              fallbackLabel: bookTitle,
                            )
                          : Icon(
                              Icons.image_outlined,
                              size: 44,
                              color: colors.textMuted,
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${(progress * 100).round()}% read • $bookTitle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Text(
                    'No Active Serial',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: onAddNewSerial,
                    icon: const Icon(Icons.add),
                    label: const Text('Add New Serial'),
                  ),
                ],
              ),
            ),
    );
  }
}
