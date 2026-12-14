import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ghat_data.dart';
import '../models/telemetry_models.dart';
import '../services/api_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _api = ApiService();

  static const String _prefSavedContact = 'pushkara_saved_contact';
  static const String _prefSavedEmail = 'pushkara_saved_email';
  static const String _prefRememberMe = 'pushkara_remember_me';

  bool _isLoading = true;
  bool _isAuthenticated = false;
  bool _requirePasswordChange = false;
  AppUser? _user;
  String? _error;

  // Email OTP flow state
  bool _otpSent = false;
  String? _pendingContact;
  String? _pendingName;
  String? _pendingOtpToken;
  DateTime? _otpExpiresAt;
  int _resendCooldownSeconds = 0;
  Timer? _resendTimer;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _isAuthenticated;
  bool get requirePasswordChange => _requirePasswordChange;
  AppUser? get user => _user;
  String? get error => _error;
  bool get isPilgrim => _user?.isPilgrim ?? true;
  bool get isAdmin => _user?.isAdmin ?? false;
  bool get isTeamLead => _user?.isTeamLead ?? false;
  bool get isSupervisor => _user?.isSupervisor ?? false;
  bool get canManageTeamLeads => _user?.canManageTeamLeads ?? false;

  bool get otpSent => _otpSent;
  String? get pendingContact => _pendingContact;
  String? get pendingName => _pendingName;
  DateTime? get otpExpiresAt => _otpExpiresAt;
  int get resendCooldownSeconds => _resendCooldownSeconds;

  /// User portal always has access to all 12 ghats and all facilities.
  String? get userGhatScope {
    if (_user == null || _user!.isPilgrim || _user!.isAdmin) return null;
    final ghat = _user!.assignedGhat?.trim();
    if (ghat == null || ghat.isEmpty || ghat.toLowerCase() == 'all') {
      return kMonitoredGhats.first.id;
    }
    return ghat;
  }

  String? get userServiceScope {
    if (_user == null ||
        _user!.isPilgrim ||
        _user!.isAdmin ||
        _user!.isSupervisor) {
      return null;
    }
    final svc = _user!.assignedService?.trim();
    if (svc == null || svc.isEmpty || svc.toLowerCase() == 'all') return null;
    return svc;
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    super.dispose();
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<String?> getSavedContact() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefRememberMe) != true) return null;
    final saved = prefs.getString(_prefSavedContact) ??
        prefs.getString(_prefSavedEmail);
    if (saved == null || saved.trim().isEmpty || !isValidEmail(saved)) {
      return null;
    }
    return saved;
  }

  Future<String?> getSavedEmail() => getSavedContact();

  static bool isValidEmail(String input) {
    final trimmed = input.trim();
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
  }

  String get maskedPendingContact {
    final c = _pendingContact ?? '';
    if (c.isEmpty) return '';
    final parts = c.split('@');
    if (parts.length == 2 && parts[0].length > 2) {
      return '${parts[0].substring(0, 2)}***@${parts[1]}';
    }
    return c;
  }

  void _startCooldown() {
    _resendTimer?.cancel();
    _resendCooldownSeconds = 30;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCooldownSeconds <= 1) {
        timer.cancel();
        _resendCooldownSeconds = 0;
      } else {
        _resendCooldownSeconds--;
      }
      notifyListeners();
    });
  }

  void resetOtpFlow() {
    _resendTimer?.cancel();
    _otpSent = false;
    _pendingContact = null;
    _pendingName = null;
    _pendingOtpToken = null;
    _otpExpiresAt = null;
    _resendCooldownSeconds = 0;
    _error = null;
    notifyListeners();
  }

  Future<bool> requestOtp(
    String emailInput, {
    required String name,
  }) async {
    _error = null;
    final rawEmail = emailInput.trim();
    final cleanName = name.trim();

    if (rawEmail.isEmpty || !isValidEmail(rawEmail)) {
      _error = 'Please enter a valid email address (e.g. name@gmail.com).';
      notifyListeners();
      return false;
    }

    if (cleanName.isEmpty) {
      _error = 'Please enter your full name.';
      notifyListeners();
      return false;
    }

    final normalizedEmail = rawEmail.toLowerCase();
    try {
      final res = await _api.post(
        '/api/auth/pilgrim-otp/request',
        data: {
          'email': normalizedEmail,
          'name': cleanName,
        },
      );

      final otpToken = res['otpToken']?.toString();
      if (res['success'] != true || otpToken == null || otpToken.isEmpty) {
        if (res['_statusCode'] == 404) {
          _error =
              'Email OTP service is not deployed on server yet (404). Approve/redeploy PushkarNigha_WEB on Vercel or run local backend.';
        } else {
          _error = res['error']?.toString() ??
              'Failed to send verification code to your email. Please try again.';
        }
        notifyListeners();
        return false;
      }

      _pendingContact = normalizedEmail;
      _pendingName = cleanName;
      _pendingOtpToken = otpToken;
      _otpExpiresAt = DateTime.now().add(const Duration(minutes: 5));
      _otpSent = true;
      _startCooldown();
      notifyListeners();
      return true;
    } on DioException {
      _error =
          'Unable to reach server to send OTP email. Check your internet connection and try again.';
      notifyListeners();
      return false;
    } catch (_) {
      _error = 'Something went wrong while sending OTP email. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> verifyOtp(
    String otpInput, {
    required String name,
    bool rememberMe = true,
  }) async {
    _error = null;
    final code = otpInput.trim();
    final cleanName = name.trim();
    final effectiveName =
        cleanName.isNotEmpty ? cleanName : (_pendingName?.trim() ?? '');

    if (!_otpSent || _pendingContact == null || _pendingOtpToken == null) {
      _error = 'Please request an OTP first.';
      notifyListeners();
      return false;
    }
    if (effectiveName.isEmpty) {
      _error = 'Please enter your full name.';
      notifyListeners();
      return false;
    }
    if (code.length != 6 || !RegExp(r'^\d{6}$').hasMatch(code)) {
      _error = 'Enter the 6-digit OTP sent to your email.';
      notifyListeners();
      return false;
    }
    if (_otpExpiresAt != null && DateTime.now().isAfter(_otpExpiresAt!)) {
      _error = 'This OTP has expired. Please tap Resend OTP.';
      notifyListeners();
      return false;
    }

    try {
      final res = await _api.post(
        '/api/auth/pilgrim-otp/verify',
        data: {
          'email': _pendingContact,
          'otp': code,
          'otpToken': _pendingOtpToken,
          'name': effectiveName,
        },
      );

      if (res['success'] != true) {
        _error = res['error']?.toString() ??
            'Invalid OTP. Please check your email and try again.';
        notifyListeners();
        return false;
      }

      final token = res['token']?.toString();
      if (token != null && token.isNotEmpty) {
        await _api.setAuthToken(token, persist: rememberMe);
      }

      final rawUser = res['user'];
      if (rawUser is Map<String, dynamic>) {
        _user = AppUser.fromJson(rawUser);
      } else {
        _user = AppUser(
          id: 'pilgrim-${DateTime.now().millisecondsSinceEpoch}',
          name: effectiveName,
          email: _pendingContact!,
          role: 'pilgrim',
          assignedDistrict: 'All Districts',
          assignedGhat: 'all',
          assignedService: 'all',
          approved: true,
          passwordChanged: true,
          lastLogin: DateTime.now().toIso8601String(),
        );
      }

      _isAuthenticated = true;
      _requirePasswordChange = false;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefRememberMe, rememberMe);
      if (rememberMe) {
        await prefs.setString(_prefSavedContact, _pendingContact!);
        await _persistUserPrefs(_user!);
      } else {
        await _clearPrefs();
      }

      _resendTimer?.cancel();
      _otpSent = false;
      _pendingOtpToken = null;
      _otpExpiresAt = null;
      _resendCooldownSeconds = 0;
      notifyListeners();
      return true;
    } on DioException {
      _error =
          'Unable to reach server to verify OTP. Check your internet connection and try again.';
      notifyListeners();
      return false;
    } catch (_) {
      _error = 'Something went wrong while verifying OTP. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<void> checkSession() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _api.init();
      final prefs = await SharedPreferences.getInstance();
      final wasAuth = prefs.getBool('pushkara_is_auth') ?? false;
      final remember = prefs.getBool(_prefRememberMe) ?? false;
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

      _restoreFromPrefs(prefs);
    } catch (_) {
      _isAuthenticated = false;
      _requirePasswordChange = false;
      _user = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _api.clearCookies();
    await _clearPrefs();
    resetOtpFlow();
    _isAuthenticated = false;
    _requirePasswordChange = false;
    _error = null;
    _user = null;
    notifyListeners();
  }

  Future<void> markPasswordChanged() async {
    _requirePasswordChange = false;
    notifyListeners();
  }

  Future<void> _persistUserPrefs(AppUser u) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pushkara_is_auth', true);
    await prefs.setString('pushkara_user_id', u.id);
    await prefs.setString('pushkara_user_name', u.name);
    await prefs.setString('pushkara_user_role', 'pilgrim');
    await prefs.setString('pushkara_user_email', u.email);
    await prefs.setString('pushkara_user_phone', u.phone ?? '');
    await prefs.setString('pushkara_user_district', u.assignedDistrict ?? '');
    await prefs.setString('pushkara_user_ghat', u.assignedGhat ?? 'all');
    await prefs.setString('pushkara_user_service', u.assignedService ?? 'all');
    await prefs.setBool('pushkara_user_pw_changed', true);
  }

  void _restoreFromPrefs(SharedPreferences prefs) {
    _isAuthenticated = true;
    _requirePasswordChange = false;
    final phone = prefs.getString('pushkara_user_phone');
    _user = AppUser(
      id: prefs.getString('pushkara_user_id') ?? 'pilgrim-local',
      name: prefs.getString('pushkara_user_name') ?? 'Pilgrim',
      email: prefs.getString('pushkara_user_email') ?? '',
      phone: (phone != null && phone.isNotEmpty) ? phone : null,
      role: 'pilgrim',
      assignedDistrict: prefs.getString('pushkara_user_district') ?? 'All Districts',
      assignedGhat: 'all',
      assignedService: 'all',
      passwordChanged: true,
    );
  }

  Future<void> _clearPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefSavedContact);
    await prefs.remove(_prefSavedEmail);
    await prefs.remove(_prefRememberMe);
    await prefs.remove('pushkara_is_auth');
    await prefs.remove('pushkara_user_id');
    await prefs.remove('pushkara_user_name');
    await prefs.remove('pushkara_user_role');
    await prefs.remove('pushkara_user_email');
    await prefs.remove('pushkara_user_phone');
    await prefs.remove('pushkara_user_district');
    await prefs.remove('pushkara_user_ghat');
    await prefs.remove('pushkara_user_service');
    await prefs.remove('pushkara_user_pw_changed');
  }
}
