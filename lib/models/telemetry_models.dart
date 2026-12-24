class AppUser {
  final String id;
  final String name;
  final String email;
  final String? phone;
  final String role; // pilgrim | admin | operator | supervisor | team_lead
  final String? assignedDistrict;
  final String? assignedGhat;
  final String? assignedService; // all | medical | lost-found | water-supply | sanitation | feeding-rooms | rescue | transport
  final bool approved;
  final bool passwordChanged;
  final String? createdAt;
  final String? lastLogin;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    required this.role,
    this.assignedDistrict,
    this.assignedGhat,
    this.assignedService,
    this.approved = true,
    this.passwordChanged = true,
    this.createdAt,
    this.lastLogin,
  });

  bool get isPilgrim {
    final lower = role.toLowerCase();
    return lower == 'pilgrim' || lower == 'user';
  }

  bool get isAdmin => role.toLowerCase() == 'admin';
  bool get isTeamLead => role.toLowerCase() == 'team_lead';
  bool get isSupervisor {
    final lower = role.toLowerCase();
    return lower == 'operator' || lower == 'supervisor';
  }

  bool get canManageTeamLeads => isAdmin || isSupervisor;

  String get contactLabel =>
      (phone != null && phone!.trim().isNotEmpty) ? phone!.trim() : email;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Pilgrim',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString(),
      role: json['role']?.toString() ?? 'pilgrim',
      assignedDistrict: json['assignedDistrict']?.toString(),
      assignedGhat: json['assignedGhat']?.toString(),
      assignedService: json['assignedService']?.toString(),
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
  final String? title;
  final String cameraId;
  final String? cameraName;
  final String? cameraLocation;
  final String? location;
  final String message;
  final String severity;
  final String priority;
  final String? ghatId;
  final String? ghatName;
  final String? serviceCategory;
  final String sourceType;
  final String? serviceRecordId;
  final bool resolved;
  final String createdAt;
  final String? ackDeadlineAt;
  final bool acknowledged;
  final String? acknowledgedBy;
  final String? acknowledgedAt;
  final bool escalated;

  const AlertItem({
    required this.id,
    this.title,
    required this.cameraId,
    this.cameraName,
    this.cameraLocation,
    this.location,
    required this.message,
    required this.severity,
    this.priority = 'medium',
    this.ghatId,
    this.ghatName,
    this.serviceCategory,
    this.sourceType = 'camera',
    this.serviceRecordId,
    required this.resolved,
    required this.createdAt,
    this.ackDeadlineAt,
    this.acknowledged = false,
    this.acknowledgedBy,
    this.acknowledgedAt,
    this.escalated = false,
  });

  bool get isUrgentOrCritical {
    final p = priority.toLowerCase();
    final s = severity.toUpperCase();
    return p == 'urgent' ||
        p == 'high' ||
        s == 'CRITICAL' ||
        s == 'HIGH' ||
        s == 'STAMPEDE_RISK';
  }

  DateTime? get createdAtDate => DateTime.tryParse(createdAt);

  DateTime? get effectiveAckDeadline {
    final explicit = DateTime.tryParse(ackDeadlineAt ?? '');
    if (explicit != null) return explicit;
    return createdAtDate?.add(const Duration(seconds: 120));
  }

  bool isEscalatedNow([DateTime? now]) {
    if (resolved || acknowledged) return false;
    if (escalated) return true;
    final deadline = effectiveAckDeadline;
    if (deadline == null) return false;
    return (now ?? DateTime.now()).isAfter(deadline);
  }

  Duration remainingAckSla([DateTime? now]) {
    final deadline = effectiveAckDeadline;
    if (deadline == null) return Duration.zero;
    final diff = deadline.difference(now ?? DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  String get displayTitle {
    if (title != null && title!.trim().isNotEmpty) return title!.trim();
    if (ghatName != null && ghatName!.trim().isNotEmpty) return ghatName!.trim();
    if (location != null && location!.trim().isNotEmpty) return location!.trim();
    if (cameraLocation != null && cameraLocation!.trim().isNotEmpty) {
      return cameraLocation!.trim();
    }
    if (cameraName != null && cameraName!.trim().isNotEmpty) {
      return cameraName!.trim();
    }
    return cameraId.isNotEmpty ? cameraId : 'Urgent Ghat Alert';
  }

  String get displayLocation {
    final parts = <String>[];
    if (ghatName != null && ghatName!.trim().isNotEmpty) {
      parts.add(ghatName!.trim());
    }
    final loc = (location != null && location!.trim().isNotEmpty)
        ? location!.trim()
        : (cameraLocation != null && cameraLocation!.trim().isNotEmpty)
            ? cameraLocation!.trim()
            : (cameraName != null && cameraName!.trim().isNotEmpty)
                ? cameraName!.trim()
                : '';
    if (loc.isNotEmpty && !parts.contains(loc)) {
      parts.add(loc);
    }
    if (parts.isNotEmpty) return parts.join(' • ');
    return cameraId.isNotEmpty ? cameraId : 'Assigned Ghat';
  }

  AlertItem copyWith({
    bool? resolved,
    bool? acknowledged,
    String? acknowledgedBy,
    String? acknowledgedAt,
    bool? escalated,
  }) {
    return AlertItem(
      id: id,
      title: title,
      cameraId: cameraId,
      cameraName: cameraName,
      cameraLocation: cameraLocation,
      location: location,
      message: message,
      severity: severity,
      priority: priority,
      ghatId: ghatId,
      ghatName: ghatName,
      serviceCategory: serviceCategory,
      sourceType: sourceType,
      serviceRecordId: serviceRecordId,
      resolved: resolved ?? this.resolved,
      createdAt: createdAt,
      ackDeadlineAt: ackDeadlineAt,
      acknowledged: acknowledged ?? this.acknowledged,
      acknowledgedBy: acknowledgedBy ?? this.acknowledgedBy,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      escalated: escalated ?? this.escalated,
    );
  }

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    final cam = json['camera'] as Map<String, dynamic>?;
    final ackAt = json['acknowledgedAt']?.toString();
    final isAck = json['acknowledged'] == true ||
        (ackAt != null && ackAt.trim().isNotEmpty);
    return AlertItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString(),
      cameraId:
          json['cameraId']?.toString() ?? cam?['cameraId']?.toString() ?? '',
      cameraName: cam?['name']?.toString(),
      cameraLocation: cam?['location']?.toString(),
      location: json['location']?.toString() ??
          cam?['location']?.toString() ??
          cam?['name']?.toString(),
      message: json['message']?.toString() ?? 'Alert triggered',
      severity: json['severity']?.toString() ?? 'HIGH',
      priority: json['priority']?.toString() ?? 'medium',
      ghatId: json['ghatId']?.toString(),
      ghatName: json['ghatName']?.toString(),
      serviceCategory: json['serviceCategory']?.toString(),
      sourceType: json['sourceType']?.toString() ?? 'camera',
      serviceRecordId: json['serviceRecordId']?.toString(),
      resolved: json['resolved'] == true,
      createdAt: json['timestamp']?.toString() ??
          json['createdAt']?.toString() ??
          '',
      ackDeadlineAt: json['ackDeadlineAt']?.toString(),
      acknowledged: isAck,
      acknowledgedBy: json['acknowledgedBy']?.toString(),
      acknowledgedAt: ackAt,
      escalated: json['escalated'] == true,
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
