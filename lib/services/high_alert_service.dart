import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HighAlertService {
  static final HighAlertService _instance = HighAlertService._internal();
  factory HighAlertService() => _instance;
  HighAlertService._internal();

  static const MethodChannel _channel = MethodChannel('pushkara/high_alert');
  static const String _prefSilencedIds = 'pushkara_silenced_alert_ids';

  final Set<String> _silencedAlertIds = <String>{};
  bool _silencedLoaded = false;
  bool _isAlertActive = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  bool get isAlertActive => _isAlertActive;

  Future<void> loadSilencedIds() async {
    if (_silencedLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_prefSilencedIds) ?? const <String>[];
      _silencedAlertIds
        ..clear()
        ..addAll(list);
      _silencedLoaded = true;
    } catch (_) {}
  }

  bool isSilenced(String id) => id.isNotEmpty && _silencedAlertIds.contains(id);

  Future<void> silenceAlert(String id) async {
    if (id.isEmpty) return;
    await loadSilencedIds();
    _silencedAlertIds.add(id);
    if (_silencedAlertIds.length > 100) {
      final trimmed = _silencedAlertIds.skip(_silencedAlertIds.length - 100).toList();
      _silencedAlertIds
        ..clear()
        ..addAll(trimmed);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefSilencedIds, _silencedAlertIds.toList());
    } catch (_) {}
  }

  Future<void> clearSilenced() async {
    _silencedAlertIds.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefSilencedIds);
    } catch (_) {}
  }

  Future<({bool notifications, bool fullScreenIntent})> requestPermissions() async {
    if (!_isAndroid) {
      return (notifications: true, fullScreenIntent: true);
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('requestPermissions');
      return (
        notifications: res?['notifications'] == true,
        fullScreenIntent: res?['fullScreenIntent'] == true,
      );
    } catch (_) {
      return (notifications: true, fullScreenIntent: true);
    }
  }

  Future<void> openFullScreenIntentSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('openFullScreenIntentSettings');
    } catch (_) {}
  }

  Future<void> showHighAlert({
    required String id,
    required String title,
    required String body,
    String ghat = '',
    bool playAlarm = true,
    bool vibrate = true,
  }) async {
    _isAlertActive = true;
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('showHighAlert', {
        'id': id,
        'title': title,
        'body': body,
        'ghat': ghat,
        'playAlarm': playAlarm,
        'vibrate': vibrate,
      });
    } catch (_) {}
  }

  Future<void> stopAlert() async {
    _isAlertActive = false;
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('stopAlert');
    } catch (_) {}
  }
}
