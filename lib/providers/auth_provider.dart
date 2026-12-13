import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ghat_data.dart';
import '../models/telemetry_models.dart';
import '../services/api_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _api = ApiService();

  static const String _prefSavedEmail = 'pushkara_saved_email';
  static const String _prefRememberMe = 'pushkara_remember_me';

  bool _isLoading = true;
  bool _isAuthenticated = false;
  bool _requirePasswordChange = false;
  AppUser? _user;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _isAuthenticated;
  bool get requirePasswordChange => _requirePasswordChange;
  AppUser? get user => _user;
  String? get error => _error;
  bool get isAdmin => _user?.isAdmin ?? false;
  bool get isTeamLead => _user?.isTeamLead ?? false;
  bool get isSupervisor => _user?.isSupervisor ?? false;
  bool get canManageTeamLeads => _user?.canManageTeamLeads ?? false;

  /// Mirrors lib/ghat-access.ts getUserGhatScope(): only admin sees all ghats
  String? get userGhatScope {
    if (_user == null) return null;
    if (_user!.isAdmin) return null;
    final ghat = _user!.assignedGhat?.trim();
    if (ghat == null || ghat.isEmpty || ghat.toLowerCase() == 'all') {
      return kMonitoredGhats.first.id;
    }
    return ghat;
  }

  String? get userServiceScope {
    if (_user == null) return null;
    if (_user!.isAdmin || _user!.isSupervisor) return null;
    final svc = _user!.assignedService?.trim();
    if (svc == null || svc.isEmpty || svc.toLowerCase() == 'all') return null;
    return svc;
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<String?> getSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefRememberMe) == false) return null;
    return prefs.getString(_prefSavedEmail);
  }

  Future<void> checkSession() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _api.init();
      final prefs = await SharedPreferences.getInstance();
      final wasAuth = prefs.getBool('pushkara_is_auth') ?? false;
      final remember = prefs.getBool(_prefRememberMe) ?? true;
      if (!wasAuth || !remember) {
        if (!remember && wasAuth) {
          await _api.clearCookies();
          await _clearPrefs();
        }
        _isAuthenticated = false;
        _requirePasswordChange = false;
        _user = null;
        _isLoading = false;
        notifyListeners();
        return;
      }

      final res = await _api.get('/api/auth/me');
      if (res['success'] == true && res['user'] is Map<String, dynamic>) {
        _user = AppUser.fromJson(res['user'] as Map<String, dynamic>);
        _isAuthenticated = true;
        _requirePasswordChange = !(_user!.passwordChanged);
        await _persistUserPrefs(_user!);
      } else {
        final status = res['_statusCode'] as int?;
        // Clear session if server rejects (401/403/404); only fallback offline on network/5xx
        if (status != null && status >= 400 && status < 500) {
          await _api.clearCookies();
          await _clearPrefs();
          _isAuthenticated = false;
          _requirePasswordChange = false;
          _user = null;
        } else {
          _restoreFromPrefs(prefs);
        }
      }
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool(_prefRememberMe) ?? true;
      if (remember && prefs.getBool('pushkara_is_auth') == true) {
        _restoreFromPrefs(prefs);
      } else {
        _isAuthenticated = false;
        _requirePasswordChange = false;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> login(String email, String password, {bool rememberMe = true}) async {
    _error = null;
    notifyListeners();
    final trimmedEmail = email.trim();
    try {
      final res = await _api.post('/api/auth/login', data: {
        'email': trimmedEmail,
        'password': password,
      });
      if (res['success'] == true && res['user'] is Map<String, dynamic>) {
        final userJson = Map<String, dynamic>.from(res['user'] as Map<String, dynamic>);
        // /api/auth/login omits user.passwordChanged and instead returns requirePasswordChange
        if (!userJson.containsKey('passwordChanged') && res.containsKey('requirePasswordChange')) {
          userJson['passwordChanged'] = res['requirePasswordChange'] != true;
        }
        _user = AppUser.fromJson(userJson);
        _isAuthenticated = true;
        _requirePasswordChange = res['requirePasswordChange'] == true;
        final token = res['token']?.toString();
        if (token != null && token.isNotEmpty) {
          await _api.setAuthToken(token, persist: rememberMe);
        }

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefRememberMe, rememberMe);
        if (rememberMe) {
          await prefs.setString(_prefSavedEmail, trimmedEmail);
          await _persistUserPrefs(_user!);
        } else {
          await prefs.remove(_prefSavedEmail);
          await _clearPrefs();
        }
        notifyListeners();
        return true;
      }
      _error = res['error']?.toString() ?? res['message']?.toString() ?? 'Authentication failed. Unauthorized access.';
      notifyListeners();
      return false;
    } catch (_) {
      _error = 'Cannot reach server (${_api.baseUrl}). Check connection & server URL.';
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await _api.post('/api/auth/logout');
    } catch (_) {}
    await _api.clearCookies();
    await _clearPrefs();
    _isAuthenticated = false;
    _requirePasswordChange = false;
    _error = null;
    _user = null;
    notifyListeners();
  }

  Future<void> markPasswordChanged() async {
    _requirePasswordChange = false;
    if (_user != null) {
      _user = AppUser(
        id: _user!.id,
        name: _user!.name,
        email: _user!.email,
        role: _user!.role,
        assignedDistrict: _user!.assignedDistrict,
        assignedGhat: _user!.assignedGhat,
        assignedService: _user!.assignedService,
        approved: _user!.approved,
        passwordChanged: true,
        createdAt: _user!.createdAt,
        lastLogin: _user!.lastLogin,
      );
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('pushkara_is_auth') == true) {
        await prefs.setBool('pushkara_user_pw_changed', true);
      }
    }
    notifyListeners();
  }

  Future<void> _persistUserPrefs(AppUser u) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pushkara_is_auth', true);
    await prefs.setString('pushkara_user_id', u.id);
    await prefs.setString('pushkara_user_name', u.name);
    await prefs.setString('pushkara_user_role', u.role);
    await prefs.setString('pushkara_user_email', u.email);
    await prefs.setString('pushkara_user_district', u.assignedDistrict ?? '');
    await prefs.setString('pushkara_user_ghat', u.assignedGhat ?? '');
    await prefs.setString('pushkara_user_service', u.assignedService ?? '');
    await prefs.setBool('pushkara_user_pw_changed', u.passwordChanged);
  }

  void _restoreFromPrefs(SharedPreferences prefs) {
    _isAuthenticated = true;
    final pwChanged = prefs.getBool('pushkara_user_pw_changed') ?? true;
    _requirePasswordChange = !pwChanged;
    _user = AppUser(
      id: prefs.getString('pushkara_user_id') ?? '',
      name: prefs.getString('pushkara_user_name') ?? 'Operator',
      email: prefs.getString('pushkara_user_email') ?? '',
      role: prefs.getString('pushkara_user_role') ?? 'operator',
      assignedDistrict: prefs.getString('pushkara_user_district'),
      assignedGhat: prefs.getString('pushkara_user_ghat'),
      assignedService: prefs.getString('pushkara_user_service'),
      passwordChanged: pwChanged,
    );
  }

  Future<void> _clearPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pushkara_is_auth');
    await prefs.remove('pushkara_user_id');
    await prefs.remove('pushkara_user_name');
    await prefs.remove('pushkara_user_email');
    await prefs.remove('pushkara_user_role');
    await prefs.remove('pushkara_user_district');
    await prefs.remove('pushkara_user_ghat');
    await prefs.remove('pushkara_user_service');
    await prefs.remove('pushkara_user_pw_changed');
  }
}
