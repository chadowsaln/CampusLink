import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final destinations = <CampusDestination>[
      CampusDestination(
          icon: Icons.home_rounded, label: isArabic ? 'الرئيسية' : 'Home'),
      CampusDestination(
          icon: Icons.auto_awesome_rounded, label: isArabic ? 'الذكاء' : 'AI'),
      CampusDestination(
          icon: Icons.menu_book_rounded,
          label: isArabic ? 'الموارد' : 'Resources'),
      CampusDestination(
          icon: Icons.groups_rounded,
          label: isArabic ? 'المجتمع' : 'Community'),
      CampusDestination(
          icon: Icons.person_rounded,
          label: isArabic ? 'حسابي' : 'Profile'),
    ];

    return ResponsiveScaffold(
      body: navigationShell,
      destinations: destinations,
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: (index) {
        navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        );
      },
    );
  }
}
