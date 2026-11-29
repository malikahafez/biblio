import 'package:flutter/material.dart';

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
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: Color(0xFF67B9B1),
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
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF7A7A7A),
              ),
              children: [
                TextSpan(
                  text: subtitleActionText,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF67B9B1),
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