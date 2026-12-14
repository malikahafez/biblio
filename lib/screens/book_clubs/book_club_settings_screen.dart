import 'package:biblio/services/firebase_storage_media_service.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
// import '../../services/google_drive_media_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/page_top_bar.dart';

class BookClubSettingsScreen extends StatefulWidget {
  final String clubId;
  final String initialName;
  final bool initialIsPrivate;
  final String inviteLink;
  final String currentBookTitle;
  final String? genre;
  final int? maxParticipants;
  final DateTime? deadline;
  final List<String> memberNames;
  final bool isHost;
  final bool initialMuted;
  final Function(String newName)? onRenameClub;
  final ValueChanged<bool>? onPrivacyChanged;
  final VoidCallback? onSelectBook;
  final Function(String? newGenre)? onGenreChanged;
  final Function(int? newMax)? onMaxParticipantsChanged;
  final ValueChanged<DateTime?>? onDeadlineChanged;
  final ValueChanged<bool>? onMuteChanged;
  final VoidCallback? onLeaveClub;
  final VoidCallback? onEndClub;
  final VoidCallback? onDeleteClub;

  const BookClubSettingsScreen({
    super.key,
    required this.clubId,
    required this.initialName,
    required this.initialIsPrivate,
    required this.inviteLink,
    required this.currentBookTitle,
    this.genre,
    this.maxParticipants,
    this.deadline,
    required this.memberNames,
    required this.isHost,
    this.initialMuted = false,
    this.onRenameClub,
    this.onPrivacyChanged,
    this.onSelectBook,
    this.onGenreChanged,
    this.onMaxParticipantsChanged,
    this.onDeadlineChanged,
    this.onMuteChanged,
    this.onLeaveClub,
    this.onEndClub,
    this.onDeleteClub,
  });

  @override
  State<BookClubSettingsScreen> createState() => _BookClubSettingsScreenState();
}

class _BookClubSettingsScreenState extends State<BookClubSettingsScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
  bool _isUploadingCover = false;
  String? _localCoverUrl;
  bool _streamsInitialized = false;
  late final AuthFirestoreService _authService;
  late final String _uid;
  late final Stream _clubDetailStream;
  late final Stream _muteStream;
  late final Stream _usersStream;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_streamsInitialized) {
      _streamsInitialized = true;
      _authService = context.read<AuthFirestoreService>();
      _uid = _authService.currentFirebaseUser?.uid ?? '';
      _clubDetailStream = _authService.streamClubDetail(widget.clubId);
      _muteStream = _authService.streamIsClubMuted(_uid, widget.clubId);
      _usersStream = _authService.streamUsersList();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final direction = _scrollController.position.userScrollDirection;

    bool nextShowChrome = _showChrome;
    if (offset <= 12 || (maxExtent > 0 && offset >= maxExtent - 24)) {
      nextShowChrome = true;
    } else if (direction == ScrollDirection.reverse && offset > 32) {
      nextShowChrome = false;
    } else if (direction == ScrollDirection.forward) {
      nextShowChrome = true;
    }

    if (nextShowChrome != _showChrome) {
      setState(() => _showChrome = nextShowChrome);
    }
  }

  void _handleBackFromSettings() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/clubs/${widget.clubId}');
    }
  }

  Future<ImageSource?> _chooseImageSourceSheet() async {
    return showModalBottomSheet<ImageSource>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleChangeClubCover(AuthFirestoreService authService) async {
    if (_isUploadingCover || widget.clubId.isEmpty) return;
    final source = await _chooseImageSourceSheet();
    if (source == null || !mounted) return;

    setState(() => _isUploadingCover = true);
    try {
      // final driveService = context.read<GoogleDriveMediaService>();
      // final uploadedUrl = await driveService.pickAndUploadClubCoverImage(
      //   clubId: widget.clubId,
      //   source: source,
      // );
      final mediaService = context.read<FirebaseStorageMediaService>();
      final uploadedUrl = await mediaService.pickAndUploadClubCoverImage(
        clubId: widget.clubId,
        source: source,
      );
      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        await authService.updateBookClubSettings(
          clubId: widget.clubId,
          coverUrl: uploadedUrl,
        );
        if (mounted) {
          setState(() => _localCoverUrl = uploadedUrl);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              // content: Text('Club cover image updated on Google Drive.'),
              content: Text('Club cover image updated.'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update cover image: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingCover = false);
      }
    }
  }

  void _copyInviteLink(String link) {
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Invite link copied: $link')));
  }

  void _confirmEndClub(AuthFirestoreService authService) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Book Club?'),
        content: const Text(
          'Ending this book club marks it as completed and closes new discussion posts, while keeping past discussions readable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await authService.endBookClub(widget.clubId);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Book club marked as ended.')),
                );
              }
              widget.onEndClub?.call();
            },
            child: const Text('End Club'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteClub(AuthFirestoreService authService) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Book Club?'),
        content: const Text(
          'This permanently deletes the book club and all of its discussion posts and comments. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await authService.deleteBookClub(widget.clubId);
              widget.onDeleteClub?.call();
              if (mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
            child: const Text(
              'Delete Club',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  void _editTextDialog({
    required String title,
    required String initialValue,
    TextInputType keyboardType = TextInputType.text,
    required Future<void> Function(String) onSaved,
  }) {
    final controller = TextEditingController(text: initialValue);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TextField(controller: controller, keyboardType: keyboardType),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await onSaved(controller.text.trim());
              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showMembersSheet(List resolvedMemberNames) {
    showModalBottomSheet(
      context: context,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          itemCount: resolvedMemberNames.length,
          itemBuilder: (context, index) => ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(resolvedMemberNames[index].toString()),
          ),
        ),
      ),
    );
  }

  void _showBookPickerDialog(
    AuthFirestoreService authService,
    String currentBookId,
  ) {
    if (widget.onSelectBook != null) {
      widget.onSelectBook!.call();
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Book to Read'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 300),
          child: SizedBox(
            width: double.maxFinite,
            child: StreamBuilder(
              stream: authService.streamBooks(includePrivateOwned: false),
              builder: (context, snap) {
                final books = (snap.data as List?) ?? const [];
                if (books.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No books available yet.'),
                  );
                }
                return ListView.builder(
                  shrinkWrap: true,
                  itemCount: books.length,
                  itemBuilder: (_, idx) {
                    final book = books[idx] as BookModel;
                    final isCurrent = book.id == currentBookId;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(book.title),
                      subtitle: Text(book.author),
                      trailing: isCurrent
                          ? const Icon(Icons.check_circle)
                          : null,
                      onTap: () async {
                        await authService.updateBookClubSettings(
                          clubId: widget.clubId,
                          bookId: book.id,
                          bookTitle: book.title,
                          coverUrl: book.coverUrl,
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildCoverBanner({
    required ColorScheme colorScheme,
    required Color surfaceCardColor,
    required Color textMutedColor,
    required bool hasCover,
    required String? resolvedCoverUrl,
    required double bannerHeight,
  }) {
    return GestureDetector(
      onTap: _isUploadingCover
          ? null
          : () => _handleChangeClubCover(_authService),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: bannerHeight,
          width: double.infinity,
          decoration: BoxDecoration(
            color: surfaceCardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.35),
            ),
          ),
          child: _isUploadingCover
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(strokeWidth: 2.5),
                      SizedBox(height: 8),
                      Text(
                        'Uploading...',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                )
              : (hasCover
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(
                            resolvedCoverUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Icon(
                                Icons.menu_book_outlined,
                                size: 36,
                                color: textMutedColor,
                              ),
                            ),
                          ),
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.photo_camera_outlined,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Change cover',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 30,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tap to upload club cover banner',
                            style: TextStyle(
                              fontSize: 13,
                              color: textMutedColor,
                            ),
                          ),
                        ],
                      )),
        ),
      ),
    );
  }

  Widget _buildHostDangerActions(BookClubModel? dbClub) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dbClub?.isEnded != true)
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: () => _confirmEndClub(_authService),
              child: const Text('End Book Club'),
            ),
          ),
        if (dbClub?.isEnded != true) const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: ElevatedButton(
            onPressed: () => _confirmDeleteClub(_authService),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete Book Club'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return StreamBuilder(
      stream: _clubDetailStream,
      builder: (context, clubSnap) {
        final dbClub = clubSnap.data as BookClubModel?;
        final clubName = (dbClub?.name.isNotEmpty ?? false)
            ? dbClub!.name
            : widget.initialName;
        final isPrivate = dbClub?.isPrivate ?? widget.initialIsPrivate;
        final currentBookId = dbClub?.bookId ?? '';
        final currentBookTitle = (dbClub?.bookTitle.isNotEmpty ?? false)
            ? dbClub!.bookTitle
            : widget.currentBookTitle;
        final resolvedCoverUrl = _localCoverUrl ?? dbClub?.coverUrl;
        final hasCover =
            resolvedCoverUrl != null && resolvedCoverUrl.trim().isNotEmpty;
        final genre = dbClub != null ? dbClub.genre : widget.genre;
        final maxParticipants = dbClub != null
            ? dbClub.maxParticipants
            : widget.maxParticipants;
        final deadline = dbClub != null ? dbClub.deadline : widget.deadline;
        final effectiveIsHost = dbClub != null
            ? (dbClub.hostId == _uid)
            : widget.isHost;
        final effectiveInviteLink = widget.inviteLink.isNotEmpty
            ? widget.inviteLink
            : 'https://biblio.app/clubs/${widget.clubId}';

        return StreamBuilder(
          stream: _muteStream,
          builder: (context, muteSnap) {
            final isMuted = (muteSnap.data as bool?) ?? widget.initialMuted;

            return StreamBuilder(
              stream: _usersStream,
              builder: (context, usersSnap) {
                final allUsers = (usersSnap.data as List?) ?? const [];
                final userById = {
                  for (final item in allUsers) (item as AppUser).uid: item,
                };
                final List resolvedMemberNames;
                if (dbClub != null && dbClub.memberIds.isNotEmpty) {
                  resolvedMemberNames = dbClub.memberIds.map((memberId) {
                    final memberUser = userById[memberId];
                    final baseName = (memberUser?.username.isNotEmpty ?? false)
                        ? memberUser!.username
                        : memberId;
                    return memberId == dbClub.hostId
                        ? '$baseName (Host)'
                        : baseName;
                  }).toList();
                } else {
                  resolvedMemberNames = widget.memberNames;
                }

                return PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) {
                    if (didPop) return;
                    _handleBackFromSettings();
                  },
                  child: Scaffold(
                    body: SafeArea(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final height = constraints.maxHeight;

                          final isCompactPhone = width < 380;
                          final isTablet = width >= 600 && width < 840;
                          final isWide = width >= 840;
                          final isShortViewport = height < 620;

                          final horizontalPadding = isWide
                              ? 40.0
                              : isTablet
                              ? 36.0
                              : isCompactPhone
                              ? 16.0
                              : 24.0;
                          final titleFontSize = isWide
                              ? 28.0
                              : isCompactPhone
                              ? 22.0
                              : 26.0;
                          final bannerHeight = isWide
                              ? 190.0
                              : isCompactPhone
                              ? 125.0
                              : 145.0;

                          final settingsListCard = Container(
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Material(
                              type: MaterialType.transparency,
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: Icon(
                                      Icons.link,
                                      color: colorScheme.onSurface,
                                    ),
                                    title: const Text('Invite link'),
                                    subtitle: Text(
                                      effectiveInviteLink,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                    trailing: const Icon(Icons.copy, size: 18),
                                    onTap: () =>
                                        _copyInviteLink(effectiveInviteLink),
                                  ),
                                  Divider(
                                    height: 1,
                                    color: colorScheme.outlineVariant,
                                  ),
                                  SwitchListTile(
                                    secondary: Icon(
                                      Icons.notifications_off_outlined,
                                      color: colorScheme.onSurface,
                                    ),
                                    title: const Text(
                                      'Mute club notifications',
                                    ),
                                    value: isMuted,
                                    activeThumbColor: colorScheme.primary,
                                    onChanged: (v) async {
                                      if (_uid.isNotEmpty) {
                                        await _authService.setClubMuted(
                                          uid: _uid,
                                          clubId: widget.clubId,
                                          muted: v,
                                        );
                                      }
                                      widget.onMuteChanged?.call(v);
                                    },
                                  ),
                                  if (effectiveIsHost) ...[
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.image_outlined,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Change cover image'),
                                      subtitle: Text(
                                        _isUploadingCover
                                            ? 'Uploading...'
                                            : (hasCover
                                                  ? 'Custom cover set'
                                                  : 'Using book cover'),
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      trailing: _isUploadingCover
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.chevron_right),
                                      onTap: _isUploadingCover
                                          ? null
                                          : () => _handleChangeClubCover(
                                              _authService,
                                            ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    SwitchListTile(
                                      secondary: Icon(
                                        isPrivate
                                            ? Icons.lock_outline
                                            : Icons.public,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Private club'),
                                      value: isPrivate,
                                      activeThumbColor: colorScheme.primary,
                                      onChanged: (v) async {
                                        await _authService
                                            .updateBookClubSettings(
                                              clubId: widget.clubId,
                                              isPrivate: v,
                                            );
                                        widget.onPrivacyChanged?.call(v);
                                      },
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.edit_outlined,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text(
                                        'Change book club name',
                                      ),
                                      subtitle: Text(
                                        clubName,
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      onTap: () => _editTextDialog(
                                        title: 'Club Name',
                                        initialValue: clubName,
                                        onSaved: (val) async {
                                          if (val.isNotEmpty) {
                                            await _authService
                                                .updateBookClubSettings(
                                                  clubId: widget.clubId,
                                                  name: val,
                                                );
                                            widget.onRenameClub?.call(val);
                                          }
                                        },
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.menu_book_outlined,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Book to read'),
                                      subtitle: Text(
                                        currentBookTitle,
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => _showBookPickerDialog(
                                        _authService,
                                        currentBookId,
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.group_outlined,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Max participants'),
                                      subtitle: Text(
                                        maxParticipants?.toString() ??
                                            'Unlimited',
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      onTap: () => _editTextDialog(
                                        title: 'Max Participants',
                                        initialValue:
                                            maxParticipants?.toString() ?? '',
                                        keyboardType: TextInputType.number,
                                        onSaved: (val) async {
                                          final parsed = int.tryParse(val);
                                          await _authService
                                              .updateBookClubSettings(
                                                clubId: widget.clubId,
                                                updateMaxParticipants: true,
                                                maxParticipants: parsed,
                                              );
                                          widget.onMaxParticipantsChanged?.call(
                                            parsed,
                                          );
                                        },
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.people_alt_outlined,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Members list'),
                                      subtitle: Text(
                                        '${resolvedMemberNames.length} members',
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => _showMembersSheet(
                                        resolvedMemberNames,
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.label_outline,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Genre (optional)'),
                                      subtitle: Text(
                                        genre ?? 'None',
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      onTap: () => _editTextDialog(
                                        title: 'Club Genre',
                                        initialValue: genre ?? '',
                                        onSaved: (val) async {
                                          final next = val.isEmpty ? null : val;
                                          await _authService
                                              .updateBookClubSettings(
                                                clubId: widget.clubId,
                                                updateGenre: true,
                                                genre: next,
                                              );
                                          widget.onGenreChanged?.call(next);
                                        },
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: colorScheme.outlineVariant,
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.event_outlined,
                                        color: colorScheme.onSurface,
                                      ),
                                      title: const Text('Reading deadline'),
                                      subtitle: Text(
                                        deadline == null
                                            ? 'No deadline'
                                            : '${deadline.day.toString().padLeft(2, '0')}/${deadline.month.toString().padLeft(2, '0')}/${deadline.year}',
                                        style: TextStyle(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      onTap: () async {
                                        final now = DateTime.now();
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate:
                                              deadline ??
                                              now.add(const Duration(days: 14)),
                                          firstDate: now,
                                          lastDate: now.add(
                                            const Duration(days: 365),
                                          ),
                                        );
                                        if (picked != null) {
                                          await _authService
                                              .updateBookClubSettings(
                                                clubId: widget.clubId,
                                                updateDeadline: true,
                                                deadline: picked,
                                              );
                                          widget.onDeadlineChanged?.call(
                                            picked,
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );

                          final leaveClubButton = ElevatedButton(
                            onPressed: () async {
                              if (_uid.isNotEmpty) {
                                await _authService.leaveBookClub(
                                  uid: _uid,
                                  clubId: widget.clubId,
                                );
                              }
                              widget.onLeaveClub?.call();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 12,
                              ),
                            ),
                            child: const Text('Leave Book Club'),
                          );

                          return Column(
                            children: [
                              AnimatedSize(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeInOut,
                                child: _showChrome
                                    ? PageTopBar(
                                        showBackButton: true,
                                        onBackPressed: _handleBackFromSettings,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              SizedBox(height: isShortViewport ? 8 : 14),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                ),
                                child: Text(
                                  'Club Settings',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: titleFontSize,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                              SizedBox(height: isShortViewport ? 10 : 16),
                              Expanded(
                                child: SingleChildScrollView(
                                  controller: _scrollController,
                                  padding: EdgeInsets.fromLTRB(
                                    horizontalPadding,
                                    0,
                                    horizontalPadding,
                                    24,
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
                                                if (effectiveIsHost) ...[
                                                  Expanded(
                                                    flex: 4,
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        _buildCoverBanner(
                                                          colorScheme:
                                                              colorScheme,
                                                          surfaceCardColor:
                                                              colors
                                                                  .surfaceCard,
                                                          textMutedColor:
                                                              colors.textMuted,
                                                          hasCover: hasCover,
                                                          resolvedCoverUrl:
                                                              resolvedCoverUrl,
                                                          bannerHeight:
                                                              bannerHeight,
                                                        ),
                                                        const SizedBox(
                                                          height: 20,
                                                        ),
                                                        _buildHostDangerActions(
                                                          dbClub,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 32),
                                                ],
                                                Expanded(
                                                  flex: 6,
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      settingsListCard,
                                                      if (!effectiveIsHost) ...[
                                                        const SizedBox(
                                                          height: 28,
                                                        ),
                                                        leaveClubButton,
                                                      ],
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
                                                if (effectiveIsHost) ...[
                                                  _buildCoverBanner(
                                                    colorScheme: colorScheme,
                                                    surfaceCardColor:
                                                        colors.surfaceCard,
                                                    textMutedColor:
                                                        colors.textMuted,
                                                    hasCover: hasCover,
                                                    resolvedCoverUrl:
                                                        resolvedCoverUrl,
                                                    bannerHeight: bannerHeight,
                                                  ),
                                                  const SizedBox(height: 16),
                                                ],
                                                settingsListCard,
                                                if (!effectiveIsHost) ...[
                                                  const SizedBox(height: 28),
                                                  leaveClubButton,
                                                ],
                                                if (effectiveIsHost) ...[
                                                  const SizedBox(height: 20),
                                                  _buildHostDangerActions(
                                                    dbClub,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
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
