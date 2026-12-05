import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../providers/theme_provider.dart';
import '../../services/auth_firestore_service.dart';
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
  final VoidCallback? onLogout;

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

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  Future _isUsernameTakenByOther(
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

  Future _isEmailTakenByOther(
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

  void _openEditProfileModal({
    required String currentUsername,
    required String currentEmail,
  }) {
    final usernameCtrl = TextEditingController(text: currentUsername);
    final emailCtrl = TextEditingController(text: currentEmail);
    final passwordCtrl = TextEditingController();
    bool isSaving = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                MediaQuery.of(modalContext).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Edit Library Card',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(modalContext).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: widget.onPickAvatar,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.photo_camera_outlined,
                            color: Theme.of(modalContext).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          const Text('Change profile picture'),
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
                      onPressed: () async {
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
                              errorMsg =
                                  'Username must be at least 3 characters.';
                              isSaving = false;
                            });
                            return;
                          }
                          if (await _isUsernameTakenByOther(
                                nextUsername,
                                currentUsername,
                              ) ==
                              true) {
                            setModalState(() {
                              errorMsg = 'That username is already taken.';
                              isSaving = false;
                            });
                            return;
                          }
                          if (await _isEmailTakenByOther(
                                nextEmail,
                                currentEmail,
                              ) ==
                              true) {
                            setModalState(() {
                              errorMsg =
                                  'That email is already associated with an account.';
                              isSaving = false;
                            });
                            return;
                          }

                          final user = FirebaseAuth.instance.currentUser;
                          if (user != null) {
                            if (nextEmail != currentEmail) {
                              await user.verifyBeforeUpdateEmail(nextEmail);
                            }
                            if (nextPassword.isNotEmpty) {
                              if (nextPassword.length < 6) {
                                setModalState(() {
                                  errorMsg =
                                      'Password must be at least 6 characters.';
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
                              'usernameLower': nextUsername.toLowerCase(),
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
                                : (e.message ?? 'Could not update profile.');
                            isSaving = false;
                          });
                        } catch (_) {
                          setModalState(() {
                            errorMsg =
                                'Failed to save changes. Please try again.';
                            isSaving = false;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future _handleLogout() async {
    Navigator.of(context).pop();
    await FirebaseAuth.instance.signOut();
    widget.onLogout?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final themeProvider = context.watch<ThemeProvider>();
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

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
        final resolvedAvatarUrl =
            (dbUser?.profileImageUrl.isNotEmpty ?? false)
                ? dbUser!.profileImageUrl
                : widget.avatarUrl;
        final resolvedBadges = dbUser != null
            ? dbUser.badgeNames
            : widget.badgeNames.map((b) => b.toString()).toList();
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
                final List resolvedMonthlyStats;
                if (statsSnap.hasData) {
                  resolvedMonthlyStats = rawStats.map((item) {
                    final m = item as Map;
                    return MonthlyIssuePoint(
                      label: (m['label'] as String?) ?? '',
                      issuesRead: (m['issuesRead'] as num?)?.toInt() ?? 0,
                    );
                  }).toList();
                } else {
                  resolvedMonthlyStats = widget.monthlyStats;
                }

                return StreamBuilder(
                  stream: authService.streamPushNotificationsEnabled(uid),
                  builder: (context, pushSnap) {
                    final pushEnabled = (pushSnap.data as bool?) ?? true;

                    return Scaffold(
                      key: _scaffoldKey,
                      endDrawer: Drawer(
                        width: MediaQuery.of(context).size.width * 0.56,
                        backgroundColor: colorScheme.surface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                        child: Column(
                          children: [
                            Container(
                              height: 52,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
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
                                itemCount: extraMenuItems.length + 1,
                                separatorBuilder: (_, _) => Divider(
                                  height: 1,
                                  color: colorScheme.outlineVariant,
                                ),
                                itemBuilder: (context, index) {
                                  if (index == extraMenuItems.length) {
                                    return ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 6,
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
                                  final label = extraMenuItems[index];
                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 6,
                                    ),
                                    title: Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text('Opened $label'),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      body: SafeArea(
                        child: Column(
                          children: [
                            Container(
                              height: 52,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              color: colors.topBarBackground,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      Icons.menu,
                                      size: 28,
                                      color: colorScheme.onSurface,
                                    ),
                                    onPressed: () => _scaffoldKey.currentState
                                        ?.openEndDrawer(),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 20,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'Account',
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    LibraryCardWidget(
                                      username: resolvedUsername,
                                      fullName: resolvedFullName,
                                      joinedDate: resolvedJoinedDate,
                                      avatarUrl: resolvedAvatarUrl,
                                      clubsJoinedCount: resolvedClubsCount,
                                      badgeNames: resolvedBadges,
                                      onEditTap: () => _openEditProfileModal(
                                        currentUsername: resolvedUsername,
                                        currentEmail: resolvedEmail,
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    Text(
                                      'Preferences',
                                      style: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    CollapsiblePreferencesCard(
                                      groups: [
                                        PreferenceGroupSection(
                                          title: 'Appearance & Spoilers',
                                          initiallyExpanded: true,
                                          options: [
                                            PreferenceOptionItem(
                                              label: 'Dark Mode',
                                              value: themeProvider.isDarkMode,
                                              onChanged: (val) => themeProvider
                                                  .toggleTheme(val),
                                            ),
                                            PreferenceOptionItem(
                                              label:
                                                  'Hide Spoilers by Default',
                                              value: resolvedHideSpoilers,
                                              onChanged: (val) {
                                                if (uid.isNotEmpty) {
                                                  authService
                                                      .updateSpoilerPreference(
                                                    uid,
                                                    val,
                                                  );
                                                }
                                                widget.onHideSpoilersChanged(
                                                  val,
                                                );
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
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 24),
                                    Text(
                                      'Statistics',
                                      style: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    MonthlyIssuesChart(
                                      points: resolvedMonthlyStats.cast(),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                ),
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
      },
    );
  }
}