import 'package:biblio/services/firebase_storage_media_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
// import '../../services/google_drive_media_service.dart';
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
  final List
  availableBooks; // Optional fallback: [{'id': 'b1', 'title': '...'}]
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
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;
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
    _scrollController.addListener(_onScroll);
    _draftClubKey = 'draft_${DateTime.now().millisecondsSinceEpoch}';
    if (widget.availableBooks.isNotEmpty) {
      final first = widget.availableBooks.first as Map;
      _selectedBookId = first['id']?.toString();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _nameController.dispose();
    _genreController.dispose();
    _maxMembersController.dispose();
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

  Future<void> _pickAndUploadCover() async {
    if (_isUploadingCover || _isSubmitting) return;
    final source = await _chooseImageSourceSheet();
    if (source == null || !mounted) return;

    setState(() {
      _errorMessage = null;
      _isUploadingCover = true;
    });
    try {
      // final driveService = context.read<GoogleDriveMediaService>();
      // final uploadedUrl = await driveService.pickAndUploadClubCoverImage(
      //   clubId: _draftClubKey,
      //   source: source,
      // );
      final mediaService = context.read<FirebaseStorageMediaService>();
      final uploadedUrl = await mediaService.pickAndUploadClubCoverImage(
        clubId: _draftClubKey,
        source: source,
      );
      if (uploadedUrl != null && uploadedUrl.isNotEmpty && mounted) {
        setState(() => _coverUrl = uploadedUrl);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Club cover image uploaded.'),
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

  Widget _buildCoverSection({
    required ColorScheme colorScheme,
    required Color surfaceCardColor,
    required Color textMutedColor,
    required bool hasCover,
    required double bannerHeight,
    required bool centerLabel,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centerLabel
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          'CLUB COVER IMAGE (OPTIONAL)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.5,
            color: textMutedColor,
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
                                _coverUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Center(
                                  child: Icon(
                                    Icons.broken_image_outlined,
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
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 32,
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
        ),
      ],
    );
  }

  Widget _buildOptionsCard({
    required ColorScheme colorScheme,
    required Color surfaceCardColor,
    required Color textMutedColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: surfaceCardColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            ListTile(
              leading: Icon(Icons.event_outlined, color: colorScheme.onSurface),
              title: const Text('Reading Deadline (Optional)'),
              subtitle: Text(
                _deadline == null
                    ? 'No deadline set'
                    : '${_deadline!.day.toString().padLeft(2, '0')}/${_deadline!.month.toString().padLeft(2, '0')}/${_deadline!.year}',
                style: TextStyle(color: textMutedColor),
              ),
              trailing: Icon(Icons.chevron_right, color: textMutedColor),
              onTap: _pickDeadline,
            ),
            Divider(height: 1, color: colorScheme.outlineVariant),
            SwitchListTile(
              secondary: Icon(
                _isPrivate ? Icons.lock_outline : Icons.public,
                color: colorScheme.onSurface,
              ),
              title: const Text('Private Book Club'),
              subtitle: Text(
                _isPrivate
                    ? 'Hidden from search; invite link only'
                    : 'Visible on Explore page',
                style: TextStyle(fontSize: 12, color: textMutedColor),
              ),
              value: _isPrivate,
              activeThumbColor: colorScheme.primary,
              onChanged: (v) => setState(() => _isPrivate = v),
            ),
          ],
        ),
      ),
    );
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
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  child: _showChrome
                      ? const PageTopBar(showBackButton: true)
                      : const SizedBox.shrink(),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final height = constraints.maxHeight;

                      final isCompactPhone = width < 380;
                      final isTablet = width >= 600 && width < 840;
                      final isWide = width >= 840;
                      final isShortViewport = height < 520;

                      final horizontalPadding = isWide
                          ? 40.0
                          : isTablet
                          ? 36.0
                          : isCompactPhone
                          ? 16.0
                          : 24.0;
                      final verticalPadding = isShortViewport || isCompactPhone
                          ? 12.0
                          : 24.0;
                      final titleFontSize = isShortViewport
                          ? 22.0
                          : isWide
                          ? 28.0
                          : isCompactPhone
                          ? 22.0
                          : 26.0;
                      final fieldGap = isShortViewport || isCompactPhone
                          ? 14.0
                          : 18.0;
                      final bannerHeight = isShortViewport
                          ? 124.0
                          : isWide
                          ? 200.0
                          : isCompactPhone
                          ? 130.0
                          : 150.0;

                      final textFieldsAndSubmit = Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                          SizedBox(height: fieldGap),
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
                            isExpanded: true,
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
                          SizedBox(height: fieldGap),
                          LabeledTextField(
                            label: 'Genre (Optional)',
                            hintText: 'Classics, Sci-Fi...',
                            controller: _genreController,
                          ),
                          SizedBox(height: fieldGap),
                          LabeledTextField(
                            label: 'Max Participants (Optional)',
                            hintText: 'Unlimited',
                            controller: _maxMembersController,
                            keyboardType: TextInputType.number,
                          ),
                          if (!isWide) ...[
                            SizedBox(height: fieldGap),
                            _buildOptionsCard(
                              colorScheme: colorScheme,
                              surfaceCardColor: colors.surfaceCard,
                              textMutedColor: colors.textMuted,
                            ),
                          ],
                          SizedBox(
                            height: isShortViewport || isCompactPhone
                                ? 20.0
                                : 28.0,
                          ),
                          PrimaryButton(
                            text: 'Create Club',
                            isLoading: _isSubmitting,
                            onPressed: _isUploadingCover
                                ? null
                                : () => _handleCreate(effectiveSelectedBookId),
                          ),
                        ],
                      );

                      return SingleChildScrollView(
                        controller: _scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                          vertical: verticalPadding,
                        ),
                        child: Center(
                          child: Form(
                            key: _formKey,
                            child: isWide
                                ? ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 1080,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Create Book Club',
                                          style: TextStyle(
                                            fontSize: titleFontSize,
                                            fontWeight: FontWeight.bold,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        SizedBox(
                                          height: isShortViewport ? 12 : 18,
                                        ),
                                        ErrorBanner(message: _errorMessage),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              flex: 4,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  _buildCoverSection(
                                                    colorScheme: colorScheme,
                                                    surfaceCardColor:
                                                        colors.surfaceCard,
                                                    textMutedColor:
                                                        colors.textMuted,
                                                    hasCover: hasCover,
                                                    bannerHeight: bannerHeight,
                                                    centerLabel: false,
                                                  ),
                                                  const SizedBox(height: 18),
                                                  _buildOptionsCard(
                                                    colorScheme: colorScheme,
                                                    surfaceCardColor:
                                                        colors.surfaceCard,
                                                    textMutedColor:
                                                        colors.textMuted,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 32),
                                            Expanded(
                                              flex: 6,
                                              child: textFieldsAndSubmit,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  )
                                : ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 640,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Create Book Club',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: titleFontSize,
                                            fontWeight: FontWeight.bold,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        SizedBox(
                                          height:
                                              isShortViewport || isCompactPhone
                                              ? 14
                                              : 22,
                                        ),
                                        ErrorBanner(message: _errorMessage),
                                        _buildCoverSection(
                                          colorScheme: colorScheme,
                                          surfaceCardColor: colors.surfaceCard,
                                          textMutedColor: colors.textMuted,
                                          hasCover: hasCover,
                                          bannerHeight: bannerHeight,
                                          centerLabel: true,
                                        ),
                                        SizedBox(height: fieldGap),
                                        textFieldsAndSubmit,
                                      ],
                                    ),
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
  }
}
