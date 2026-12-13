import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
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
    final link = 'https://biblio.app/club/${widget.clubId}';
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Book club link copied: $link')));
  }

  Future _handleJoin({
    required AuthFirestoreService authService,
    required String uid,
    required bool alreadyJoined,
  }) async {
    if (alreadyJoined) {
      widget.onJoined?.call();
      return;
    }
    if (uid.isEmpty) return;

    setState(() => _isJoining = true);
    try {
      final canJoin = await authService.canJoinOrCreateClub(uid);
      if (!canJoin) {
        if (!mounted) return;
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Book Club Limit Reached'),
            content: const Text(
              'Free accounts can join or host up to ${FreemiumLimits.maxFreeActiveClubs} active book clubs at once. Leave or end an active club, or upgrade to Premium for unlimited clubs.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        );
        return;
      }

      await authService.joinBookClub(uid: uid, clubId: widget.clubId);
      if (!mounted) return;
      setState(() {
        _isJoining = false;
        _hasJoined = true;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Joined book club!')));
      widget.onJoined?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isJoining = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not join club: $e')));
    }
  }

  Widget _buildBanner({
    required double height,
    required Color surfaceColor,
    required Color mutedColor,
    required String? bannerUrl,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: height,
        width: double.infinity,
        color: surfaceColor,
        child: (bannerUrl != null && bannerUrl.isNotEmpty)
            ? Image.network(
                bannerUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.menu_book_outlined,
                  size: 42,
                  color: mutedColor,
                ),
              )
            : Icon(
                Icons.menu_book_outlined,
                size: 42,
                color: mutedColor,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamClubDetail(widget.clubId),
      builder: (context, clubSnap) {
        final dbClub = clubSnap.data as BookClubModel?;
        final resolvedClubName = (dbClub?.name.isNotEmpty ?? false)
            ? dbClub!.name
            : widget.clubName;
        final resolvedMemberCount =
            dbClub != null ? dbClub.memberIds.length : widget.memberCount;
        final resolvedGenre =
            (dbClub?.genre != null && dbClub!.genre!.isNotEmpty)
                ? dbClub.genre!
                : widget.genre;
        final hostId = dbClub?.hostId ?? '';
        final bookId = dbClub?.bookId ?? '';
        final alreadyMemberInDb = dbClub != null &&
            uid.isNotEmpty &&
            dbClub.memberIds.contains(uid);
        final effectiveJoined = _hasJoined || alreadyMemberInDb;

        return StreamBuilder(
          stream: authService.streamUsersList(),
          builder: (context, usersSnap) {
            final allUsers = (usersSnap.data as List?) ?? const [];
            final matchedHosts =
                allUsers.where((u) => (u as AppUser).uid == hostId).toList();
            final hostUser =
                matchedHosts.isNotEmpty ? matchedHosts.first as AppUser : null;
            final resolvedHostName = (hostUser?.username.isNotEmpty ?? false)
                ? hostUser!.username
                : ((hostUser?.fullName.isNotEmpty ?? false)
                    ? hostUser!.fullName
                    : widget.hostName);
            final resolvedHostAvatar =
                (hostUser?.profileImageUrl.isNotEmpty ?? false)
                    ? hostUser!.profileImageUrl
                    : widget.hostAvatarUrl;

            return StreamBuilder(
              stream: authService.streamBooks(),
              builder: (context, booksSnap) {
                final allBooks = (booksSnap.data as List?) ?? const [];
                final matchedBooks = allBooks
                    .where((b) => (b as BookModel).id == bookId)
                    .toList();
                final dbBook = matchedBooks.isNotEmpty
                    ? matchedBooks.first as BookModel
                    : null;
                final resolvedBannerUrl =
                    (dbClub?.coverUrl != null && dbClub!.coverUrl!.isNotEmpty)
                        ? dbClub.coverUrl
                        : (dbBook?.coverUrl ?? widget.bannerUrl);

                final String resolvedDescription;
                if (dbClub != null) {
                  final readingTitle = dbClub.bookTitle.isNotEmpty
                      ? dbClub.bookTitle
                      : (dbBook?.title ?? '');
                  final summaryText = dbBook?.summary ?? '';
                  if (readingTitle.isNotEmpty && summaryText.isNotEmpty) {
                    resolvedDescription =
                        'Currently reading: $readingTitle\n\n$summaryText';
                  } else if (readingTitle.isNotEmpty) {
                    resolvedDescription = 'Currently reading: $readingTitle';
                  } else {
                    resolvedDescription = widget.description;
                  }
                } else {
                  resolvedDescription = widget.description;
                }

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
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth;
                              final isCompactPhone = width < 380;
                              final isTablet = width >= 600 && width < 840;
                              final isWide = width >= 840;

                              final horizontalPadding = isWide
                                  ? 40.0
                                  : isTablet
                                      ? 36.0
                                      : isCompactPhone
                                          ? 16.0
                                          : 28.0;
                              final verticalPadding =
                                  isCompactPhone ? 14.0 : 20.0;
                              final titleFontSize = isWide
                                  ? 30.0
                                  : isCompactPhone
                                      ? 22.0
                                      : 26.0;
                              final bannerHeight = isWide
                                  ? 280.0
                                  : isCompactPhone
                                      ? 145.0
                                      : 175.0;
                              final avatarRadius = isCompactPhone ? 20.0 : 22.0;

                              final hostRow = Row(
                                children: [
                                  CircleAvatar(
                                    radius: avatarRadius,
                                    backgroundColor: colorScheme.primary
                                        .withValues(alpha: 0.2),
                                    backgroundImage:
                                        (resolvedHostAvatar != null &&
                                                resolvedHostAvatar.isNotEmpty)
                                            ? NetworkImage(resolvedHostAvatar)
                                            : null,
                                    child: (resolvedHostAvatar == null ||
                                            resolvedHostAvatar.isEmpty)
                                        ? Icon(
                                            Icons.person,
                                            color: colorScheme.primary,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: colorScheme.onSurface
                                                .withValues(alpha: 0.75),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Hosted by $resolvedHostName',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );

                              final joinButton = SizedBox(
                                width: isWide ? 200 : 160,
                                height: 44,
                                child: ElevatedButton(
                                  onPressed: _isJoining
                                      ? null
                                      : () => _handleJoin(
                                            authService: authService,
                                            uid: uid,
                                            alreadyJoined: effectiveJoined,
                                          ),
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
                                          effectiveJoined ? 'Joined' : 'join',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                ),
                              );

                              final bannerWidget = _buildBanner(
                                height: bannerHeight,
                                surfaceColor: colors.surfaceCard,
                                mutedColor: colors.textMuted,
                                bannerUrl: resolvedBannerUrl,
                              );

                              return SingleChildScrollView(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                  vertical: verticalPadding,
                                ),
                                child: Center(
                                  child: isWide
                                      ? ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 1080,
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                flex: 5,
                                                child: bannerWidget,
                                              ),
                                              const SizedBox(width: 36),
                                              Expanded(
                                                flex: 5,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      resolvedClubName,
                                                      style: TextStyle(
                                                        fontSize: titleFontSize,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color:
                                                            colorScheme.primary,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      '$resolvedMemberCount members · $resolvedGenre',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 20),
                                                    hostRow,
                                                    const SizedBox(height: 20),
                                                    Text(
                                                      resolvedDescription,
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        color: colors.textMuted,
                                                        height: 1.5,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 28),
                                                    joinButton,
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      : ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 640,
                                          ),
                                          child: Column(
                                            children: [
                                              Text(
                                                resolvedClubName,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: titleFontSize,
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                '$resolvedMemberCount members',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                              Text(
                                                '($resolvedGenre)',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                              SizedBox(
                                                height:
                                                    isCompactPhone ? 14 : 20,
                                              ),
                                              hostRow,
                                              SizedBox(
                                                height:
                                                    isCompactPhone ? 14 : 18,
                                              ),
                                              bannerWidget,
                                              SizedBox(
                                                height:
                                                    isCompactPhone ? 14 : 20,
                                              ),
                                              Text(
                                                resolvedDescription,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: colors.textMuted,
                                                  height: 1.45,
                                                ),
                                              ),
                                              SizedBox(
                                                height:
                                                    isCompactPhone ? 20 : 28,
                                              ),
                                              joinButton,
                                            ],
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}