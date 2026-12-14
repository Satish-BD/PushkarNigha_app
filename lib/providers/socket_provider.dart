import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../models/telemetry_models.dart';
import '../services/api_service.dart';
import '../services/high_alert_service.dart';

class EscalationNotification {
  final String id;
  final String title;
  final String ghatName;
  final String category;
  final String priority;
  final DateTime timestamp;

  const EscalationNotification({
    required this.id,
    required this.title,
    required this.ghatName,
    required this.category,
    required this.priority,
    required this.timestamp,
  });
}

class SocketProvider extends ChangeNotifier {
  final ApiService _api = ApiService();
  final HighAlertService _highAlert = HighAlertService();
  IO.Socket? _socket;
  Timer? _fallbackTimer;

  bool _connected = false;
  bool _isTeamLeadMode = false;
  List<CameraFeed> _cameras = [];
  List<AlertItem> _alerts = [];
  List<AnalyticsRecord> _analytics = [];
  AnalyticsSummary _summary = const AnalyticsSummary();
  final List<EscalationNotification> _escalations = [];
  int _serviceVersion = 0;
  int _parkingVersion = 0;
  int _advisoryVersion = 0;

  bool get connected => _connected;
  bool get isTeamLeadMode => _isTeamLeadMode;
  List<CameraFeed> get cameras => _cameras;
  List<AlertItem> get alerts => _alerts;
  List<AnalyticsRecord> get analytics => _analytics;
  AnalyticsSummary get summary => _summary;
  List<EscalationNotification> get escalations => _escalations;
  int get serviceVersion => _serviceVersion;
  int get parkingVersion => _parkingVersion;
  int get advisoryVersion => _advisoryVersion;

  List<AlertItem> get unacknowledgedUrgentAlerts {
    final list = _alerts
        .where((a) => !a.resolved && !a.acknowledged && a.isUrgentOrCritical)
        .toList();
    list.sort((a, b) {
      final ad = a.effectiveAckDeadline;
      final bd = b.effectiveAckDeadline;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });
    return list;
  }

  bool _isServerlessUrl(String url) => url.contains('.vercel.app');

  void connect({bool isTeamLead = false}) {
    disconnect();
    _isTeamLeadMode = isTeamLead;
    _highAlert.loadSilencedIds();
    final url = _api.baseUrl;
    if (!_isServerlessUrl(url)) {
      _socket = IO.io(
        url,
        IO.OptionBuilder()
            .setTransports(['websocket', 'polling'])
            .enableAutoConnect()
            .enableReconnection()
            .build(),
      );

      _socket!.onConnect((_) {
        _connected = true;
        notifyListeners();
        fetchData();
      });

      _socket!.onDisconnect((_) {
        _connected = false;
        notifyListeners();
      });

      _socket!.on('analytics_update', (data) {
        if (!_isTeamLeadMode) fetchData();
      });

      _socket!.on('alert_trigger', (data) {
        if (data is Map<String, dynamic>) {
          _upsertAlert(AlertItem.fromJson(data));
          notifyListeners();
        } else {
          fetchData();
        }
      });

      _socket!.on('alert_updated', (data) {
        if (data is Map<String, dynamic>) {
          final updated = AlertItem.fromJson(data);
          if (updated.resolved) {
            _alerts.removeWhere((a) => a.id == updated.id);
          } else {
            _upsertAlert(updated);
          }
          notifyListeners();
        } else {
          fetchData();
        }
      });

      _socket!.on('alert_resolved', (data) {
        final resolvedId = (data is Map) ? data['id']?.toString() : null;
        if (resolvedId != null) {
          _alerts.removeWhere((a) => a.id == resolvedId);
          notifyListeners();
        } else {
          fetchData();
        }
      });

      _socket!.on('services_updated', (_) {
        _serviceVersion++;
        notifyListeners();
      });

      _socket!.on('parking_updated', (_) {
        _parkingVersion++;
        notifyListeners();
      });

      _socket!.on('advisories_updated', (_) {
        _advisoryVersion++;
        notifyListeners();
      });

      _socket!.on('service_escalation', (data) {
        if (data is Map) {
          _escalations.insert(
            0,
            EscalationNotification(
              id: data['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
              title: data['title']?.toString() ?? 'Urgent Service Escalation',
              ghatName: data['ghatName']?.toString() ?? 'Ghat Sector',
              category: data['category']?.toString() ?? 'service',
              priority: data['priority']?.toString() ?? 'urgent',
              timestamp: DateTime.now(),
            ),
          );
          notifyListeners();
        }
      });
    }

    fetchData();
    _fallbackTimer?.cancel();
    final intervalSec = _isTeamLeadMode
        ? 10
        : (_isServerlessUrl(url) ? 15 : 30);
    _fallbackTimer = Timer.periodic(
      Duration(seconds: intervalSec),
      (_) {
        fetchData();
      },
    );
  }

  void _upsertAlert(AlertItem item) {
    if (item.id.isEmpty) {
      _alerts = [item, ..._alerts];
      return;
    }
    final idx = _alerts.indexWhere((a) => a.id == item.id);
    if (idx >= 0) {
      final copy = List<AlertItem>.from(_alerts);
      copy[idx] = item;
      _alerts = copy;
    } else {
      _alerts = [item, ..._alerts];
    }
  }

  Future<void> fetchData() async {
    try {
      if (_isTeamLeadMode) {
        final alertRes = await _api.get('/api/alerts', query: {'resolved': 'false'});
        if (alertRes['alerts'] is List) {
          _alerts = (alertRes['alerts'] as List)
              .whereType<Map<String, dynamic>>()
              .map(AlertItem.fromJson)
              .toList();
        }
        if (_isServerlessUrl(_api.baseUrl)) {
          _connected = true;
        }
        notifyListeners();
        return;
      }

      final results = await Future.wait([
        _api.get('/api/cameras'),
        _api.get('/api/analytics', query: {'limit': 20}),
        _api.get('/api/alerts', query: {'resolved': 'false'}),
      ]);

      final camRes = results[0];
      if (camRes['cameras'] is List) {
        _cameras = (camRes['cameras'] as List)
            .whereType<Map<String, dynamic>>()
            .map(CameraFeed.fromJson)
            .toList();
      }

      final anaRes = results[1];
      if (anaRes['summary'] is Map<String, dynamic>) {
        _summary = AnalyticsSummary.fromJson(anaRes['summary'] as Map<String, dynamic>);
      }
      final rawList = anaRes['history'] ?? anaRes['analytics'];
      if (rawList is List) {
        _analytics = rawList
            .whereType<Map<String, dynamic>>()
            .map(AnalyticsRecord.fromJson)
            .toList();
      }

      final alertRes = results[2];
      if (alertRes['alerts'] is List) {
        _alerts = (alertRes['alerts'] as List)
            .whereType<Map<String, dynamic>>()
            .map(AlertItem.fromJson)
            .toList();
      }

      if (_isServerlessUrl(_api.baseUrl)) {
        _connected = true;
      }
      notifyListeners();
    } catch (_) {
      if (_isServerlessUrl(_api.baseUrl)) {
        _connected = false;
        notifyListeners();
      }
    }
  }

  Future<bool> acknowledgeAlert(String id) async {
    await _highAlert.silenceAlert(id);
    if (unacknowledgedUrgentAlerts.where((a) => a.id != id).isEmpty) {
      await _highAlert.stopAlert();
    }
    try {
      final res = await _api.patch('/api/alerts', data: {'id': id, 'action': 'ack'});
      if (res['success'] == true) {
        if (res['alert'] is Map<String, dynamic>) {
          _upsertAlert(AlertItem.fromJson(res['alert'] as Map<String, dynamic>));
        } else {
          _alerts = _alerts
              .map((a) => a.id == id
                  ? a.copyWith(
                      acknowledged: true,
                      acknowledgedAt: DateTime.now().toIso8601String(),
                    )
                  : a)
              .toList();
        }
        notifyListeners();
        return true;
      }
    } catch (_) {}
    notifyListeners();
    return false;
  }

  Future<bool> resolveAlert(String id) async {
    await _highAlert.silenceAlert(id);
    if (unacknowledgedUrgentAlerts.where((a) => a.id != id).isEmpty) {
      await _highAlert.stopAlert();
    }
    try {
      final res = await _api.patch(
        '/api/alerts',
        data: {'id': id, 'action': 'resolve', 'resolved': true},
      );
      if (res['success'] == true) {
        _alerts.removeWhere((a) => a.id == id);
        notifyListeners();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> createFieldAlert({
    required String title,
    required String message,
    required String priority,
    String? location,
    String? ghatId,
    String? serviceCategory,
  }) async {
    try {
      final sev = priority == 'urgent'
          ? 'CRITICAL'
          : priority == 'high'
              ? 'HIGH'
              : 'MEDIUM';
      final res = await _api.post('/api/alerts', data: {
        'title': title,
        'message': message,
        'priority': priority,
        'severity': sev,
        if (location != null && location.trim().isNotEmpty) 'location': location.trim(),
        if (ghatId != null && ghatId.isNotEmpty) 'ghatId': ghatId,
        if (serviceCategory != null && serviceCategory.isNotEmpty) 'serviceCategory': serviceCategory,
      });
      if (res['success'] == true) {
        if (res['alert'] is Map<String, dynamic>) {
          _upsertAlert(AlertItem.fromJson(res['alert'] as Map<String, dynamic>));
          notifyListeners();
        } else {
          await fetchData();
        }
        return true;
      }
    } catch (_) {}
    return false;
  }

  void clearEscalations() {
    _escalations.clear();
    notifyListeners();
  }

  void disconnect() {
    _fallbackTimer?.cancel();
    _socket?.dispose();
    _socket = null;
    _connected = false;
  }

  @override
  void dispose() {
    disconnect();
    super.dispose();
  }
}
