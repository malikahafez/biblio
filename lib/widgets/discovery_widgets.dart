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

    return Row(
      children: [
        Expanded(
          child: _TabSegment(
            label: 'Serials',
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
  final bool isSelected;
  final Color activeColor;
  final Color inactiveColor;
  final Color activeTextColor;
  final Color inactiveTextColor;
  final VoidCallback onTap;

  const _TabSegment({
    required this.label,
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
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        color: isSelected ? activeColor : inactiveColor,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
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

    return TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: (_) => onSubmitted?.call(),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hintText,
        filled: true,
        fillColor: colors.inputFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        suffixIcon: IconButton(
          icon: Icon(Icons.search_rounded, color: colors.textMuted),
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
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 15, color: colors.textMuted),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = items[index];
              return GestureDetector(
                onTap: () => onItemTap(item),
                child: SizedBox(
                  width: 72,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 42,
                        backgroundColor: colors.surfaceCard,
                        backgroundImage:
                            (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                                ? NetworkImage(item.imageUrl!)
                                : null,
                        child: (item.imageUrl == null || item.imageUrl!.isEmpty)
                            ? Icon(
                                Icons.image_outlined,
                                size: 20,
                                color: colorScheme.primary,
                              )
                            : null,
                      ),
                      // const SizedBox(height: 8),
                      // Container(
                      //   height: 4,
                      //   width: 64,
                      //   decoration: BoxDecoration(
                      //     color: colorScheme.primary,
                      //     borderRadius: BorderRadius.circular(2),
                      //   ),
                      // ),
                      const SizedBox(height: 5),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: colors.textMuted),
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

    return Column(
      children: [
        ListTile(
          onTap: onTap,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Icon(icon, size: 22, color: colorScheme.onSurface),
          title: Text(
            title,
            style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
          ),
          trailing: Icon(Icons.chevron_right, color: colors.textMuted),
        ),
        if (showDivider)
          Divider(height: 1, thickness: 0.7, color: colorScheme.outlineVariant),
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
            final crossAxisCount = constraints.maxWidth > 500 ? 6 : 4;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: genres.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.85,
              ),
              itemBuilder: (context, index) {
                final genre = genres[index];
                return GestureDetector(
                  onTap: () => onGenreTap(genre),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.surfaceCard,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Center(
                            child: (genre.imageUrl != null &&
                                    genre.imageUrl!.isNotEmpty)
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.network(
                                      genre.imageUrl!,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Icon(
                                    Icons.image_outlined,
                                    size: 24,
                                    color: colors.textMuted,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          genre.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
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