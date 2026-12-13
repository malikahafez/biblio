import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../models/app_models.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/page_top_bar.dart';
import '../explore/book_club_preview_screen.dart';
import 'book_club_detail_screen.dart';

class ClubInviteResolverScreen extends StatelessWidget {
  final String? clubId;
  final String? inviteCode;

  const ClubInviteResolverScreen({super.key, this.clubId, this.inviteCode});

  Widget _buildResponsiveMessageScaffold({
    required BuildContext context,
    required IconData icon,
    required String message,
    required Color mutedColor,
    required Color iconColor,
    Widget? action,
  }) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const PageTopBar(showBackButton: true),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final height = constraints.maxHeight;

                  final isCompactPhone = width < 380;
                  final isWide = width >= 600;
                  final isShort = height < 420;

                  final horizontalPadding = isWide
                      ? 40.0
                      : isCompactPhone
                          ? 16.0
                          : 24.0;
                  final verticalPadding = isShort ? 12.0 : 24.0;
                  final iconSize = isCompactPhone ? 36.0 : 44.0;
                  final fontSize = isCompactPhone ? 14.0 : 15.0;

                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: verticalPadding,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (height - (verticalPadding * 2))
                            .clamp(0.0, double.infinity),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: iconSize, color: iconColor),
                              SizedBox(height: isShort ? 10 : 14),
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: fontSize,
                                  height: 1.4,
                                  color: mutedColor,
                                ),
                              ),
                              if (action != null) ...[
                                SizedBox(height: isShort ? 14 : 20),
                                action,
                              ],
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
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final authService = context.read<AuthFirestoreService>();
    final uid = authService.currentFirebaseUser?.uid ?? '';

    return StreamBuilder(
      stream: authService.streamClubByIdOrInviteCode(
        clubId: clubId,
        inviteCode: inviteCode,
      ),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting &&
            snap.data == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final club = snap.data as BookClubModel?;
        if (club == null) {
          return _buildResponsiveMessageScaffold(
            context: context,
            icon: Icons.link_off_outlined,
            message: 'Book club not found or invite link is invalid.',
            mutedColor: colors.textMuted,
            iconColor: colors.textMuted,
            action: ElevatedButton(
              onPressed: () => context.go('/explore'),
              child: const Text('Back to Explore'),
            ),
          );
        }

        final providedCode = (inviteCode ?? '').trim().toUpperCase();
        final clubCode = (club.inviteCode ?? '').trim().toUpperCase();
        final isAlreadyMember = uid.isNotEmpty && club.memberIds.contains(uid);

        // Private clubs require either existing membership, matching invite code, or direct clubId link
        final hasValidPrivateAccess = !club.isPrivate ||
            isAlreadyMember ||
            (clubId != null && clubId!.isNotEmpty && club.id == clubId) ||
            (providedCode.isNotEmpty && providedCode == clubCode);

        if (!hasValidPrivateAccess) {
          return _buildResponsiveMessageScaffold(
            context: context,
            icon: Icons.lock_outline,
            message:
                'This is a private book club. A valid invite link or code is required.',
            mutedColor: colors.textMuted,
            iconColor: colors.textMuted,
            action: ElevatedButton(
              onPressed: () => context.go('/explore'),
              child: const Text('Back to Explore'),
            ),
          );
        }

        if (isAlreadyMember) {
          return BookClubDetailScreen(
            clubId: club.id,
            clubName: club.name,
            bookId: club.bookId,
            bookTitle: club.bookTitle,
            bookCoverUrl: club.coverUrl,
            readingProgress: 0.0,
            onOpenSettings: () => context.push('/clubs/${club.id}/settings'),
            onOpenReader: () {
              if (club.bookId.isEmpty) return;
              context.push('/reader/${club.bookId}?issue=1');
            },
            onSeeAllDiscussions: () =>
                context.push('/clubs/${club.id}/discussions'),
            onStartReply: (_) => context.push('/clubs/${club.id}/discussions'),
          );
        }

        return BookClubPreviewScreen(
          clubId: club.id,
          clubName: club.name,
          memberCount: club.memberIds.length,
          genre: (club.genre != null && club.genre!.isNotEmpty)
              ? club.genre!
              : 'General',
          hostName: 'Club Host',
          bannerUrl: club.coverUrl,
          description: club.bookTitle.isNotEmpty
              ? 'Currently reading: ${club.bookTitle}'
              : 'Join this book club to read and discuss together.',
          onJoined: () => context.go('/club/${club.id}'),
        );
      },
    );
  }
}