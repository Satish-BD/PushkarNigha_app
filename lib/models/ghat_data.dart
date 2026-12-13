import 'package:flutter/material.dart';
import '../core/theme.dart';

class GhatData {
  final String id;
  final String name;
  final String district;
  final String districtFull;
  final double lat;
  final double lng;
  final int occupancy;
  final int capacity;
  final String risk; // safe | moderate | busy | critical
  final String trend; // up | down | stable
  final int camerasCount;
  final double crowdDensity;
  final String lastUpdated;
  final int inMen;
  final int inWomen;
  final int inOthers;
  final int outMen;
  final int outWomen;
  final int outOthers;
  final String camInId;
  final String camOutId;
  final String aiTrend;

  const GhatData({
    required this.id,
    required this.name,
    required this.district,
    required this.districtFull,
    required this.lat,
    required this.lng,
    required this.occupancy,
    required this.capacity,
    required this.risk,
    required this.trend,
    required this.camerasCount,
    required this.crowdDensity,
    required this.lastUpdated,
    required this.inMen,
    required this.inWomen,
    required this.inOthers,
    required this.outMen,
    required this.outWomen,
    required this.outOthers,
    required this.camInId,
    required this.camOutId,
    required this.aiTrend,
  });
}

class GhatCounterState {
  int inMen;
  int inWomen;
  int inOthers;
  int outMen;
  int outWomen;
  int outOthers;
  int capacity;

  GhatCounterState({
    this.inMen = 0,
    this.inWomen = 0,
    this.inOthers = 0,
    this.outMen = 0,
    this.outWomen = 0,
    this.outOthers = 0,
    required this.capacity,
  });

  int get totalEntered => inMen + inWomen + inOthers;
  int get totalExited => outMen + outWomen + outOthers;
  int get currentCrowd => (totalEntered - totalExited).clamp(0, 999999);
  int get remainingCapacity => (capacity - currentCrowd).clamp(0, 999999);
  double get densityPct =>
      capacity > 0 ? ((currentCrowd / capacity) * 100).clamp(0.0, 100.0) : 0.0;
  bool get isEntryBlocked => currentCrowd >= capacity;

  factory GhatCounterState.fromJson(Map<String, dynamic> json, int defaultCap) {
    return GhatCounterState(
      inMen: (json['inMen'] as num?)?.toInt() ?? 0,
      inWomen: (json['inWomen'] as num?)?.toInt() ?? 0,
      inOthers: (json['inOthers'] as num?)?.toInt() ?? 0,
      outMen: (json['outMen'] as num?)?.toInt() ?? 0,
      outWomen: (json['outWomen'] as num?)?.toInt() ?? 0,
      outOthers: (json['outOthers'] as num?)?.toInt() ?? 0,
      capacity: (json['capacity'] as num?)?.toInt() ?? defaultCap,
    );
  }

  Map<String, dynamic> toJson() => {
        'inMen': inMen,
        'inWomen': inWomen,
        'inOthers': inOthers,
        'outMen': outMen,
        'outWomen': outWomen,
        'outOthers': outOthers,
        'capacity': capacity,
      };
}

const List<String> kDistricts = [
  'East Godavari',
  'West Godavari',
  'Khammam',
];

const List<GhatData> kMonitoredGhats = [
  // --- EAST GODAVARI DISTRICT ---
  GhatData(
    id: 'ghat-dowleswaram',
    name: 'Dowleswaram Ghat',
    district: 'East Godavari',
    districtFull: 'East Godavari – Dowleswaram',
    lat: 16.9426,
    lng: 81.7867,
    occupancy: 4500,
    capacity: 8000,
    risk: 'busy',
    trend: 'up',
    camerasCount: 24,
    crowdDensity: 56.2,
    lastUpdated: 'Just Now',
    inMen: 2500,
    inWomen: 2300,
    inOthers: 200,
    outMen: 300,
    outWomen: 150,
    outOthers: 50,
    camInId: 'CAM-IN-DOWL-01',
    camOutId: 'CAM-OUT-DOWL-01',
    aiTrend: 'Peak projected in 15m',
  ),
  GhatData(
    id: 'ghat-goshpada',
    name: 'Goshpada Ghat',
    district: 'East Godavari',
    districtFull: 'East Godavari – Goshpada',
    lat: 16.9500,
    lng: 81.7950,
    occupancy: 2800,
    capacity: 6500,
    risk: 'moderate',
    trend: 'stable',
    camerasCount: 18,
    crowdDensity: 43.1,
    lastUpdated: 'Just Now',
    inMen: 1500,
    inWomen: 1600,
    inOthers: 100,
    outMen: 200,
    outWomen: 150,
    outOthers: 50,
    camInId: 'CAM-IN-GOSH-01',
    camOutId: 'CAM-OUT-GOSH-01',
    aiTrend: 'Flow velocity normal',
  ),
  GhatData(
    id: 'ghat-kotipalli',
    name: 'Kotipalli Ghat',
    district: 'East Godavari',
    districtFull: 'East Godavari – Kotipalli',
    lat: 16.5731,
    lng: 82.0372,
    occupancy: 1200,
    capacity: 5000,
    risk: 'safe',
    trend: 'down',
    camerasCount: 12,
    crowdDensity: 24.0,
    lastUpdated: '3 mins ago',
    inMen: 800,
    inWomen: 700,
    inOthers: 50,
    outMen: 200,
    outWomen: 100,
    outOthers: 50,
    camInId: 'CAM-IN-KOTI-01',
    camOutId: 'CAM-OUT-KOTI-01',
    aiTrend: 'Low density clearance',
  ),
  GhatData(
    id: 'ghat-pushkar',
    name: 'Pushkar Ghat',
    district: 'East Godavari',
    districtFull: 'East Godavari – Rajamahendravaram',
    lat: 16.9891,
    lng: 81.7843,
    occupancy: 7200,
    capacity: 9000,
    risk: 'busy',
    trend: 'stable',
    camerasCount: 36,
    crowdDensity: 80.0,
    lastUpdated: 'Just Now',
    inMen: 4200,
    inWomen: 4000,
    inOthers: 300,
    outMen: 800,
    outWomen: 400,
    outOthers: 100,
    camInId: 'CAM-IN-PUSH-01',
    camOutId: 'CAM-OUT-PUSH-01',
    aiTrend: 'Steady flow projected',
  ),
  // --- WEST GODAVARI DISTRICT ---
  GhatData(
    id: 'ghat-kovvur',
    name: 'Kovvur Ghat',
    district: 'West Godavari',
    districtFull: 'West Godavari – Kovvur',
    lat: 17.0156,
    lng: 81.7297,
    occupancy: 4800,
    capacity: 7500,
    risk: 'busy',
    trend: 'up',
    camerasCount: 22,
    crowdDensity: 64.0,
    lastUpdated: 'Just Now',
    inMen: 2800,
    inWomen: 2600,
    inOthers: 150,
    outMen: 400,
    outWomen: 300,
    outOthers: 50,
    camInId: 'CAM-IN-KOVV-01',
    camOutId: 'CAM-OUT-KOVV-01',
    aiTrend: 'Devotee inflow rising',
  ),
  GhatData(
    id: 'ghat-narasapuram',
    name: 'Narasapuram Ghat',
    district: 'West Godavari',
    districtFull: 'West Godavari – Narasapuram',
    lat: 16.4344,
    lng: 81.6940,
    occupancy: 1500,
    capacity: 6000,
    risk: 'safe',
    trend: 'stable',
    camerasCount: 14,
    crowdDensity: 25.0,
    lastUpdated: 'Just Now',
    inMen: 1000,
    inWomen: 900,
    inOthers: 50,
    outMen: 250,
    outWomen: 150,
    outOthers: 50,
    camInId: 'CAM-IN-NARA-01',
    camOutId: 'CAM-OUT-NARA-01',
    aiTrend: 'Monitoring stable',
  ),
  GhatData(
    id: 'ghat-pattiseema',
    name: 'Pattiseema Ghat',
    district: 'West Godavari',
    districtFull: 'West Godavari – Pattiseema',
    lat: 16.9883,
    lng: 81.6147,
    occupancy: 5400,
    capacity: 7000,
    risk: 'busy',
    trend: 'up',
    camerasCount: 28,
    crowdDensity: 77.1,
    lastUpdated: '3 mins ago',
    inMen: 3200,
    inWomen: 3000,
    inOthers: 100,
    outMen: 500,
    outWomen: 350,
    outOthers: 50,
    camInId: 'CAM-IN-PATT-01',
    camOutId: 'CAM-OUT-PATT-01',
    aiTrend: 'Flow vector stable',
  ),
  GhatData(
    id: 'ghat-siddhantam',
    name: 'Siddhantam Ghat',
    district: 'West Godavari',
    districtFull: 'West Godavari – Siddhantam',
    lat: 17.0200,
    lng: 81.7100,
    occupancy: 1100,
    capacity: 5500,
    risk: 'safe',
    trend: 'down',
    camerasCount: 10,
    crowdDensity: 20.0,
    lastUpdated: 'Just Now',
    inMen: 700,
    inWomen: 600,
    inOthers: 50,
    outMen: 150,
    outWomen: 80,
    outOthers: 20,
    camInId: 'CAM-IN-SIDD-01',
    camOutId: 'CAM-OUT-SIDD-01',
    aiTrend: 'Standard flow index',
  ),
  // --- KHAMMAM DISTRICT ---
  GhatData(
    id: 'ghat-bhadrachalam',
    name: 'Bhadrachalam Main Ghat',
    district: 'Khammam',
    districtFull: 'Khammam – Bhadrachalam',
    lat: 17.6688,
    lng: 80.8936,
    occupancy: 5920,
    capacity: 7500,
    risk: 'busy',
    trend: 'up',
    camerasCount: 34,
    crowdDensity: 78.9,
    lastUpdated: '2 mins ago',
    inMen: 3500,
    inWomen: 3200,
    inOthers: 150,
    outMen: 500,
    outWomen: 350,
    outOthers: 80,
    camInId: 'CAM-IN-BHAD-01',
    camOutId: 'CAM-OUT-BHAD-01',
    aiTrend: 'Bathing steps density elevated',
  ),
  GhatData(
    id: 'ghat-edugurallapalli',
    name: 'Edugurallapalli Ghat',
    district: 'Khammam',
    districtFull: 'Khammam – Edugurallapalli',
    lat: 17.6500,
    lng: 80.8800,
    occupancy: 950,
    capacity: 5000,
    risk: 'safe',
    trend: 'stable',
    camerasCount: 8,
    crowdDensity: 19.0,
    lastUpdated: 'Just Now',
    inMen: 600,
    inWomen: 550,
    inOthers: 30,
    outMen: 120,
    outWomen: 80,
    outOthers: 30,
    camInId: 'CAM-IN-EDUG-01',
    camOutId: 'CAM-OUT-EDUG-01',
    aiTrend: 'Safe flow margins',
  ),
  GhatData(
    id: 'ghat-koonavaram',
    name: 'Koonavaram Ghat',
    district: 'Khammam',
    districtFull: 'Khammam – Koonavaram',
    lat: 17.6000,
    lng: 80.9500,
    occupancy: 2100,
    capacity: 6000,
    risk: 'moderate',
    trend: 'stable',
    camerasCount: 16,
    crowdDensity: 35.0,
    lastUpdated: '5 mins ago',
    inMen: 1200,
    inWomen: 1100,
    inOthers: 100,
    outMen: 180,
    outWomen: 100,
    outOthers: 20,
    camInId: 'CAM-IN-KOON-01',
    camOutId: 'CAM-OUT-KOON-01',
    aiTrend: 'Steady volume index',
  ),
  GhatData(
    id: 'ghat-seetharama',
    name: 'Seetharama Ghat',
    district: 'Khammam',
    districtFull: 'Khammam – Seetharama',
    lat: 17.6300,
    lng: 80.8700,
    occupancy: 5100,
    capacity: 7000,
    risk: 'busy',
    trend: 'up',
    camerasCount: 24,
    crowdDensity: 72.9,
    lastUpdated: 'Just Now',
    inMen: 3000,
    inWomen: 2800,
    inOthers: 100,
    outMen: 400,
    outWomen: 350,
    outOthers: 50,
    camInId: 'CAM-IN-SEET-01',
    camOutId: 'CAM-OUT-SEET-01',
    aiTrend: 'Advisory routing active',
  ),
];

String getZoneLabel(double density) {
  if (density < 30) return 'OPEN ZONE';
  if (density <= 65) return 'CROWDED';
  return 'HIGHLY CROWDED';
}

String getRiskLabel(double density) {
  if (density < 50) return 'safe';
  if (density <= 65) return 'warn';
  if (density <= 88) return 'busy';
  return 'crit';
}

Color getRiskColor(String risk) {
  switch (risk) {
    case 'safe':
      return AppColors.safeGreen;
    case 'moderate':
    case 'warn':
      return AppColors.warnOrange;
    case 'busy':
      return AppColors.busyOrange;
    case 'critical':
    case 'crit':
      return AppColors.critRed;
    default:
      return const Color(0xFF94A3B8);
  }
}
