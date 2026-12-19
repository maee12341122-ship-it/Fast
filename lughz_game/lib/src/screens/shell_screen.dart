import 'package:flutter/material.dart';
import '../services/cloud_service.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'journey_screen.dart';
import 'missions_screen.dart';
import 'profile_screen.dart';
import 'competition_screen.dart';
import 'admin_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});
  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    // The management tab exists only for accounts the server recognises as
    // admins; everyone else sees the five player tabs.
    return ValueListenableBuilder<bool>(
      valueListenable: CloudService.adminNotifier,
      builder: (context, isAdmin, _) {
        final pages = <Widget>[
          const HomeScreen(),
          const JourneyScreen(),
          const MissionsScreen(),
          const CompetitionScreen(),
          if (isAdmin) const AdminScreen(),
          const ProfileScreen(),
        ];
        final destinations = <NavigationDestination>[
          const NavigationDestination(
              icon: Icon(Icons.auto_awesome_outlined),
              selectedIcon: Icon(Icons.auto_awesome),
              label: 'الرئيسية'),
          const NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore),
              label: 'الرحلة'),
          const NavigationDestination(
              icon: Icon(Icons.bolt_outlined),
              selectedIcon: Icon(Icons.bolt),
              label: 'المهام'),
          const NavigationDestination(
              icon: Icon(Icons.emoji_events_outlined),
              selectedIcon: Icon(Icons.emoji_events),
              label: 'التنافس'),
          if (isAdmin)
            const NavigationDestination(
                icon: Icon(Icons.admin_panel_settings_outlined),
                selectedIcon: Icon(Icons.admin_panel_settings),
                label: 'الإدارة'),
          const NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'حسابي'),
        ];
        final current = index >= pages.length ? pages.length - 1 : index;
        return Scaffold(
          body: SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: KeyedSubtree(
                key: ValueKey('${isAdmin ? 'admin' : 'player'}-$current'),
                child: pages[current],
              ),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: LughzTheme.panel,
            indicatorColor: LughzTheme.mint.withValues(alpha: .18),
            selectedIndex: current,
            onDestinationSelected: (v) => setState(() => index = v),
            destinations: destinations,
          ),
        );
      },
    );
  }
}
