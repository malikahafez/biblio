import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class PreferenceOptionItem {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const PreferenceOptionItem({
    required this.label,
    required this.value,
    required this.onChanged,
  });
}

class PreferenceGroupSection {
  final String title;
  final List<PreferenceOptionItem> options;
  final bool initiallyExpanded;

  const PreferenceGroupSection({
    required this.title,
    required this.options,
    this.initiallyExpanded = false,
  });
}

class CollapsiblePreferencesCard extends StatefulWidget {
  final List<PreferenceGroupSection> groups;

  const CollapsiblePreferencesCard({
    super.key,
    required this.groups,
  });

  @override
  State<CollapsiblePreferencesCard> createState() =>
      _CollapsiblePreferencesCardState();
}

class _CollapsiblePreferencesCardState
    extends State<CollapsiblePreferencesCard> {
  late List<bool> _expandedStates;

  @override
  void initState() {
    super.initState();
    _expandedStates =
        widget.groups.map((g) => g.initiallyExpanded).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: List.generate(widget.groups.length, (groupIndex) {
          final group = widget.groups[groupIndex];
          final isExpanded = _expandedStates[groupIndex];

          return Column(
            children: [
              InkWell(
                onTap: () {
                  setState(() {
                    _expandedStates[groupIndex] = !_expandedStates[groupIndex];
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        group.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        color: colorScheme.onSurface,
                      ),
                    ],
                  ),
                ),
              ),
              if (isExpanded)
                ...group.options.map(
                  (opt) => Padding(
                    padding: const EdgeInsets.only(left: 14, right: 8),
                    child: SwitchListTile(
                      dense: true,
                      title: Text(
                        opt.label,
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textMuted,
                        ),
                      ),
                      value: opt.value,
                      activeThumbColor: colorScheme.primary,
                      onChanged: opt.onChanged,
                    ),
                  ),
                ),
              if (groupIndex < widget.groups.length - 1)
                Divider(
                  height: 1,
                  indent: 14,
                  endIndent: 14,
                  color: colorScheme.outlineVariant,
                ),
            ],
          );
        }),
      ),
    );
  }
}