import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/page_top_bar.dart';

class BookClubPreviewScreen extends StatefulWidget {
  final String clubId;
  final String clubName;
  final int memberCount;
  final String genre;
  final String hostName;
  final String? hostAvatarUrl;
  final String? bannerUrl;
  final String description;
  final VoidCallback? onJoined;

  const BookClubPreviewScreen({
    super.key,
    required this.clubId,
    required this.clubName,
    required this.memberCount,
    required this.genre,
    required this.hostName,
    this.hostAvatarUrl,
    this.bannerUrl,
    required this.description,
    this.onJoined,
  });

  @override
  State<BookClubPreviewScreen> createState() => _BookClubPreviewScreenState();
}

class _BookClubPreviewScreenState extends State<BookClubPreviewScreen> {
  bool _isJoining = false;
  bool _hasJoined = false;

  void _shareClubLink() {
    final link = 'https://pagepace.app/club/${widget.clubId}';
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Book club link copied: $link')),
    );
  }

  Future<void> _handleJoin() async {
    if (_hasJoined) {
      widget.onJoined?.call();
      return;
    }

    setState(() => _isJoining = true);
    // Hook up Firestore arrayUnion on /bookClubs/{clubId} members here
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    setState(() {
      _isJoining = false;
      _hasJoined = true;
    });
    widget.onJoined?.call();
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
              trailingAction: IconButton(
                icon: Icon(
                  Icons.send_outlined,
                  size: 22,
                  color: colorScheme.onSurface,
                ),
                onPressed: _shareClubLink,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                child: Column(
                  children: [
                    Text(
                      widget.clubName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${widget.memberCount} members',
                      style: TextStyle(fontSize: 13, color: colors.textMuted),
                    ),
                    Text(
                      '(${widget.genre})',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: colorScheme.primary.withValues(alpha: 0.2),
                          backgroundImage: (widget.hostAvatarUrl != null &&
                                  widget.hostAvatarUrl!.isNotEmpty)
                              ? NetworkImage(widget.hostAvatarUrl!)
                              : null,
                          child: (widget.hostAvatarUrl == null ||
                                  widget.hostAvatarUrl!.isEmpty)
                              ? Icon(Icons.person, color: colorScheme.primary)
                              : null,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 8,
                                decoration: BoxDecoration(
                                  color: colorScheme.onSurface.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Hosted by ${widget.hostName}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 175,
                        width: double.infinity,
                        color: colors.surfaceCard,
                        child: (widget.bannerUrl != null &&
                                widget.bannerUrl!.isNotEmpty)
                            ? Image.network(widget.bannerUrl!, fit: BoxFit.cover)
                            : Icon(
                                Icons.menu_book_outlined,
                                size: 42,
                                color: colors.textMuted,
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      widget.description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textMuted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: 160,
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _isJoining ? null : _handleJoin,
                        child: _isJoining
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.onPrimary,
                                ),
                              )
                            : Text(
                                _hasJoined ? 'Joined' : 'join',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}