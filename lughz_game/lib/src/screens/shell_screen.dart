import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/cloud_service.dart';
import '../services/first_run_service.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'journey_screen.dart';
import 'missions_screen.dart';
import 'profile_screen.dart';
import 'competition_screen.dart';
import 'admin_login_screen.dart';
import 'settings_screen.dart';
import 'notifications_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});
  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  String _selectedTab = 'home';
  final List<String> _tabHistory = <String>[];
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _handlingBack = false;

  void _selectTab(String destination) {
    if (destination == _selectedTab) return;
    _tabHistory.add(_selectedTab);
    if (_tabHistory.length > 20) _tabHistory.removeAt(0);
    setState(() => _selectedTab = destination);
  }

  String _previousTab() {
    final available = <String>{
      'home', 'journey', 'missions', 'competition', 'profile',
      if (CloudService.adminNotifier.value) 'admin',
    };
    while (_tabHistory.isNotEmpty) {
      final candidate = _tabHistory.removeLast();
      if (candidate != _selectedTab && available.contains(candidate)) {
        return candidate;
      }
    }
    return 'home';
  }

  Future<void> _requestAppExit() async {
    if (!mounted || _handlingBack) return;
    _handlingBack = true;
    try {
      final shouldExit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.exit_to_app_rounded,
            color: LughzTheme.gold,
            size: 30,
          ),
          title: const Text('هل تريد الخروج حقاً؟'),
          content: const Text(
            'تأكد أنك انتهيت من اللعب. سيبقى تقدمك المحفوظ كما هو، ويمكنك العودة ومتابعة رحلتك لاحقاً.',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('البقاء في اللعبة'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: LughzTheme.coral,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('خروج نهائي'),
            ),
          ],
        ),
      );
      if (shouldExit == true) {
        await SystemNavigator.pop();
      }
    } finally {
      _handlingBack = false;
    }
  }

  Future<void> _handleBack() async {
    if (!mounted || _handlingBack) return;
    final scaffold = _scaffoldKey.currentState;
    if (scaffold?.isDrawerOpen == true) {
      scaffold!.closeDrawer();
      return;
    }

    // Inner pushed pages are popped by Navigator first. Then revisit
    // previously selected sections in reverse order; Home is the final root.
    if (_tabHistory.isNotEmpty) {
      final previous = _previousTab();
      if (previous != _selectedTab) {
        setState(() => _selectedTab = previous);
        return;
      }
    }
    if (_selectedTab != 'home') {
      setState(() => _selectedTab = 'home');
      return;
    }

    await _requestAppExit();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showAccountWelcome());
  }

  Future<void> _showAccountWelcome() async {
    if (!mounted) return;
    if (CloudService.currentUser != null) {
      await FirstRunService.markWelcomePromptSeen();
      return;
    }
    if (!await FirstRunService.shouldShowWelcomePrompt() || !mounted) return;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مرحباً بك في لُغز 👋'),
        content: const Text(
          'هل لديك حساب من قبل؟ سجّل بالبريد نفسه لاسترجاع المراحل والنجوم والخبرة والمكافآت التي حفظتها سابقاً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'guest'),
            child: const Text('ابدأ كضيف'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, 'new'),
            child: const Text('إنشاء حساب جديد'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'existing'),
            child: const Text('لدي حساب سابق'),
          ),
        ],
      ),
    );
    await FirstRunService.markWelcomePromptSeen();
    if (!mounted || (choice != 'existing' && choice != 'new')) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(initialCreateAccount: choice == 'new'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The management tab exists only for accounts the server recognises as
    // admins; everyone else sees the five player tabs.
    return ValueListenableBuilder<bool>(
      valueListenable: CloudService.adminNotifier,
      builder: (context, isAdmin, _) {
        // Keep a stable tab identity when admin permissions change. This
        // prevents the selected tab from unexpectedly jumping to another page.
        final tabIds = <String>[
          'home', 'journey', 'missions', 'competition',
          if (isAdmin) 'admin',
          'profile',
        ];
        final pages = <Widget>[
          const HomeScreen(),
          const JourneyScreen(),
          const MissionsScreen(),
          const CompetitionScreen(),
          if (isAdmin) const AdminLoginScreen(),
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
        final selectedIndex = tabIds.indexOf(_selectedTab);
        final current = selectedIndex < 0 ? 0 : selectedIndex;
        final user = CloudService.currentUser;
        return PopScope<void>(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _handleBack();
          },
          child: Scaffold(
            key: _scaffoldKey,
            backgroundColor: LughzTheme.ink,
            drawer: Drawer(
              backgroundColor: LughzTheme.panel,
              child: SafeArea(
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [LughzTheme.violet, LughzTheme.panel2],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const CircleAvatar(
                            radius: 27,
                            backgroundColor: Colors.white24,
                            child: Icon(Icons.psychology_alt_rounded, size: 31, color: Colors.white),
                          ),
                          const SizedBox(height: 12),
                          const Text('لُغز', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: Colors.white)),
                          const SizedBox(height: 3),
                          Text(
                            user?.email ?? 'تلعب كضيف',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        children: [
                          _drawerDestination(context, icon: Icons.home_rounded, label: 'الرئيسية', destination: 'home', selected: _selectedTab),
                          _drawerDestination(context, icon: Icons.map_outlined, label: 'الرحلة والعوالم', destination: 'journey', selected: _selectedTab),
                          _drawerDestination(context, icon: Icons.bolt_rounded, label: 'المهام والجوائز', destination: 'missions', selected: _selectedTab),
                          _drawerDestination(context, icon: Icons.groups_rounded, label: 'الأصدقاء والتحديات', destination: 'competition', selected: _selectedTab),
                          ListTile(
                            leading: const Icon(Icons.notifications_active_rounded, color: LughzTheme.blue),
                            title: const Text('الإشعارات'),
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                            },
                          ),
                          if (isAdmin)
                            _drawerDestination(context, icon: Icons.admin_panel_settings_rounded, label: 'لوحة المشرف', destination: 'admin', selected: _selectedTab),
                          _drawerDestination(context, icon: Icons.emoji_events_outlined, label: 'ملفي وإنجازاتي', destination: 'profile', selected: _selectedTab),
                          const Divider(height: 24, indent: 18, endIndent: 18),
                          ListTile(
                            leading: const Icon(Icons.exit_to_app_rounded,
                                color: LughzTheme.coral),
                            title: const Text('الخروج من التطبيق'),
                            subtitle: const Text('سيظهر تأكيد قبل الإغلاق'),
                            onTap: () {
                              Navigator.pop(context);
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                _requestAppExit();
                              });
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.settings_rounded, color: LughzTheme.gold),
                            title: const Text('الإعدادات'),
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                            },
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text('لُغز • فكّر، اكتشف، وتقدّم', style: TextStyle(color: LughzTheme.muted.withOpacity(.8), fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ),
            body: ColoredBox(
              color: LughzTheme.ink,
              child: SafeArea(
                // Only the selected tab is built. Building all six tabs at once
                // (each one hitting storage/network in initState) made the app
                // heavy and, when one tab failed, turned the whole body grey.
                // A tab is rebuilt fresh each time it is opened, so progress,
                // coins and the map are always up to date.
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(.035, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey('tab-${tabIds[current]}'),
                    child: pages[current],
                  ),
                ),
              ),
            ),
            bottomNavigationBar: NavigationBar(
              backgroundColor: LughzTheme.panel,
              indicatorColor: LughzTheme.mint.withValues(alpha: .18),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              selectedIndex: current,
              onDestinationSelected: (v) => _selectTab(tabIds[v]),
              destinations: destinations,
            ),
          ),
        );
      },
    );
  }

  Widget _drawerDestination(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String destination,
    required String selected,
  }) {
    return ListTile(
      selected: selected == destination,
      selectedTileColor: LughzTheme.mint.withOpacity(.12),
      leading: Icon(icon, color: selected == destination ? LughzTheme.mint : LughzTheme.muted),
      title: Text(label, style: TextStyle(fontWeight: selected == destination ? FontWeight.w900 : FontWeight.w600)),
      onTap: () {
        Navigator.pop(context);
        _selectTab(destination);
      },
    );
  }

}
