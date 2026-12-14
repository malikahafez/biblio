import 'package:biblio/widgets/biblio_network_image.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class DiscoveryTabSwitcher extends StatelessWidget {
  final int selectedIndex; // 0 = Serials, 1 = Book Clubs
  final ValueChanged<int> onChanged;

  const DiscoveryTabSwitcher({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 380;

    return Row(
      children: [
        Expanded(
          child: _TabSegment(
            label: 'Serials',
            height: isCompact ? 40 : 44,
            fontSize: isCompact ? 14 : 15,
            isSelected: selectedIndex == 0,
            activeColor: colorScheme.primary,
            inactiveColor: colors.topBarBackground,
            activeTextColor: colorScheme.onPrimary,
            inactiveTextColor: colorScheme.onSurface,
            onTap: () => onChanged(0),
          ),
        ),
        Expanded(
          child: _TabSegment(
            label: 'Book Clubs',
            height: isCompact ? 40 : 44,
            fontSize: isCompact ? 14 : 15,
            isSelected: selectedIndex == 1,
            activeColor: colorScheme.primary,
            inactiveColor: colors.topBarBackground,
            activeTextColor: colorScheme.onPrimary,
            inactiveTextColor: colorScheme.onSurface,
            onTap: () => onChanged(1),
          ),
        ),
      ],
    );
  }
}

class _TabSegment extends StatelessWidget {
  final String label;
  final double height;
  final double fontSize;
  final bool isSelected;
  final Color activeColor;
  final Color inactiveColor;
  final Color activeTextColor;
  final Color inactiveTextColor;
  final VoidCallback onTap;

  const _TabSegment({
    required this.label,
    required this.height,
    required this.fontSize,
    required this.isSelected,
    required this.activeColor,
    required this.inactiveColor,
    required this.activeTextColor,
    required this.inactiveTextColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        alignment: Alignment.center,
        color: isSelected ? activeColor : inactiveColor,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: isSelected ? activeTextColor : inactiveTextColor,
          ),
        ),
      ),
    );
  }
}

class DiscoverySearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  const DiscoverySearchBar({
    super.key,
    required this.controller,
    this.hintText = 'Search',
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final colorScheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 380;

    return TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: (_) => onSubmitted?.call(),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hintText,
        isDense: isCompact,
        filled: true,
        fillColor: colors.inputFill,
        contentPadding: EdgeInsets.symmetric(
          horizontal: isCompact ? 14 : 18,
          vertical: isCompact ? 10 : 13,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            Icons.search_rounded,
            size: isCompact ? 20 : 22,
            color: colors.textMuted,
          ),
          onPressed: onSubmitted,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
    );
  }
}

class TrendingItemData {
  final String id;
  final String title;
  final String? imageUrl;

  const TrendingItemData({
    required this.id,
    required this.title,
    this.imageUrl,
  });
}

class TrendingStripSection extends StatelessWidget {
  final String label;
  final List<TrendingItemData> items;
  final ValueChanged<TrendingItemData> onItemTap;

  const TrendingStripSection({
    super.key,
    this.label = 'trending',
    required this.items,
    required this.onItemTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final screenWidth = MediaQuery.sizeOf(context).width;

    final double avatarRadius = screenWidth < 380
        ? 32.0
        : screenWidth >= 720
            ? 44.0
            : 38.0;
    final double itemWidth = (avatarRadius * 2) + 12;
    final double stripHeight = (avatarRadius * 2) + 28;
    final double spacing = screenWidth >= 720 ? 16.0 : 12.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 15, color: colors.textMuted),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: stripHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => SizedBox(width: spacing),
            itemBuilder: (context, index) {
              final item = items[index];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onItemTap(item),
                child: SizedBox(
                  width: itemWidth,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BiblioAvatarImage(
                        imageUrl: item.imageUrl,
                        radius: avatarRadius,
                        fallbackText: item.title,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.title,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: screenWidth < 380 ? 10.5 : 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class DiscoveryActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool showDivider;

  const DiscoveryActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.showDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final isCompact = MediaQuery.sizeOf(context).width < 380;

    return Column(
      children: [
        ListTile(
          onTap: onTap,
          dense: isCompact,
          contentPadding: EdgeInsets.symmetric(
            horizontal: isCompact ? 10 : 14,
            vertical: isCompact ? 0 : 2,
          ),
          leading: Icon(
            icon,
            size: isCompact ? 20 : 22,
            color: colorScheme.onSurface,
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isCompact ? 13 : 14,
              color: colorScheme.onSurface,
            ),
          ),
          trailing: Icon(Icons.chevron_right, color: colors.textMuted),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 0.7,
            color: colorScheme.outlineVariant,
          ),
      ],
    );
  }
}

class GenreItemData {
  final String id;
  final String name;
  final String? imageUrl;

  const GenreItemData({
    required this.id,
    required this.name,
    this.imageUrl,
  });
}

class GenreGridSection extends StatelessWidget {
  final String sectionTitle;
  final List<GenreItemData> genres;
  final ValueChanged<GenreItemData> onGenreTap;

  const GenreGridSection({
    super.key,
    required this.sectionTitle,
    required this.genres,
    required this.onGenreTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          sectionTitle,
          style: TextStyle(fontSize: 15, color: colors.textMuted),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final crossAxisCount = maxWidth >= 720
                ? 6
                : maxWidth >= 520
                    ? 5
                    : 4;
            final spacing = maxWidth >= 600 ? 12.0 : 10.0;
            final childAspectRatio = maxWidth < 380 ? 0.78 : 0.85;

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: genres.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: spacing,
                mainAxisSpacing: spacing,
                childAspectRatio: childAspectRatio,
              ),
              itemBuilder: (context, index) {
                final genre = genres[index];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onGenreTap(genre),
                  child: Container(
                    padding: EdgeInsets.all(maxWidth < 380 ? 6 : 8),
                    decoration: BoxDecoration(
                      color: colors.surfaceCard,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: SizedBox(
                            width: double.infinity,
                            child: BiblioNetworkImage(
                              imageUrl: genre.imageUrl,
                              borderRadius: BorderRadius.circular(6),
                              fallbackIcon: Icons.auto_stories_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          genre.name,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: maxWidth < 380 ? 10 : 11,
                            fontWeight: FontWeight.w500,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}