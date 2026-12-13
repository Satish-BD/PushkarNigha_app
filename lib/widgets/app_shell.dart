import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../models/telemetry_models.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';
import '../screens/auth_screens.dart';
import '../services/high_alert_service.dart';

enum AppRoute {
  overview,
  monitoring,
  services,
  reporting,
  alerts,
  users,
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
  final void Function(AppRoute route, {String? serviceCategory}) onNavigate;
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
    final isAdmin = auth.isAdmin;
    final isTeamLead = auth.isTeamLead;
    final canSeeEscalations = auth.isAdmin || auth.isSupervisor;
    final canManageUsers = auth.canManageTeamLeads;
    final unackedCount = socket.unacknowledgedUrgentAlerts.length;
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 768;
    final collapsed = isWide ? (_userCollapsedOverride ?? (width < 1024)) : false;

    final sidebar = _SidebarContent(
      currentRoute: widget.currentRoute,
      selectedServiceCategory: widget.selectedServiceCategory,
      isAdmin: isAdmin,
      isTeamLead: isTeamLead,
      canSeeEscalations: canSeeEscalations,
      canManageUsers: canManageUsers,
      collapsed: collapsed,
      servicesOpen: _servicesOpen,
      userName: auth.user?.name ?? 'Pushkara Nigha',
      userRole: auth.user?.role ?? 'operator',
      assignedGhat: auth.user?.assignedGhat,
      assignedService: auth.user?.assignedService,
      escalationsCount: socket.escalations.length,
      unackedAlertsCount: unackedCount,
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
      onOpenEscalations: () => _showEscalationsDialog(context, socket),
      onChangePassword: () {
        if (!isWide) Navigator.of(context).maybePop();
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
        );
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
        await HighAlertService().stopAlert();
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
                    'GOVERNMENT OF ANDHRA PRADESH',
                    style: TextStyle(
                      fontSize: 9,
                      letterSpacing: 1.1,
                      color: AppColors.accentMint,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _routeTitle(widget.currentRoute, widget.selectedServiceCategory),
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
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: socket.connected
                        ? AppColors.safeGreen.withValues(alpha: 0.18)
                        : AppColors.warnOrange.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: (socket.connected ? AppColors.safeGreen : AppColors.warnOrange)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PulseDot(
                        color: socket.connected ? AppColors.safeGreen : AppColors.warnOrange,
                        size: 7,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        socket.connected ? 'LIVE' : 'SYNC',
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
                if (canSeeEscalations)
                  IconButton(
                    tooltip: 'Urgent Ghat Escalations',
                    icon: socket.escalations.isNotEmpty
                        ? Badge(
                            label: Text('${socket.escalations.length}'),
                            backgroundColor: AppColors.critBright,
                            child: const Icon(
                              Icons.notifications_active,
                              size: 20,
                              color: Color(0xFFFBBF24),
                            ),
                          )
                        : const Icon(
                            Icons.notifications_outlined,
                            size: 20,
                            color: Color(0xFFCBD5E1),
                          ),
                    onPressed: () => _showEscalationsDialog(context, socket),
                  )
                else if (isTeamLead && unackedCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Badge(
                      label: Text('$unackedCount'),
                      backgroundColor: AppColors.critBright,
                      child: const Icon(
                        Icons.notifications_active,
                        size: 20,
                        color: Color(0xFFFBBF24),
                      ),
                    ),
                  ),
              ],
            ),
      drawer: isWide
          ? null
          : Drawer(
              width: 260,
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
                  width: collapsed ? 68 : 240,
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
                      onTap: () => setState(() => _userCollapsedOverride = !collapsed),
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
              child: _HighAlertOverlay(
                onOpenAlerts: () => widget.onNavigate(AppRoute.alerts),
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _routeTitle(AppRoute route, String? cat) {
    switch (route) {
      case AppRoute.overview:
        return 'ICCC Overview';
      case AppRoute.monitoring:
        return 'Crowd Monitoring';
      case AppRoute.services:
        final found = kServiceCategories.where((c) => c.id == cat);
        return found.isNotEmpty ? found.first.label : 'Ghat Services Hub';
      case AppRoute.reporting:
        return 'ICCC Reporting';
      case AppRoute.alerts:
        return 'Urgent Field Alerts';
      case AppRoute.users:
        return 'User Management';
    }
  }

  void _showEscalationsDialog(BuildContext context, SocketProvider socket) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Flexible(
              child: Text(
                'Urgent Ghat Escalations',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govText,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (socket.escalations.isNotEmpty)
              TextButton(
                onPressed: () {
                  socket.clearEscalations();
                  Navigator.pop(dialogContext);
                },
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.govTeal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                ),
                child: const Text(
                  'Clear',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        content: SizedBox(
          width: 340,
          child: socket.escalations.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No new urgent escalations.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.govSubtle),
                  ),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: socket.escalations.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final e = socket.escalations[i];
                      return Material(
                        color: const Color(0xFFFEF2F2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: Color(0xFFFECACA)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(dialogContext);
                            widget.onNavigate(AppRoute.services, serviceCategory: e.category);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: AppColors.critRed,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        e.title,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF7F1D1D),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${e.ghatName} • ${e.id}',
                                        style: GovStyles.tabular(
                                          fontSize: 10.5,
                                          color: AppColors.critDark,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_ios,
                                  size: 12,
                                  color: AppColors.critDark,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _SidebarContent extends StatelessWidget {
  final AppRoute currentRoute;
  final String? selectedServiceCategory;
  final bool isAdmin;
  final bool isTeamLead;
  final bool canSeeEscalations;
  final bool canManageUsers;
  final bool collapsed;
  final bool servicesOpen;
  final String userName;
  final String userRole;
  final String? assignedGhat;
  final String? assignedService;
  final int escalationsCount;
  final int unackedAlertsCount;
  final VoidCallback onToggleServices;
  final VoidCallback onOpenEscalations;
  final VoidCallback onChangePassword;
  final void Function(AppRoute route, {String? serviceCategory}) onNavigate;
  final VoidCallback onLogout;

  const _SidebarContent({
    required this.currentRoute,
    required this.selectedServiceCategory,
    required this.isAdmin,
    required this.isTeamLead,
    required this.canSeeEscalations,
    required this.canManageUsers,
    required this.collapsed,
    required this.servicesOpen,
    required this.userName,
    required this.userRole,
    this.assignedGhat,
    this.assignedService,
    required this.escalationsCount,
    required this.unackedAlertsCount,
    required this.onToggleServices,
    required this.onOpenEscalations,
    required this.onChangePassword,
    required this.onNavigate,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final displayName = userName.trim().isNotEmpty ? userName.trim() : 'Pushkara Nigha';
    final initialLetter = displayName[0].toUpperCase();
    final isServicesActive = currentRoute == AppRoute.services;

    return Material(
      color: AppColors.govNavy,
      child: SafeArea(
        child: Column(
          children: [
            // Brand block matching Sidebar.jsx
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 14 : 16,
                vertical: 18,
              ),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0x12FFFFFF))),
              ),
              child: Row(
                mainAxisAlignment:
                    collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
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
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ],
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
                            'PUSHKARA NIGHA',
                            style: TextStyle(
                              color: AppColors.accentMint,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.3,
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

            // Navigation items strictly matching Web RBAC
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                children: [
                  if (isTeamLead)
                    _navItem(
                      icon: Icons.notifications_active_outlined,
                      label: 'Alerts',
                      badgeCount: unackedAlertsCount,
                      active: currentRoute == AppRoute.alerts,
                      onTap: () => onNavigate(AppRoute.alerts),
                    )
                  else ...[
                    if (isAdmin)
                      _navItem(
                        icon: Icons.dashboard_outlined,
                        label: 'Overview',
                        active: currentRoute == AppRoute.overview,
                        onTap: () => onNavigate(AppRoute.overview),
                      ),
                    _navItem(
                      icon: Icons.show_chart,
                      label: 'Monitoring',
                      active: currentRoute == AppRoute.monitoring,
                      onTap: () => onNavigate(AppRoute.monitoring),
                    ),

                    // Collapsible Ghat Services group
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Column(
                        children: [
                          _servicesHeaderItem(isServicesActive),
                          if (!collapsed && servicesOpen)
                            Padding(
                              padding: const EdgeInsets.only(left: 16, right: 4, top: 2, bottom: 4),
                              child: Column(
                                children: _kSidebarServiceSubitems.map((sub) {
                                  final subActive = currentRoute == AppRoute.services &&
                                      selectedServiceCategory == sub.id;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Material(
                                      color: subActive
                                          ? AppColors.govTeal.withValues(alpha: 0.12)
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
                                                  overflow: TextOverflow.ellipsis,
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
                      icon: Icons.description_outlined,
                      label: 'Reporting',
                      active: currentRoute == AppRoute.reporting,
                      onTap: () => onNavigate(AppRoute.reporting),
                    ),
                    _navItem(
                      icon: Icons.notifications_active_outlined,
                      label: 'Alerts',
                      badgeCount: unackedAlertsCount,
                      active: currentRoute == AppRoute.alerts,
                      onTap: () => onNavigate(AppRoute.alerts),
                    ),
                    if (canManageUsers)
                      _navItem(
                        icon: Icons.group_outlined,
                        label: isAdmin ? 'User Management' : 'Team Leads',
                        active: currentRoute == AppRoute.users,
                        onTap: () => onNavigate(AppRoute.users),
                      ),
                  ],
                ],
              ),
            ),

            // Footer: Escalations + Role Badge + Change Password + Sign Out
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x10FFFFFF))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (canSeeEscalations)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Tooltip(
                        message: collapsed ? 'Urgent Escalations' : '',
                        child: Material(
                          color: escalationsCount > 0
                              ? AppColors.warnAmber.withValues(alpha: 0.14)
                              : const Color(0x0DFFFFFF),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(
                              color: escalationsCount > 0
                                  ? AppColors.warnAmber.withValues(alpha: 0.35)
                                  : const Color(0x14FFFFFF),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: onOpenEscalations,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: collapsed ? 0 : 12,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisAlignment: collapsed
                                    ? MainAxisAlignment.center
                                    : MainAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.notifications_active_outlined,
                                    size: 16,
                                    color: escalationsCount > 0
                                        ? const Color(0xFFFBBF24)
                                        : AppColors.govSubtle,
                                  ),
                                  if (!collapsed) ...[
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'Escalations',
                                        style: TextStyle(
                                          color: Color(0xFFCBD5E1),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (escalationsCount > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppColors.critBright,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '$escalationsCount',
                                          style: GovStyles.tabular(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!collapsed) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Text(
                        _roleScopeLabel(),
                        style: const TextStyle(
                          color: AppColors.accentMint,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  if (isTeamLead)
                    Tooltip(
                      message: collapsed ? 'Change Password' : '',
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onChangePassword,
                          child: Container(
                            width: double.infinity,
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
                                  Icons.lock_outline,
                                  size: 16,
                                  color: Color(0xFF94A3B8),
                                ),
                                if (!collapsed) ...[
                                  const SizedBox(width: 10),
                                  const Text(
                                    'Change Password',
                                    style: TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Tooltip(
                    message: collapsed ? 'Sign Out' : '',
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onLogout,
                        child: Container(
                          width: double.infinity,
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
                                Icons.logout,
                                size: 16,
                                color: Color(0xFF94A3B8),
                              ),
                              if (!collapsed) ...[
                                const SizedBox(width: 10),
                                const Text(
                                  'Sign Out',
                                  style: TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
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

  Widget _servicesHeaderItem(bool isServicesActive) {
    final activeAll = isServicesActive && selectedServiceCategory == null;
    final highlighted = isServicesActive || servicesOpen;
    return Tooltip(
      message: collapsed ? 'Ghat Services' : '',
      child: Material(
        color: activeAll
            ? AppColors.govTeal.withValues(alpha: 0.22)
            : (highlighted ? const Color(0x0DFFFFFF) : Colors.transparent),
        borderRadius: activeAll
            ? const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              )
            : BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (collapsed) {
              onNavigate(AppRoute.services);
            } else if (isServicesActive && selectedServiceCategory == null) {
              onToggleServices();
            } else {
              onNavigate(AppRoute.services);
            }
          },
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: collapsed ? 0 : 12,
              vertical: 10,
            ),
            decoration: activeAll
                ? const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: AppColors.accentMint, width: 4),
                    ),
                  )
                : null,
            child: Row(
              mainAxisAlignment:
                  collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: [
                Icon(
                  Icons.monitor_heart_outlined,
                  size: 18,
                  color: highlighted ? AppColors.accentMint : AppColors.govSubtle,
                ),
                if (!collapsed) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Ghat Services',
                      style: TextStyle(
                        color: highlighted ? Colors.white : const Color(0xFF94A3B8),
                        fontSize: 13.5,
                        fontWeight: activeAll ? FontWeight.w700 : FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onToggleServices,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: AnimatedRotation(
                          turns: servicesOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.keyboard_arrow_down,
                            size: 17,
                            color: servicesOpen
                                ? AppColors.accentMint
                                : AppColors.govSubtle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _roleScopeLabel() {
    final roleLabel = switch (userRole.toLowerCase()) {
      'team_lead' => 'TEAM LEAD',
      'operator' || 'supervisor' => 'SUPERVISOR',
      _ => userRole.toUpperCase(),
    };
    final ghatName = (assignedGhat == null || assignedGhat!.isEmpty || assignedGhat == 'all')
        ? ''
        : kMonitoredGhats
            .where((g) => g.id == assignedGhat)
            .map((g) => g.name)
            .firstOrNull ?? assignedGhat!;
    final svcLabel = (assignedService == null || assignedService!.isEmpty || assignedService == 'all')
        ? ''
        : kServiceCategories
            .where((c) => c.id == assignedService)
            .map((c) => c.shortLabel)
            .firstOrNull ?? assignedService!;
    return [
      roleLabel,
      if (ghatName.isNotEmpty) ghatName,
      if (svcLabel.isNotEmpty) svcLabel,
    ].join(' · ');
  }

  Widget _navItem({
    required IconData icon,
    required String label,
    int badgeCount = 0,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Tooltip(
        message: collapsed ? label : '',
        child: Material(
          color: active ? AppColors.govTeal.withValues(alpha: 0.22) : Colors.transparent,
          borderRadius: active
              ? const BorderRadius.only(
                  topRight: Radius.circular(8),
                  bottomRight: Radius.circular(8),
                )
              : BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed ? 0 : 12,
                vertical: 10,
              ),
              decoration: active
                  ? BoxDecoration(
                      border: const Border(
                        left: BorderSide(color: AppColors.accentMint, width: 4),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.accentMint.withValues(alpha: 0.08),
                          blurRadius: 12,
                        ),
                      ],
                    )
                  : null,
              child: Row(
                mainAxisAlignment:
                    collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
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
                          color: active ? Colors.white : const Color(0xFF94A3B8),
                          fontSize: 13.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badgeCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.critBright,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$badgeCount',
                          style: GovStyles.tabular(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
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
}

class _HighAlertOverlay extends StatefulWidget {
  final Widget child;
  final VoidCallback onOpenAlerts;

  const _HighAlertOverlay({
    required this.child,
    required this.onOpenAlerts,
  });

  @override
  State<_HighAlertOverlay> createState() => _HighAlertOverlayState();
}

class _HighAlertOverlayState extends State<_HighAlertOverlay> {
  final HighAlertService _highAlert = HighAlertService();
  Timer? _tickTimer;
  String? _lastTriggeredId;
  bool _permsRequested = false;
  bool _showFullScreenPrompt = false;
  bool _acknowledging = false;

  @override
  void initState() {
    super.initState();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _ensurePermissionsIfTeamLead(AuthProvider auth) async {
    if (_permsRequested || !auth.isTeamLead) return;
    _permsRequested = true;
    await _highAlert.loadSilencedIds();
    final perms = await _highAlert.requestPermissions();
    if (mounted && !perms.fullScreenIntent) {
      setState(() => _showFullScreenPrompt = true);
    }
  }

  List<AlertItem> _activeQueue(AuthProvider auth, SocketProvider socket) {
    final allUrgent = socket.unacknowledgedUrgentAlerts;
    if (auth.isTeamLead) {
      return allUrgent.where((a) => !_highAlert.isSilenced(a.id)).toList();
    }
    if (auth.isSupervisor) {
      final scope = auth.userGhatScope;
      return allUrgent
          .where((a) =>
              a.isEscalatedNow() &&
              (scope == null || a.ghatId == null || a.ghatId == scope) &&
              !_highAlert.isSilenced(a.id))
          .toList();
    }
    return const <AlertItem>[];
  }

  void _syncNativeAlarm(List<AlertItem> queue) {
    if (queue.isEmpty) {
      if (_lastTriggeredId != null || _highAlert.isAlertActive) {
        _lastTriggeredId = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _highAlert.stopAlert();
        });
      }
      return;
    }

    final top = queue.first;
    if (_lastTriggeredId != top.id) {
      _lastTriggeredId = top.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _highAlert.showHighAlert(
          id: top.id,
          title: top.displayTitle,
          body: top.message,
          ghat: top.displayLocation,
        );
      });
    }
  }

  String _formatCountdown(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _serviceLabel(String? category) {
    if (category == null || category.isEmpty) return 'Field Alert';
    if (category == 'all') return 'Ghat-Wide SOS';
    return kServiceCategories
        .where((c) => c.id == category)
        .map((c) => c.label)
        .firstOrNull ?? category;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final socket = context.watch<SocketProvider>();

    if (auth.isTeamLead) {
      _ensurePermissionsIfTeamLead(auth);
    }

    final queue = _activeQueue(auth, socket);
    _syncNativeAlarm(queue);

    final top = queue.isNotEmpty ? queue.first : null;
    final remaining = top?.remainingAckSla() ?? Duration.zero;
    final escalated = top?.isEscalatedNow() ?? false;

    return Stack(
      children: [
        Column(
          children: [
            if (_showFullScreenPrompt && auth.isTeamLead)
              Container(
                width: double.infinity,
                color: const Color(0xFFFEF3C7),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active, size: 16, color: Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Enable Full-Screen Alerts so urgent incidents wake your lock screen.',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        _highAlert.openFullScreenIntentSettings();
                        setState(() => _showFullScreenPrompt = false);
                      },
                      child: const Text('Enable', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 15, color: Color(0xFF92400E)),
                      onPressed: () => setState(() => _showFullScreenPrompt = false),
                    ),
                  ],
                ),
              ),
            Expanded(child: widget.child),
          ],
        ),
        if (top != null)
          Positioned.fill(
            child: Material(
              color: const Color(0xDE090D16),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F090B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.critBright, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x88EF4444),
                              blurRadius: 24,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.critBright.withValues(alpha: 0.2),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.warning_amber_rounded,
                                    color: Color(0xFFFCA5A5),
                                    size: 26,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'URGENT FIELD ALERT',
                                        style: TextStyle(
                                          color: Color(0xFFFCA5A5),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                      Text(
                                        'Immediate Response Required',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (queue.length > 1)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.critBright,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '+${queue.length - 1} QUEUED',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${top.displayLocation} · ${_serviceLabel(top.serviceCategory)}',
                                style: const TextStyle(
                                  color: Color(0xFFFDE68A),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              top.displayTitle,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              top.message,
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: escalated
                                    ? const Color(0x44DC2626)
                                    : const Color(0x33F59E0B),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: escalated ? AppColors.critBright : AppColors.warnAmber,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    escalated
                                        ? 'ESCALATED TO SUPERVISOR'
                                        : 'ESCALATES IN',
                                    style: TextStyle(
                                      color: escalated
                                          ? const Color(0xFFFCA5A5)
                                          : const Color(0xFFFDE68A),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  Text(
                                    escalated ? 'OVERDUE' : _formatCountdown(remaining),
                                    style: GovStyles.tabular(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton.icon(
                              onPressed: _acknowledging
                                  ? null
                                  : () async {
                                      setState(() => _acknowledging = true);
                                      await socket.acknowledgeAlert(top.id);
                                      if (mounted) {
                                        setState(() => _acknowledging = false);
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.critBright,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(Icons.check_circle_outline, size: 20),
                              label: Text(
                                _acknowledging
                                    ? 'ACKNOWLEDGING...'
                                    : 'ACKNOWLEDGE & SILENCE',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: () async {
                                    await _highAlert.silenceAlert(top.id);
                                    await _highAlert.stopAlert();
                                    if (mounted) setState(() {});
                                  },
                                  child: const Text(
                                    'Silence Alarm Only',
                                    style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await _highAlert.silenceAlert(top.id);
                                    await _highAlert.stopAlert();
                                    widget.onOpenAlerts();
                                  },
                                  child: const Text(
                                    'Open Alerts Feed →',
                                    style: TextStyle(
                                      color: AppColors.accentMint,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
