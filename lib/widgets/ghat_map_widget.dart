import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import 'wayfinding_map_viewer.dart';

class _WaterMapPoint {
  final String id;
  final String name;
  final String ghatId;
  final String ghatName;
  final String district;
  final double lat;
  final double lng;
  final int dispatched;
  final int supplied;
  final int remaining;
  final String status; // Optimal | Low Stock | Critical
  final String unit;

  const _WaterMapPoint({
    required this.id,
    required this.name,
    required this.ghatId,
    required this.ghatName,
    required this.district,
    required this.lat,
    required this.lng,
    required this.dispatched,
    required this.supplied,
    required this.remaining,
    required this.status,
    required this.unit,
  });
}

const List<int> _kGhatWaterSupplied = [
  12400000,
  9200000,
  6800000,
  15600000,
  5400000,
  6200000,
  4800000,
  7400000,
  4600000,
  6400000,
  6100000,
  5100000,
];

List<_WaterMapPoint> _buildWaterPoints(List<GhatData> scopedGhats) {
  final scopedIds = scopedGhats.map((g) => g.id).toSet();
  const types = ['Hydration Line', 'Water Tanker', 'RO Kiosk'];
  final points = <_WaterMapPoint>[];
  for (var idx = 0; idx < kMonitoredGhats.length; idx++) {
    final g = kMonitoredGhats[idx];
    if (!scopedIds.contains(g.id)) continue;
    final supplied = _kGhatWaterSupplied[idx % _kGhatWaterSupplied.length];
    final dispatched = idx == 3
        ? supplied + 280000
        : idx == 0
            ? supplied + 560000
            : supplied + 1400000 + (idx % 3) * 450000;
    final remaining = (dispatched - supplied).clamp(0, 999999999);
    final status = remaining < 300000
        ? 'Critical'
        : remaining < 700000
            ? 'Low Stock'
            : 'Optimal';
    final latOffset = idx.isEven ? -0.0085 : 0.0085;
    final lngOffset = idx % 3 == 0 ? 0.011 : -0.011;
    points.add(_WaterMapPoint(
      id: 'WAT-PT-${(idx + 1).toString().padLeft(2, '0')}',
      name: '${g.name.replaceAll(' Ghat', '')} ${types[idx % types.length]}',
      ghatId: g.id,
      ghatName: g.name,
      district: g.district,
      lat: g.lat + latOffset,
      lng: g.lng + lngOffset,
      dispatched: dispatched,
      supplied: supplied,
      remaining: remaining,
      status: status,
      unit: 'RWS Station-${(idx + 1).toString().padLeft(2, '0')}',
    ));
  }
  return points;
}

class GhatMapWidget extends StatefulWidget {
  final List<GhatData> ghats;
  final Map<String, GhatCounterState>? liveStates;
  final Map<String, bool>? alertGhatIds;
  final bool showOperators;
  final bool isUserPortal;
  final double height;
  final void Function(GhatData ghat)? onGhatTap;
  final void Function(String category)? onOpenServiceCategory;

  const GhatMapWidget({
    super.key,
    required this.ghats,
    this.liveStates,
    this.alertGhatIds,
    this.showOperators = false,
    this.isUserPortal = true,
    this.height = 360,
    this.onGhatTap,
    this.onOpenServiceCategory,
  });

  @override
  State<GhatMapWidget> createState() => _GhatMapWidgetState();
}

class _GhatMapWidgetState extends State<GhatMapWidget>
    with SingleTickerProviderStateMixin {
  final MapController _mapCtrl = MapController();
  late final AnimationController _pulseCtrl;
  late final List<ServiceItem> _serviceItems;

  String? _selectedGhatId;
  String? _selectedOperatorId;
  String? _selectedWaterId;

  late bool _showOperators;
  bool _showConnections = true;
  bool _showWaterSupply = true;
  bool _showUserGhatLink = true;
  UserPosition? _userLocation;
  bool _locating = false;
  String? _locationStatus;
  double _currentZoom = 9.4;
  Map<String, WayfindingMapMeta> _wayfindingMapsByGhat = {};

  @override
  void initState() {
    super.initState();
    _showOperators = widget.showOperators;
    _serviceItems = buildInitialServiceItems();
    _currentZoom = widget.ghats.length == 1 ? 13.0 : 9.4;
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
    _fetchWayfindingMaps();
  }

  Future<void> _fetchWayfindingMaps() async {
    try {
      final res = await ApiService().get('/api/wayfinding-maps');
      if (res['success'] == true && res['maps'] is List && mounted) {
        final next = <String, WayfindingMapMeta>{};
        for (final raw in res['maps'] as List) {
          if (raw is Map<String, dynamic>) {
            final meta = WayfindingMapMeta.fromJson(raw);
            if (meta.ghatId.isNotEmpty) {
              next[meta.ghatId] = meta;
            }
          }
        }
        setState(() => _wayfindingMapsByGhat = next);
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant GhatMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showOperators != widget.showOperators) {
      _showOperators = widget.showOperators;
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _mapCtrl.dispose();
    super.dispose();
  }

  String _riskForGhat(GhatData g, GhatCounterState? st) {
    if (widget.alertGhatIds?[g.id] == true) return 'critical';
    final d = st != null ? st.densityPct : g.crowdDensity;
    if (d < 30) return 'safe';
    if (d <= 55) return 'moderate';
    if (d <= 80) return 'busy';
    return 'critical';
  }

  Color _opStatusColor(String status) {
    switch (status) {
      case 'dispatched':
        return AppColors.govTeal;
      case 'busy':
        return AppColors.warnOrange;
      default:
        return AppColors.indigoOperator;
    }
  }

  String _opStatusLabel(String status) {
    switch (status) {
      case 'dispatched':
        return 'DISPATCHED';
      case 'busy':
        return 'BUSY';
      default:
        return 'ONLINE';
    }
  }

  double _distanceKm(double lat1, double lng1, double lat2, double lng2) =>
      LocationService.distanceKm(lat1, lng1, lat2, lng2);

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
      _moveCamera(LatLng(pos.lat, pos.lng), 15.0);
    } else {
      setState(() {
        _locationStatus = res.errorMessage ?? 'Could not get your location.';
        _locating = false;
      });
    }
  }

  String _distanceLabel(double lat1, double lng1, double lat2, double lng2) {
    final km = _distanceKm(lat1, lng1, lat2, lng2);
    if (km < 1) return '${(km * 1000).round().clamp(50, 999)} m';
    return '${km.toStringAsFixed(1)} km';
  }

  LatLng _initialCenter() {
    if (widget.ghats.length == 1) {
      return LatLng(widget.ghats.first.lat, widget.ghats.first.lng);
    }
    return const LatLng(16.95, 81.62);
  }

  void _moveCamera(LatLng target, double zoom) {
    _currentZoom = zoom.clamp(7.0, 18.0);
    _mapCtrl.move(target, _currentZoom);
  }

  void _resetView() {
    setState(() {
      _selectedGhatId = null;
      _selectedOperatorId = null;
      _selectedWaterId = null;
    });
    _moveCamera(_initialCenter(), widget.ghats.length == 1 ? 13.0 : 9.4);
  }

  void _selectGhat(GhatData g, {required bool useInlineOverlay}) {
    if (widget.onGhatTap != null) {
      widget.onGhatTap!(g);
      return;
    }
    setState(() {
      _selectedOperatorId = null;
      _selectedWaterId = null;
      _selectedGhatId = g.id;
    });
    _moveCamera(LatLng(g.lat, g.lng), 12.0);
    if (!useInlineOverlay) {
      _openGhatModal(g);
    }
  }

  void _selectOperator(MapOperator op, {required bool useInlineOverlay}) {
    setState(() {
      _selectedGhatId = null;
      _selectedWaterId = null;
      _selectedOperatorId = op.id;
    });
    _moveCamera(LatLng(op.lat, op.lng), 13.0);
    if (!useInlineOverlay) {
      _openOperatorModal(op);
    }
  }

  void _selectWater(_WaterMapPoint w, {required bool useInlineOverlay}) {
    setState(() {
      _selectedGhatId = null;
      _selectedOperatorId = null;
      _selectedWaterId = w.id;
    });
    _moveCamera(LatLng(w.lat, w.lng), 13.0);
    if (!useInlineOverlay) {
      _openWaterModal(w);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ghats = widget.ghats;
    final ghatById = {for (final g in ghats) g.id: g};
    final visibleOperators = kActiveMapOperators
        .where((op) => ghatById.containsKey(op.assignedGhatId))
        .toList();
    final waterPoints = _buildWaterPoints(ghats);

    final selectedGhat = _selectedGhatId != null ? ghatById[_selectedGhatId] : null;
    final selectedOperator = _selectedOperatorId != null
        ? visibleOperators.where((o) => o.id == _selectedOperatorId).firstOrNull
        : null;
    final selectedWater = _selectedWaterId != null
        ? waterPoints.where((w) => w.id == _selectedWaterId).firstOrNull
        : null;

    ({GhatData ghat, double distanceKm})? userGhatTarget;
    if (_userLocation != null && ghats.isNotEmpty) {
      if (selectedGhat != null) {
        userGhatTarget = (
          ghat: selectedGhat,
          distanceKm: _distanceKm(
            _userLocation!.lat,
            _userLocation!.lng,
            selectedGhat.lat,
            selectedGhat.lng,
          ),
        );
      } else {
        for (final g in ghats) {
          final d = _distanceKm(
            _userLocation!.lat,
            _userLocation!.lng,
            g.lat,
            g.lng,
          );
          if (userGhatTarget == null || d < userGhatTarget.distanceKm) {
            userGhatTarget = (ghat: g, distanceKm: d);
          }
        }
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final useInlineOverlay = widget.height >= 450 && constraints.maxWidth >= 560;
        final isCompactLegend = constraints.maxWidth < 500;
        final isCompactControls = constraints.maxWidth < 460;

        final layerPills = <Widget>[
          if (!widget.isUserPortal) ...[
            _layerTogglePill(
              active: _showOperators,
              activeColor: AppColors.indigoOperator,
              leading: CustomPaint(
                size: const Size(10, 10),
                painter: _TriangleMarkerPainter(
                  fillColor:
                      _showOperators ? Colors.white : AppColors.indigoOperator,
                  strokeWidth: 0,
                ),
              ),
              icon: Icons.people_outline,
              label: 'Operators (${visibleOperators.length})',
              onTap: () {
                setState(() {
                  _showOperators = !_showOperators;
                  if (!_showOperators) _selectedOperatorId = null;
                });
              },
            ),
            if (_showOperators)
              _layerTogglePill(
                active: _showConnections,
                activeColor: AppColors.govTeal,
                icon: Icons.alt_route,
                label: _showConnections
                    ? 'Links (${visibleOperators.length})'
                    : 'Links Off',
                onTap: () =>
                    setState(() => _showConnections = !_showConnections),
              ),
          ],
          _layerTogglePill(
            active: _showWaterSupply,
            activeColor: AppColors.waterBlue,
            icon: Icons.water_drop_outlined,
            label: 'Water (${waterPoints.length})',
            onTap: () {
              setState(() {
                _showWaterSupply = !_showWaterSupply;
                if (!_showWaterSupply) _selectedWaterId = null;
              });
            },
          ),
          if (_userLocation != null && userGhatTarget != null)
            _layerTogglePill(
              active: _showUserGhatLink,
              activeColor: AppColors.linkBlue,
              icon: Icons.route,
              label: _showUserGhatLink
                  ? 'My Ghat Link (${userGhatTarget.distanceKm.toStringAsFixed(1)} km)'
                  : 'My Ghat Link Off',
              onTap: () =>
                  setState(() => _showUserGhatLink = !_showUserGhatLink),
            ),
        ];

        final googleMapsBtn = Material(
          color: AppColors.govNavy,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Color(0xFF1E3A8A)),
          ),
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () async {
              double? destLat;
              double? destLng;
              if (_selectedGhatId != null) {
                final matched = widget.ghats.where((g) => g.id == _selectedGhatId);
                if (matched.isNotEmpty) {
                  destLat = matched.first.lat;
                  destLng = matched.first.lng;
                }
              }
              if (destLat == null && userGhatTarget != null) {
                destLat = userGhatTarget.ghat.lat;
                destLng = userGhatTarget.ghat.lng;
              }
              if (destLat == null && widget.ghats.isNotEmpty) {
                destLat = widget.ghats.first.lat;
                destLng = widget.ghats.first.lng;
              }
              if (destLat == null || destLng == null) return;
              final ok = await LocationService.openGoogleMapsDirections(
                destLat: destLat,
                destLng: destLng,
                origin: _userLocation,
              );
              if (!ok && mounted) {
                setState(() {
                  _locationStatus = 'Could not open Google Maps on this device.';
                });
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_rounded, size: 14, color: Colors.white),
                  const SizedBox(width: 5),
                  Text(
                    isCompactControls ? 'Maps Route' : 'Google Maps Route',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        );

        final myLocationBtn = Material(
          color: Colors.white.withValues(alpha: 0.96),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppColors.govBorder),
          ),
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _locating ? null : _handleShowMyLocation,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
                    _locating
                        ? 'Finding…'
                        : (isCompactControls ? 'Locate' : 'My location'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govSlate700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        );

        final resetViewBtn = Material(
          color: Colors.white.withValues(alpha: 0.96),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppColors.govBorder),
          ),
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _resetView,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: Icon(Icons.center_focus_strong, size: 14, color: AppColors.govSlate700),
            ),
          ),
        );

        final centerViewBtn = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            googleMapsBtn,
            const SizedBox(width: 5),
            myLocationBtn,
            const SizedBox(width: 5),
            resetViewBtn,
          ],
        );

        return Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
            height: widget.height,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapCtrl,
                  options: MapOptions(
                    initialCenter: _initialCenter(),
                    initialZoom: widget.ghats.length == 1 ? 13.0 : 9.4,
                    minZoom: 7,
                    maxZoom: 18,
                    onTap: (_, _) {
                      if (_selectedGhatId != null ||
                          _selectedOperatorId != null ||
                          _selectedWaterId != null) {
                        setState(() {
                          _selectedGhatId = null;
                          _selectedOperatorId = null;
                          _selectedWaterId = null;
                        });
                      }
                    },
                    onPositionChanged: (pos, _) {
                      _currentZoom = pos.zoom;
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
                    if (_showUserGhatLink && _userLocation != null && userGhatTarget != null)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: [
                              LatLng(_userLocation!.lat, _userLocation!.lng),
                              LatLng(userGhatTarget.ghat.lat, userGhatTarget.ghat.lng),
                            ],
                            strokeWidth: 2.6,
                            color: AppColors.linkBlue.withValues(alpha: 0.92),
                            pattern: StrokePattern.dashed(segments: const [7, 6]),
                          ),
                        ],
                      ),
                    if (_showOperators && _showConnections)
                      PolylineLayer(
                        polylines: visibleOperators.map((op) {
                          final target = ghatById[op.assignedGhatId]!;
                          final st = widget.liveStates?[target.id];
                          final highlighted = selectedOperator?.id == op.id ||
                              selectedGhat?.id == target.id;
                          final riskColor = getRiskColor(_riskForGhat(target, st));
                          return Polyline(
                            points: [LatLng(op.lat, op.lng), LatLng(target.lat, target.lng)],
                            strokeWidth: highlighted ? 2.5 : 1.6,
                            color: highlighted
                                ? riskColor.withValues(alpha: 0.95)
                                : const Color(0xFF6366F1).withValues(alpha: 0.55),
                            pattern: StrokePattern.dashed(segments: const [6, 7]),
                          );
                        }).toList(),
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
                        // Ghat Pulsing Markers
                        ...ghats.map((g) {
                          final st = widget.liveStates?[g.id];
                          final risk = _riskForGhat(g, st);
                          final color = getRiskColor(risk);
                          final isSelected = selectedGhat?.id == g.id;
                          final coreSize = isSelected ? 20.0 : 14.0;
                          return Marker(
                            point: LatLng(g.lat, g.lng),
                            width: 44,
                            height: 44,
                            child: GestureDetector(
                              onTap: () => _selectGhat(g, useInlineOverlay: useInlineOverlay),
                              child: AnimatedBuilder(
                                animation: _pulseCtrl,
                                builder: (_, _) {
                                  final ringScale = 1.0 + (_pulseCtrl.value * 1.25);
                                  final ringOpacity = (1.0 - _pulseCtrl.value) * 0.65;
                                  return Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Transform.scale(
                                        scale: ringScale,
                                        child: Container(
                                          width: coreSize * 1.6,
                                          height: coreSize * 1.6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: color.withValues(alpha: ringOpacity),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: coreSize,
                                        height: coreSize,
                                        decoration: BoxDecoration(
                                          color: color,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.95),
                                            width: 2.2,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: color.withValues(alpha: 0.55),
                                              blurRadius: 10,
                                            ),
                                            const BoxShadow(
                                              color: Color(0x44000000),
                                              blurRadius: 4,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          );
                        }),

                        // Active Operator Triangle Markers
                        if (_showOperators)
                          ...visibleOperators.map((op) {
                            final isSelected = selectedOperator?.id == op.id;
                            final size = isSelected ? 24.0 : 18.0;
                            final color = _opStatusColor(op.status);
                            return Marker(
                              point: LatLng(op.lat, op.lng),
                              width: 32,
                              height: 32,
                              child: GestureDetector(
                                onTap: () =>
                                    _selectOperator(op, useInlineOverlay: useInlineOverlay),
                                child: Center(
                                  child: CustomPaint(
                                    size: Size(size, size),
                                    painter: _TriangleMarkerPainter(fillColor: color),
                                  ),
                                ),
                              ),
                            );
                          }),

                        // Water Supply Diamond Markers
                        if (_showWaterSupply)
                          ...waterPoints.map((w) {
                            final isSelected = selectedWater?.id == w.id;
                            final size = isSelected ? 20.0 : 15.0;
                            final fill = w.status == 'Critical'
                                ? AppColors.critRed
                                : w.status == 'Low Stock'
                                    ? AppColors.warnOrange
                                    : AppColors.waterBlue;
                            return Marker(
                              point: LatLng(w.lat, w.lng),
                              width: 30,
                              height: 30,
                              child: GestureDetector(
                                onTap: () =>
                                    _selectWater(w, useInlineOverlay: useInlineOverlay),
                                child: Center(
                                  child: Transform.rotate(
                                    angle: math.pi / 4,
                                    child: Container(
                                      width: size,
                                      height: size,
                                      decoration: BoxDecoration(
                                        color: fill,
                                        borderRadius: BorderRadius.circular(3.5),
                                        border: Border.all(color: Colors.white, width: 2),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x660284C7),
                                            blurRadius: 6,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: Container(
                                          width: 4.5,
                                          height: 4.5,
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ],
                ),

                // Top Layer Toggle Pills + Center View Button (non-overlapping on phone & tablet)
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: isCompactControls
                      ? Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ...layerPills,
                            centerViewBtn,
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: layerPills,
                              ),
                            ),
                            const SizedBox(width: 8),
                            centerViewBtn,
                          ],
                        ),
                ),

                // Bottom Legend + Zoom Controls (non-overlapping Row)
                if (_locationStatus != null)
                  Positioned(
                    top: isCompactControls ? 82 : 52,
                    right: 10,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 270),
                      child: Material(
                        color: Colors.white.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(8),
                        elevation: 3,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.info_outline, size: 14, color: AppColors.warnOrange),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _locationStatus!,
                                  style: const TextStyle(fontSize: 11, color: AppColors.govSlate700),
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                onTap: () => setState(() => _locationStatus = null),
                                child: const Icon(Icons.close, size: 14, color: AppColors.govMuted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.govBorder),
                              boxShadow: const [
                                BoxShadow(color: Color(0x14000000), blurRadius: 6),
                              ],
                            ),
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _legendShapeDot(AppColors.safeGreen,
                                    widget.isUserPortal ? 'Peaceful' : 'Ghat'),
                                if (!widget.isUserPortal)
                                  _legendTriangle(
                                      AppColors.indigoOperator, 'Operator'),
                                _legendDiamond(AppColors.waterBlue, 'Water'),
                                if (_userLocation != null)
                                  _legendShapeDot(AppColors.linkBlue, 'You'),
                                if (!isCompactLegend) ...[
                                  if (!widget.isUserPortal)
                                    _legendDashedLine(
                                        AppColors.govTeal, 'Link'),
                                  if (_userLocation != null &&
                                      _showUserGhatLink)
                                    _legendDashedLine(
                                        AppColors.linkBlue, 'My Ghat'),
                                  const SizedBox(width: 2),
                                  _legendShapeDot(AppColors.warnOrange,
                                      widget.isUserPortal ? 'Moderate' : 'Warn'),
                                  _legendShapeDot(AppColors.busyOrange, 'Busy'),
                                  _legendShapeDot(AppColors.critRed,
                                      widget.isUserPortal ? 'Heavy' : 'Crit'),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.white.withValues(alpha: 0.96),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: AppColors.govBorder),
                        ),
                        elevation: 2,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: () =>
                                  _moveCamera(_mapCtrl.camera.center, _currentZoom + 0.8),
                              child: const SizedBox(
                                width: 30,
                                height: 28,
                                child: Icon(Icons.add, size: 16, color: AppColors.govText),
                              ),
                            ),
                            const SizedBox(width: 30, child: Divider(height: 1)),
                            InkWell(
                              onTap: () =>
                                  _moveCamera(_mapCtrl.camera.center, _currentZoom - 0.8),
                              child: const SizedBox(
                                width: 30,
                                height: 28,
                                child: Icon(Icons.remove, size: 16, color: AppColors.govText),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Floating Selected Overlay Card on wide/tablet map
                if (useInlineOverlay &&
                    (selectedGhat != null ||
                        selectedOperator != null ||
                        selectedWater != null))
                  Positioned(
                    left: 12,
                    bottom: 46,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 400,
                        maxHeight: widget.height - 108,
                      ),
                      child: SingleChildScrollView(
                        child: selectedGhat != null
                            ? _buildGhatDetailCard(
                                selectedGhat,
                                visibleOperators,
                                useInlineOverlay: true,
                                onClose: () => setState(() => _selectedGhatId = null),
                              )
                            : selectedOperator != null
                                ? _buildOperatorDetailCard(
                                    selectedOperator,
                                    ghatById,
                                    useInlineOverlay: true,
                                    onClose: () =>
                                        setState(() => _selectedOperatorId = null),
                                  )
                                : _buildWaterDetailCard(
                                    selectedWater!,
                                    ghatById,
                                    useInlineOverlay: true,
                                    onClose: () =>
                                        setState(() => _selectedWaterId = null),
                                  ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  Widget _layerTogglePill({
    required bool active,
    required Color activeColor,
    Widget? leading,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: active ? activeColor : Colors.white.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(8),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? activeColor : AppColors.govBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading, const SizedBox(width: 5)],
              Icon(
                icon,
                size: 13,
                color: active ? Colors.white : AppColors.govSlate700,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : AppColors.govSlate700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendShapeDot(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.govSecondary,
          ),
        ),
      ],
    );
  }

  Widget _legendTriangle(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(9, 9),
          painter: _TriangleMarkerPainter(fillColor: c, strokeWidth: 0),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.govSecondary,
          ),
        ),
      ],
    );
  }

  Widget _legendDiamond(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.govSecondary,
          ),
        ),
      ],
    );
  }

  Widget _legendDashedLine(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(width: 5, height: 2, color: c),
            const SizedBox(width: 2),
            Container(width: 5, height: 2, color: c),
          ],
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.govSecondary,
          ),
        ),
      ],
    );
  }

  void _openGhatModal(GhatData g) {
    final ghatById = {for (final item in widget.ghats) item.id: item};
    final visibleOperators = kActiveMapOperators
        .where((op) => ghatById.containsKey(op.assignedGhatId))
        .toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: _buildGhatDetailCard(
            g,
            visibleOperators,
            useInlineOverlay: false,
            onClose: () => Navigator.pop(sheetContext),
          ),
        ),
      ),
    );
  }

  void _openOperatorModal(MapOperator op) {
    final ghatById = {for (final item in widget.ghats) item.id: item};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: _buildOperatorDetailCard(
            op,
            ghatById,
            useInlineOverlay: false,
            onClose: () => Navigator.pop(sheetContext),
          ),
        ),
      ),
    );
  }

  void _openWaterModal(_WaterMapPoint w) {
    final ghatById = {for (final item in widget.ghats) item.id: item};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: _buildWaterDetailCard(
            w,
            ghatById,
            useInlineOverlay: false,
            onClose: () => Navigator.pop(sheetContext),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildWayfindingMapSection(GhatData g) {
    final meta = _wayfindingMapsByGhat[g.id];
    if (meta == null) return const [];

    final baseUrl = ApiService().baseUrl;
    return [
      const SizedBox(height: 10),
      Material(
        color: const Color(0xFFF8FAFC),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showWayfindingImagePopup(
            context,
            ghatId: g.id,
            ghatName: g.name,
            imageUrl: meta.imageUrl,
            baseUrl: baseUrl,
          ),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: SizedBox(
                    width: 88,
                    height: 50,
                    child: Image.network(
                      meta.resolveUrl(baseUrl),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: Color(0xFFE2E8F0),
                        child: Icon(Icons.map_outlined,
                            size: 20, color: AppColors.govMuted),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ghat Map',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                        ),
                      ),
                      Text(
                        'Tap to zoom',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.govMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.open_in_full_rounded,
                  size: 16,
                  color: AppColors.govTeal,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildGhatDetailCard(
    GhatData g,
    List<MapOperator> visibleOperators, {
    required bool useInlineOverlay,
    required VoidCallback onClose,
  }) {
    final st = widget.liveStates?[g.id];
    final crowd = st?.currentCrowd ?? g.occupancy;
    final cap = st?.capacity ?? g.capacity;
    final density = st?.densityPct ?? g.crowdDensity;
    final risk = _riskForGhat(g, st);
    final color = getRiskColor(risk);
    final fmt = NumberFormat('#,##,###');
    final assignedOps = widget.isUserPortal
        ? const <MapOperator>[]
        : visibleOperators.where((op) => op.assignedGhatId == g.id).toList();
    final nearbyServices =
        _serviceItems.where((s) => s.ghatId == g.id).take(6).toList();
    final comfortLabel = density < 30
        ? 'PEACEFUL'
        : density <= 55
            ? 'MODERATE'
            : density <= 80
                ? 'BUSY'
                : 'HEAVY CROWD';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        boxShadow: useInlineOverlay
            ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6))]
            : null,
      ),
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
                      g.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      g.districtFull,
                      style: GovStyles.tabular(
                        fontSize: 10.5,
                        color: AppColors.govMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  widget.isUserPortal ? comfortLabel : risk.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _closeIconButton(onClose),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: widget.isUserPortal
                ? [
                    _overlayStat('COMFORT', comfortLabel, color),
                    _overlayStat(
                        'CROWD LEVEL', '${density.toStringAsFixed(0)}%', color),
                    _overlayStat('VISITORS', fmt.format(crowd), AppColors.govText),
                    _overlayStat('CAPACITY', fmt.format(cap), AppColors.govMuted),
                  ]
                : [
                    _overlayStat('LIVE CROWD', fmt.format(crowd), AppColors.govText),
                    _overlayStat('OCCUPANCY', '${density.toStringAsFixed(1)}%', color),
                    _overlayStat('CAPACITY', fmt.format(cap), AppColors.govMuted),
                    _overlayStat('CAMERAS', '${g.camerasCount}', AppColors.govTeal),
                  ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (density / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: const Color(0x0F000000),
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  widget.isUserPortal
                      ? (density < 50
                          ? 'Recommended for comfortable Snanam'
                          : 'Moderate to high visitor flow')
                      : 'AI Prediction: ${g.aiTrend}',
                  style: GovStyles.tabular(fontSize: 10, color: AppColors.govMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                g.lastUpdated,
                style: GovStyles.tabular(fontSize: 10, color: AppColors.govMuted),
              ),
            ],
          ),
          ..._buildWayfindingMapSection(g),
          if (assignedOps.isNotEmpty || nearbyServices.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 8),
            if (assignedOps.isNotEmpty) ...[
              Text(
                'ASSIGNED OPERATORS (${assignedOps.length})',
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govSubtle,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: assignedOps.map((op) {
                  final dist = _distanceLabel(op.lat, op.lng, g.lat, g.lng);
                  return Material(
                    color: const Color(0xFFEEF2FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: const BorderSide(color: Color(0xFFC7D2FE)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        if (!useInlineOverlay) onClose();
                        _selectOperator(op, useInlineOverlay: useInlineOverlay);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        child: Text(
                          '▲ ${op.name} ($dist)',
                          style: GovStyles.tabular(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF4338CA),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (nearbyServices.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'NEARBY GHAT SERVICES (${nearbyServices.length})',
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govSubtle,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: nearbyServices.map((srv) {
                  return Material(
                    color: const Color(0xFFF0FDFA),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                      side: const BorderSide(color: Color(0xFF99F6E4)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        if (!useInlineOverlay) onClose();
                        widget.onOpenServiceCategory?.call(srv.category);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.isUserPortal
                                  ? (kServiceCategories
                                          .where((c) => c.id == srv.category)
                                          .firstOrNull
                                          ?.shortLabel ??
                                      srv.category)
                                  : srv.id,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF115E59),
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(Icons.north_east, size: 11, color: Color(0xFF115E59)),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildOperatorDetailCard(
    MapOperator op,
    Map<String, GhatData> ghatById, {
    required bool useInlineOverlay,
    required VoidCallback onClose,
  }) {
    final opColor = _opStatusColor(op.status);
    final linkedGhat = ghatById[op.assignedGhatId];
    final linkedSt = (linkedGhat != null && widget.liveStates != null)
        ? widget.liveStates![linkedGhat.id]
        : null;
    final linkedCrowd = linkedSt?.currentCrowd ?? linkedGhat?.occupancy ?? 0;
    final linkedRisk = linkedGhat != null ? _riskForGhat(linkedGhat, linkedSt) : 'safe';
    final dist = linkedGhat != null
        ? _distanceLabel(op.lat, op.lng, linkedGhat.lat, linkedGhat.lng)
        : 'N/A';
    final nearbyServices = _serviceItems
        .where((s) => s.ghatId == op.assignedGhatId)
        .take(2)
        .toList();
    final fmt = NumberFormat('#,##,###');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.indigoOperator.withValues(alpha: 0.28)),
        boxShadow: useInlineOverlay
            ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6))]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CustomPaint(
                size: const Size(12, 12),
                painter: _TriangleMarkerPainter(fillColor: opColor, strokeWidth: 0),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  op.name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: opColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _opStatusLabel(op.status),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: opColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _closeIconButton(onClose),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${op.role} • ${op.badgeId}',
            style: GovStyles.tabular(fontSize: 11, color: AppColors.govMuted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.phone, size: 12, color: AppColors.indigoOperator),
                  const SizedBox(width: 4),
                  Text(
                    op.phone,
                    style: GovStyles.tabular(fontSize: 11, color: AppColors.govSecondary),
                  ),
                ],
              ),
              Text(
                '${op.shift} • Ping ${op.lastPing}',
                style: GovStyles.tabular(fontSize: 10.5, color: AppColors.govSubtle),
              ),
            ],
          ),
          if (linkedGhat != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.govSurfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.govBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ASSIGNED GHAT ($dist AWAY)',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.govSubtle,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(Icons.location_on, size: 13, color: AppColors.govTeal),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                linkedGhat.name,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.govText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Live Crowd: ${fmt.format(linkedCrowd)} • Risk: ${linkedRisk.toUpperCase()}',
                          style: GovStyles.tabular(
                            fontSize: 10,
                            color: AppColors.govMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () {
                      if (!useInlineOverlay) onClose();
                      _selectGhat(linkedGhat, useInlineOverlay: useInlineOverlay);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.govTeal,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Focus Ghat', style: TextStyle(fontSize: 10.5)),
                  ),
                ],
              ),
            ),
          ],
          if (nearbyServices.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'NEARBY ASSIGNED SERVICES (${nearbyServices.length})',
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: AppColors.govSubtle,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 6),
            ...nearbyServices.map((srv) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: const BorderSide(color: AppColors.govBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        if (!useInlineOverlay) onClose();
                        widget.onOpenServiceCategory?.call(srv.category);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    srv.title,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.govText,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${srv.id} • ${srv.assignedUnit}',
                                    style: GovStyles.tabular(
                                      fontSize: 10,
                                      color: AppColors.govMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Text(
                              'Open',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.govTeal,
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(Icons.north_east, size: 12, color: AppColors.govTeal),
                          ],
                        ),
                      ),
                    ),
                  ),
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildWaterDetailCard(
    _WaterMapPoint w,
    Map<String, GhatData> ghatById, {
    required bool useInlineOverlay,
    required VoidCallback onClose,
  }) {
    final badgeBg = w.status == 'Critical'
        ? AppColors.critRed.withValues(alpha: 0.12)
        : w.status == 'Low Stock'
            ? AppColors.warnOrange.withValues(alpha: 0.12)
            : AppColors.waterBlue.withValues(alpha: 0.12);
    final badgeColor = w.status == 'Critical'
        ? AppColors.critDark
        : w.status == 'Low Stock'
            ? const Color(0xFFB45309)
            : const Color(0xFF0369A1);
    final linkedGhat = ghatById[w.ghatId];
    final fmt = NumberFormat('#,##,###');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.waterBlue.withValues(alpha: 0.3)),
        boxShadow: useInlineOverlay
            ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6))]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.water_drop, size: 16, color: AppColors.waterBlue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  w.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  w.status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _closeIconButton(onClose),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${w.id} • ${w.unit} • ${w.district}',
            style: GovStyles.tabular(fontSize: 10.5, color: AppColors.govMuted),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.govSurfaceAlt,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.govBorder),
            ),
            child: Row(
              children: [
                _overlayStat('DISPATCHED', fmt.format(w.dispatched), AppColors.govText),
                _overlayStat('SUPPLIED', fmt.format(w.supplied), AppColors.govTeal),
                _overlayStat('REMAINING', fmt.format(w.remaining), AppColors.waterBlue),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (linkedGhat != null)
                OutlinedButton(
                  onPressed: () {
                    if (!useInlineOverlay) onClose();
                    _selectGhat(linkedGhat, useInlineOverlay: useInlineOverlay);
                  },
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.govSurfaceMuted,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                  ),
                  child: Text('Focus ${linkedGhat.name}', style: const TextStyle(fontSize: 10.5)),
                ),
              ElevatedButton.icon(
                onPressed: () {
                  if (!useInlineOverlay) onClose();
                  widget.onOpenServiceCategory?.call('water-supply');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.waterBlue,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  minimumSize: Size.zero,
                ),
                icon: const Icon(Icons.north_east, size: 12),
                label: const Text('Water Dashboard', style: TextStyle(fontSize: 10.5)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _overlayStat(String label, String val, Color valueColor) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: AppColors.govSubtle,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            val,
            style: GovStyles.tabular(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _closeIconButton(VoidCallback onClose) {
    return Material(
      color: const Color(0x0D000000),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onClose,
        child: const SizedBox(
          width: 24,
          height: 24,
          child: Icon(Icons.close, size: 14, color: AppColors.govMuted),
        ),
      ),
    );
  }
}

class _TriangleMarkerPainter extends CustomPainter {
  final Color fillColor;
  final double strokeWidth;

  const _TriangleMarkerPainter({
    required this.fillColor,
    this.strokeWidth = 2.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height * 0.08)
      ..lineTo(size.width * 0.92, size.height * 0.88)
      ..lineTo(size.width * 0.08, size.height * 0.88)
      ..close();

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.35), 3, false);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    if (strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TriangleMarkerPainter old) =>
      old.fillColor != fillColor || old.strokeWidth != strokeWidth;
}
