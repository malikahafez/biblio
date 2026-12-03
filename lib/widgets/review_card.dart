import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ReviewCard extends StatelessWidget {
  final String reviewerName;
  final String? avatarUrl;
  final String formattedDate; // e.g., DD/MM/YYYY hh:mm
  final String reviewText;
  final int rating; // 1 to 5
  final bool containsSpoiler;
  final bool hideSpoilerByDefault;
  final Map<String, int> reactions; // e.g., {'like': 4, 'heart': 2, 'wow': 1, 'smile': 3}
  final ValueChanged<String> onReact;

  const ReviewCard({
    super.key,
    required this.reviewerName,
    this.avatarUrl,
    required this.formattedDate,
    required this.reviewText,
    required this.rating,
    this.containsSpoiler = false,
    this.hideSpoilerByDefault = true,
    required this.reactions,
    required this.onReact,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return _ReviewCardBody(
      reviewerName: reviewerName,
      avatarUrl: avatarUrl,
      formattedDate: formattedDate,
      reviewText: reviewText,
      rating: rating,
      containsSpoiler: containsSpoiler,
      initiallyMasked: containsSpoiler && hideSpoilerByDefault,
      reactions: reactions,
      onReact: onReact,
      surfaceColor: colors.surfaceCard,
      mutedColor: colors.textMuted,
      primaryColor: colorScheme.primary,
      onSurfaceColor: colorScheme.onSurface,
    );
  }
}

class _ReviewCardBody extends StatefulWidget {
  final String reviewerName;
  final String? avatarUrl;
  final String formattedDate;
  final String reviewText;
  final int rating;
  final bool containsSpoiler;
  final bool initiallyMasked;
  final Map<String, int> reactions;
  final ValueChanged<String> onReact;
  final Color surfaceColor;
  final Color mutedColor;
  final Color primaryColor;
  final Color onSurfaceColor;

  const _ReviewCardBody({
    required this.reviewerName,
    this.avatarUrl,
    required this.formattedDate,
    required this.reviewText,
    required this.rating,
    required this.containsSpoiler,
    required this.initiallyMasked,
    required this.reactions,
    required this.onReact,
    required this.surfaceColor,
    required this.mutedColor,
    required this.primaryColor,
    required this.onSurfaceColor,
  });

  @override
  State<_ReviewCardBody> createState() => _ReviewCardBodyState();
}

class _ReviewCardBodyState extends State<_ReviewCardBody> {
  late bool _isMasked;

  @override
  void initState() {
    super.initState();
    _isMasked = widget.initiallyMasked;
  }

  @override
  Widget build(BuildContext context) {
    final reactionOptions = [
      {'key': 'like', 'icon': Icons.thumb_up, 'color': Colors.amber.shade700},
      {'key': 'heart', 'icon': Icons.favorite, 'color': Colors.redAccent},
      {'key': 'wow', 'icon': Icons.sentiment_satisfied_alt, 'color': Colors.orange},
      {'key': 'smile', 'icon': Icons.tag_faces, 'color': Colors.amber.shade600},
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.surfaceColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: widget.primaryColor.withValues(alpha: 0.2),
            backgroundImage:
                (widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty)
                    ? NetworkImage(widget.avatarUrl!)
                    : null,
            child: (widget.avatarUrl == null || widget.avatarUrl!.isEmpty)
                ? Text(
                    widget.reviewerName.isNotEmpty
                        ? widget.reviewerName[0].toUpperCase()
                        : 'U',
                    style: TextStyle(
                      color: widget.primaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.reviewerName,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: widget.onSurfaceColor,
                      ),
                    ),
                    Text(
                      widget.formattedDate,
                      style: TextStyle(fontSize: 11, color: widget.mutedColor),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_isMasked)
                  GestureDetector(
                    onTap: () => setState(() => _isMasked = false),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: widget.primaryColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.visibility_off_outlined,
                            size: 16,
                            color: widget.primaryColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Spoiler detected — tap to reveal',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: widget.primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Text(
                    widget.reviewText,
                    style: TextStyle(
                      fontSize: 13,
                      color: widget.onSurfaceColor,
                      height: 1.35,
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: List.generate(5, (idx) {
                        final filled = idx < widget.rating;
                        return Icon(
                          filled ? Icons.star : Icons.star_border,
                          size: 16,
                          color: widget.primaryColor,
                        );
                      }),
                    ),
                    Row(
                      children: reactionOptions.map((opt) {
                        final key = opt['key'] as String;
                        final count = widget.reactions[key] ?? 0;
                        return GestureDetector(
                          onTap: () => widget.onReact(key),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Row(
                              children: [
                                Icon(
                                  opt['icon'] as IconData,
                                  size: 15,
                                  color: opt['color'] as Color,
                                ),
                                if (count > 0) ...[
                                  const SizedBox(width: 2),
                                  Text(
                                    '$count',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: widget.mutedColor,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}