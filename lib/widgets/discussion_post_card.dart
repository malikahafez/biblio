import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class DiscussionPostCard extends StatefulWidget {
  final String postId;
  final String authorName;
  final String? authorAvatarUrl;
  final String formattedDate;
  final String bodyText;
  final bool containsSpoiler;
  final bool hideSpoilerByDefault;
  final int commentCount;
  final Map postReactions;
  final List replies;
  final Function(String reactionKey) onReactPost;
  final Function(String commentId, String reactionKey) onReactComment;
  final Function(String? replyToAuthor) onReply;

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
    this.replies = const [],
    required this.onReactPost,
    required this.onReactComment,
    required this.onReply,
  });

  @override
  State<DiscussionPostCard> createState() => _DiscussionPostCardState();
}

class _DiscussionPostCardState extends State<DiscussionPostCard> {
  late bool _spoilerRevealed =
      !widget.containsSpoiler || !widget.hideSpoilerByDefault;
  bool _showReplies = false;
  final Set _revealedReplyIds = {};

  @override
  void didUpdateWidget(covariant DiscussionPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.containsSpoiler || !widget.hideSpoilerByDefault) {
      _spoilerRevealed = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final effectiveCommentCount = widget.replies.isNotEmpty
        ? widget.replies.length
        : widget.commentCount;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
                radius: 18,
                backgroundColor: colorScheme.surfaceContainerHighest,
                backgroundImage:
                    (widget.authorAvatarUrl != null &&
                        widget.authorAvatarUrl!.isNotEmpty)
                    ? NetworkImage(widget.authorAvatarUrl!)
                    : null,
                child:
                    (widget.authorAvatarUrl == null ||
                        widget.authorAvatarUrl!.isEmpty)
                    ? Icon(Icons.person, size: 18, color: colorScheme.primary)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.authorName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      widget.formattedDate,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.containsSpoiler && !_spoilerRevealed)
            InkWell(
              onTap: () => setState(() => _spoilerRevealed = true),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Contains spoilers — tap to reveal',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textMuted,
                  ),
                ),
              ),
            )
          else
            Text(
              widget.bodyText,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: colorScheme.onSurface,
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildReactionChip(
                emoji: '👍',
                count: (widget.postReactions['like'] as num?)?.toInt() ?? 0,
                onTap: () => widget.onReactPost('like'),
                colorScheme: colorScheme,
                colors: colors,
              ),
              const SizedBox(width: 6),
              _buildReactionChip(
                emoji: '❤️',
                count: (widget.postReactions['heart'] as num?)?.toInt() ?? 0,
                onTap: () => widget.onReactPost('heart'),
                colorScheme: colorScheme,
                colors: colors,
              ),
              const SizedBox(width: 6),
              _buildReactionChip(
                emoji: '😮',
                count: (widget.postReactions['wow'] as num?)?.toInt() ?? 0,
                onTap: () => widget.onReactPost('wow'),
                colorScheme: colorScheme,
                colors: colors,
              ),
              const Spacer(),
              InkWell(
                onTap: () => setState(() => _showReplies = !_showReplies),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _showReplies
                            ? Icons.chat_bubble
                            : Icons.chat_bubble_outline,
                        size: 16,
                        color: colors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$effectiveCommentCount',
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                      Icon(
                        _showReplies
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 16,
                        color: colors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: () => widget.onReply(null),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Reply',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (_showReplies) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: colorScheme.outlineVariant),
            const SizedBox(height: 10),
            if (widget.replies.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'No replies yet.',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              )
            else
              ...widget.replies.map((rawReply) {
                final reply = rawReply as Map;
                final commentId = (reply['id'] as String?) ?? '';
                final author = (reply['authorName'] as String?) ?? 'Member';
                final replyTo = reply['replyToAuthor'] as String?;
                final text = (reply['bodyText'] as String?) ?? '';
                final dateStr = (reply['formattedDate'] as String?) ?? '';
                final replyHasSpoiler =
                    (reply['containsSpoiler'] as bool?) ?? false;
                final hideReply =
                    replyHasSpoiler &&
                    widget.hideSpoilerByDefault &&
                    !_revealedReplyIds.contains(commentId);
                final rawReacts = (reply['reactions'] as Map?) ?? const {};
                final likeCount = (rawReacts['like'] as num?)?.toInt() ?? 0;

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              replyTo != null ? '$author -> @$replyTo' : author,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                          Text(
                            dateStr,
                            style: TextStyle(
                              fontSize: 10,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (hideReply)
                        InkWell(
                          onTap: () =>
                              setState(() => _revealedReplyIds.add(commentId)),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Contains spoilers — tap to reveal',
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                        )
                      else
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          _buildReactionChip(
                            emoji: '👍',
                            count: likeCount,
                            onTap: () {
                              if (commentId.isNotEmpty) {
                                widget.onReactComment(commentId, 'like');
                              }
                            },
                            colorScheme: colorScheme,
                            colors: colors,
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: () => widget.onReply(author),
                            child: Text(
                              'Reply',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }

  Widget _buildReactionChip({
    required String emoji,
    required int count,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
    required colors,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '$emoji $count',
          style: TextStyle(fontSize: 11, color: colors.textMuted),
        ),
      ),
    );
  }
}
