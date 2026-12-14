import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class AppBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final String? userAvatarUrl;
  final Axis? axis;

  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.userAvatarUrl,
    this.axis,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final effectiveAxis =
        axis ??
        ((size.width > size.height || size.width >= 720)
            ? Axis.vertical
            : Axis.horizontal);
    final isVertical = effectiveAxis == Axis.vertical;
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final activeColor = colorScheme.primary;
    final inactiveColor = colorScheme.onSurface;
    final isCompact = isVertical ? size.height < 400 : size.width < 380;
    final iconSize = isCompact ? 24.0 : 28.0;
    final avatarRadius = isCompact ? 13.0 : 15.0;

    final items = <Widget>[
      _NavItem(
        icon: Icons.home_rounded,
        iconSize: iconSize,
        isSelected: currentIndex == 0,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
        onTap: () => onTap(0),
      ),
      _NavItem(
        icon: Icons.search_rounded,
        iconSize: iconSize,
        isSelected: currentIndex == 1,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
        onTap: () => onTap(1),
      ),
      _NavItem(
        icon: Icons.menu_book_outlined,
        iconSize: iconSize,
        isSelected: currentIndex == 2,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
        onTap: () => onTap(2),
      ),
      _NavItem(
        icon: Icons.groups_outlined,
        iconSize: iconSize,
        isSelected: currentIndex == 3,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
        onTap: () => onTap(3),
      ),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(4),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: currentIndex == 4 ? activeColor : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: CircleAvatar(
              radius: avatarRadius,
              backgroundColor: activeColor.withValues(alpha: 0.25),
              backgroundImage:
                  (userAvatarUrl != null && userAvatarUrl!.isNotEmpty)
                  ? NetworkImage(userAvatarUrl!)
                  : null,
              child: (userAvatarUrl == null || userAvatarUrl!.isEmpty)
                  ? Icon(
                      Icons.person,
                      size: avatarRadius + 3,
                      color: inactiveColor,
                    )
                  : null,
            ),
          ),
        ),
      ),
    ];

    if (isVertical) {
      final railWidth = isCompact ? 62.0 : 72.0;

      return Container(
        decoration: BoxDecoration(
          color: colors.topBarBackground,
          border: Border(
            right: BorderSide(color: colorScheme.outlineVariant, width: 0.5),
          ),
        ),
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: railWidth,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: items,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    }

    final barHeight = isCompact ? 54.0 : 60.0;

    return Container(
      decoration: BoxDecoration(
        color: colors.topBarBackground,
        border: Border(
          top: BorderSide(color: colorScheme.outlineVariant, width: 0.5),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: barHeight,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: items,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final bool isSelected;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.iconSize,
    required this.isSelected,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
      icon: Icon(
        icon,
        size: iconSize,
        color: isSelected ? activeColor : inactiveColor,
      ),
    );
  }
}
