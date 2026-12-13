class AppUser {
  final String id;
  final String name;
  final String email;
  final String role; // admin | supervisor
  final String? assignedDistrict;
  final String? assignedGhat;
  final bool approved;
  final bool passwordChanged;
  final String? createdAt;
  final String? lastLogin;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.assignedDistrict,
    this.assignedGhat,
    this.approved = true,
    this.passwordChanged = true,
    this.createdAt,
    this.lastLogin,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Operator',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'supervisor',
      assignedDistrict: json['assignedDistrict']?.toString(),
      assignedGhat: json['assignedGhat']?.toString(),
      approved: json['approved'] ?? true,
      passwordChanged: json['passwordChanged'] ?? true,
      createdAt: json['createdAt']?.toString(),
      lastLogin: (json['loginLogs'] is List &&
              (json['loginLogs'] as List).isNotEmpty &&
              (json['loginLogs'] as List).first is Map)
          ? ((json['loginLogs'] as List).first as Map)['loginTime']?.toString()
          : null,
    );
  }
}

class CameraFeed {
  final String id;
  final String cameraId;
  final String name;
  final String location;
  final String? rtspUrl;
  final String status;
  final String updatedAt;
  final int peopleCount;
  final int uniquePeople;
  final double riskScore;
  final String density;
  final double densityValue;
  final int male;
  final int female;
  final int unknown;

  const CameraFeed({
    required this.id,
    required this.cameraId,
    required this.name,
    required this.location,
    this.rtspUrl,
    required this.status,
    required this.updatedAt,
    required this.peopleCount,
    required this.uniquePeople,
    required this.riskScore,
    required this.density,
    this.densityValue = 0.0,
    required this.male,
    required this.female,
    required this.unknown,
  });

  factory CameraFeed.fromJson(Map<String, dynamic> json) {
    final gender = json['genderBreakdown'] as Map<String, dynamic>? ?? {};
    final rawDensity = json['density'];
    final densityValue = rawDensity is num ? rawDensity.toDouble() : double.tryParse(rawDensity?.toString() ?? '') ?? 0.0;
    final densityLabel = rawDensity is num || double.tryParse(rawDensity?.toString() ?? '') != null
        ? (densityValue < 0.25 ? 'LOW' : densityValue < 0.5 ? 'MODERATE' : densityValue < 0.75 ? 'ELEVATED' : 'CRITICAL')
        : rawDensity?.toString().toUpperCase() ?? 'LOW';
    return CameraFeed(
      id: json['id']?.toString() ?? '',
      cameraId: json['cameraId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      rtspUrl: json['rtspUrl']?.toString(),
      status: json['status']?.toString() ?? 'active',
      updatedAt: json['updatedAt']?.toString() ?? '',
      peopleCount: (json['peopleCount'] as num?)?.toInt() ?? 0,
      uniquePeople: (json['uniquePeople'] as num?)?.toInt() ?? 0,
      riskScore: (json['riskScore'] as num?)?.toDouble() ?? 0.0,
      density: densityLabel,
      densityValue: densityValue,
      male: (gender['male'] as num?)?.toInt() ?? 0,
      female: (gender['female'] as num?)?.toInt() ?? 0,
      unknown: (gender['unknown'] as num?)?.toInt() ?? 0,
    );
  }
}

class AlertItem {
  final String id;
  final String cameraId;
  final String? cameraName;
  final String? cameraLocation;
  final String message;
  final String severity;
  final bool resolved;
  final String createdAt;

  const AlertItem({
    required this.id,
    required this.cameraId,
    this.cameraName,
    this.cameraLocation,
    required this.message,
    required this.severity,
    required this.resolved,
    required this.createdAt,
  });

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    final cam = json['camera'] as Map<String, dynamic>?;
    return AlertItem(
      id: json['id']?.toString() ?? '',
      cameraId: json['cameraId']?.toString() ?? cam?['cameraId']?.toString() ?? '',
      cameraName: cam?['name']?.toString(),
      cameraLocation: cam?['location']?.toString(),
      message: json['message']?.toString() ?? 'Alert triggered',
      severity: json['severity']?.toString() ?? 'HIGH',
      resolved: json['resolved'] == true,
      createdAt: json['timestamp']?.toString() ?? json['createdAt']?.toString() ?? '',
    );
  }
}

class AnalyticsSummary {
  final int totalPeople;
  final int uniquePeople;
  final int maleCount;
  final int femaleCount;
  final int unknownGender;
  final double averageRisk;
  final int totalCameras;

  const AnalyticsSummary({
    this.totalPeople = 0,
    this.uniquePeople = 0,
    this.maleCount = 0,
    this.femaleCount = 0,
    this.unknownGender = 0,
    this.averageRisk = 0.0,
    this.totalCameras = 0,
  });

  factory AnalyticsSummary.fromJson(Map<String, dynamic> json) {
    return AnalyticsSummary(
      totalPeople: (json['totalPeople'] as num?)?.toInt() ?? 0,
      uniquePeople: (json['uniquePeople'] as num?)?.toInt() ?? 0,
      maleCount: (json['maleCount'] as num?)?.toInt() ?? 0,
      femaleCount: (json['femaleCount'] as num?)?.toInt() ?? 0,
      unknownGender: (json['unknownGender'] as num?)?.toInt() ?? 0,
      averageRisk: (json['averageRisk'] as num?)?.toDouble() ?? 0.0,
      totalCameras: (json['totalCameras'] as num?)?.toInt() ?? 0,
    );
  }
}

class AnalyticsRecord {
  final String id;
  final String cameraId;
  final int totalPeople;
  final int uniquePeople;
  final int maleCount;
  final int femaleCount;
  final int unknownGender;
  final double riskScore;
  final String density;
  final String timestamp;

  const AnalyticsRecord({
    required this.id,
    required this.cameraId,
    required this.totalPeople,
    required this.uniquePeople,
    required this.maleCount,
    required this.femaleCount,
    required this.unknownGender,
    required this.riskScore,
    required this.density,
    required this.timestamp,
  });

  factory AnalyticsRecord.fromJson(Map<String, dynamic> json) {
    final cam = json['camera'] as Map<String, dynamic>?;
    return AnalyticsRecord(
      id: json['id']?.toString() ?? '',
      cameraId: json['cameraId']?.toString() ?? cam?['cameraId']?.toString() ?? 'CAM',
      totalPeople: (json['totalPeople'] as num?)?.toInt() ?? 0,
      uniquePeople: (json['uniquePeople'] as num?)?.toInt() ?? 0,
      maleCount: (json['maleCount'] as num?)?.toInt() ?? 0,
      femaleCount: (json['femaleCount'] as num?)?.toInt() ?? 0,
      unknownGender: (json['unknownGender'] as num?)?.toInt() ?? 0,
      riskScore: (json['riskScore'] as num?)?.toDouble() ?? 0.0,
      density: json['density']?.toString() ?? 'LOW',
      timestamp: json['timestamp']?.toString() ?? json['createdAt']?.toString() ?? '',
    );
  }
}
