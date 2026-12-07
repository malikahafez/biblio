import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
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
        content: TextField(controller: controller, keyboardType: keyboardType),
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
      builder: (ctx) => ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: resolvedMemberNames.length,
        itemBuilder: (context, index) => ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(resolvedMemberNames[index].toString()),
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
        content: SizedBox(
          width: double.maxFinite,
          child: StreamBuilder(
            stream: authService.streamBooks(),
            builder: (context, snap) {
              final books = (snap.data as List?) ?? const [];
              if (books.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No books available yet.'),
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.builder(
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
                ),
              );
            },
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

        final clubName = (dbClub?.name.isNotEmpty ?? false)
            ? dbClub!.name
            : widget.initialName;
        final isPrivate = dbClub?.isPrivate ?? widget.initialIsPrivate;
        final currentBookId = dbClub?.bookId ?? '';
        final currentBookTitle = (dbClub?.bookTitle.isNotEmpty ?? false)
            ? dbClub!.bookTitle
            : widget.currentBookTitle;
        final genre = dbClub != null ? dbClub.genre : widget.genre;
        final maxParticipants = dbClub != null
            ? dbClub.maxParticipants
            : widget.maxParticipants;
        final deadline = dbClub != null ? dbClub.deadline : widget.deadline;
        final effectiveIsHost = dbClub != null
            ? (dbClub.hostId == uid)
            : widget.isHost;
        final effectiveInviteLink = widget.inviteLink.isNotEmpty
            ? widget.inviteLink
            : 'https://biblio.app/clubs/${widget.clubId}';

        return StreamBuilder(
          stream: authService.streamIsClubMuted(uid, widget.clubId),
          builder: (context, muteSnap) {
            final isMuted = (muteSnap.data as bool?) ?? widget.initialMuted;

            return StreamBuilder(
              stream: authService.streamUsersList(),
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

                return Scaffold(
                  body: SafeArea(
                    child: Column(
                      children: [
                        const PageTopBar(showBackButton: true),
                        const SizedBox(height: 18),
                        Text(
                          'Club Settings',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Column(
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    color: colors.surfaceCard,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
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
                                        trailing: const Icon(
                                          Icons.copy,
                                          size: 18,
                                        ),
                                        onTap: () => _copyInviteLink(
                                          effectiveInviteLink,
                                        ),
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
                                          if (uid.isNotEmpty) {
                                            await authService.setClubMuted(
                                              uid: uid,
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
                                            await authService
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
                                                await authService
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
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
                                          onTap: () => _showBookPickerDialog(
                                            authService,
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
                                                maxParticipants?.toString() ??
                                                '',
                                            keyboardType: TextInputType.number,
                                            onSaved: (val) async {
                                              final parsed = int.tryParse(val);
                                              await authService
                                                  .updateBookClubSettings(
                                                    clubId: widget.clubId,
                                                    updateMaxParticipants: true,
                                                    maxParticipants: parsed,
                                                  );
                                              widget.onMaxParticipantsChanged
                                                  ?.call(parsed);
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
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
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
                                              final next = val.isEmpty
                                                  ? null
                                                  : val;
                                              await authService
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
                                                  now.add(
                                                    const Duration(days: 14),
                                                  ),
                                              firstDate: now,
                                              lastDate: now.add(
                                                const Duration(days: 365),
                                              ),
                                            );
                                            if (picked != null) {
                                              await authService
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
                                if (!effectiveIsHost) ...[
                                  const SizedBox(height: 28),
                                  ElevatedButton(
                                    onPressed: () async {
                                      if (uid.isNotEmpty) {
                                        await authService.leaveBookClub(
                                          uid: uid,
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
                                  ),
                                ],
                                const SizedBox(height: 24),
                              ],
                            ),
                          ),
                        ),
                        if (effectiveIsHost) ...[
                          const SizedBox(height: 24),
                          if (dbClub?.isEnded != true)
                            SizedBox(
                              width: double.infinity,
                              height: 44,
                              child: OutlinedButton(
                                onPressed: () => _confirmEndClub(authService),
                                child: const Text('End Book Club'),
                              ),
                            ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: ElevatedButton(
                              onPressed: () => _confirmDeleteClub(authService),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Delete Book Club'),
                            ),
                          ),
                        ],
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
