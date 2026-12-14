import 'package:biblio/services/firebase_storage_media_service.dart';
import 'package:biblio/services/push_notification_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../providers/theme_provider.dart';
import '../../services/auth_firestore_service.dart';
// import '../../services/google_drive_media_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/collapsible_preferences_card.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/labeled_text_field.dart';
import '../../widgets/library_card_widget.dart';
import '../../widgets/monthly_issues_chart.dart';
import '../../widgets/primary_button.dart';

class AccountScreen extends StatefulWidget {
  final String username;
  final String fullName;
  final String email;
  final String joinedDate;
  final String? avatarUrl;
  final int clubsJoinedCount;
  final List badgeNames;
  final bool hideSpoilersByDefault;
  final ValueChanged onHideSpoilersChanged;
  final List monthlyStats;
  final VoidCallback? onPickAvatar;
  final VoidCallback? onProfileUpdated;
  final Future<void> Function()? onLogout;

  const AccountScreen({
    super.key,
    required this.username,
    required this.fullName,
    required this.email,
    required this.joinedDate,
    this.avatarUrl,
    required this.clubsJoinedCount,
    required this.badgeNames,
    required this.hideSpoilersByDefault,
    required this.onHideSpoilersChanged,
    required this.monthlyStats,
    this.onPickAvatar,
    this.onProfileUpdated,
    this.onLogout,
  });

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  // In State (or convert StatelessWidget to StatefulWidget):
  final ScrollController _scrollController = ScrollController();
  bool _showChrome = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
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

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  List<MonthlyIssuePoint> _buildResolvedMonthlyStats({
    required bool hasFirestoreData,
    required List rawStats,
  }) {
    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final now = DateTime.now();
    final Map<String, int> countsByLabel = {};
    final List<String> orderedLabels = [];
    for (int i = 5; i >= 0; i--) {
      final dt = DateTime(now.year, now.month - i, 1);
      final label = monthNames[dt.month - 1];
      orderedLabels.add(label);
      countsByLabel[label] = 0;
    }

    if (hasFirestoreData && rawStats.isNotEmpty) {
      for (final item in rawStats) {
        final m = item as Map;
        final label = ((m['label'] as String?) ?? '').trim();
        final issuesRead = (m['issuesRead'] as num?)?.toInt() ?? 0;
        if (label.isEmpty) continue;
        if (countsByLabel.containsKey(label)) {
          countsByLabel[label] = issuesRead;
        } else {
          orderedLabels.add(label);
          countsByLabel[label] = issuesRead;
        }
      }
    } else if (!hasFirestoreData && widget.monthlyStats.isNotEmpty) {
      for (final point in widget.monthlyStats) {
        final p = point as MonthlyIssuePoint;
        if (countsByLabel.containsKey(p.label)) {
          countsByLabel[p.label] = p.issuesRead;
        }
      }
    }

    return orderedLabels
        .map(
          (label) => MonthlyIssuePoint(
            label: label,
            issuesRead: countsByLabel[label] ?? 0,
          ),
        )
        .toList();
  }

  Future<bool> _isUsernameTakenByOther(
    String candidate,
    String currentUsername,
  ) async {
    final lower = candidate.trim().toLowerCase();
    if (lower == currentUsername.trim().toLowerCase()) return false;
    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('usernameLower', isEqualTo: lower)
        .limit(1)
        .get();
    return query.docs.isNotEmpty;
  }

  Future<bool> _isEmailTakenByOther(
    String candidate,
    String currentEmail,
  ) async {
    final trimmed = candidate.trim().toLowerCase();
    if (trimmed == currentEmail.trim().toLowerCase()) return false;
    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('email', isEqualTo: candidate.trim())
        .limit(1)
        .get();
    return query.docs.isNotEmpty;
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

  void _openEditProfileModal({
    required String currentUsername,
    required String currentEmail,
    String? currentAvatarUrl,
  }) {
    final usernameCtrl = TextEditingController(text: currentUsername);
    final emailCtrl = TextEditingController(text: currentEmail);
    final passwordCtrl = TextEditingController();
    // final driveService = context.read<GoogleDriveMediaService>();
    final mediaService = context.read<FirebaseStorageMediaService>();
    bool isSaving = false;
    bool isUploadingAvatar = false;
    String? previewAvatarUrl = currentAvatarUrl;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            Future<void> handleAvatarUpload() async {
              if (isUploadingAvatar || isSaving) return;
              final user = FirebaseAuth.instance.currentUser;
              if (user == null) return;
              final source = await _chooseImageSourceSheet();
              if (source == null || !modalContext.mounted) return;
              setModalState(() {
                errorMsg = null;
                isUploadingAvatar = true;
              });
              try {
                // final uploadedUrl = await driveService
                //     .pickAndUploadUserProfileImage(
                //       uid: user.uid,
                //       source: source,
                //     );
                final uploadedUrl = await mediaService
                    .pickAndUploadUserProfileImage(
                      uid: user.uid,
                      source: source,
                    );
                if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(user.uid)
                      .set({
                        'profileImageUrl': uploadedUrl,
                      }, SetOptions(merge: true));
                  if (modalContext.mounted) {
                    setModalState(() {
                      previewAvatarUrl = uploadedUrl;
                    });
                  }
                  widget.onPickAvatar?.call();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Profile picture uploaded.'),
                      ),
                    );
                  }
                }
              } catch (e) {
                if (modalContext.mounted) {
                  setModalState(() {
                    errorMsg = 'Could not upload profile picture: $e';
                  });
                }
              } finally {
                if (modalContext.mounted) {
                  setModalState(() => isUploadingAvatar = false);
                }
              }
            }

            final hasPreviewAvatar =
                previewAvatarUrl != null && previewAvatarUrl!.trim().isNotEmpty;
            final modalWidth = MediaQuery.sizeOf(modalContext).width;
            final modalHorizontalPadding = modalWidth < 380 ? 16.0 : 24.0;

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  modalHorizontalPadding,
                  20,
                  modalHorizontalPadding,
                  MediaQuery.of(modalContext).viewInsets.bottom + 24,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Edit Library Card',
                        style: TextStyle(
                          fontSize: modalWidth < 380 ? 18 : 20,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(modalContext).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      GestureDetector(
                        onTap: isUploadingAvatar ? null : handleAvatarUpload,
                        child: Column(
                          children: [
                            Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                CircleAvatar(
                                  radius: 40,
                                  backgroundColor: Theme.of(modalContext)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.16),
                                  backgroundImage: hasPreviewAvatar
                                      ? NetworkImage(previewAvatarUrl!)
                                      : null,
                                  child: isUploadingAvatar
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : (!hasPreviewAvatar
                                            ? Icon(
                                                Icons.person,
                                                size: 38,
                                                color: Theme.of(modalContext)
                                                    .colorScheme
                                                    .primary,
                                              )
                                            : null),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Theme.of(modalContext)
                                        .colorScheme
                                        .primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.photo_camera_outlined,
                                    size: 14,
                                    color: Theme.of(modalContext)
                                        .colorScheme
                                        .onPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isUploadingAvatar
                                  ? 'Uploading...'
                                  : 'Change profile picture',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(modalContext)
                                    .colorScheme
                                    .primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      ErrorBanner(message: errorMsg),
                      LabeledTextField(
                        label: 'Username',
                        hintText: 'Enter username',
                        controller: usernameCtrl,
                      ),
                      const SizedBox(height: 14),
                      LabeledTextField(
                        label: 'Email',
                        hintText: 'Enter email',
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 14),
                      LabeledTextField(
                        label: 'New Password (Optional)',
                        hintText: 'Leave blank to keep current',
                        controller: passwordCtrl,
                        obscureText: true,
                      ),
                      const SizedBox(height: 22),
                      PrimaryButton(
                        text: 'Save Changes',
                        isLoading: isSaving,
                        onPressed: isUploadingAvatar
                            ? null
                            : () async {
                                setModalState(() {
                                  errorMsg = null;
                                  isSaving = true;
                                });
                                try {
                                  final nextUsername = usernameCtrl.text.trim();
                                  final nextEmail = emailCtrl.text.trim();
                                  final nextPassword = passwordCtrl.text;

                                  if (nextUsername.length < 3) {
                                    setModalState(() {
                                      errorMsg = 'Username must be at least 3 characters.';
                                      isSaving = false;
                                    });
                                    return;
                                  }
                                  if (await _isUsernameTakenByOther(
                                    nextUsername,
                                    currentUsername,
                                  )) {
                                    setModalState(() {
                                      errorMsg =
                                          'That username is already taken.';
                                      isSaving = false;
                                    });
                                    return;
                                  }
                                  if (await _isEmailTakenByOther(
                                    nextEmail,
                                    currentEmail,
                                  )) {
                                    setModalState(() {
                                      errorMsg = 'That email is already associated with an account.';
                                      isSaving = false;
                                    });
                                    return;
                                  }

                                  final user =
                                      FirebaseAuth.instance.currentUser;
                                  if (user != null) {
                                    if (nextEmail != currentEmail) {
                                      await user.verifyBeforeUpdateEmail(
                                        nextEmail,
                                      );
                                    }
                                    if (nextPassword.isNotEmpty) {
                                      if (nextPassword.length < 6) {
                                        setModalState(() {
                                          errorMsg = 'Password must be at least 6 characters.';
                                          isSaving = false;
                                        });
                                        return;
                                      }
                                      await user.updatePassword(nextPassword);
                                    }
                                    await FirebaseFirestore.instance
                                        .collection('users')
                                        .doc(user.uid)
                                        .update({
                                          'username': nextUsername,
                                          'usernameLower': nextUsername
                                              .toLowerCase(),
                                          'email': nextEmail,
                                        });
                                  }
                                  widget.onProfileUpdated?.call();
                                  if (modalContext.mounted) {
                                    Navigator.pop(modalContext);
                                  }
                                } on FirebaseAuthException catch (e) {
                                  setModalState(() {
                                    errorMsg = e.code == 'requires-recent-login'
                                        ? 'Please log out and log back in before changing sensitive account details.'
                                        : (e.message ??
                                              'Could not update profile.');
                                    isSaving = false;
                                  });
                                } catch (_) {
                                  setModalState(() {
                                    errorMsg = 'Failed to save changes. Please try again.';
                                    isSaving = false;
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleLogout() async {
    if (widget.onLogout != null) {
      await widget.onLogout!.call();
      return;
    }
    final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    PushNotificationService? pushService;
    AuthFirestoreService? authService;

    try {
      pushService = context.read<PushNotificationService>();
    } catch (_) {}

    try {
      authService = context.read<AuthFirestoreService>();
    } catch (_) {}

    if (currentUid.isNotEmpty && pushService != null) {
      try {
        await pushService
            .removeCurrentDeviceRegistration(currentUid)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        // Safe no-op if offline or already signed out
      }
    }

    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }

    if (widget.onLogout != null) {
      widget.onLogout!.call();
    }

    if (authService != null) {
      await authService.signOut();
    } else {
      await FirebaseAuth.instance.signOut();
    }
  }

  Future<bool> _reauthenticateWithPasswordDialog(String email) async {
    final passwordCtrl = TextEditingController();
    String? dialogError;
    bool isSubmitting = false;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('Confirm Your Password'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'For security, please enter your password again to complete account deletion.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  if (dialogError != null) ...[
                    Text(
                      dialogError!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(dialogCtx).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      hintText: 'Enter current password',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting
                  ? null
                  : () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final pwd = passwordCtrl.text;
                      if (pwd.isEmpty) {
                        setDialogState(
                          () => dialogError = 'Please enter your password.',
                        );
                        return;
                      }
                      setDialogState(() {
                        dialogError = null;
                        isSubmitting = true;
                      });
                      try {
                        final user = FirebaseAuth.instance.currentUser;
                        final targetEmail = (user?.email ?? email).trim();
                        if (user == null || targetEmail.isEmpty) {
                          throw FirebaseAuthException(
                            code: 'user-not-found',
                            message: 'No signed-in user found.',
                          );
                        }
                        final credential = EmailAuthProvider.credential(
                          email: targetEmail,
                          password: pwd,
                        );
                        await user.reauthenticateWithCredential(credential);
                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx, true);
                        }
                      } on FirebaseAuthException catch (e) {
                        setDialogState(() {
                          dialogError =
                              e.message ??
                              'Incorrect password. Please try again.';
                          isSubmitting = false;
                        });
                      } catch (_) {
                        setDialogState(() {
                          dialogError = 'Could not verify your identity. Please try again.';
                          isSubmitting = false;
                        });
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Verify & Delete'),
            ),
          ],
        ),
      ),
    );
    return result == true;
  }

  Future<void> _confirmAndDeleteAccount({
    required AuthFirestoreService authService,
    required String currentEmail,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account?'),
        content: const Text(
          'This permanently deletes your Biblio account, reading progress, TBR lists, and preferences. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid ?? authService.currentFirebaseUser?.uid ?? '';
    if (uid.isEmpty || user == null) return;

    try {
      await authService.deleteUserAccountData(uid);
      await user.delete();
      if (!mounted) return;
      widget.onLogout?.call();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        final reauthed = await _reauthenticateWithPasswordDialog(currentEmail);
        if (!reauthed || !mounted) return;
        try {
          await authService.deleteUserAccountData(uid);
          await FirebaseAuth.instance.currentUser?.delete();
          if (!mounted) return;
          widget.onLogout?.call();
        } catch (retryErr) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Could not complete account deletion: $retryErr'),
            ),
          );
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Could not delete account.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not delete account: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final themeProvider = context.watch<ThemeProvider>();
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = screenWidth < 380
        ? screenWidth * 0.78
        : screenWidth < 600
        ? screenWidth * 0.64
        : 340.0;
    final extraMenuItems = [
      'Setting 1',
      'Setting 2',
      'Setting 3',
      'Setting 4',
      'Setting 5',
      'Setting 6',
    ];

    return StreamBuilder(
      stream: authService.streamUserProfile(uid),
      builder: (context, userSnap) {
        final dbUser = userSnap.data as AppUser?;
        final resolvedUsername = (dbUser?.username.isNotEmpty ?? false)
            ? dbUser!.username
            : widget.username;
        final resolvedFullName = (dbUser?.fullName.isNotEmpty ?? false)
            ? dbUser!.fullName
            : (resolvedUsername.isNotEmpty
                  ? resolvedUsername
                  : widget.fullName);
        final resolvedEmail = (dbUser?.email.isNotEmpty ?? false)
            ? dbUser!.email
            : (authService.currentFirebaseUser?.email ?? widget.email);
        final resolvedJoinedDate = dbUser != null
            ? _formatDate(dbUser.createdAt)
            : widget.joinedDate;
        final resolvedAvatarUrl = (dbUser?.profileImageUrl.isNotEmpty ?? false)
            ? dbUser!.profileImageUrl
            : widget.avatarUrl;
        // final resolvedBadges = dbUser != null
        //     ? dbUser.badgeNames
        //     : widget.badgeNames.map((b) => b.toString()).toList();
        final resolvedHideSpoilers =
            dbUser?.hideSpoilersByDefault ?? widget.hideSpoilersByDefault;

        return StreamBuilder(
          stream: authService.streamUserClubs(uid),
          builder: (context, clubsSnap) {
            final dbClubs = (clubsSnap.data as List?) ?? const [];
            final resolvedClubsCount = clubsSnap.hasData
                ? dbClubs.length
                : widget.clubsJoinedCount;

            return StreamBuilder(
              stream: authService.streamUserMonthlyStats(uid),
              builder: (context, statsSnap) {
                final rawStats = (statsSnap.data as List?) ?? const [];
                final resolvedMonthlyStats = _buildResolvedMonthlyStats(
                  hasFirestoreData: statsSnap.hasData,
                  rawStats: rawStats,
                );

                return StreamBuilder(
                  stream: authService.streamPushNotificationsEnabled(uid),
                  builder: (context, pushSnap) {
                    final pushEnabled = (pushSnap.data as bool?) ?? true;

                    return Scaffold(
                      key: _scaffoldKey,
                      endDrawer: Drawer(
                        width: drawerWidth,
                        backgroundColor: colorScheme.surface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                        child: SafeArea(
                          child: Column(
                            children: [
                              Container(
                                height: 48,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                color: colors.topBarBackground,
                                alignment: Alignment.centerRight,
                                child: IconButton(
                                  icon: Icon(
                                    Icons.close,
                                    color: colorScheme.onSurface,
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                              ),
                              Expanded(
                                child: ListView.separated(
                                  padding: EdgeInsets.zero,
                                  itemCount: 2,
                                  separatorBuilder: (_, _) => Divider(
                                    height: 1,
                                    color: colorScheme.outlineVariant,
                                  ),
                                  itemBuilder: (context, index) {
                                    if (index == 0) {
                                      return ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 4,
                                            ),
                                        title: Text(
                                          'Delete account',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            color: colorScheme.error,
                                          ),
                                        ),
                                        onTap: () {
                                          Navigator.of(context).pop();
                                          _confirmAndDeleteAccount(
                                            authService: authService,
                                            currentEmail: resolvedEmail,
                                          );
                                        },
                                      );
                                    }
                                    if (index == 1) {
                                      return ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 4,
                                            ),
                                        title: Text(
                                          'Log out',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            color: colorScheme.error,
                                          ),
                                        ),
                                        onTap: _handleLogout,
                                      );
                                    }

                                    // final label = extraMenuItems[index];
                                    // return ListTile(
                                    //   contentPadding:
                                    //       const EdgeInsets.symmetric(
                                    //         horizontal: 20,
                                    //         vertical: 4,
                                    //       ),
                                    //   title: Text(
                                    //     label,
                                    //     style: TextStyle(
                                    //       fontSize: 15,
                                    //       color: colorScheme.onSurface,
                                    //     ),
                                    //   ),
                                    //   onTap: () {
                                    //     Navigator.of(context).pop();
                                    //     ScaffoldMessenger.of(context)
                                    //         .showSnackBar(
                                    //           SnackBar(
                                    //             content: Text('Opened $label'),
                                    //           ),
                                    //         );
                                    //   },
                                    // );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      body: SafeArea(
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
                            final verticalPadding =
                                isShortViewport || isCompactPhone ? 12.0 : 20.0;
                            final headingFontSize = isShortViewport
                                ? 21.0
                                : isWide
                                ? 28.0
                                : isCompactPhone
                                ? 22.0
                                : 26.0;
                            final sectionGap = isShortViewport || isCompactPhone
                                ? 16.0
                                : 24.0;

                            final accountColumn = Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Account',
                                  style: TextStyle(
                                    fontSize: isShortViewport
                                        ? 22.0
                                        : isWide
                                        ? 30.0
                                        : isCompactPhone
                                        ? 24.0
                                        : 28.0,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                SizedBox(
                                  height: isShortViewport || isCompactPhone
                                      ? 12
                                      : 18,
                                ),
                                LibraryCardWidget(
                                  username: resolvedUsername,
                                  fullName: resolvedFullName,
                                  joinedDate: resolvedJoinedDate,
                                  avatarUrl: resolvedAvatarUrl,
                                  clubsJoinedCount: resolvedClubsCount,
                                  // badgeNames: resolvedBadges,
                                  onEditTap: () => _openEditProfileModal(
                                    currentUsername: resolvedUsername,
                                    currentEmail: resolvedEmail,
                                    currentAvatarUrl: resolvedAvatarUrl,
                                  ),
                                ),
                              ],
                            );

                            final preferencesAndStatsColumn = Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Preferences',
                                  style: TextStyle(
                                    fontSize: headingFontSize,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                CollapsiblePreferencesCard(
                                  groups: [
                                    PreferenceGroupSection(
                                      title: 'Appearance & Spoilers',
                                      initiallyExpanded: true,
                                      options: [
                                        PreferenceOptionItem(
                                          label: 'Dark Mode',
                                          value: themeProvider.isDarkMode,
                                          onChanged: (val) =>
                                              themeProvider.toggleTheme(val),
                                        ),
                                        PreferenceOptionItem(
                                          label: 'Hide Spoilers by Default',
                                          value: resolvedHideSpoilers,
                                          onChanged: (val) {
                                            if (uid.isNotEmpty) {
                                              authService
                                                  .updateSpoilerPreference(
                                                    uid,
                                                    val,
                                                  );
                                            }
                                            widget.onHideSpoilersChanged(val);
                                          },
                                        ),
                                      ],
                                    ),
                                    PreferenceGroupSection(
                                      title: 'Notifications',
                                      initiallyExpanded: false,
                                      options: [
                                        PreferenceOptionItem(
                                          label: 'Push Notifications',
                                          value: pushEnabled,
                                          onChanged: (val) {
                                            if (uid.isNotEmpty) {
                                              authService
                                                  .updatePushNotificationsEnabled(
                                                    uid,
                                                    val,
                                                  );
                                              context
                                                  .read<
                                                    PushNotificationService
                                                  >()
                                                  .syncUserRegistration(
                                                    uid: uid,
                                                    pushEnabled: val,
                                                  );
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                SizedBox(height: sectionGap),
                                Text(
                                  'Statistics',
                                  style: TextStyle(
                                    fontSize: headingFontSize,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                MonthlyIssuesChart(
                                  points: resolvedMonthlyStats,
                                ),
                              ],
                            );

                            return Column(
                              children: [
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeInOut,
                                  child: _showChrome
                                      ? Container(
                                          height: isShortViewport ? 44 : 52,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          color: colors.topBarBackground,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              IconButton(
                                                icon: Icon(
                                                  Icons.menu,
                                                  size: 28,
                                                  color: colorScheme.onSurface,
                                                ),
                                                onPressed: () => _scaffoldKey
                                                    .currentState
                                                    ?.openEndDrawer(),
                                              ),
                                            ],
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    controller: _scrollController,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: horizontalPadding,
                                      vertical: verticalPadding,
                                    ),
                                    child: Center(
                                      child: isWide
                                          ? ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 1120,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Expanded(
                                                    flex: 5,
                                                    child: accountColumn,
                                                  ),
                                                  const SizedBox(width: 36),
                                                  Expanded(
                                                    flex: 5,
                                                    child:
                                                        preferencesAndStatsColumn,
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
                                                  accountColumn,
                                                  SizedBox(height: sectionGap),
                                                  preferencesAndStatsColumn,
                                                  const SizedBox(height: 16),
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
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
