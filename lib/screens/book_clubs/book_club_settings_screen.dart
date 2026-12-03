import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  });

  @override
  State<BookClubSettingsScreen> createState() => _BookClubSettingsScreenState();
}

class _BookClubSettingsScreenState extends State<BookClubSettingsScreen> {
  late String _clubName;
  late bool _isPrivate;
  late bool _isMuted;
  late String? _genre;
  late int? _maxParticipants;
  late DateTime? _deadline;

  @override
  void initState() {
    super.initState();
    _clubName = widget.initialName;
    _isPrivate = widget.initialIsPrivate;
    _isMuted = widget.initialMuted;
    _genre = widget.genre;
    _maxParticipants = widget.maxParticipants;
    _deadline = widget.deadline;
  }

  void _copyInviteLink() {
    Clipboard.setData(ClipboardData(text: widget.inviteLink));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Invite link copied: ${widget.inviteLink}')),
    );
  }

  void _editTextDialog({
    required String title,
    required String initialValue,
    TextInputType keyboardType = TextInputType.text,
    required ValueChanged<String> onSaved,
  }) {
    final controller = TextEditingController(text: initialValue);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          keyboardType: keyboardType,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              onSaved(controller.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showMembersSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: widget.memberNames.length,
        itemBuilder: (context, index) => ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(widget.memberNames[index]),
        ),
      ),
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
                              widget.inviteLink,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                            trailing: const Icon(Icons.copy, size: 18),
                            onTap: _copyInviteLink,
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
                            title: const Text('Mute club notifications'),
                            value: _isMuted,
                            activeThumbColor: colorScheme.primary,
                            onChanged: (v) {
                              setState(() => _isMuted = v);
                              widget.onMuteChanged?.call(v);
                            },
                          ),
                          if (widget.isHost) ...[
                            Divider(
                              height: 1,
                              color: colorScheme.outlineVariant,
                            ),
                            SwitchListTile(
                              secondary: Icon(
                                _isPrivate
                                    ? Icons.lock_outline
                                    : Icons.public,
                                color: colorScheme.onSurface,
                              ),
                              title: const Text('Private club'),
                              value: _isPrivate,
                              activeThumbColor: colorScheme.primary,
                              onChanged: (v) {
                                setState(() => _isPrivate = v);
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
                              title: const Text('Change book club name'),
                              subtitle: Text(
                                _clubName,
                                style: TextStyle(color: colors.textMuted),
                              ),
                              onTap: () => _editTextDialog(
                                title: 'Club Name',
                                initialValue: _clubName,
                                onSaved: (val) {
                                  if (val.isNotEmpty) {
                                    setState(() => _clubName = val);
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
                                widget.currentBookTitle,
                                style: TextStyle(color: colors.textMuted),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: widget.onSelectBook,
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
                                _maxParticipants?.toString() ?? 'Unlimited',
                                style: TextStyle(color: colors.textMuted),
                              ),
                              onTap: () => _editTextDialog(
                                title: 'Max Participants',
                                initialValue: _maxParticipants?.toString() ?? '',
                                keyboardType: TextInputType.number,
                                onSaved: (val) {
                                  final parsed = int.tryParse(val);
                                  setState(() => _maxParticipants = parsed);
                                  widget.onMaxParticipantsChanged?.call(parsed);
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
                                '${widget.memberNames.length} members',
                                style: TextStyle(color: colors.textMuted),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: _showMembersSheet,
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
                                _genre ?? 'None',
                                style: TextStyle(color: colors.textMuted),
                              ),
                              onTap: () => _editTextDialog(
                                title: 'Club Genre',
                                initialValue: _genre ?? '',
                                onSaved: (val) {
                                  final next = val.isEmpty ? null : val;
                                  setState(() => _genre = next);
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
                                _deadline == null
                                    ? 'No deadline'
                                    : '${_deadline!.day.toString().padLeft(2, '0')}/${_deadline!.month.toString().padLeft(2, '0')}/${_deadline!.year}',
                                style: TextStyle(color: colors.textMuted),
                              ),
                              onTap: () async {
                                final now = DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      _deadline ?? now.add(const Duration(days: 14)),
                                  firstDate: now,
                                  lastDate: now.add(const Duration(days: 365)),
                                );
                                if (picked != null) {
                                  setState(() => _deadline = picked);
                                  widget.onDeadlineChanged?.call(picked);
                                }
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!widget.isHost) ...[
                      const SizedBox(height: 28),
                      ElevatedButton(
                        onPressed: widget.onLeaveClub,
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
          ],
        ),
      ),
    );
  }
}