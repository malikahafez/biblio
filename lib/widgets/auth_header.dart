import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AuthHeader extends StatelessWidget {
  final String title;
  final String subtitlePrefix;
  final String subtitleActionText;
  final VoidCallback onSubtitleTap;

  const AuthHeader({
    super.key,
    required this.title,
    required this.subtitlePrefix,
    required this.subtitleActionText,
    required this.onSubtitleTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final muted = context.appColors.textMuted;

    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: primary,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: onSubtitleTap,
          child: RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              text: subtitlePrefix,
              style: TextStyle(
                fontSize: 14,
                color: muted,
              ),
              children: [
                TextSpan(
                  text: subtitleActionText,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}