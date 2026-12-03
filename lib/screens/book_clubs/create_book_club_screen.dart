import 'package:flutter/material.dart';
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

  const BookClubCreationPayload({
    required this.name,
    required this.selectedBookId,
    this.genre,
    this.deadline,
    this.maxParticipants,
    required this.isPrivate,
    this.inviteCode,
  });
}

class CreateBookClubScreen extends StatefulWidget {
  final List availableBooks; // [{'id': 'b1', 'title': '...'}]
  final ValueChanged<BookClubCreationPayload> onSubmit;

  const CreateBookClubScreen({
    super.key,
    required this.availableBooks,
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

  String? _selectedBookId;
  DateTime? _deadline;
  bool _isPrivate = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.availableBooks.isNotEmpty) {
      _selectedBookId = widget.availableBooks.first['id'];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _genreController.dispose();
    _maxMembersController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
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

  void _handleCreate() {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;

    if (_selectedBookId == null) {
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

    widget.onSubmit(
      BookClubCreationPayload(
        name: _nameController.text.trim(),
        selectedBookId: _selectedBookId!,
        genre: _genreController.text.trim().isEmpty
            ? null
            : _genreController.text.trim(),
        deadline: _deadline,
        maxParticipants: maxParticipants,
        isPrivate: _isPrivate,
        inviteCode: inviteCode,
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
                      DropdownButtonFormField<String>(
                        initialValue: _selectedBookId,
                        items: widget.availableBooks
                            .map(
                              (b) => DropdownMenuItem<String>(
                                value: b['id'],
                                child: Text(b['title'] ?? ''),
                              ),
                            )
                            .toList(),
                        onChanged: (val) => setState(() => _selectedBookId = val),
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
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                Icons.event_outlined,
                                color: colorScheme.onSurface,
                              ),
                              title: const Text('Reading Deadline (Optional)'),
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
                              onChanged: (v) => setState(() => _isPrivate = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                      PrimaryButton(
                        text: 'Create Club',
                        onPressed: _handleCreate,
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
  }
}