import 'package:biblio/widgets/biblio_network_image.dart';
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
  final Map<String, int>
  reactions; // e.g., {'like': 4, 'heart': 2, 'wow': 1, 'smile': 3}
  final String? selectedReaction;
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
    this.selectedReaction,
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
      selectedReaction: selectedReaction,
      onReact: onReact,
      surfaceColor: colors.surfaceCard,
      mutedColor: colors.textMuted,
      primaryColor: colorScheme.primary,
      onSurfaceColor: colorScheme.onSurface,
      surfaceHighestColor: colorScheme.surfaceContainerHighest,
      outlineVariantColor: colorScheme.outlineVariant,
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
  final String? selectedReaction;
  final ValueChanged<String> onReact;
  final Color surfaceColor;
  final Color mutedColor;
  final Color primaryColor;
  final Color onSurfaceColor;
  final Color surfaceHighestColor;
  final Color outlineVariantColor;

  const _ReviewCardBody({
    required this.reviewerName,
    this.avatarUrl,
    required this.formattedDate,
    required this.reviewText,
    required this.rating,
    required this.containsSpoiler,
    required this.initiallyMasked,
    required this.reactions,
    this.selectedReaction,
    required this.onReact,
    required this.surfaceColor,
    required this.mutedColor,
    required this.primaryColor,
    required this.onSurfaceColor,
    required this.surfaceHighestColor,
    required this.outlineVariantColor,
  });

  @override
  State<_ReviewCardBody> createState() => _ReviewCardBodyState();
}

class _ReviewCardBodyState extends State<_ReviewCardBody> {
  static const List _reactionOptions = [
    {'key': 'like', 'emoji': '👍'},
    {'key': 'heart', 'emoji': '❤️'},
    {'key': 'wow', 'emoji': '😮'},
    {'key': 'smile', 'emoji': '😄'},
  ];

  late bool _isMasked;
  late String? _activeReaction;
  final Map<String, int> _reactionDeltas = {};

  @override
  void initState() {
    super.initState();
    _isMasked = widget.initiallyMasked;
    _activeReaction = widget.selectedReaction;
  }

  @override
  void didUpdateWidget(covariant _ReviewCardBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.containsSpoiler && widget.containsSpoiler) {
      _isMasked = widget.initiallyMasked;
    }
    if (oldWidget.reactions != widget.reactions) {
      _reactionDeltas.clear();
    }
    if (oldWidget.selectedReaction != widget.selectedReaction &&
        widget.selectedReaction != null) {
      _activeReaction = widget.selectedReaction;
    }
  }

  void _handleReactionTap(String reactionKey) {
    setState(() {
      if (_activeReaction == reactionKey) {
        _reactionDeltas[reactionKey] = (_reactionDeltas[reactionKey] ?? 0) - 1;
        _activeReaction = null;
      } else {
        if (_activeReaction != null) {
          final prevKey = _activeReaction!;
          _reactionDeltas[prevKey] = (_reactionDeltas[prevKey] ?? 0) - 1;
        }
        _reactionDeltas[reactionKey] = (_reactionDeltas[reactionKey] ?? 0) + 1;
        _activeReaction = reactionKey;
      }
    });
    widget.onReact(reactionKey);
  }

  Widget _buildReactionChip({
    required BuildContext context,
    required String emoji,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 380;
    final bgColor = isSelected
        ? widget.primaryColor.withValues(alpha: 0.18)
        : widget.surfaceHighestColor;
    final borderColor = isSelected
        ? widget.primaryColor
        : widget.outlineVariantColor.withValues(alpha: 0.4);
    final textColor = isSelected ? widget.primaryColor : widget.mutedColor;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      constraints: const BoxConstraints(minHeight: 28),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 8 : 10,
              vertical: isCompact ? 4 : 5,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(emoji, style: TextStyle(fontSize: isCompact ? 12 : 13)),
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: isCompact ? 11 : 12,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clampedRating = widget.rating.clamp(0, 5);
    final isCompact = MediaQuery.sizeOf(context).width < 380;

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
          BiblioAvatarImage(
            imageUrl: widget.avatarUrl,
            radius: 22,
            fallbackText: widget.reviewerName,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        widget.reviewerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: widget.onSurfaceColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                  children: List.generate(5, (idx) {
                    final filled = idx < clampedRating;
                    return Icon(
                      filled ? Icons.star : Icons.star_border,
                      size: isCompact ? 15 : 16,
                      color: widget.primaryColor,
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _reactionOptions.map((opt) {
                    final key = opt['key']!;
                    final emoji = opt['emoji']!;
                    final baseCount = widget.reactions[key] ?? 0;
                    final rawCount = baseCount + (_reactionDeltas[key] ?? 0);
                    final count = rawCount < 0 ? 0 : rawCount;
                    final isSelected = _activeReaction == key;

                    return _buildReactionChip(
                      context: context,
                      emoji: emoji,
                      count: count,
                      isSelected: isSelected,
                      onTap: () => _handleReactionTap(key),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
