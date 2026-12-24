import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';

const LatLng _defaultCenter = LatLng(16.92, 81.82);
const double _defaultZoom = 9;

const Map<String, String> _categoryTitles = {
  'all': 'All Ghat Service Locations Map',
  'water-supply': 'Water Supply & RO Kiosk Locations',
  'medical': 'Medical & First Aid Camp Locations',
  'lost-found': 'Lost & Found / Information Booth Locations',
  'sanitation': 'Sanitation & Bio-Toilet Locations',
  'feeding-rooms': 'Mother & Baby Feeding Room Locations',
  'rescue': 'River Rescue & SDRF Station Locations',
  'transport': 'Parking Areas & Shuttle Hub Locations',
};

class ServiceLocationMap extends StatefulWidget {
  final String category;
  final String selectedGhat;
  final double height;
  final Map<String, int> parkingOverrides;

  const ServiceLocationMap({
    super.key,
    this.category = 'all',
    this.selectedGhat = 'all',
    this.height = 360,
    this.parkingOverrides = const {},
  });

  @override
  State<ServiceLocationMap> createState() => _ServiceLocationMapState();
}

class _ServiceLocationMapState extends State<ServiceLocationMap> {
  final MapController _mapController = MapController();
  final ApiService _api = ApiService();
  final Map<String, int> _liveOccupied = {};
  final NumberFormat _numFmt = NumberFormat('#,##,###', 'en_IN');

  bool _mapReady = false;
  String? _selectedPointId;
  int _lastParkingVer = -1;
  double _currentZoom = _defaultZoom;
  UserPosition? _userLocation;
  bool _locating = false;
  String? _locationStatus;

  Future<void> _handleShowMyLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationStatus = null;
    });
    final res = await LocationService.getCurrentPosition();
    if (!mounted) return;
    if (res.position != null) {
      final pos = res.position!;
      setState(() {
        _userLocation = pos;
        _locating = false;
      });
      if (_mapReady) {
        _currentZoom = 14.5;
        _mapController.move(LatLng(pos.lat, pos.lng), 14.5);
      }
    } else {
      setState(() {
        _locationStatus = res.errorMessage ?? 'Could not get your location.';
        _locating = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadLiveParking();
  }

  @override
  void didUpdateWidget(covariant ServiceLocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category || oldWidget.selectedGhat != widget.selectedGhat) {
      _selectedPointId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _recenter());
    }
  }

  Future<void> _loadLiveParking() async {
    try {
      final res = await _api.get('/api/parking');
      final parking = res['parking'];
      if (parking is Map<String, dynamic>) {
        for (final entry in parking.entries) {
          final value = entry.value;
          if (value is Map) {
            final occ = (value['occupiedSpaces'] as num?)?.toInt();
            if (occ != null) _liveOccupied[entry.key] = occ;
          }
        }
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  String _effectiveGhat(BuildContext context) {
    try {
      final auth = context.watch<AuthProvider>();
      final scope = auth.userGhatScope;
      if (scope != null && scope.isNotEmpty) return scope;
    } catch (_) {}
    return widget.selectedGhat;
  }

  List<ServiceLocationPoint> _buildPoints(String effectiveGhat) {
    return kServiceLocationPoints.where((p) {
      if (widget.category != 'all' && p.category != widget.category) return false;
      if (effectiveGhat != 'all' && p.ghatId != effectiveGhat) return false;
      return true;
    }).map((p) {
      final overrideOcc = widget.parkingOverrides[p.id];
      final liveOcc = overrideOcc ?? _liveOccupied[p.id];
      final total = p.totalSpaces;
      if (p.category == 'transport' && liveOcc != null && total != null) {
        final clampedOcc = liveOcc.clamp(0, total);
        final available = (total - clampedOcc).clamp(0, total);
        final pct = total > 0 ? clampedOcc / total : 0.0;
        final status = pct >= 0.9 ? 'critical' : (pct >= 0.7 ? 'attention' : 'operational');
        return ServiceLocationPoint(
          id: p.id,
          category: p.category,
          name: p.name,
          ghatId: p.ghatId,
          ghatName: p.ghatName,
          district: p.district,
          lat: p.lat,
          lng: p.lng,
          status: status,
          primaryLabel: p.primaryLabel,
          primaryValue: '$available / $total Free',
          secondaryLabel: p.secondaryLabel,
          secondaryValue: p.secondaryValue,
          assignedUnit: p.assignedUnit,
          contact: p.contact,
          notes: p.notes,
          totalSpaces: total,
          occupiedSpaces: clampedOcc,
          availableSpaces: available,
        );
      }
      return p;
    }).toList();
  }

  void _recenter([String? ghatFilter]) {
    if (!_mapReady) return;
    final filter = ghatFilter ?? _effectiveGhatSafe();
    final points = _buildPoints(filter);
    setState(() => _selectedPointId = null);
    if (points.isEmpty) {
      _currentZoom = _defaultZoom;
      _mapController.move(_defaultCenter, _defaultZoom);
      return;
    }
    if (filter != 'all') {
      _currentZoom = 13;
      _mapController.move(LatLng(points.first.lat, points.first.lng), 13);
    } else {
      _currentZoom = _defaultZoom;
      _mapController.move(_defaultCenter, _defaultZoom);
    }
  }

  String _effectiveGhatSafe() {
    try {
      final scope = context.read<AuthProvider>().userGhatScope;
      if (scope != null && scope.isNotEmpty) return scope;
    } catch (_) {}
    return widget.selectedGhat;
  }

  void _zoomBy(double delta) {
    if (!_mapReady) return;
    final nextZoom = (_currentZoom + delta).clamp(5.0, 18.0);
    _currentZoom = nextZoom;
    _mapController.move(_mapController.camera.center, nextZoom);
  }

  Color _categoryAccent(String id) {
    final matches = kServiceCategories.where((c) => c.id == id);
    return matches.isNotEmpty ? matches.first.accentColor : AppColors.govTeal;
  }

  Color _pinColor(ServiceLocationPoint point) {
    if (point.status == 'critical') return AppColors.critRed;
    if (point.status == 'attention') return AppColors.warnOrange;
    return _categoryAccent(point.category);
  }

  @override
  Widget build(BuildContext context) {
    try {
      final socket = context.watch<SocketProvider>();
      if (_lastParkingVer != socket.parkingVersion) {
        _lastParkingVer = socket.parkingVersion;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadLiveParking();
        });
      }
    } catch (_) {}

    final effectiveGhat = _effectiveGhat(context);
    final points = _buildPoints(effectiveGhat);
    final parkingPoints = points
        .where((p) => p.category == 'transport' && p.totalSpaces != null)
        .toList();
    final parkingTotal = parkingPoints.fold<int>(0, (sum, p) => sum + (p.totalSpaces ?? 0));
    final parkingAvailable = parkingPoints.fold<int>(0, (sum, p) => sum + (p.availableSpaces ?? 0));
    final accent = _categoryAccent(widget.category);

    ServiceLocationPoint? activePoint;
    if (_selectedPointId != null) {
      for (final p in points) {
        if (p.id == _selectedPointId) {
          activePoint = p;
          break;
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
        boxShadow: [
          BoxShadow(
            color: AppColors.govText.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 600;
              final titleBlock = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(Icons.place_outlined, size: 17, color: accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _categoryTitles[widget.category] ?? 'Service Locations Map',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.govText,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${points.length} ${points.length == 1 ? 'Location' : 'Locations'}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.govSecondary,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Tap any map pin to inspect exact ghat coordinates, unit status, and live availability.',
                          style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final actionsBlock = Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (parkingPoints.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.directions_car_outlined, size: 14, color: AppColors.transportEmerald),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '${_numFmt.format(parkingAvailable)} / ${_numFmt.format(parkingTotal)} Spaces Available',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF065F46),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _recenter(effectiveGhat),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.govSecondary,
                      side: const BorderSide(color: AppColors.govBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 30),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: const Icon(Icons.rotate_left, size: 13),
                    label: const Text('Reset View', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ],
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 8),
                    actionsBlock,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 10),
                  actionsBlock,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.govBorder),
              color: const Color(0xFFF8FAFC),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _defaultCenter,
                      initialZoom: _defaultZoom,
                      onMapReady: () {
                        _mapReady = true;
                        _recenter(effectiveGhat);
                      },
                      onPositionChanged: (pos, _) {
                        _currentZoom = pos.zoom;
                      },
                      onTap: (_, _) {
                        if (_selectedPointId != null) {
                          setState(() => _selectedPointId = null);
                        }
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'in.gov.ap.pushkara.pushkar_nigha_app',
                      ),
                      if (_userLocation != null)
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: LatLng(_userLocation!.lat, _userLocation!.lng),
                              radius: _userLocation!.accuracyMeters.clamp(15.0, 500.0),
                              useRadiusInMeter: true,
                              color: const Color(0xFF3B82F6).withValues(alpha: 0.14),
                              borderColor: AppColors.linkBlue.withValues(alpha: 0.45),
                              borderStrokeWidth: 1.2,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          if (_userLocation != null)
                            Marker(
                              point: LatLng(_userLocation!.lat, _userLocation!.lng),
                              width: 22,
                              height: 22,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.linkBlue,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.linkBlue.withValues(alpha: 0.45),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ...points.map((point) {
                          final color = _pinColor(point);
                          final isSelected = _selectedPointId == point.id;
                          final showParkingPill =
                              point.category == 'transport' && point.availableSpaces != null;
                          final dotSize = isSelected ? 20.0 : 16.0;

                          return Marker(
                            point: LatLng(point.lat, point.lng),
                            width: showParkingPill ? 76 : 36,
                            height: showParkingPill ? 50 : 36,
                            child: GestureDetector(
                              onTap: () {
                                setState(() => _selectedPointId = point.id);
                                if (_mapReady) {
                                  _currentZoom = 13;
                                  _mapController.move(LatLng(point.lat, point.lng), 13);
                                }
                              },
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    width: dotSize,
                                    height: dotSize,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 2.5),
                                      boxShadow: [
                                        BoxShadow(
                                          color: color.withValues(alpha: isSelected ? 0.65 : 0.45),
                                          blurRadius: isSelected ? 12 : 8,
                                          spreadRadius: isSelected ? 2 : 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (showParkingPill)
                                    Container(
                                      margin: const EdgeInsets.only(top: 2),
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.96),
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(color: color.withValues(alpha: 0.45)),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x1F000000),
                                            blurRadius: 4,
                                            offset: Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        '${point.availableSpaces} free',
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          fontFamily: 'monospace',
                                          color: AppColors.govText,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }),
                        ],
                      ),
                    ],
                  ),
                  // Leaflet-style zoom controls top-left
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.govBorderStrong),
                        boxShadow: const [
                          BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 2)),
                        ],
                      ),
                      child: Material(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(6),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: () => _zoomBy(1.0),
                              child: const SizedBox(
                                width: 30,
                                height: 28,
                                child: Icon(Icons.add, size: 16, color: AppColors.govText),
                              ),
                            ),
                            const Divider(height: 1, thickness: 1, color: AppColors.govBorder),
                            InkWell(
                              onTap: () => _zoomBy(-1.0),
                              child: const SizedBox(
                                width: 30,
                                height: 28,
                                child: Icon(Icons.remove, size: 16, color: AppColors.govText),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Google Maps Route + My Location buttons top-right
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: [
                        Material(
                          color: AppColors.govNavy,
                          borderRadius: BorderRadius.circular(6),
                          elevation: 2,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () async {
                              ServiceLocationPoint? target = activePoint;
                              if (target == null && points.isNotEmpty) {
                                if (_userLocation != null) {
                                  target = points.reduce((a, b) {
                                    final da = LocationService.distanceKm(
                                        _userLocation!.lat, _userLocation!.lng, a.lat, a.lng);
                                    final db = LocationService.distanceKm(
                                        _userLocation!.lat, _userLocation!.lng, b.lat, b.lng);
                                    return da <= db ? a : b;
                                  });
                                } else {
                                  target = points.first;
                                }
                              }
                              if (target == null) return;
                              final ok = await LocationService.openGoogleMapsDirections(
                                destLat: target.lat,
                                destLng: target.lng,
                                origin: _userLocation,
                              );
                              if (!ok && mounted) {
                                setState(() {
                                  _locationStatus = 'Could not open Google Maps on this device.';
                                });
                              }
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFF1E3A8A)),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.directions_rounded, size: 14, color: Colors.white),
                                  SizedBox(width: 5),
                                  Text(
                                    'Google Maps Route',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Material(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(6),
                          elevation: 2,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _locating ? null : _handleShowMyLocation,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.govBorderStrong),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _locating
                                      ? const SizedBox(
                                          width: 13,
                                          height: 13,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.linkBlue),
                                        )
                                      : const Icon(Icons.my_location, size: 14, color: AppColors.linkBlue),
                                  const SizedBox(width: 5),
                                  Text(
                                    _locating ? 'Finding…' : 'My location',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.govSlate700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_locationStatus != null)
                    Positioned(
                      top: 46,
                      right: 10,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 250),
                        child: Material(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(6),
                          elevation: 3,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.info_outline, size: 13, color: AppColors.warnOrange),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    _locationStatus!,
                                    style: const TextStyle(fontSize: 10.5, color: AppColors.govSlate700),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () => setState(() => _locationStatus = null),
                                  child: const Icon(Icons.close, size: 13, color: AppColors.govMuted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Selected Location Info Overlay Card (matches ServiceLocationMap.jsx)
                  if (activePoint != null)
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: 380,
                            maxHeight: widget.height * 0.68,
                          ),
                          child: _SelectedLocationCard(
                            point: activePoint,
                            pinColor: _pinColor(activePoint),
                            statusStyle: _statusStyle(activePoint.status),
                            onClose: () => setState(() => _selectedPointId = null),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  _StatusStyle _statusStyle(String status) {
    switch (status) {
      case 'critical':
        return const _StatusStyle('URGENT', Color(0xFFB91C1C), Color(0x1FEF4444));
      case 'attention':
        return const _StatusStyle('NEEDS ACTION', Color(0xFFB45309), Color(0x24F59E0B));
      default:
        return const _StatusStyle('OPERATIONAL', Color(0xFF047857), Color(0x1F10B981));
    }
  }
}

class _SelectedLocationCard extends StatelessWidget {
  final ServiceLocationPoint point;
  final Color pinColor;
  final _StatusStyle statusStyle;
  final VoidCallback onClose;

  const _SelectedLocationCard({
    required this.point,
    required this.pinColor,
    required this.statusStyle,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.govBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        point.name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${point.ghatName} • ${point.district}',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.govMuted,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusStyle.bg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    statusStyle.label,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: statusStyle.color,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onClose,
                    borderRadius: BorderRadius.circular(4),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.close, size: 15, color: AppColors.govMuted),
                    ),
                  ),
                ),
              ],
            ),
            if (point.category == 'transport' && point.totalSpaces != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.govBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Parking Spaces Available',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.govSecondary,
                          ),
                        ),
                        Text(
                          '${point.availableSpaces ?? 0} / ${point.totalSpaces}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.transportEmerald,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: point.totalSpaces! > 0
                            ? ((point.occupiedSpaces ?? 0) / point.totalSpaces!).clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 6,
                        backgroundColor: AppColors.govBorder,
                        valueColor: AlwaysStoppedAnimation<Color>(pinColor),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Occupied: ${point.occupiedSpaces ?? 0}',
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: AppColors.govMuted,
                            fontFamily: 'monospace',
                          ),
                        ),
                        Text(
                          'Free: ${point.totalSpaces! > 0 ? (((point.availableSpaces ?? 0) / point.totalSpaces!) * 100).round() : 0}%',
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: AppColors.govMuted,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _metricBox(point.primaryLabel, point.primaryValue)),
                const SizedBox(width: 8),
                Expanded(child: _metricBox(point.secondaryLabel, point.secondaryValue)),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              point.notes,
              style: const TextStyle(fontSize: 11, color: AppColors.govSecondary),
            ),
            const SizedBox(height: 7),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    point.assignedUnit,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.phone, size: 11, color: AppColors.govMuted),
                    const SizedBox(width: 3),
                    Text(
                      point.contact,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.govMuted,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _metricBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.govText,
              fontFamily: 'monospace',
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _StatusStyle {
  final String label;
  final Color color;
  final Color bg;

  const _StatusStyle(this.label, this.color, this.bg);
}
