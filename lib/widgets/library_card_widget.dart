import 'package:biblio/widgets/biblio_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class LibraryCardWidget extends StatelessWidget {
  final String username;
  final String fullName;
  final String joinedDate; // e.g., DD/MM/YYYY
  final String? avatarUrl;
  final int clubsJoinedCount;
  // final List<String> badgeNames;
  final VoidCallback onEditTap;

  const LibraryCardWidget({
    super.key,
    required this.username,
    required this.fullName,
    required this.joinedDate,
    this.avatarUrl,
    required this.clubsJoinedCount,
    // required this.badgeNames,
    required this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 92,
                  height: 92,
                  color: colorScheme.primary.withValues(alpha: 0.25),
                  child: (avatarUrl != null && avatarUrl!.isNotEmpty)
                      ? BiblioNetworkImage(
                          imageUrl: avatarUrl,
                          fallbackIcon: Icons.person_rounded,
                        )
                      : Icon(
                          Icons.person_rounded,
                          size: 46,
                          color: colorScheme.primary,
                        ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: colors.textMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'joined since $joinedDate',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onEditTap,
                icon: Icon(
                  Icons.edit_outlined,
                  size: 22,
                  color: colors.textMuted,
                ),
                tooltip: 'Edit Profile',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '$clubsJoinedCount book clubs joined',
            style: TextStyle(fontSize: 13, color: colors.textMuted),
          ),
          const SizedBox(height: 4),
          // Text(
          //   '${badgeNames.length} badges',
          //   style: TextStyle(fontSize: 13, color: colors.textMuted),
          // ),
          // const SizedBox(height: 12),
          // SizedBox(
          //   height: 48,
          //   child: ListView.separated(
          //     scrollDirection: Axis.horizontal,
          //     itemCount: badgeNames.isEmpty ? 5 : badgeNames.length,
          //     separatorBuilder: (_, _) => const SizedBox(width: 12),
          //     itemBuilder: (context, index) {
          //       final hasBadge = index < badgeNames.length;
          //       final label = hasBadge ? badgeNames[index] : 'Locked Badge';
          //       return Tooltip(
          //         message: label,
          //         child: CircleAvatar(
          //           radius: 23,
          //           backgroundColor: hasBadge
          //               ? colorScheme.primary.withValues(alpha: 0.25)
          //               : colorScheme.surfaceContainerHighest,
          //           child: Icon(
          //             Icons.emoji_events_outlined,
          //             size: 20,
          //             color: hasBadge ? colorScheme.primary : colors.textMuted,
          //           ),
          //         ),
          //       );
          //     },
          //   ),
          // ),
        ],
      ),
    );
  }
}
