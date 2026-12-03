import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class DiscussionCommentItem {
  final String id;
  final String authorName;
  final String? authorAvatarUrl;
  final String formattedDate;
  final String text;
  final bool containsSpoiler;
  final Map<String, int> reactions;
  final String? replyToAuthor;

  const DiscussionCommentItem({
    required this.id,
    required this.authorName,
    this.authorAvatarUrl,
    required this.formattedDate,
    required this.text,
    this.containsSpoiler = false,
    this.reactions = const {},
    this.replyToAuthor,
  });
}

class DiscussionPostCard extends StatefulWidget {
  final String postId;
  final String authorName;
  final String? authorAvatarUrl;
  final String formattedDate;
  final String bodyText;
  final bool containsSpoiler;
  final bool hideSpoilerByDefault;
  final int commentCount;
  final Map<String, int> postReactions;
  final List<DiscussionCommentItem> previewComments;
  final ValueChanged<String> onReactPost;
  final Function(String commentId, String reactionKey) onReactComment;
  final Function(String? replyToAuthor) onReply;
  final VoidCallback? onOpenFullThread;

  const DiscussionPostCard({
    super.key,
    required this.postId,
    required this.authorName,
    this.authorAvatarUrl,
    required this.formattedDate,
    required this.bodyText,
    this.containsSpoiler = false,
    this.hideSpoilerByDefault = true,
    required this.commentCount,
    required this.postReactions,
    this.previewComments = const [],
    required this.onReactPost,
    required this.onReactComment,
    required this.onReply,
    this.onOpenFullThread,
  });

  @override
  State<DiscussionPostCard> createState() => _DiscussionPostCardState();
}

class _DiscussionPostCardState extends State<DiscussionPostCard> {
  late bool _isPostMasked;

  @override
  void initState() {
    super.initState();
    _isPostMasked = widget.containsSpoiler && widget.hideSpoilerByDefault;
  }

  Widget _buildReactionBar({
    required Map<String, int> counts,
    required ValueChanged<String> onSelect,
    required Color mutedColor,
    required Color onSurfaceColor,
    int? commentCount,
    VoidCallback? onCommentTap,
    bool showReplyLabel = false,
    VoidCallback? onReplyTap,
  }) {
    final options = [
      {'key': 'like', 'icon': Icons.thumb_up, 'color': Colors.amber.shade700},
      {'key': 'heart', 'icon': Icons.favorite, 'color': Colors.redAccent},
      {'key': 'wow', 'icon': Icons.sentiment_satisfied_alt, 'color': Colors.orange},
      {'key': 'smile', 'icon': Icons.tag_faces, 'color': Colors.amber.shade600},
    ];

    return Row(
      children: [
        if (commentCount != null) ...[
          GestureDetector(
            onTap: onCommentTap,
            child: Row(
              children: [
                Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 16,
                  color: onSurfaceColor,
                ),
                const SizedBox(width: 4),
                Text(
                  '$commentCount',
                  style: TextStyle(fontSize: 12, color: mutedColor),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
        ...options.map((opt) {
          final key = opt['key'] as String;
          final count = counts[key] ?? 0;
          return GestureDetector(
            onTap: () => onSelect(key),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  Icon(
                    opt['icon'] as IconData,
                    size: 16,
                    color: opt['color'] as Color,
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 2),
                    Text(
                      '$count',
                      style: TextStyle(fontSize: 11, color: mutedColor),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        const Spacer(),
        if (showReplyLabel)
          GestureDetector(
            onTap: onReplyTap,
            child: Text(
              'reply',
              style: TextStyle(
                fontSize: 12,
                color: mutedColor,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: colorScheme.primary.withValues(alpha: 0.2),
                backgroundImage: (widget.authorAvatarUrl != null &&
                        widget.authorAvatarUrl!.isNotEmpty)
                    ? NetworkImage(widget.authorAvatarUrl!)
                    : null,
                child: (widget.authorAvatarUrl == null ||
                        widget.authorAvatarUrl!.isEmpty)
                    ? Icon(Icons.person, color: colorScheme.primary)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.formattedDate,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isPostMasked)
            GestureDetector(
              onTap: () => setState(() => _isPostMasked = false),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Spoiler detected — tap to reveal discussion post',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Text(
              widget.bodyText,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: colorScheme.onSurface,
              ),
            ),
          const SizedBox(height: 14),
          _buildReactionBar(
            counts: widget.postReactions,
            onSelect: widget.onReactPost,
            mutedColor: colors.textMuted,
            onSurfaceColor: colorScheme.onSurface,
            commentCount: widget.commentCount,
            onCommentTap: () => widget.onReply(null),
          ),
          if (widget.previewComments.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...widget.previewComments.map((comment) {
              return Column(
                children: [
                  Divider(height: 16, color: colorScheme.outlineVariant),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor:
                            colorScheme.primary.withValues(alpha: 0.2),
                        backgroundImage: (comment.authorAvatarUrl != null &&
                                comment.authorAvatarUrl!.isNotEmpty)
                            ? NetworkImage(comment.authorAvatarUrl!)
                            : null,
                        child: (comment.authorAvatarUrl == null ||
                                comment.authorAvatarUrl!.isEmpty)
                            ? Text(
                                comment.authorName.isNotEmpty
                                    ? comment.authorName[0].toUpperCase()
                                    : 'U',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  comment.replyToAuthor != null
                                      ? '${comment.authorName} ▸ @${comment.replyToAuthor}'
                                      : comment.authorName,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                                Text(
                                  comment.formattedDate,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              comment.text,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildReactionBar(
                              counts: comment.reactions,
                              onSelect: (key) =>
                                  widget.onReactComment(comment.id, key),
                              mutedColor: colors.textMuted,
                              onSurfaceColor: colorScheme.onSurface,
                              showReplyLabel: true,
                              onReplyTap: () =>
                                  widget.onReply(comment.authorName),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }),
          ],
          if (widget.onOpenFullThread != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: widget.onOpenFullThread,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'open thread',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}