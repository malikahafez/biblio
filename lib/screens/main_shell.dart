import 'package:flutter/material.dart';
import '../widgets/app_bottom_nav_bar.dart';

class MainShell extends StatefulWidget {
  final List<Widget> tabPages;
  final String? userAvatarUrl;

  const MainShell({
    super.key,
    required this.tabPages,
    this.userAvatarUrl,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isHorizontal = constraints.maxWidth > constraints.maxHeight ||
            constraints.maxWidth >= 720;

        final indexedContent = IndexedStack(
          index: _selectedIndex,
          children: widget.tabPages,
        );

        if (isHorizontal) {
          return Scaffold(
            body: Row(
              children: [
                AppBottomNavBar(
                  axis: Axis.vertical,
                  currentIndex: _selectedIndex,
                  userAvatarUrl: widget.userAvatarUrl,
                  onTap: (index) => setState(() => _selectedIndex = index),
                ),
                Expanded(child: indexedContent),
              ],
            ),
          );
        }

        return Scaffold(
          body: indexedContent,
          bottomNavigationBar: AppBottomNavBar(
            axis: Axis.horizontal,
            currentIndex: _selectedIndex,
            userAvatarUrl: widget.userAvatarUrl,
            onTap: (index) => setState(() => _selectedIndex = index),
          ),
        );
      },
    );
  }
}