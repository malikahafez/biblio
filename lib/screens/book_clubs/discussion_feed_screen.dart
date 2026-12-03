import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/discussion_post_card.dart';
import '../../widgets/page_top_bar.dart';

class DiscussionFeedScreen extends StatefulWidget {
  final String clubId;
  final bool isHost;
  final List<DiscussionPostCard> posts;
  final ValueChanged<String>? onCreatePost; // Host only
  final Function(String postId, String commentText, String? replyToAuthor)?
      onSubmitComment;
  final VoidCallback? onLoadOlderPosts;

  const DiscussionFeedScreen({
    super.key,
    required this.clubId,
    required this.isHost,
    required this.posts,
    this.onCreatePost,
    this.onSubmitComment,
    this.onLoadOlderPosts,
  });

  @override
  State<DiscussionFeedScreen> createState() => _DiscussionFeedScreenState();
}

class _DiscussionFeedScreenState extends State<DiscussionFeedScreen> {
  void _showNewHostPostDialog() {
    if (!widget.isHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only the book club host can create discussion posts.'),
        ),
      );
      return;
    }

    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Discussion Post'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Share a discussion question or prompt...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                widget.onCreatePost?.call(controller.text.trim());
                Navigator.pop(ctx);
              }
            },
            child: const Text('Post'),
          ),
        ],
      ),
    );
  }

  void _showCommentSheet(String postId, String? replyToAuthor) {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                replyToAuthor != null
                    ? 'Reply to @$replyToAuthor'
                    : 'Add a comment',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Write your thoughts...',
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () {
                    if (controller.text.trim().isNotEmpty) {
                      widget.onSubmitComment?.call(
                        postId,
                        controller.text.trim(),
                        replyToAuthor,
                      );
                      Navigator.pop(ctx);
                    }
                  },
                  child: const Text('Send'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PageTopBar(
              showBackButton: true,
              trailingAction: widget.isHost
                  ? IconButton(
                      icon: Icon(
                        Icons.add,
                        size: 28,
                        color: colorScheme.onSurface,
                      ),
                      onPressed: _showNewHostPostDialog,
                    )
                  : const SizedBox(width: 48),
            ),
            const SizedBox(height: 16),
            Text(
              'Discussion',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: widget.posts.length + 1,
                itemBuilder: (context, index) {
                  if (index == widget.posts.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          TextButton(
                            onPressed: widget.onLoadOlderPosts,
                            child: Text(
                              'older posts',
                              style: TextStyle(color: colors.textMuted),
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_down,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    );
                  }
                  return widget.posts[index];
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}