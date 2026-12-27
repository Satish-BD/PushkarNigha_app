import 'dart:io';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  static const String _prefServerUrl = 'pushkara_server_url';
  static const String _prefAuthToken = 'pushkara_auth_token';
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String vercelProductionUrl = 'https://pushkara-nigha-snowy.vercel.app';
  static String get defaultBaseUrl => _envBaseUrl.isNotEmpty
      ? _envBaseUrl
      : vercelProductionUrl;

  static const List<String> _legacyLocalUrls = [
    'http://localhost:3000',
    'http://192.168.29.241:3000',
    'http://10.0.2.2:3000',
  ];

  static const List<String> _fallbackUrls = [
    vercelProductionUrl,
    'http://localhost:3000',
    'http://192.168.29.241:3000',
    'http://10.0.2.2:3000',
  ];

  late Dio _dio;
  PersistCookieJar? _cookieJar;
  String _baseUrl = defaultBaseUrl;
  String? _authToken;
  bool _initialized = false;

  String get baseUrl => _baseUrl;

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_prefServerUrl);
    if (savedUrl != null &&
        _envBaseUrl.isEmpty &&
        _legacyLocalUrls.contains(savedUrl)) {
      _baseUrl = defaultBaseUrl;
      await prefs.setString(_prefServerUrl, _baseUrl);
    } else {
      _baseUrl = savedUrl ?? defaultBaseUrl;
    }
    _authToken = prefs.getString(_prefAuthToken);

    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Content-Type': 'application/json'},
        extra: kIsWeb ? {'withCredentials': true} : null,
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    if (!kIsWeb) {
      final appDocDir = await getApplicationDocumentsDirectory();
      final cookiePath = '${appDocDir.path}/.cookies';
      await Directory(cookiePath).create(recursive: true);
      _cookieJar = PersistCookieJar(storage: FileStorage(cookiePath));
      _dio.interceptors.add(CookieManager(_cookieJar!));
    }
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _authToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
    _initialized = true;
  }

  Future<bool> _tryFallbackUrl() async {
    if (kIsWeb) return false;
    final probeDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 2),
        receiveTimeout: const Duration(seconds: 2),
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    for (final candidate in _fallbackUrls) {
      if (candidate == _baseUrl) continue;
      try {
        final res = await probeDio.get('$candidate/api/state');
        if ((res.statusCode ?? 500) < 500) {
          await setBaseUrl(candidate);
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  Future<bool> _tryUpdatedServerFallback() async {
    if (kIsWeb || _baseUrl != vercelProductionUrl) return false;
    final probeDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(milliseconds: 1500),
        receiveTimeout: const Duration(milliseconds: 1500),
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    for (final candidate in _fallbackUrls) {
      if (candidate == _baseUrl) continue;
      try {
        final res = await probeDio.get('$candidate/api/advisories');
        if (res.statusCode == 200) {
          await setBaseUrl(candidate);
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  Future<Response> _withFallback(
    Future<Response> Function() fn, {
    bool fallbackOn404 = false,
  }) async {
    try {
      final res = await fn();
      if (fallbackOn404 &&
          res.statusCode == 404 &&
          await _tryUpdatedServerFallback()) {
        return await fn();
      }
      return res;
    } on DioException catch (e) {
      final isNetErr = e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.unknown;
      if (isNetErr && await _tryFallbackUrl()) {
        return await fn();
      }
      rethrow;
    }
  }

  Future<void> setBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    _baseUrl = cleaned;
    _dio.options.baseUrl = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefServerUrl, cleaned);
  }

  Future<void> setAuthToken(String? token, {bool persist = true}) async {
    final cleaned = token?.trim();
    _authToken = (cleaned != null && cleaned.isNotEmpty) ? cleaned : null;
    final prefs = await SharedPreferences.getInstance();
    if (_authToken != null && persist) {
      await prefs.setString(_prefAuthToken, _authToken!);
    } else {
      await prefs.remove(_prefAuthToken);
    }
  }

  Future<void> clearCookies() async {
    await _cookieJar?.deleteAll();
    _authToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefAuthToken);
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) async {
    await init();
    final res = await _withFallback(
      () => _dio.get(path, queryParameters: query),
      fallbackOn404: path.startsWith('/api/advisories'),
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> post(String path, {dynamic data}) async {
    await init();
    final res = await _withFallback(
      () => _dio.post(path, data: data),
      fallbackOn404: path.startsWith('/api/auth/pilgrim-otp'),
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> patch(String path, {dynamic data}) async {
    await init();
    final res = await _withFallback(() => _dio.patch(path, data: data));
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> put(String path, {dynamic data}) async {
    await init();
    final res = await _withFallback(() => _dio.put(path, data: data));
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> delete(String path, {dynamic data}) async {
    await init();
    final res = await _withFallback(() => _dio.delete(path, data: data));
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> uploadFile(
    String path, {
    required String filePath,
    required String fileName,
    Map<String, dynamic>? fields,
    void Function(int sent, int total)? onProgress,
  }) async {
    await init();
    final formData = FormData.fromMap({
      if (fields != null) ...fields,
      'file': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    final res = await _dio.post(
      path,
      data: formData,
      onSendProgress: onProgress,
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> uploadBytes(
    String path, {
    required List<int> bytes,
    required String fileName,
    String? contentType,
    Map<String, dynamic>? fields,
    void Function(int sent, int total)? onProgress,
  }) async {
    await init();
    final formData = FormData.fromMap({
      if (fields != null) ...fields,
      'file': MultipartFile.fromBytes(
        bytes,
        filename: fileName,
        contentType: contentType != null ? DioMediaType.parse(contentType) : null,
      ),
    });
    final res = await _dio.post(
      path,
      data: formData,
      onSendProgress: onProgress,
    );
    return _unwrap(res);
  }

  Map<String, dynamic> _unwrap(Response res) {
    final status = res.statusCode ?? 500;
    if (res.data is Map<String, dynamic>) {
      final map = Map<String, dynamic>.from(res.data as Map<String, dynamic>);
      map['_statusCode'] = status;
      return map;
    }
    return {
      '_statusCode': status,
      'success': status >= 200 && status < 300,
      'data': res.data,
    };
  }
}
