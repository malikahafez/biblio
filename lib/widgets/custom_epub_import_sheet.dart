import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
// import '../services/google_drive_media_service.dart';
import '../services/firebase_storage_media_service.dart';
import '../services/serial_importer_and_delivery_service.dart';
import '../theme/app_theme.dart';

class CustomEpubImportSheet extends StatefulWidget {
  final String uid;
  final bool isPremiumUser;

  const CustomEpubImportSheet({
    super.key,
    required this.uid,
    required this.isPremiumUser,
  });

  static Future<CustomEpubImportResult?> show(
    BuildContext context, {
    required String uid,
    required bool isPremiumUser,
  }) {
    return showModalBottomSheet<CustomEpubImportResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CustomEpubImportSheet(
        uid: uid,
        isPremiumUser: isPremiumUser,
      ),
    );
  }

  @override
  State<CustomEpubImportSheet> createState() => _CustomEpubImportSheetState();
}

class _CustomEpubImportSheetState extends State<CustomEpubImportSheet> {
  final _titleController = TextEditingController();
  final _authorController = TextEditingController();

  PlatformFile? _selectedFile;
  int _chaptersPerIssue = 1;
  bool _isPickingFile = false;
  bool _isUploading = false;
  String _stageText = '';
  String? _errorText;
  EpubUploadCancellationToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _browseForEpub() async {
    if (_isPickingFile || _isUploading) return;
    setState(() {
      _isPickingFile = true;
      _errorText = null;
    });

    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Select an EPUB book',
        type: FileType.custom,
        allowedExtensions: ['epub'],
      );
      if (!mounted) return;
      if (files.isNotEmpty) {
        final file = files.single;
        setState(() {
          _selectedFile = file;
          if (_titleController.text.trim().isEmpty) {
            _titleController.text = file.name.replaceAll(
              RegExp(r'\.epub$', caseSensitive: false),
              '',
            );
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = 'Could not open file browser: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingFile = false);
      }
    }
  }

  Future<void> _startUpload() async {
    final file = _selectedFile;
    if (file == null || _isUploading) return;

    final token = EpubUploadCancellationToken();
    setState(() {
      _cancelToken = token;
      _isUploading = true;
      _errorText = null;
      _stageText = 'Starting import...';
    });

    try {
      final serialService = context.read<SerialImporterAndDeliveryService>();
      // final driveService = context.read<GoogleDriveMediaService>();
      final mediaService = context.read<FirebaseStorageMediaService>();


      final result = await serialService.serializeAndUploadPickedEpub(
        uid: widget.uid,
        isPremiumUser: widget.isPremiumUser,
        pickedFile: file,
        // driveService: driveService,
        mediaService: mediaService,
        cancelToken: token,
        customTitle: _titleController.text.trim(),
        customAuthor: _authorController.text.trim(),
        chaptersPerIssue: _chaptersPerIssue,
        onStageChanged: (stage) {
          if (mounted && !token.isCancelled) {
            setState(() => _stageText = stage);
          }
        },
      );

      if (mounted && !token.isCancelled) {
        Navigator.of(context).pop(result);
      }
    } on EpubUploadCancelledException {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _stageText = '';
          _errorText = 'Upload cancelled.';
        });
      }
    } catch (e) {
      if (mounted && !token.isCancelled) {
        setState(() {
          _isUploading = false;
          _stageText = '';
          _errorText = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _handleCancelOrBack() {
    if (_isUploading) {
      _cancelToken?.cancel();
      setState(() {
        _isUploading = false;
        _stageText = '';
        _errorText = 'Upload cancelled.';
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return PopScope(
      canPop: !_isUploading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleCancelOrBack();
        }
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar with Back / Close button always accessible
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: _isUploading ? 'Cancel upload' : 'Back',
                    onPressed: _handleCancelOrBack,
                  ),
                  Expanded(
                    child: Text(
                      'Import Custom EPUB',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _handleCancelOrBack,
                    child: Text(_isUploading ? 'Cancel' : 'Close'),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // In-app file selector card
              InkWell(
                onTap: (_isUploading || _isPickingFile) ? null : _browseForEpub,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _selectedFile != null
                          ? colorScheme.primary
                          : colorScheme.outlineVariant,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedFile != null
                            ? Icons.menu_book_rounded
                            : Icons.upload_file_outlined,
                        size: 32,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedFile?.name ?? 'Select an .epub file',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _selectedFile != null
                                  ? 'Tap to choose a different file'
                                  : 'Browse your device storage for a DRM-free EPUB',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isPickingFile)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),

              if (_selectedFile != null) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _titleController,
                  enabled: !_isUploading,
                  decoration: const InputDecoration(
                    labelText: 'Book Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _authorController,
                  enabled: !_isUploading,
                  decoration: const InputDecoration(
                    labelText: 'Author (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Chapters per serialized issue',
                      style: TextStyle(fontSize: 13),
                    ),
                    DropdownButton<int>(
                      value: _chaptersPerIssue,
                      onChanged: _isUploading
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() => _chaptersPerIssue = val);
                              }
                            },
                      items: const [1, 2, 3, 5]
                          .map(
                            (n) => DropdownMenuItem(
                              value: n,
                              child: Text('$n ${n == 1 ? 'chapter' : 'chapters'}'),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ],

              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorText!,
                  style: TextStyle(color: colorScheme.error, fontSize: 13),
                ),
              ],

              if (_isUploading) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Text(
                  _stageText,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ],

              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _handleCancelOrBack,
                      child: Text(_isUploading ? 'Cancel Upload' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: (_selectedFile == null || _isUploading)
                          ? null
                          : _startUpload,
                      child: const Text('Serialize & Import'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}