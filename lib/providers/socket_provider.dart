import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../models/telemetry_models.dart';
import '../services/api_service.dart';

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
  IO.Socket? _socket;
  Timer? _fallbackTimer;

  bool _connected = false;
  List<CameraFeed> _cameras = [];
  List<AlertItem> _alerts = [];
  List<AnalyticsRecord> _analytics = [];
  AnalyticsSummary _summary = const AnalyticsSummary();
  final List<EscalationNotification> _escalations = [];
  int _serviceVersion = 0;
  int _parkingVersion = 0;

  bool get connected => _connected;
  List<CameraFeed> get cameras => _cameras;
  List<AlertItem> get alerts => _alerts;
  List<AnalyticsRecord> get analytics => _analytics;
  AnalyticsSummary get summary => _summary;
  List<EscalationNotification> get escalations => _escalations;
  int get serviceVersion => _serviceVersion;
  int get parkingVersion => _parkingVersion;

  bool _isServerlessUrl(String url) => url.contains('.vercel.app');

  void connect() {
    disconnect();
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
        fetchData();
      });

      _socket!.on('alert_trigger', (data) {
        if (data is Map<String, dynamic>) {
          _alerts = [AlertItem.fromJson(data), ..._alerts];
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
    _fallbackTimer = Timer.periodic(
      Duration(seconds: _isServerlessUrl(url) ? 15 : 30),
      (_) {
        fetchData();
      },
    );
  }

  Future<void> fetchData() async {
    try {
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

  Future<bool> resolveAlert(String id) async {
    try {
      final res = await _api.put('/api/alerts', data: {'id': id, 'resolved': true});
      if (res['success'] == true) {
        _alerts.removeWhere((a) => a.id == id);
        notifyListeners();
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
