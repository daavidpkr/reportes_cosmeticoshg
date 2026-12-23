import 'package:flutter/material.dart';
import '../../widgets/profile_session_panel.dart';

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
                    tooltip: 'Atrás',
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
              PopupMenuButton<ReportMobileMenuAction>(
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
                  CheckedPopupMenuItem(
                    value: ReportMobileMenuAction.collections,
                    checked: collectionsActive,
                    child: const ListTile(
                      leading: Icon(Icons.payments_outlined),
                      title: Text('Reportes mensuales'),
                    ),
                  ),
                  CheckedPopupMenuItem(
                    value: ReportMobileMenuAction.catalogs,
                    checked: catalogsActive,
                    child: const ListTile(
                      leading: Icon(Icons.auto_stories_outlined),
                      title: Text('Catálogos'),
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: ReportMobileMenuAction.notifications,
                    child: ListTile(
                      leading: Icon(Icons.notifications_outlined),
                      title: Text('Notificaciones'),
                    ),
                  ),
                  if (showUpdates)
                    const PopupMenuItem(
                      value: ReportMobileMenuAction.updates,
                      child: ListTile(
                        leading: Icon(Icons.system_update_outlined),
                        title: Text('Updates'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: ReportMobileMenuAction.refresh,
                    child: ListTile(
                      leading: Icon(Icons.refresh),
                      title: Text('Actualizar datos'),
                    ),
                  ),
                  PopupMenuItem(
                    value: ReportMobileMenuAction.theme,
                    child: ListTile(
                      leading: Icon(darkMode
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined),
                      title: const Text('Cambiar tema'),
                    ),
                  ),
                  if (false)
                    const PopupMenuItem(
                      value: ReportMobileMenuAction.logout,
                      child: ListTile(
                        leading: Icon(Icons.logout),
                        title: Text('Cerrar sesión'),
                      ),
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
