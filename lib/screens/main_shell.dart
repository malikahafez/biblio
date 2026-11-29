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
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: widget.tabPages,
      ),
      bottomNavigationBar: AppBottomNavBar(
        currentIndex: _selectedIndex,
        userAvatarUrl: widget.userAvatarUrl,
        onTap: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }
}