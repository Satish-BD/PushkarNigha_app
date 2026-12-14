import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/socket_provider.dart';
import 'screens/auth_screens.dart';
import 'screens/ghats_screen.dart';
import 'screens/help_profile_screen.dart';
import 'screens/services_screen.dart';
import 'screens/user_home_screen.dart';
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
      title: 'Pushkara Nigha • Pilgrim Portal',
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
  AppRoute _route = AppRoute.home;
  String? _serviceCategory;
  String? _serviceGhat;
  String? _lastAuthUserKey;
  bool _socketStarted = false;

  void _navigateTo(
    AppRoute route, {
    String? serviceCategory,
    String? ghatId,
  }) {
    setState(() {
      _route = route;
      _serviceCategory = serviceCategory;
      _serviceGhat = ghatId;
    });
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
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.govGreen, AppColors.govTeal],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.water_rounded,
                    color: Colors.white,
                    size: 28,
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
                  'Loading Pushkara Nigha Pilgrim Guide...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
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
      _route = AppRoute.home;
      _serviceCategory = null;
      _serviceGhat = null;
      _lastAuthUserKey = null;
      return const LoginScreen();
    }

    final currentUserKey = '${auth.user?.id ?? ''}|${auth.user?.role ?? ''}';
    final userChanged = _lastAuthUserKey != currentUserKey;
    if (userChanged) {
      _lastAuthUserKey = currentUserKey;
      _route = AppRoute.home;
      _serviceCategory = null;
      _serviceGhat = null;
    }

    if (!_socketStarted || userChanged) {
      _socketStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<SocketProvider>().connect(isTeamLead: false);
      });
    }

    return AppShell(
      currentRoute: _route,
      selectedServiceCategory: _serviceCategory,
      onNavigate: _navigateTo,
      child: _buildPage(_route),
    );
  }

  Widget _buildPage(AppRoute route) {
    switch (route) {
      case AppRoute.home:
        return UserHomeScreen(
          onOpenGhats: () => _navigateTo(AppRoute.ghats),
          onOpenHelp: () => _navigateTo(AppRoute.help),
          onOpenServices: ({category, ghatId}) => _navigateTo(
            AppRoute.services,
            serviceCategory: category,
            ghatId: ghatId,
          ),
        );
      case AppRoute.ghats:
        return GhatsScreen(
          onOpenServices: ({category, ghatId}) => _navigateTo(
            AppRoute.services,
            serviceCategory: category,
            ghatId: ghatId,
          ),
        );
      case AppRoute.services:
        return ServicesScreen(
          initialCategory: _serviceCategory,
          initialGhat: _serviceGhat,
        );
      case AppRoute.help:
        return HelpProfileScreen(
          onOpenServices: ({category, ghatId}) => _navigateTo(
            AppRoute.services,
            serviceCategory: category,
            ghatId: ghatId,
          ),
        );
    }
  }
}
