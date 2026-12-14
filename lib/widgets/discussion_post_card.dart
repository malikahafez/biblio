import 'package:biblio/widgets/biblio_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class _UserAvatarCache {
  static final Map<String, Future<String?>> _inFlight = {};

  static Future<String?> getAvatarUrl(String uid) {
    if (uid.trim().isEmpty) return Future.value(null);
    return _inFlight.putIfAbsent(uid, () async {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        final data = snap.data();
        if (data == null) return null;
        return (data['profileImageUrl'] as String?) ??
            (data['avatarUrl'] as String?) ??
            (data['photoUrl'] as String?);
      } catch (_) {
        return null;
      }
    });
  }
}

class LiveReplyAvatar extends StatelessWidget {
  final String? authorId;
  final String fallbackName;
  final String? initialAvatarUrl;
  final double radius;

  const LiveReplyAvatar({
    super.key,
    required this.authorId,
    required this.fallbackName,
    this.initialAvatarUrl,
    this.radius = 18,
  });

  @override
  Widget build(BuildContext context) {
    final uid = authorId?.trim() ?? '';
    if (uid.isEmpty) {
      return BiblioAvatarImage(
        imageUrl: initialAvatarUrl,
        radius: radius,
        fallbackText: fallbackName,
      );
    }

    return FutureBuilder<String?>(
      future: _UserAvatarCache.getAvatarUrl(uid),
      initialData: initialAvatarUrl,
      builder: (context, snapshot) {
        final resolvedUrl = snapshot.data ?? initialAvatarUrl;
        return BiblioAvatarImage(
          imageUrl: resolvedUrl,
          radius: radius,
          fallbackText: fallbackName,
        );
      },
    );
  }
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
  final Set<String> _revealedReplyIds = {};
  final Set<String> _selectedPostReactions = {};
  final Set<String> _selectedCommentReactions = {};

  @override
  void didUpdateWidget(covariant DiscussionPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.containsSpoiler || !widget.hideSpoilerByDefault) {
      _spoilerRevealed = true;
    }
  }

  void _togglePostReaction(String reactionKey) {
    setState(() {
      if (_selectedPostReactions.contains(reactionKey)) {
        _selectedPostReactions.remove(reactionKey);
      } else {
        _selectedPostReactions.add(reactionKey);
      }
    });
    widget.onReactPost(reactionKey);
  }

  void _toggleCommentReaction(String commentId, String reactionKey) {
    if (commentId.isEmpty) return;
    final token = '$commentId::$reactionKey';
    setState(() {
      if (_selectedCommentReactions.contains(token)) {
        _selectedCommentReactions.remove(token);
      } else {
        _selectedCommentReactions.add(token);
      }
    });
    widget.onReactComment(commentId, reactionKey);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final effectiveCommentCount = widget.replies.isNotEmpty
        ? widget.replies.length
        : widget.commentCount;
    const replyReactionOptions = [
      {'key': 'like', 'emoji': '👍'},
      {'key': 'heart', 'emoji': '❤️'},
      {'key': 'wow', 'emoji': '😮'},
    ];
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
              BiblioAvatarImage(
                imageUrl: widget.authorAvatarUrl,
                radius: 18,
                fallbackText: widget.authorName,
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
                context: context,
                emoji: '👍',
                count: (widget.postReactions['like'] as num?)?.toInt() ?? 0,
                isSelected: _selectedPostReactions.contains('like'),
                onTap: () => _togglePostReaction('like'),
                colorScheme: colorScheme,
                // colors: colors,
              ),
              const SizedBox(width: 6),
              _buildReactionChip(
                context: context,

                emoji: '❤️',
                count: (widget.postReactions['heart'] as num?)?.toInt() ?? 0,
                isSelected: _selectedPostReactions.contains('heart'),
                onTap: () => _togglePostReaction('heart'),
                colorScheme: colorScheme,
                // colors: colors,
              ),
              const SizedBox(width: 6),
              _buildReactionChip(
                context: context,

                emoji: '😮',
                count: (widget.postReactions['wow'] as num?)?.toInt() ?? 0,
                isSelected: _selectedPostReactions.contains('wow'),
                onTap: () => _togglePostReaction('wow'),
                colorScheme: colorScheme,
                // colors: colors,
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
                final authorId =
                    (reply['authorId'] as String?) ??
                    (reply['userId'] as String?);
                final initialReplyAvatarUrl =
                    (reply['avatarUrl'] as String?) ??
                    (reply['authorAvatarUrl'] as String?) ??
                    (reply['photoUrl'] as String?);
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
                final isReplyLikeSelected = _selectedCommentReactions.contains(
                  '$commentId::like',
                );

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
                          LiveReplyAvatar(
                            authorId: authorId,
                            fallbackName: author,
                            initialAvatarUrl: initialReplyAvatarUrl,
                            radius: 18,
                          ),
                          const SizedBox(width: 10),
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
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: replyReactionOptions.map((opt) {
                                final key = opt['key'] as String;
                                final emoji = opt['emoji'] as String;
                                final count =
                                    (rawReacts[key] as num?)?.toInt() ?? 0;
                                final isSelected = _selectedCommentReactions
                                    .contains('$commentId::$key');

                                return _buildReactionChip(
                                  context: context,

                                  emoji: emoji,
                                  count: count,
                                  isSelected: isSelected,
                                  onTap: () =>
                                      _toggleCommentReaction(commentId, key),
                                  colorScheme: colorScheme,
                                  // colors: colors,
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () => widget.onReply(author),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Text(
                                'Reply',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.primary,
                                ),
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
    required BuildContext context,
    required String emoji,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
    // required AppColorsExtension colors,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 380;
    final bgColor = isSelected
        ? colorScheme.primary.withValues(alpha: 0.18)
        : colorScheme.surfaceContainerHighest;
    final borderColor = isSelected
        ? colorScheme.primary
        : colorScheme.outlineVariant.withValues(alpha: 0.4);
    final textColor = isSelected
        ? colorScheme.primary
        : context.appColors.textMuted;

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
}
