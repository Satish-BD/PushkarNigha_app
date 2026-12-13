import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pushkar_nigha_app/main.dart';
import 'package:pushkar_nigha_app/models/service_data.dart';
import 'package:pushkar_nigha_app/models/telemetry_models.dart';
import 'package:pushkar_nigha_app/providers/auth_provider.dart';
import 'package:pushkar_nigha_app/providers/socket_provider.dart';
import 'package:pushkar_nigha_app/screens/auth_screens.dart';
import 'package:pushkar_nigha_app/screens/monitoring_screen.dart';
import 'package:pushkar_nigha_app/screens/overview_screen.dart';
import 'package:pushkar_nigha_app/screens/reporting_screen.dart';
import 'package:pushkar_nigha_app/screens/services_screen.dart';
import 'package:pushkar_nigha_app/screens/users_screen.dart';
import 'package:pushkar_nigha_app/widgets/app_shell.dart';

/// 1x1 transparent PNG bytes so FlutterMap TileLayer renders cleanly offline.
const List<int> _kTransparentPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

class _MockHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient implements HttpClient {
  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) async => _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> putUrl(Uri url) async => _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) async => _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _MockHttpClientRequest(url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  final Uri uri;
  _MockHttpClientRequest(this.uri);

  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Encoding encoding = utf8;

  @override
  bool bufferOutput = true;

  @override
  int contentLength = -1;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  void add(List<int> data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {}

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse(uri);

  @override
  Future<HttpClientResponse> get done async => _MockHttpClientResponse(uri);

  @override
  Future<void> flush() async {}

  @override
  void write(Object? object) {}

  @override
  void writeAll(Iterable objects, [String separator = '']) {}

  @override
  void writeCharCode(int charCode) {}

  @override
  void writeln([Object? object = '']) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _map = {};

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _map.putIfAbsent(name.toLowerCase(), () => []).add('$value');
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = ['$value'];
  }

  @override
  String? value(String name) => _map[name.toLowerCase()]?.firstOrNull;

  @override
  List<String>? operator [](String name) => _map[name.toLowerCase()];

  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _map.forEach(action);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final Uri uri;
  _MockHttpClientResponse(this.uri);

  List<int> get _bytes {
    if (uri.host.contains('tile.openstreetmap.org')) {
      return _kTransparentPng;
    }
    return utf8.encode(jsonEncode(_jsonPayload(uri.path)));
  }

  Map<String, dynamic> _jsonPayload(String path) {
    if (path.endsWith('/api/auth/me')) {
      return {
        'success': true,
        'user': {
          'id': 'u-admin',
          'name': 'ICCC Admin',
          'email': 'admin@ap.gov.in',
          'role': 'admin',
          'assignedDistrict': 'All Districts',
          'assignedGhat': 'all',
          'approved': true,
          'passwordChanged': false,
        },
      };
    }
    if (path.endsWith('/api/users')) {
      return {
        'users': [
          {
            'id': 'u-1',
            'name': 'ICCC Admin',
            'email': 'admin@ap.gov.in',
            'role': 'admin',
            'assignedDistrict': 'All Districts',
            'assignedGhat': 'all',
            'approved': true,
            'passwordChanged': true,
          },
          {
            'id': 'u-2',
            'name': 'Pushkar Supervisor',
            'email': 'sup.pushkar@ap.gov.in',
            'role': 'supervisor',
            'assignedDistrict': 'East Godavari',
            'assignedGhat': 'ghat-pushkar',
            'approved': true,
            'passwordChanged': false,
          },
        ],
      };
    }
    if (path.endsWith('/api/analytics')) {
      return {
        'analytics': [
          {
            'id': 'an-1',
            'cameraId': 'cam_pushkar_in',
            'totalPeople': 420,
            'uniquePeople': 380,
            'maleCount': 220,
            'femaleCount': 185,
            'unknownGender': 15,
            'density': 0.42,
            'riskScore': 0.38,
            'createdAt': '2026-12-12T10:30:00Z',
          },
        ],
      };
    }
    if (path.endsWith('/api/services')) {
      return {
        'success': true,
        'items': buildInitialServiceItems().map((e) => e.toJson()).toList(),
      };
    }
    if (path.endsWith('/api/parking')) {
      return {'success': true, 'parking': <String, dynamic>{}};
    }
    if (path.endsWith('/api/water-shredder')) {
      return {'success': false};
    }
    if (path.endsWith('/api/state')) {
      return {'success': true, 'state': <String, dynamic>{}};
    }
    if (path.endsWith('/api/cameras')) {
      return {'cameras': <dynamic>[]};
    }
    if (path.endsWith('/api/alerts')) {
      return {'alerts': <dynamic>[]};
    }
    return {'success': true};
  }

  @override
  int get statusCode => 200;
  @override
  String get reasonPhrase => 'OK';
  @override
  int get contentLength => _bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  List<Cookie> get cookies => const [];
  @override
  X509Certificate? get certificate => null;
  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  HttpHeaders get headers {
    final h = _MockHttpHeaders();
    h.set(
      'content-type',
      uri.host.contains('tile.openstreetmap.org')
          ? 'image/png'
          : 'application/json',
    );
    return h;
  }

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) async =>
      this;

  @override
  Future<Socket> detachSocket() =>
      throw UnsupportedError('detachSocket not supported in mock');
}

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  bool _loadingState;
  bool _authState;
  bool _pwChangeState;
  AppUser? _userState;
  String? _error;

  _FakeAuthProvider({
    bool isLoading = false,
    bool isAuthenticated = false,
    bool requirePasswordChange = false,
    AppUser? user,
  })  : _loadingState = isLoading,
        _authState = isAuthenticated,
        _pwChangeState = requirePasswordChange,
        _userState = user;

  @override
  bool get isLoading => _loadingState;
  @override
  bool get isAuthenticated => _authState;
  @override
  bool get requirePasswordChange => _pwChangeState;
  @override
  AppUser? get user => _userState;
  @override
  String? get error => _error;
  @override
  bool get isAdmin => _userState?.isAdmin ?? false;
  @override
  bool get isTeamLead => _userState?.isTeamLead ?? false;
  @override
  bool get isSupervisor => _userState?.isSupervisor ?? false;
  @override
  bool get canManageTeamLeads => _userState?.canManageTeamLeads ?? false;

  @override
  String? get userGhatScope {
    if (_userState == null || _userState!.isAdmin) return null;
    final ghat = _userState!.assignedGhat?.trim();
    if (ghat == null || ghat.isEmpty || ghat.toLowerCase() == 'all') return null;
    return ghat;
  }

  @override
  String? get userServiceScope {
    if (_userState == null || _userState!.isAdmin || _userState!.isSupervisor) {
      return null;
    }
    final svc = _userState!.assignedService?.trim();
    if (svc == null || svc.isEmpty || svc.toLowerCase() == 'all') return null;
    return svc;
  }

  @override
  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  Future<String?> getSavedEmail() async => null;

  @override
  Future<void> checkSession() async {
    _loadingState = false;
    notifyListeners();
  }

  @override
  Future<bool> login(String email, String password, {bool rememberMe = true}) async {
    _authState = true;
    notifyListeners();
    return true;
  }

  @override
  Future<void> logout() async {
    _authState = false;
    _userState = null;
    notifyListeners();
  }

  @override
  Future<void> markPasswordChanged() async {
    _pwChangeState = false;
    notifyListeners();
  }
}

class _FakeSocketProvider extends ChangeNotifier implements SocketProvider {
  @override
  bool get connected => true;
  @override
  List<CameraFeed> get cameras => const [];
  @override
  List<AlertItem> get alerts => const [];
  @override
  List<AnalyticsRecord> get analytics => const [];
  @override
  AnalyticsSummary get summary => const AnalyticsSummary();
  @override
  List<EscalationNotification> get escalations => [
        EscalationNotification(
          id: 'MED-101',
          title: 'Heat Exhaustion Triage',
          ghatName: 'Pushkar Ghat',
          category: 'medical',
          priority: 'urgent',
          timestamp: DateTime(2026, 12, 12, 12, 0),
        ),
      ];
  @override
  bool get isTeamLeadMode => false;
  @override
  List<AlertItem> get unacknowledgedUrgentAlerts => const [];
  @override
  int get serviceVersion => 0;
  @override
  int get parkingVersion => 0;

  @override
  void connect({bool isTeamLead = false}) {}
  @override
  Future<void> fetchData() async {}
  @override
  Future<bool> acknowledgeAlert(String id) async => true;
  @override
  Future<bool> resolveAlert(String id) async => true;
  @override
  Future<bool> createFieldAlert({
    required String title,
    required String message,
    required String priority,
    String? location,
    String? ghatId,
    String? serviceCategory,
  }) async =>
      true;
  @override
  void clearEscalations() => notifyListeners();
  @override
  void disconnect() {}
}

final AppUser _adminUser = AppUser(
  id: 'u-admin',
  name: 'ICCC Admin',
  email: 'admin@ap.gov.in',
  role: 'admin',
  assignedDistrict: 'All Districts',
  assignedGhat: 'all',
  approved: true,
  passwordChanged: false,
);

final AppUser _supervisorUser = AppUser(
  id: 'u-sup',
  name: 'Pushkar Supervisor',
  email: 'sup.pushkar@ap.gov.in',
  role: 'supervisor',
  assignedDistrict: 'East Godavari',
  assignedGhat: 'ghat-pushkar',
  approved: true,
  passwordChanged: false,
);

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpAndAssertClean(
  WidgetTester tester,
  Widget widget, {
  Future<void> Function()? interactions,
}) async {
  final capturedErrors = <String>[];
  var phase = 'initial render';
  final originalOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    String formatted;
    try {
      formatted = details.toString();
    } catch (_) {
      formatted = '${details.exceptionAsString()}\n${details.stack}';
    }
    capturedErrors.add('[$phase]\n$formatted');
  };

  Object? testFailure;
  StackTrace? testStack;

  try {
    await tester.pumpWidget(widget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 250));

    final dynamic directEx = tester.takeException();
    if (directEx != null) {
      capturedErrors.add('[$phase takeException]\n$directEx');
    }

    if (capturedErrors.isEmpty && interactions != null) {
      phase = 'interaction';
      try {
        await interactions();
        await tester.pump(const Duration(milliseconds: 150));
      } catch (e, st) {
        testFailure = e;
        testStack = st;
      }
      final dynamic afterEx = tester.takeException();
      if (afterEx != null) {
        capturedErrors.add('[$phase takeException]\n$afterEx');
      }
    }

    // Unmount widget cleanly so repeating controllers/timers cancel before teardown.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  } finally {
    FlutterError.onError = originalOnError;
  }

  expect(
    capturedErrors,
    isEmpty,
    reason: capturedErrors.join('\n========================================\n'),
  );
  if (testFailure != null) {
    Error.throwWithStackTrace(testFailure, testStack ?? StackTrace.current);
  }
}

Widget _wrapShell({
  required AuthProvider auth,
  required SocketProvider socket,
  required AppRoute route,
  String? serviceCategory,
  required Widget child,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<SocketProvider>.value(value: socket),
    ],
    child: MaterialApp(
      home: AppShell(
        currentRoute: route,
        selectedServiceCategory: serviceCategory,
        onNavigate: (_, {serviceCategory}) {},
        child: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    HttpOverrides.global = _MockHttpOverrides();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.path,
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('PushkarNighaApp builds cleanly', (WidgetTester tester) async {
    _setPhoneViewport(tester);
    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FakeAuthProvider(),
          ),
          ChangeNotifierProvider<SocketProvider>(
            create: (_) => _FakeSocketProvider(),
          ),
        ],
        child: const PushkarNighaApp(),
      ),
    );
  });

  testWidgets('Auth screens & role-based post-login landing on 390x844 phone',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // 1. Unauthenticated shows LoginScreen without Node URL row
    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FakeAuthProvider(),
          ),
          ChangeNotifierProvider<SocketProvider>(
            create: (_) => _FakeSocketProvider(),
          ),
        ],
        child: const PushkarNighaApp(),
      ),
      interactions: () async {
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.textContaining('Node:'), findsNothing);
        final rememberFinder = find.text('Remember me');
        await tester.ensureVisible(rememberFinder);
        await tester.pump();
        await tester.tap(rememberFinder);
        await tester.pump();
        final forgotFinder = find.text('Forgot Password?');
        await tester.ensureVisible(forgotFinder);
        await tester.pump();
        await tester.tap(forgotFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      },
    );

    // 2. ChangePasswordScreen directly renders cleanly on 390x844
    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FakeAuthProvider(user: _adminUser, isAuthenticated: true),
          ),
        ],
        child: const MaterialApp(home: ChangePasswordScreen()),
      ),
    );

    // 3. Admin with requirePasswordChange=true lands straight on OverviewScreen (NO forced ChangePasswordScreen)
    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FakeAuthProvider(
              isAuthenticated: true,
              requirePasswordChange: true,
              user: _adminUser,
            ),
          ),
          ChangeNotifierProvider<SocketProvider>(
            create: (_) => _FakeSocketProvider(),
          ),
        ],
        child: const PushkarNighaApp(),
      ),
      interactions: () async {
        expect(find.byType(ChangePasswordScreen), findsNothing);
        expect(find.byType(OverviewScreen), findsOneWidget);

        // Verify Admin sidebar routes match WEB Sidebar.jsx (and ZERO telemetry items)
        final ScaffoldState scaffold = tester.firstState(find.byType(Scaffold));
        scaffold.openDrawer();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Overview'), findsOneWidget);
        expect(find.text('Monitoring'), findsOneWidget);
        expect(find.text('Ghat Services'), findsOneWidget);
        expect(find.text('Reporting'), findsOneWidget);
        expect(find.text('User Management'), findsOneWidget);
        expect(find.text('TELEMETRY & SYSTEM'), findsNothing);
        expect(find.text('AI Alerts'), findsNothing);
        expect(find.text('Analytics'), findsNothing);
        expect(find.text('Cameras'), findsNothing);
        expect(find.text('Video Upload'), findsNothing);
        expect(find.text('Settings'), findsNothing);
      },
    );

    // 4. Supervisor lands straight on MonitoringScreen with strict non-admin menu
    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FakeAuthProvider(
              isAuthenticated: true,
              requirePasswordChange: true,
              user: _supervisorUser,
            ),
          ),
          ChangeNotifierProvider<SocketProvider>(
            create: (_) => _FakeSocketProvider(),
          ),
        ],
        child: const PushkarNighaApp(),
      ),
      interactions: () async {
        expect(find.byType(ChangePasswordScreen), findsNothing);
        expect(find.byType(MonitoringScreen), findsOneWidget);

        final ScaffoldState scaffold = tester.firstState(find.byType(Scaffold));
        scaffold.openDrawer();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Overview'), findsNothing);
        expect(find.text('User Management'), findsNothing);
        expect(find.text('Monitoring'), findsOneWidget);
        expect(find.text('Ghat Services'), findsOneWidget);
        expect(find.text('Reporting'), findsOneWidget);
        expect(find.text('TELEMETRY & SYSTEM'), findsNothing);
        expect(find.text('Settings'), findsNothing);
      },
    );
  });

  testWidgets('OverviewScreen & MonitoringScreen render cleanly on 390x844',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // Overview (Admin)
    await _pumpAndAssertClean(
      tester,
      _wrapShell(
        auth: _FakeAuthProvider(isAuthenticated: true, user: _adminUser),
        socket: _FakeSocketProvider(),
        route: AppRoute.overview,
        child: OverviewScreen(onNavigateToServices: ({category}) {}),
      ),
      interactions: () async {
        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 100));
        final logBtn = find.text('Log Request');
        if (logBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(logBtn.first);
          await tester.tap(logBtn.first);
          await tester.pump(const Duration(milliseconds: 100));
        }
      },
    );

    // Monitoring (Admin & Supervisor)
    for (final user in [_adminUser, _supervisorUser]) {
      await _pumpAndAssertClean(
        tester,
        _wrapShell(
          auth: _FakeAuthProvider(isAuthenticated: true, user: user),
          socket: _FakeSocketProvider(),
          route: AppRoute.monitoring,
          child: const MonitoringScreen(),
        ),
        interactions: () async {
          await tester.drag(find.byType(ListView).first, const Offset(0, -400));
          await tester.pump(const Duration(milliseconds: 100));
        },
      );
    }
  });

  testWidgets(
      'ServicesScreen renders all 7 categories cleanly for Admin and Supervisor on 390x844',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    const categories = <String?>[
      null,
      'water-supply',
      'medical',
      'lost-found',
      'sanitation',
      'rescue',
      'transport',
    ];

    for (final user in [_adminUser, _supervisorUser]) {
      for (final cat in categories) {
        await _pumpAndAssertClean(
          tester,
          _wrapShell(
            auth: _FakeAuthProvider(isAuthenticated: true, user: user),
            socket: _FakeSocketProvider(),
            route: AppRoute.services,
            serviceCategory: cat,
            child: ServicesScreen(initialCategory: cat),
          ),
          interactions: () async {
            final verticalScrollable = find.descendant(
              of: find.byType(ServicesScreen),
              matching: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              ),
            );
            if (cat == 'water-supply') {
              // Exercise all 4 Water Supply tabs + breadcrumb
              for (final tabLabel in [
                'Plastic Shredder & Recycling',
                'Ghat Stock & Shortages',
                'Supplier Monitoring',
                'Analytics Overview',
              ]) {
                final finder = find.text(tabLabel);
                await tester.scrollUntilVisible(
                  finder,
                  200,
                  scrollable: verticalScrollable.first,
                );
                await tester.ensureVisible(finder);
                await tester.pump();
                expect(finder, findsOneWidget);
                await tester.tap(finder);
                await tester.pump(const Duration(milliseconds: 120));
              }
            } else if (cat == 'lost-found') {
              final logCase = find.text('Log Case');
              if (logCase.evaluate().isNotEmpty) {
                await tester.ensureVisible(logCase.first);
                await tester.pump();
                await tester.tap(logCase.first);
                await tester.pump(const Duration(milliseconds: 100));
              }
              final posterBtn = find.text('Poster');
              if (posterBtn.evaluate().isNotEmpty) {
                await tester.scrollUntilVisible(
                  posterBtn.first,
                  250,
                  scrollable: verticalScrollable.first,
                );
                await tester.ensureVisible(posterBtn.first);
                await tester.pump();
                await tester.tap(posterBtn.first);
                await tester.pump(const Duration(milliseconds: 150));
                final closeBtn = find.text('Close');
                if (closeBtn.evaluate().isNotEmpty) {
                  await tester.tap(closeBtn.last);
                  await tester.pump(const Duration(milliseconds: 100));
                }
              }
            } else {
              if (verticalScrollable.evaluate().isNotEmpty) {
                await tester.drag(verticalScrollable.first, const Offset(0, -450));
                await tester.pump(const Duration(milliseconds: 100));
              }
            }
          },
        );
      }
    }
  });

  testWidgets('ReportingScreen renders cleanly on 390x844',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // ReportingScreen (Admin + Supervisor)
    for (final user in [_adminUser, _supervisorUser]) {
      await _pumpAndAssertClean(
        tester,
        _wrapShell(
          auth: _FakeAuthProvider(isAuthenticated: true, user: user),
          socket: _FakeSocketProvider(),
          route: AppRoute.reporting,
          child: const ReportingScreen(),
        ),
        interactions: () async {
          final verticalScrollable = find.descendant(
            of: find.byType(ReportingScreen),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          );
          if (verticalScrollable.evaluate().isNotEmpty) {
            await tester.drag(verticalScrollable.first, const Offset(0, -450));
            await tester.pump(const Duration(milliseconds: 100));
          }
          final preShift = find.text('Generate Pre-Shift Summary');
          if (preShift.evaluate().isNotEmpty) {
            await tester.ensureVisible(preShift);
            await tester.pump();
            await tester.tap(preShift);
            await tester.pump(const Duration(milliseconds: 100));
          }
          final summaryCard = find.text('ICCC Daily Summary');
          if (summaryCard.evaluate().isNotEmpty) {
            await tester.ensureVisible(summaryCard);
            await tester.pump();
            await tester.tap(summaryCard);
            await tester.pump(const Duration(milliseconds: 150));
            final closeBtn = find.text('Close');
            if (closeBtn.evaluate().isNotEmpty) {
              await tester.tap(closeBtn.first);
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
        },
      );
    }
  });

  testWidgets('UsersScreen renders cleanly on 390x844',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // UsersScreen (Admin)
    await _pumpAndAssertClean(
      tester,
      _wrapShell(
        auth: _FakeAuthProvider(isAuthenticated: true, user: _adminUser),
        socket: _FakeSocketProvider(),
        route: AppRoute.users,
        child: const UsersScreen(),
      ),
      interactions: () async {
        final addBtn = find.text('Add User');
        expect(addBtn, findsOneWidget);
        await tester.ensureVisible(addBtn);
        await tester.pump();
        await tester.tap(addBtn);
        await tester.pump(const Duration(milliseconds: 150));

        final verticalScrollable = find.descendant(
          of: find.byType(UsersScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        if (verticalScrollable.evaluate().isNotEmpty) {
          await tester.drag(verticalScrollable.first, const Offset(0, -500));
          await tester.pump(const Duration(milliseconds: 100));
        }
      },
    );
  });
}
