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
import 'package:pushkar_nigha_app/screens/ghats_screen.dart';
import 'package:pushkar_nigha_app/screens/help_profile_screen.dart';
import 'package:pushkar_nigha_app/screens/services_screen.dart';
import 'package:pushkar_nigha_app/screens/user_home_screen.dart';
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
  Future<HttpClientRequest> postUrl(Uri url) async =>
      _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) async =>
      _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> putUrl(Uri url) async => _MockHttpClientRequest(url);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) async =>
      _MockHttpClientRequest(url);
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
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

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
    if (path.endsWith('/api/services')) {
      return {
        'success': true,
        'items': buildInitialServiceItems().map((e) => e.toJson()).toList(),
      };
    }
    if (path.endsWith('/api/advisories')) {
      return {
        'success': true,
        'advisories': <Map<String, dynamic>>[],
      };
    }
    if (path.endsWith('/api/auth/pilgrim-otp/request')) {
      return {
        'success': true,
        'otpToken': 'mock-otp-jwt-token',
        'message': 'Verification code sent to your email.',
      };
    }
    if (path.endsWith('/api/auth/pilgrim-otp/verify')) {
      return {
        'success': true,
        'token': 'mock-pilgrim-session-token',
        'user': {
          'id': 'pilgrim-1',
          'name': 'Lakshmi Devi',
          'email': 'lakshmi@example.com',
          'role': 'pilgrim',
          'assignedDistrict': 'All Districts',
          'assignedGhat': 'all',
          'assignedService': 'all',
          'approved': true,
          'passwordChanged': true,
        },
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
  List<EscalationNotification> get escalations => const [];
  @override
  bool get isTeamLeadMode => false;
  @override
  List<AlertItem> get unacknowledgedUrgentAlerts => const [];
  @override
  int get serviceVersion => 0;
  @override
  int get parkingVersion => 0;
  @override
  int get advisoryVersion => 0;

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
  void clearEscalations() {}
  @override
  void disconnect() {}
}

class _TestAuthProvider extends AuthProvider {
  bool _loadingOverride;
  bool _authOverride;
  AppUser? _userOverride;

  _TestAuthProvider({
    bool isLoading = false,
    bool isAuthenticated = false,
    AppUser? user,
  })  : _loadingOverride = isLoading,
        _authOverride = isAuthenticated,
        _userOverride = user;

  @override
  bool get isLoading => _loadingOverride;
  @override
  bool get isAuthenticated => _authOverride || super.isAuthenticated;
  @override
  AppUser? get user => _userOverride ?? super.user;

  @override
  Future<void> checkSession() async {
    _loadingOverride = false;
    notifyListeners();
  }

  @override
  Future<void> logout() async {
    _authOverride = false;
    _userOverride = null;
    await super.logout();
  }
}

final AppUser _pilgrimUser = const AppUser(
  id: 'pilgrim-1',
  name: 'Lakshmi Devi',
  email: 'lakshmi@example.com',
  phone: '+91 9876543210',
  role: 'pilgrim',
  assignedDistrict: 'All Districts',
  assignedGhat: 'all',
  assignedService: 'all',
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
        onNavigate: (_, {serviceCategory, ghatId}) {},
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

  testWidgets('Pilgrim Email OTP login (required name + email -> OTP -> UserHomeScreen -> logout reset)',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final auth = _TestAuthProvider();

    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<SocketProvider>(
            create: (_) => _FakeSocketProvider(),
          ),
        ],
        child: const PushkarNighaApp(),
      ),
      interactions: () async {
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('PILGRIM & VISITOR PORTAL'), findsOneWidget);
        expect(find.text('RESTRICTED OPERATIONAL PORTAL'), findsNothing);
        expect(find.text('AI CROWD COMMAND CENTER'), findsNothing);

        // Name is mandatory: email alone must fail
        await tester.enterText(find.byType(TextField).at(0), 'lakshmi@example.com');
        await tester.tap(find.text('Send OTP'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(auth.otpSent, isFalse);
        expect(find.text('Please enter your full name.'), findsOneWidget);

        // Enter full name and request email OTP
        await tester.enterText(find.byType(TextField).at(1), 'Lakshmi Devi');
        await tester.pump();
        await tester.ensureVisible(find.text('Send OTP'));
        await tester.tap(find.text('Send OTP'));
        for (var i = 0; i < 20 && !auth.otpSent && auth.error == null; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        }
        await tester.pump(const Duration(milliseconds: 100));

        expect(auth.otpSent, isTrue, reason: 'auth.error=${auth.error}');
        expect(find.text('ENTER 6-DIGIT OTP'), findsOneWidget);
        expect(find.textContaining('Verification Code:'), findsNothing);

        // Verify OTP -> enters UserHomeScreen
        await tester.enterText(find.byType(TextField).first, '123456');
        await tester.ensureVisible(find.text('Verify OTP & Enter Portal'));
        await tester.tap(find.text('Verify OTP & Enter Portal'));
        for (var i = 0; i < 20 && !auth.isAuthenticated && auth.error == null; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        }
        await tester.pump(const Duration(milliseconds: 150));

        expect(auth.isAuthenticated, isTrue, reason: 'auth.error=${auth.error}');
        expect(find.byType(UserHomeScreen), findsOneWidget);

        // Logout -> resets saved details & login fields
        await tester.runAsync(() => auth.logout());
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(LoginScreen), findsOneWidget);
        final emailField = tester.widget<TextField>(find.byType(TextField).at(0));
        final nameField = tester.widget<TextField>(find.byType(TextField).at(1));
        expect(emailField.controller?.text, isEmpty);
        expect(nameField.controller?.text, isEmpty);
      },
    );
  });

  testWidgets('Authenticated User Portal shows only user-facing navigation',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    await _pumpAndAssertClean(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _TestAuthProvider(
              isAuthenticated: true,
              user: _pilgrimUser,
            ),
          ),
          ChangeNotifierProvider<SocketProvider>(
            create: (_) => _FakeSocketProvider(),
          ),
        ],
        child: const PushkarNighaApp(),
      ),
      interactions: () async {
        expect(find.byType(UserHomeScreen), findsOneWidget);
        expect(find.text('Monitoring'), findsNothing);
        expect(find.text('Reporting'), findsNothing);
        expect(find.text('User Management'), findsNothing);
        expect(find.text('Active AI Feeds'), findsNothing);

        // Open drawer to verify user-portal sidebar items
        final ScaffoldState scaffold = tester.firstState(find.byType(Scaffold));
        scaffold.openDrawer();
        await tester.pump(const Duration(milliseconds: 250));

        final drawer = find.byType(Drawer);
        expect(find.descendant(of: drawer, matching: find.text('PILGRIM PORTAL')), findsOneWidget);
        expect(find.descendant(of: drawer, matching: find.text('Ghats & Crowd')), findsOneWidget);
        expect(find.descendant(of: drawer, matching: find.text('Ghat Services')), findsOneWidget);
        expect(find.descendant(of: drawer, matching: find.text('Help & SOS')), findsOneWidget);
      },
    );
  });

  testWidgets('GhatsScreen & HelpProfileScreen render cleanly on 390x844',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    await _pumpAndAssertClean(
      tester,
      _wrapShell(
        auth: _TestAuthProvider(isAuthenticated: true, user: _pilgrimUser),
        socket: _FakeSocketProvider(),
        route: AppRoute.ghats,
        child: GhatsScreen(onOpenServices: ({category, ghatId}) {}),
      ),
      interactions: () async {
        expect(find.text('All 12 Pushkar Ghats & Facilities'), findsOneWidget);
        final pushkar = find.text('Pushkar Ghat');
        final verticalScrollable = find.descendant(
          of: find.byType(GhatsScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        await tester.scrollUntilVisible(
          pushkar,
          250,
          scrollable: verticalScrollable.first,
        );
        await tester.drag(verticalScrollable.first, const Offset(0, -180));
        await tester.pump();
        await tester.tap(pushkar.first);
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('FACILITIES & SERVICES DETAILS'), findsOneWidget);
      },
    );

    await _pumpAndAssertClean(
      tester,
      _wrapShell(
        auth: _TestAuthProvider(isAuthenticated: true, user: _pilgrimUser),
        socket: _FakeSocketProvider(),
        route: AppRoute.help,
        child: HelpProfileScreen(onOpenServices: ({category, ghatId}) {}),
      ),
      interactions: () async {
        expect(find.text('24×7 Emergency & Facility Helplines'), findsOneWidget);
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 100));
      },
    );
  });

  testWidgets(
      'ServicesScreen renders all 7 categories in User Portal mode on 390x844',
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

    for (final cat in categories) {
      await _pumpAndAssertClean(
        tester,
        _wrapShell(
          auth: _TestAuthProvider(isAuthenticated: true, user: _pilgrimUser),
          socket: _FakeSocketProvider(),
          route: AppRoute.services,
          serviceCategory: cat,
          child: ServicesScreen(initialCategory: cat),
        ),
        interactions: () async {
          expect(find.text('Reset'), findsNothing);
          expect(find.text('Resolve'), findsNothing);
          expect(find.text('Dispatch'), findsNothing);

          final verticalScrollable = find.descendant(
            of: find.byType(ServicesScreen),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          );
          if (cat == 'water-supply') {
            for (final tabLabel in [
              'All 12 Ghats Water Status',
              'Bottle Recycling Bins',
              'Water Kiosks & Map',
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
            expect(find.text('CCTV'), findsNothing);
            final reportBtn = find.text('Report Missing / Found');
            expect(reportBtn, findsOneWidget);
            await tester.ensureVisible(reportBtn);
            await tester.pump();
            await tester.tap(reportBtn);
            await tester.pump(const Duration(milliseconds: 100));
          } else if (verticalScrollable.evaluate().isNotEmpty) {
            await tester.drag(
                verticalScrollable.first, const Offset(0, -450));
            await tester.pump(const Duration(milliseconds: 100));
          }
        },
      );
    }
  });
}
