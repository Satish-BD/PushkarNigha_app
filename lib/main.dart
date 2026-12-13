import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/socket_provider.dart';
import 'screens/auth_screens.dart';
import 'screens/monitoring_screen.dart';
import 'screens/overview_screen.dart';
import 'screens/reporting_screen.dart';
import 'screens/services_screen.dart';
import 'screens/users_screen.dart';
import 'widgets/app_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..checkSession()),
        ChangeNotifierProvider(create: (_) => SocketProvider()),
      ],
      child: const PushkarNighaApp(),
    ),
  );
}

class PushkarNighaApp extends StatelessWidget {
  const PushkarNighaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pushkara Nigha ICCC',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  AppRoute? _route;
  String? _serviceCategory;
  String? _lastAuthUserKey;
  bool _socketStarted = false;

  bool _isAllowedRoute(AppRoute route, bool isAdmin) {
    if (isAdmin) {
      return route == AppRoute.overview ||
          route == AppRoute.monitoring ||
          route == AppRoute.services ||
          route == AppRoute.reporting ||
          route == AppRoute.users;
    }
    return route == AppRoute.monitoring ||
        route == AppRoute.services ||
        route == AppRoute.reporting;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isLoading) {
      return Scaffold(
        backgroundColor: AppColors.govNavy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.authNavy,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'PN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.accentMint,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Connecting to Pushkara Nigha ICCC...',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!auth.isAuthenticated) {
      if (_socketStarted) {
        _socketStarted = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          context.read<SocketProvider>().disconnect();
        });
      }
      _route = null;
      _serviceCategory = null;
      _lastAuthUserKey = null;
      return const LoginScreen();
    }

    // Matches WEB (app/login/page.tsx + components/LayoutShell.jsx + components/Sidebar.jsx):
    // Admin lands on Overview (accesses overview, monitoring, services, reporting, users);
    // Operator/Supervisor lands on Monitoring (can only access monitoring, services, reporting).
    final currentUserKey = '${auth.user?.id ?? ''}|${auth.user?.role ?? ''}';
    final userChanged = _lastAuthUserKey != currentUserKey;
    final defaultRoute = auth.isAdmin ? AppRoute.overview : AppRoute.monitoring;
    final candidateRoute = (_route == null || userChanged) ? defaultRoute : _route!;
    final effectiveRoute = _isAllowedRoute(candidateRoute, auth.isAdmin)
        ? candidateRoute
        : AppRoute.monitoring;

    if (userChanged) {
      _lastAuthUserKey = currentUserKey;
      _serviceCategory = null;
    }
    _route = effectiveRoute;

    if (!_socketStarted) {
      _socketStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<SocketProvider>().connect();
      });
    }

    return AppShell(
      currentRoute: effectiveRoute,
      selectedServiceCategory: _serviceCategory,
      onNavigate: (r, {serviceCategory}) {
        if (!_isAllowedRoute(r, auth.isAdmin)) {
          setState(() {
            _route = AppRoute.monitoring;
            _serviceCategory = null;
          });
          return;
        }
        setState(() {
          _route = r;
          _serviceCategory = serviceCategory;
        });
      },
      child: _buildPage(effectiveRoute),
    );
  }

  Widget _buildPage(AppRoute route) {
    switch (route) {
      case AppRoute.overview:
        return OverviewScreen(
          onNavigateToServices: ({category}) {
            setState(() {
              _route = AppRoute.services;
              _serviceCategory = category;
            });
          },
        );
      case AppRoute.monitoring:
        return const MonitoringScreen();
      case AppRoute.services:
        return ServicesScreen(initialCategory: _serviceCategory);
      case AppRoute.reporting:
        return const ReportingScreen();
      case AppRoute.users:
        return const UsersScreen();
    }
  }
}
