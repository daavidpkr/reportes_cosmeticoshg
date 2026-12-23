import 'package:flutter/material.dart';
import '../../widgets/profile_session_panel.dart';

class ReportDesktopTopBar extends StatelessWidget {
  const ReportDesktopTopBar({
    required this.leading,
    required this.navigation,
    required this.onCalendar,
    required this.onVerifyInvoices,
    required this.calendarActive,
    required this.onRefresh,
    required this.refreshing,
    required this.onToggleTheme,
    required this.darkMode,
    required this.onLogout,
    required this.onProfileSwitch,
    required this.onProfileLogout,
    super.key,
  });

  final Widget leading;
  final List<Widget> navigation;
  final VoidCallback onCalendar;
  final VoidCallback onVerifyInvoices;
  final bool calendarActive;
  final VoidCallback? onRefresh;
  final bool refreshing;
  final VoidCallback? onToggleTheme;
  final bool darkMode;
  final VoidCallback? onLogout;
  final ProfileAction onProfileSwitch;
  final Future<void> Function() onProfileLogout;

  @override
  Widget build(BuildContext context) => Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: const BoxDecoration(
          gradient:
              LinearGradient(colors: [Color(0xFF591530), Color(0xFF3D1A4A)]),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 20),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: navigation),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Calendario de cobros',
              onPressed: onCalendar,
              style: IconButton.styleFrom(
                backgroundColor:
                    calendarActive ? Colors.white.withValues(alpha: .18) : null,
              ),
              icon: Icon(Icons.calendar_month_outlined,
                  color: calendarActive ? Colors.white : Colors.white70),
            ),
            IconButton(
              tooltip: 'Verificar facturas',
              onPressed: onVerifyInvoices,
              icon:
                  const Icon(Icons.fact_check_outlined, color: Colors.white70),
            ),
            IconButton(
              tooltip: 'Actualizar datos',
              onPressed: onRefresh,
              icon: refreshing
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.refresh, color: Colors.white70),
            ),
            IconButton(
              tooltip: darkMode ? 'Modo claro' : 'Modo oscuro',
              onPressed: onToggleTheme,
              icon: Icon(
                  darkMode
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  color: Colors.white70),
            ),
            IconButton(
              tooltip: 'Perfil',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => ProfileSessionDialog(
                  onSwitch: onProfileSwitch,
                  onLogout: onProfileLogout,
                ),
              ),
              icon: const Icon(Icons.account_circle_outlined,
                  color: Colors.white70),
            ),
          ],
        ),
      );
}

class ReportMobileNavigationBar extends StatelessWidget {
  const ReportMobileNavigationBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) => NavigationBar(
        height: 68,
        selectedIndex: selectedIndex,
        indicatorColor: Theme.of(context).colorScheme.secondaryContainer,
        onDestinationSelected: onDestinationSelected,
        destinations: destinations,
      );
}
