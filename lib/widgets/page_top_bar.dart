import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

class PageTopBar extends StatelessWidget {
  final bool showBackButton;
  final VoidCallback? onBackPressed;
  final Widget? trailingAction;

  const PageTopBar({
    super.key,
    this.showBackButton = true,
    this.onBackPressed,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    final topBarBg = context.appColors.topBarBackground;
    final iconColor = Theme.of(context).colorScheme.onSurface;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: topBarBg,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (showBackButton)
            IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 22,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed:
                  onBackPressed ??
                  () {
                    if (context.canPop()) {
                      context.pop();
                    } else if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      context.go('/home');
                    }
                  },
            )
          else
            const SizedBox(width: 48),
          if (trailingAction != null)
            trailingAction!
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
