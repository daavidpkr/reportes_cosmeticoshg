import 'package:flutter/material.dart';
import '../../widgets/profile_session_panel.dart';
import '../../widgets/hg_menu_widgets.dart';

import 'report_navigation_widgets.dart';

enum ReportMobileMenuAction {
  collections,
  catalogs,
  notifications,
  updates,
  refresh,
  theme,
  logout,
}

class ReportMobileScaffold extends StatelessWidget {
  const ReportMobileScaffold({
    required this.body,
    required this.selectedDestination,
    required this.logoMenu,
    required this.selectedNavigationIndex,
    required this.navigationDestinations,
    required this.onNavigationSelected,
    required this.onCalendar,
    required this.onBack,
    required this.onOpenCollections,
    required this.onOpenCatalogs,
    required this.onOpenNotifications,
    required this.onOpenUpdates,
    required this.onRefresh,
    required this.onToggleTheme,
    required this.onLogout,
    required this.onProfileSwitch,
    required this.onProfileLogout,
    required this.floatingActionButton,
    required this.showBackButton,
    required this.collectionsActive,
    required this.catalogsActive,
    required this.showUpdates,
    required this.refreshing,
    required this.darkMode,
    super.key,
  });

  final Widget body;
  final Object selectedDestination;
  final Widget logoMenu;
  final int? selectedNavigationIndex;
  final List<NavigationDestination> navigationDestinations;
  final ValueChanged<int> onNavigationSelected;
  final VoidCallback onCalendar;
  final VoidCallback onBack;
  final VoidCallback onOpenCollections;
  final VoidCallback onOpenCatalogs;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenUpdates;
  final VoidCallback onRefresh;
  final VoidCallback onToggleTheme;
  final VoidCallback onLogout;
  final ProfileAction onProfileSwitch;
  final Future<void> Function() onProfileLogout;
  final Widget? floatingActionButton;
  final bool showBackButton;
  final bool collectionsActive;
  final bool catalogsActive;
  final bool showUpdates;
  final bool refreshing;
  final bool darkMode;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !showBackButton,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && showBackButton) onBack();
        },
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: showBackButton
                ? IconButton(
                    tooltip: 'AtrÃ¡s',
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back),
                  )
                : null,
            foregroundColor: Colors.white,
            flexibleSpace: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xFF591530), Color(0xFF3D1A4A)],
                ),
              ),
            ),
            titleSpacing: 16,
            title: logoMenu,
            actions: [
              HgActionMenuButton<ReportMobileMenuAction>(
                tooltip: 'Abrir menú',
                icon: const Icon(Icons.menu),
                onSelected: (action) {
                  switch (action) {
                    case ReportMobileMenuAction.collections:
                      onOpenCollections();
                    case ReportMobileMenuAction.catalogs:
                      onOpenCatalogs();
                    case ReportMobileMenuAction.notifications:
                      onOpenNotifications();
                    case ReportMobileMenuAction.updates:
                      onOpenUpdates();
                    case ReportMobileMenuAction.refresh:
                      onRefresh();
                    case ReportMobileMenuAction.theme:
                      onToggleTheme();
                    case ReportMobileMenuAction.logout:
                      break;
                  }
                },
                itemBuilder: (_) => [
                  const HgMenuHeader('Menú'),
                  HgMenuItem(
                    value: ReportMobileMenuAction.collections,
                    checked: collectionsActive,
                    icon: Icons.payments_outlined,
                    label: 'Reportes mensuales',
                  ),
                  HgMenuItem(
                    value: ReportMobileMenuAction.catalogs,
                    checked: catalogsActive,
                    icon: Icons.auto_stories_outlined,
                    label: 'Catálogos',
                  ),
                  const PopupMenuDivider(height: 10),
                  HgMenuItem(
                    value: ReportMobileMenuAction.notifications,
                    icon: Icons.notifications_outlined,
                    label: 'Notificaciones',
                  ),
                  if (showUpdates)
                    HgMenuItem(
                      value: ReportMobileMenuAction.updates,
                      icon: Icons.system_update_outlined,
                      label: 'Actualizaciones',
                    ),
                  HgMenuItem(
                    value: ReportMobileMenuAction.refresh,
                    icon: Icons.refresh,
                    label: 'Actualizar datos',
                  ),
                  HgMenuItem(
                    value: ReportMobileMenuAction.theme,
                    icon: darkMode
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    label: 'Cambiar tema',
                  ),
                ],
              ),
              const SizedBox(width: 8),
              ProfileButton(
                onSwitch: onProfileSwitch,
                onLogout: onProfileLogout,
              ),
            ],
          ),
          floatingActionButton: floatingActionButton,
          bottomNavigationBar: selectedNavigationIndex == null
              ? null
              : ReportMobileNavigationBar(
                  selectedIndex: selectedNavigationIndex!,
                  onDestinationSelected: (index) {
                    if (index == 3) {
                      onCalendar();
                    } else {
                      onNavigationSelected(index);
                    }
                  },
                  destinations: navigationDestinations,
                ),
          body: body,
        ),
      );
}
