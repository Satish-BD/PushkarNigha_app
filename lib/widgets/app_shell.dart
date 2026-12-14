import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';

enum AppRoute {
  home,
  ghats,
  services,
  help,
}

class _SidebarSubItem {
  final String id;
  final String label;
  const _SidebarSubItem(this.id, this.label);
}

const List<_SidebarSubItem> _kSidebarServiceSubitems = [
  _SidebarSubItem('water-supply', 'Water Supply'),
  _SidebarSubItem('medical', 'Medical & First Aid'),
  _SidebarSubItem('lost-found', 'Lost & Found'),
  _SidebarSubItem('sanitation', 'Sanitation & Toilets'),
  _SidebarSubItem('rescue', 'River Rescue'),
  _SidebarSubItem('transport', 'Shuttles & Parking'),
];

class AppShell extends StatefulWidget {
  final AppRoute currentRoute;
  final String? selectedServiceCategory;
  final void Function(AppRoute route, {String? serviceCategory, String? ghatId})
      onNavigate;
  final Widget child;

  const AppShell({
    super.key,
    required this.currentRoute,
    this.selectedServiceCategory,
    required this.onNavigate,
    required this.child,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool? _userCollapsedOverride;
  late bool _servicesOpen;

  @override
  void initState() {
    super.initState();
    _servicesOpen = widget.currentRoute == AppRoute.services;
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentRoute == AppRoute.services && !_servicesOpen) {
      _servicesOpen = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final socket = context.watch<SocketProvider>();
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 768;
    final collapsed = isWide ? (_userCollapsedOverride ?? (width < 1024)) : false;

    final sidebar = _UserSidebarContent(
      currentRoute: widget.currentRoute,
      selectedServiceCategory: widget.selectedServiceCategory,
      collapsed: collapsed,
      servicesOpen: _servicesOpen,
      userName: auth.user?.name ?? 'Pilgrim',
      userContact: auth.user?.contactLabel ?? 'Visitor',
      onToggleServices: () {
        if (collapsed) {
          setState(() {
            _userCollapsedOverride = false;
            _servicesOpen = true;
          });
        } else {
          setState(() => _servicesOpen = !_servicesOpen);
        }
      },
      onNavigate: (r, {serviceCategory}) {
        if (!isWide) Navigator.of(context).maybePop();
        if (r == AppRoute.services && collapsed) {
          setState(() {
            _userCollapsedOverride = false;
            _servicesOpen = true;
          });
        }
        widget.onNavigate(r, serviceCategory: serviceCategory);
      },
      onLogout: () async {
        if (!isWide) Navigator.of(context).maybePop();
        await auth.logout();
      },
    );

    return Scaffold(
      backgroundColor: AppColors.govBg,
      appBar: isWide
          ? null
          : AppBar(
              backgroundColor: AppColors.govNavy,
              elevation: 0,
              titleSpacing: 4,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'GODAVARI PUSHKARALU • PILGRIM PORTAL',
                    style: TextStyle(
                      fontSize: 9,
                      letterSpacing: 1.0,
                      color: AppColors.accentMint,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _routeTitle(
                        widget.currentRoute, widget.selectedServiceCategory),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              actions: [
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: socket.connected
                        ? AppColors.safeGreen.withValues(alpha: 0.18)
                        : AppColors.govTeal.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: (socket.connected
                              ? AppColors.safeGreen
                              : AppColors.accentMint)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PulseDot(
                        color: socket.connected
                            ? AppColors.safeGreen
                            : AppColors.accentMint,
                        size: 7,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        socket.connected ? 'LIVE' : 'GUIDE',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Emergency Helpline & SOS',
                  icon: const Icon(
                    Icons.support_agent_rounded,
                    size: 21,
                    color: AppColors.accentMint,
                  ),
                  onPressed: () => widget.onNavigate(AppRoute.help),
                ),
              ],
            ),
      drawer: isWide
          ? null
          : Drawer(
              width: 265,
              backgroundColor: AppColors.govNavy,
              child: sidebar,
            ),
      body: Row(
        children: [
          if (isWide)
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: collapsed ? 68 : 244,
                  decoration: const BoxDecoration(
                    color: AppColors.govNavy,
                    border: Border(
                      right: BorderSide(color: Color(0x12FFFFFF)),
                    ),
                  ),
                  child: sidebar,
                ),
                Positioned(
                  top: 24,
                  right: -12,
                  child: Material(
                    color: AppColors.govTeal,
                    shape: const CircleBorder(
                      side: BorderSide(color: AppColors.govNavy, width: 2),
                    ),
                    elevation: 3,
                    child: InkWell(
                      onTap: () =>
                          setState(() => _userCollapsedOverride = !collapsed),
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: AnimatedRotation(
                          turns: collapsed ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 240),
                          child: const Icon(
                            Icons.chevron_left,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          Expanded(
            child: Material(
              color: AppColors.govBg,
              child: widget.child,
            ),
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              backgroundColor: Colors.white,
              elevation: 4,
              indicatorColor: AppColors.govTeal.withValues(alpha: 0.14),
              selectedIndex: widget.currentRoute.index,
              onDestinationSelected: (idx) {
                final target = AppRoute.values[idx];
                widget.onNavigate(target);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon:
                      Icon(Icons.explore, color: AppColors.govGreen),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.temple_hindu_outlined),
                  selectedIcon:
                      Icon(Icons.temple_hindu, color: AppColors.govGreen),
                  label: 'Ghats',
                ),
                NavigationDestination(
                  icon: Icon(Icons.medical_services_outlined),
                  selectedIcon:
                      Icon(Icons.medical_services, color: AppColors.govGreen),
                  label: 'Services',
                ),
                NavigationDestination(
                  icon: Icon(Icons.support_agent_outlined),
                  selectedIcon:
                      Icon(Icons.support_agent, color: AppColors.govGreen),
                  label: 'Help & SOS',
                ),
              ],
            ),
    );
  }

  String _routeTitle(AppRoute route, String? cat) {
    switch (route) {
      case AppRoute.home:
        return 'Pilgrim Home';
      case AppRoute.ghats:
        return '12 Ghats & Crowd Guide';
      case AppRoute.services:
        final found = kServiceCategories.where((c) => c.id == cat);
        return found.isNotEmpty ? found.first.label : 'Ghat Facilities & Services';
      case AppRoute.help:
        return 'Helplines, SOS & Profile';
    }
  }
}

class _UserSidebarContent extends StatelessWidget {
  final AppRoute currentRoute;
  final String? selectedServiceCategory;
  final bool collapsed;
  final bool servicesOpen;
  final String userName;
  final String userContact;
  final VoidCallback onToggleServices;
  final void Function(AppRoute route, {String? serviceCategory}) onNavigate;
  final VoidCallback onLogout;

  const _UserSidebarContent({
    required this.currentRoute,
    required this.selectedServiceCategory,
    required this.collapsed,
    required this.servicesOpen,
    required this.userName,
    required this.userContact,
    required this.onToggleServices,
    required this.onNavigate,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final displayName =
        userName.trim().isNotEmpty ? userName.trim() : 'Pilgrim';
    final initialLetter = displayName[0].toUpperCase();
    final isServicesActive = currentRoute == AppRoute.services;

    return Material(
      color: AppColors.govNavy,
      child: SafeArea(
        child: Column(
          children: [
            // Brand header
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 14 : 16,
                vertical: 18,
              ),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0x12FFFFFF))),
              ),
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.govGreen, AppColors.govTeal],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initialLetter,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              letterSpacing: 0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          const Text(
                            'PILGRIM PORTAL',
                            style: TextStyle(
                              color: AppColors.accentMint,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Pilgrim Navigation items
            Expanded(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                children: [
                  _navItem(
                    icon: Icons.explore_outlined,
                    label: 'Home',
                    active: currentRoute == AppRoute.home,
                    onTap: () => onNavigate(AppRoute.home),
                  ),
                  _navItem(
                    icon: Icons.temple_hindu_outlined,
                    label: 'Ghats & Crowd',
                    active: currentRoute == AppRoute.ghats,
                    onTap: () => onNavigate(AppRoute.ghats),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Column(
                      children: [
                        _servicesHeaderItem(isServicesActive),
                        if (!collapsed && servicesOpen)
                          Padding(
                            padding: const EdgeInsets.only(
                                left: 16, right: 4, top: 2, bottom: 4),
                            child: Column(
                              children: _kSidebarServiceSubitems.map((sub) {
                                final subActive =
                                    currentRoute == AppRoute.services &&
                                        selectedServiceCategory == sub.id;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Material(
                                    color: subActive
                                        ? AppColors.govTeal
                                            .withValues(alpha: 0.14)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => onNavigate(
                                        AppRoute.services,
                                        serviceCategory: sub.id,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 7.5),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: subActive
                                                    ? AppColors.accentMint
                                                    : Colors.transparent,
                                                border: Border.all(
                                                  color: subActive
                                                      ? AppColors.accentMint
                                                      : AppColors.govMuted,
                                                  width: 1.3,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                sub.label,
                                                style: TextStyle(
                                                  color: subActive
                                                      ? AppColors.accentMint
                                                      : AppColors.govSubtle,
                                                  fontSize: 12.5,
                                                  fontWeight: subActive
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                ),
                                                overflow:
                                                    TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _navItem(
                    icon: Icons.support_agent_outlined,
                    label: 'Help & SOS',
                    active: currentRoute == AppRoute.help,
                    onTap: () => onNavigate(AppRoute.help),
                  ),
                ],
              ),
            ),

            // Footer: Contact info + Sign Out
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x10FFFFFF))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!collapsed) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0x0DFFFFFF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x14FFFFFF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SIGNED IN AS PILGRIM',
                            style: TextStyle(
                              color: AppColors.accentMint,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            userContact,
                            style: const TextStyle(
                              color: Color(0xFFE2E8F0),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                  Material(
                    color: const Color(0x14EF4444),
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onLogout,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: collapsed ? 0 : 12,
                          vertical: 9,
                        ),
                        child: Row(
                          mainAxisAlignment: collapsed
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.logout_rounded,
                              size: 16,
                              color: Color(0xFFFCA5A5),
                            ),
                            if (!collapsed) ...[
                              const SizedBox(width: 10),
                              const Text(
                                'Sign Out',
                                style: TextStyle(
                                  color: Color(0xFFFCA5A5),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Tooltip(
        message: collapsed ? label : '',
        child: Material(
          color: active
              ? AppColors.govTeal.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 0 : 12,
                vertical: 9.5,
              ),
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active ? AppColors.accentMint : AppColors.govSubtle,
                  ),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: active ? Colors.white : const Color(0xFFCBD5E1),
                          fontSize: 13,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _servicesHeaderItem(bool isServicesActive) {
    return Tooltip(
      message: collapsed ? 'Ghat Services' : '',
      child: Material(
        color: isServicesActive
            ? AppColors.govTeal.withValues(alpha: 0.18)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onToggleServices,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: collapsed ? 0 : 12,
              vertical: 9.5,
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(
                  Icons.medical_services_outlined,
                  size: 18,
                  color: isServicesActive
                      ? AppColors.accentMint
                      : AppColors.govSubtle,
                ),
                if (!collapsed) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => onNavigate(AppRoute.services),
                      child: Text(
                        'Ghat Services',
                        style: TextStyle(
                          color: isServicesActive
                              ? Colors.white
                              : const Color(0xFFCBD5E1),
                          fontSize: 13,
                          fontWeight: isServicesActive
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  Icon(
                    servicesOpen
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    size: 16,
                    color: AppColors.govSubtle,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
