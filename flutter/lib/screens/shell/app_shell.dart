import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/routing/app_router.dart';
import '../../providers/auth/auth_provider.dart';

class AppShell extends StatefulWidget {
  final Widget child;

  const AppShell({super.key, required this.child});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _routes = [
    AppRoute.vault,
    AppRoute.search,
    AppRoute.generator,
    AppRoute.security,
    AppRoute.settings,
  ];

  void _onTap(int index) {
    context.read<AuthProvider>().recordActivity();
    final route = _routes[index];
    Navigator.of(context).pushNamedAndRemoveUntil(route.path, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final routeName = ModalRoute.of(context)?.settings.name ?? '';
    final currentIndex = _routes.indexWhere((r) => routeName == r.path || routeName.startsWith('${r.path}/'));
    final safeIndex = currentIndex >= 0 ? currentIndex : 0;

    return Scaffold(
      body: GestureDetector(
        onTap: () => context.read<AuthProvider>().recordActivity(),
        onPanDown: (_) => context.read<AuthProvider>().recordActivity(),
        child: widget.child,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.outlineVariant, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: safeIndex,
          onDestinationSelected: _onTap,
          backgroundColor: AppColors.graphiteDeep,
          indicatorColor: AppColors.copperSecurity.withValues(alpha: 0.2),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            _NavDest(
              icon: Icons.vpn_key_outlined,
              selectedIcon: Icons.vpn_key,
              label: 'VAULT',
            ),
            _NavDest(
              icon: Icons.search_outlined,
              selectedIcon: Icons.search,
              label: 'SEARCH',
            ),
            _NavDest(
              icon: Icons.password_outlined,
              selectedIcon: Icons.password,
              label: 'GENERATE',
            ),
            _NavDest(
              icon: Icons.shield_outlined,
              selectedIcon: Icons.shield,
              label: 'SECURITY',
            ),
            _NavDest(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings,
              label: 'SETTINGS',
            ),
          ],
        ),
      ),
    );
  }
}

class _NavDest extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;

  const _NavDest({
    required this.icon,
    this.selectedIcon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return NavigationDestination(
      icon: Icon(icon, color: AppColors.onSurfaceVariant),
      selectedIcon: Icon(selectedIcon ?? icon, color: AppColors.copperSecurity),
      label: label,
    );
  }
}
