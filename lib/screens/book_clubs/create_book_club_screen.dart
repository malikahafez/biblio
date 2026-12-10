import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../services/google_drive_media_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/labeled_text_field.dart';
import '../../widgets/page_top_bar.dart';
import '../../widgets/primary_button.dart';

class BookClubCreationPayload {
  final String name;
  final String selectedBookId;
  final String? genre;
  final DateTime? deadline;
  final int? maxParticipants;
  final bool isPrivate;
  final String? inviteCode;
  final String? coverUrl;

  const BookClubCreationPayload({
    required this.name,
    required this.selectedBookId,
    this.genre,
    this.deadline,
    this.maxParticipants,
    required this.isPrivate,
    this.inviteCode,
    this.coverUrl,
  });
}

class CreateBookClubScreen extends StatefulWidget {
  final List availableBooks; // Optional fallback: [{'id': 'b1', 'title': '...'}]
  final ValueChanged onSubmit;

  const CreateBookClubScreen({
    super.key,
    this.availableBooks = const [],
    required this.onSubmit,
  });

  @override
  State<CreateBookClubScreen> createState() => _CreateBookClubScreenState();
}

class _CreateBookClubScreenState extends State<CreateBookClubScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _genreController = TextEditingController();
  final _maxMembersController = TextEditingController();

  late final String _draftClubKey;
  String? _selectedBookId;
  String? _coverUrl;
  DateTime? _deadline;
  bool _isPrivate = false;
  bool _isUploadingCover = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _draftClubKey = 'draft_${DateTime.now().millisecondsSinceEpoch}';
    if (widget.availableBooks.isNotEmpty) {
      final first = widget.availableBooks.first as Map;
      _selectedBookId = first['id']?.toString();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _genreController.dispose();
    _maxMembersController.dispose();
    super.dispose();
  }

  Future<ImageSource?> _chooseImageSourceSheet() async {
    return showModalBottomSheet<ImageSource>(
      context: context,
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

  Future<void> _pickAndUploadCover() async {
    if (_isUploadingCover || _isSubmitting) return;

    final source = await _chooseImageSourceSheet();
    if (source == null || !mounted) return;

    setState(() {
      _errorMessage = null;
      _isUploadingCover = true;
    });

    try {
      final driveService = context.read<GoogleDriveMediaService>();
      final uploadedUrl = await driveService.pickAndUploadClubCoverImage(
        clubId: _draftClubKey,
        source: source,
      );

      if (uploadedUrl != null && uploadedUrl.isNotEmpty && mounted) {
        setState(() => _coverUrl = uploadedUrl);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Club cover image uploaded to Google Drive.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not upload cover image: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingCover = false);
      }
    }
  }

  Future _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 14)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _deadline = picked);
    }
  }

  void _handleCreate(String? activeSelectedBookId) async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;

    if (activeSelectedBookId == null || activeSelectedBookId.isEmpty) {
      setState(() => _errorMessage = 'Please select a book for this club.');
      return;
    }

    int? maxParticipants;
    if (_maxMembersController.text.trim().isNotEmpty) {
      final parsed = int.tryParse(_maxMembersController.text.trim());
      if (parsed == null || parsed < 2) {
        setState(() => _errorMessage = 'Max participants must be at least 2.');
        return;
      }
      maxParticipants = parsed;
    }

    final inviteCode = _isPrivate
        ? 'CLUB-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}'
        : null;

    setState(() => _isSubmitting = true);
    try {
      final authService = context.read<AuthFirestoreService>();
      final uid = authService.currentFirebaseUser?.uid ?? '';
      final canCreate = await authService.canJoinOrCreateClub(uid);
      if (!canCreate) {
        setState(() {
          _errorMessage =
              'Free accounts can participate in or host up to ${FreemiumLimits.maxFreeActiveClubs} active book clubs at once. Upgrade to Premium for unlimited clubs.';
        });
        return;
      }

      widget.onSubmit(
        BookClubCreationPayload(
          name: _nameController.text.trim(),
          selectedBookId: activeSelectedBookId,
          genre: _genreController.text.trim().isEmpty
              ? null
              : _genreController.text.trim(),
          deadline: _deadline,
          maxParticipants: maxParticipants,
          isPrivate: _isPrivate,
          inviteCode: inviteCode,
          coverUrl: _coverUrl,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final hasCover = _coverUrl != null && _coverUrl!.trim().isNotEmpty;

    return StreamBuilder(
      stream: authService.streamBooks(),
      builder: (context, booksSnap) {
        final dbBooks = (booksSnap.data as List?) ?? const [];
        final List bookOptions;
        if (dbBooks.isNotEmpty) {
          bookOptions = dbBooks.map((item) {
            final b = item as BookModel;
            return {'id': b.id, 'title': b.title};
          }).toList();
        } else {
          bookOptions = widget.availableBooks;
        }

        final validIds = bookOptions
            .map((b) => (b as Map)['id']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toList();

        final String? effectiveSelectedBookId;
        if (_selectedBookId != null && validIds.contains(_selectedBookId)) {
          effectiveSelectedBookId = _selectedBookId;
        } else if (validIds.isNotEmpty) {
          effectiveSelectedBookId = validIds.first;
        } else {
          effectiveSelectedBookId = null;
        }

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                const PageTopBar(showBackButton: true),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          Text(
                            'Create Book Club',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 22),
                          ErrorBanner(message: _errorMessage),
                          Text(
                            'CLUB COVER IMAGE (OPTIONAL)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.5,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: (_isUploadingCover || _isSubmitting)
                                ? null
                                : _pickAndUploadCover,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                height: 150,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: colors.surfaceCard,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: colorScheme.outline
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: _isUploadingCover
                                    ? const Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                            ),
                                            SizedBox(height: 8),
                                            Text(
                                              'Uploading to Google Drive...',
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
                                                _coverUrl!,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) =>
                                                    Center(
                                                  child: Icon(
                                                    Icons.broken_image_outlined,
                                                    color: colors.textMuted,
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                right: 10,
                                                bottom: 10,
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 6,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black
                                                        .withValues(alpha: 0.65),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      20,
                                                    ),
                                                  ),
                                                  child: const Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.edit_outlined,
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
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons
                                                    .add_photo_alternate_outlined,
                                                size: 32,
                                                color: colorScheme.primary,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Tap to upload club cover banner',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: colors.textMuted,
                                                ),
                                              ),
                                            ],
                                          )),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          LabeledTextField(
                            label: 'Club Name',
                            hintText: 'Cool Book Club',
                            controller: _nameController,
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'Club name is required';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'BOOK TO READ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.5,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField(
                            key: ValueKey(effectiveSelectedBookId),
                            initialValue: effectiveSelectedBookId,
                            items: bookOptions.map((item) {
                              final b = item as Map;
                              final id = b['id']?.toString() ?? '';
                              final title = b['title']?.toString() ?? '';
                              return DropdownMenuItem(
                                value: id,
                                child: Text(
                                  title,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (val) => setState(
                              () => _selectedBookId = val?.toString(),
                            ),
                          ),
                          const SizedBox(height: 18),
                          LabeledTextField(
                            label: 'Genre (Optional)',
                            hintText: 'Classics, Sci-Fi...',
                            controller: _genreController,
                          ),
                          const SizedBox(height: 18),
                          LabeledTextField(
                            label: 'Max Participants (Optional)',
                            hintText: 'Unlimited',
                            controller: _maxMembersController,
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 18),
                          Container(
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Material(
                              type: MaterialType.transparency,
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: Icon(
                                      Icons.event_outlined,
                                      color: colorScheme.onSurface,
                                    ),
                                    title: const Text(
                                      'Reading Deadline (Optional)',
                                    ),
                                    subtitle: Text(
                                      _deadline == null
                                          ? 'No deadline set'
                                          : '${_deadline!.day.toString().padLeft(2, '0')}/${_deadline!.month.toString().padLeft(2, '0')}/${_deadline!.year}',
                                      style: TextStyle(color: colors.textMuted),
                                    ),
                                    trailing: Icon(
                                      Icons.chevron_right,
                                      color: colors.textMuted,
                                    ),
                                    onTap: _pickDeadline,
                                  ),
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
                                    title: const Text('Private Book Club'),
                                    subtitle: Text(
                                      _isPrivate
                                          ? 'Hidden from search; invite link only'
                                          : 'Visible on Explore page',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                    value: _isPrivate,
                                    activeThumbColor: colorScheme.primary,
                                    onChanged: (v) =>
                                        setState(() => _isPrivate = v),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          PrimaryButton(
                            text: 'Create Club',
                            isLoading: _isSubmitting,
                            onPressed: _isUploadingCover
                                ? null
                                : () => _handleCreate(effectiveSelectedBookId),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}