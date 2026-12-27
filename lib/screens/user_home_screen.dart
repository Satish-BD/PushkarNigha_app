import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/ghat_map_widget.dart';
import '../widgets/wayfinding_map_viewer.dart';

class UserHomeScreen extends StatefulWidget {
  final void Function({String? category, String? ghatId})? onOpenServices;
  final VoidCallback? onOpenGhats;
  final VoidCallback? onOpenHelp;

  const UserHomeScreen({
    super.key,
    this.onOpenServices,
    this.onOpenGhats,
    this.onOpenHelp,
  });

  @override
  State<UserHomeScreen> createState() => _UserHomeScreenState();
}

class _UserHomeScreenState extends State<UserHomeScreen> {
  final ApiService _api = ApiService();
  final Map<String, GhatCounterState> _liveStates = {};
  final Map<String, int> _parkingOverrides = {};
  List<ServiceItem> _serviceItems = buildInitialServiceItems();
  List<Map<String, dynamic>> _advisories = [];

  DateTime _lastRefresh = DateTime.now();
  bool _refreshing = false;
  Timer? _syncTimer;
  int _lastAdvisoryVer = -1;
  int _lastServiceVer = -1;
  int _lastParkingVer = -1;
  UserPosition? _userLocation;
  bool _locatingUser = false;

  @override
  void initState() {
    super.initState();
    _fetchAll();
    _detectUserLocation();
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) => _fetchAll());
  }

  Future<void> _detectUserLocation() async {
    if (_locatingUser) return;
    setState(() => _locatingUser = true);
    final res = await LocationService.getCurrentPosition();
    if (!mounted) return;
    setState(() {
      if (res.position != null) {
        _userLocation = res.position;
      }
      _locatingUser = false;
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    await Future.wait([
      _fetchState(),
      _fetchServices(),
      _fetchParking(),
      _fetchAdvisories(),
    ]);
  }

  Future<void> _fetchAdvisories() async {
    try {
      final res = await _api.get('/api/advisories');
      if (res['success'] == true && res['advisories'] is List && mounted) {
        setState(() {
          _advisories = (res['advisories'] as List)
              .whereType<Map<String, dynamic>>()
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _manualRefresh(SocketProvider socket) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await Future.wait([_fetchAll(), socket.fetchData()]);
    if (mounted) {
      setState(() {
        _lastRefresh = DateTime.now();
        _refreshing = false;
      });
    }
  }

  Future<void> _fetchState() async {
    try {
      final res = await _api.get('/api/state');
      if (res['success'] == true &&
          res['state'] is Map<String, dynamic> &&
          mounted) {
        final raw = res['state'] as Map<String, dynamic>;
        setState(() {
          for (final g in kMonitoredGhats) {
            if (raw[g.id] is Map<String, dynamic>) {
              _liveStates[g.id] = GhatCounterState.fromJson(
                raw[g.id] as Map<String, dynamic>,
                g.capacity,
              );
            }
          }
          _lastRefresh = DateTime.now();
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchServices() async {
    try {
      final res = await _api.get('/api/services');
      if (res['success'] == true && res['items'] is List && mounted) {
        final parsed = (res['items'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ServiceItem.fromJson)
            .toList();
        if (parsed.isNotEmpty) {
          setState(() => _serviceItems = parsed);
        }
      }
    } catch (_) {}
  }

  Future<void> _fetchParking() async {
    try {
      final res = await _api.get('/api/parking');
      if (res['success'] == true &&
          res['parking'] is Map<String, dynamic> &&
          mounted) {
        final pMap = res['parking'] as Map<String, dynamic>;
        setState(() {
          for (final entry in pMap.entries) {
            if (entry.value is Map) {
              final occ = (entry.value['occupiedSpaces'] as num?)?.toInt();
              if (occ != null) _parkingOverrides[entry.key] = occ;
            }
          }
        });
      }
    } catch (_) {}
  }

  double _densityFor(GhatData g) {
    final st = _liveStates[g.id];
    return st != null ? st.densityPct : g.crowdDensity;
  }

  int _totalFreeParkingSpaces() {
    int totalFree = 0;
    for (final p in kServiceLocationPoints) {
      if (p.category == 'transport' && p.totalSpaces != null) {
        final occ = _parkingOverrides[p.id] ?? p.occupiedSpaces ?? 0;
        totalFree += (p.totalSpaces! - occ).clamp(0, p.totalSpaces!);
      }
    }
    return totalFree;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final socket = context.watch<SocketProvider>();
    if (_lastAdvisoryVer != socket.advisoryVersion) {
      _lastAdvisoryVer = socket.advisoryVersion;
      if (socket.advisoryVersion > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fetchAdvisories());
      }
    }
    if (_lastServiceVer != socket.serviceVersion) {
      _lastServiceVer = socket.serviceVersion;
      if (socket.serviceVersion > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fetchServices());
      }
    }
    if (_lastParkingVer != socket.parkingVersion) {
      _lastParkingVer = socket.parkingVersion;
      if (socket.parkingVersion > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fetchParking());
      }
    }
    final fmt = NumberFormat('#,##,###', 'en_IN');

    final userName = (auth.user?.name.trim().isNotEmpty == true)
        ? auth.user!.name.trim()
        : 'Pilgrim';

    // Sort ghats by safety + proximity to user's current location (when available)
    final sortedByComfort = List<GhatData>.from(kMonitoredGhats)
      ..sort((a, b) {
        final da = _userLocation != null
            ? LocationService.distanceKm(
                _userLocation!.lat, _userLocation!.lng, a.lat, a.lng)
            : null;
        final db = _userLocation != null
            ? LocationService.distanceKm(
                _userLocation!.lat, _userLocation!.lng, b.lat, b.lng)
            : null;
        return GhatSafetyHelper.safetyRankScore(_densityFor(a), da)
            .compareTo(GhatSafetyHelper.safetyRankScore(_densityFor(b), db));
      });
    final bestGhat = sortedByComfort.first;
    final bestDensity = _densityFor(bestGhat);
    final peacefulCount =
        kMonitoredGhats.where((g) => _densityFor(g) < 55).length;
    final freeParking = _totalFreeParkingSpaces();
    final activeFacilitiesCount =
        _serviceItems.where((s) => s.status != 'resolved').length;

    return Material(
      color: AppColors.govBg,
      child: RefreshIndicator(
        onRefresh: () => _manualRefresh(socket),
        child: LayoutBuilder(
          builder: (context, viewport) {
            final isTablet = viewport.maxWidth >= 680;
            final pad = isTablet ? 20.0 : 14.0;

            return ListView(
              padding: EdgeInsets.all(pad),
              children: [
                // ── Pilgrim Welcome Header ──
                GovHeaderCard(
                  eyebrow: 'GODAVARI PUSHKARALU 2027 • PILGRIM PORTAL',
                  title: 'Namaskaram, $userName',
                  description:
                      'Check live ghat crowd comfort, drinking water kiosks, medical camps, toilets, free shuttles & parking.',
                  trailing: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.mainStatBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.mainStatBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const PulseDot(
                                color: AppColors.safeGreen, size: 7),
                            const SizedBox(width: 6),
                            Text(
                              'Updated ${DateFormat('hh:mm a').format(_lastRefresh)}',
                              style: GovStyles.tabular(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.emeraldText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          onTap: () => _manualRefresh(socket),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.govBorder),
                            ),
                            child: _refreshing
                                ? const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.govTeal,
                                    ),
                                  )
                                : const Icon(
                                    Icons.refresh_rounded,
                                    size: 17,
                                    color: AppColors.govMuted,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ── Quick Pilgrim Shortcuts ──
                _buildQuickActionsStrip(),
                const SizedBox(height: 14),

                // ── Live Info & Advisories from Admin / Operators ──
                _buildAdvisoriesSection(socket),

                // ── 4 Pilgrim-Friendly Summary Cards ──
                _buildSummaryGrid(
                  width: viewport.maxWidth,
                  peacefulCount: peacefulCount,
                  bestGhat: bestGhat,
                  bestDensity: bestDensity,
                  freeParking: fmt.format(freeParking),
                  activeFacilities: activeFacilitiesCount,
                ),
                const SizedBox(height: 16),

                // ── Interactive Ghat & Facility Locator Map ──
                _buildMapSection(isTablet),
                const SizedBox(height: 16),

                // ── Recommended Peaceful Ghats Now ──
                _buildRecommendedGhatsSection(sortedByComfort, viewport.maxWidth),
                const SizedBox(height: 16),

                // ── All 6 Ghat Services Directory ──
                _buildServicesDirectorySection(viewport.maxWidth),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickActionsStrip() {
    final actions = [
      (
        'Ghat Maps',
        Icons.map_outlined,
        AppColors.govTeal,
        () => showQuickWayfindingMapsSheet(context),
      ),
      (
        'Drinking Water',
        Icons.water_drop_outlined,
        AppColors.waterBlue,
        () => widget.onOpenServices?.call(category: 'water-supply'),
      ),
      (
        'Medical & 108',
        Icons.medical_services_outlined,
        AppColors.critRed,
        () => widget.onOpenServices?.call(category: 'medical'),
      ),
      (
        'Toilets',
        Icons.wc_rounded,
        AppColors.govTeal,
        () => widget.onOpenServices?.call(category: 'sanitation'),
      ),
      (
        'Feeding Rooms',
        Icons.child_care_outlined,
        const Color(0xFFDB2777),
        () => widget.onOpenServices?.call(category: 'feeding-rooms'),
      ),
      (
        'Shuttles & Parking',
        Icons.directions_bus_outlined,
        AppColors.transportEmerald,
        () => widget.onOpenServices?.call(category: 'transport'),
      ),
      (
        'Lost & Found',
        Icons.person_search_outlined,
        AppColors.warnOrange,
        () => widget.onOpenServices?.call(category: 'lost-found'),
      ),
      (
        'Emergency SOS',
        Icons.sos_rounded,
        const Color(0xFFB91C1C),
        () => widget.onOpenHelp?.call(),
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: actions.map((a) {
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: a.$4,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.govBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: a.$3.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Icon(a.$2, size: 16, color: a.$3),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        a.$1,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSummaryGrid({
    required double width,
    required int peacefulCount,
    required GhatData bestGhat,
    required double bestDensity,
    required String freeParking,
    required int activeFacilities,
  }) {
    final cols = width >= 900 ? 4 : 2;
    const spacing = 10.0;
    final cardWidth = ((width - (width >= 680 ? 40 : 28) - spacing * (cols - 1) - 0.5) / cols)
        .floorToDouble();

    final cards = [
      _HomeStatSpec(
        label: 'Comfortable Ghats',
        value: '$peacefulCount / ${kMonitoredGhats.length}',
        sub: 'Peaceful or moderate flow',
        icon: Icons.temple_hindu_outlined,
        color: AppColors.safeGreen,
        onTap: widget.onOpenGhats,
      ),
      _HomeStatSpec(
        label: 'Best Ghat Now',
        value: bestGhat.name.replaceAll(' Ghat', ''),
        sub: '${bestDensity.toStringAsFixed(0)}% crowd • Least wait',
        icon: Icons.thumb_up_alt_outlined,
        color: AppColors.govTeal,
        onTap: () => _openGhatDetailsSheet(bestGhat),
      ),
      _HomeStatSpec(
        label: 'Free Parking Slots',
        value: freeParking,
        sub: 'Live holding-area spaces',
        icon: Icons.local_parking_rounded,
        color: AppColors.transportEmerald,
        onTap: () => widget.onOpenServices?.call(category: 'transport'),
      ),
      _HomeStatSpec(
        label: 'Active Help & Camps',
        value: '$activeFacilities',
        sub: 'Water, medical, toilets & booths',
        icon: Icons.support_agent_rounded,
        color: AppColors.waterBlue,
        onTap: () => widget.onOpenServices?.call(),
      ),
    ];

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: cards.map((c) {
        return SizedBox(
          width: cardWidth,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: c.onTap,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.govBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            c.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.govMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: c.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(c.icon, size: 15, color: c.color),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.value,
                      style: GovStyles.tabular(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.sub,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.govSubtle,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMapSection(bool isTablet) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: GovStyles.govCardDecoration(borderRadius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ghats & Drinking Water Map',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tap any ghat pin to check crowd comfort & facilities, or tap My Location to find the nearest ghat.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.govMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => showQuickWayfindingMapsSheet(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      minimumSize: const Size(0, 30),
                      side: const BorderSide(color: AppColors.govTeal),
                    ),
                    icon: const Icon(Icons.map_outlined,
                        size: 14, color: AppColors.govTeal),
                    label: const Text(
                      'Ghat Maps',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govTeal,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: widget.onOpenGhats,
                    icon: const Icon(Icons.list_alt_rounded, size: 15),
                    label: const Text(
                      'All 12 Ghats',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          GhatMapWidget(
            ghats: kMonitoredGhats,
            liveStates: _liveStates,
            showOperators: false,
            isUserPortal: true,
            height: isTablet ? 400 : 310,
            onOpenServiceCategory: (cat) =>
                widget.onOpenServices?.call(category: cat),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendedGhatsSection(
    List<GhatData> sortedGhats,
    double width,
  ) {
    final topRecommended = sortedGhats.take(4).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: GovStyles.govCardDecoration(borderRadius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _userLocation != null
                          ? 'Safest Ghats Near Your Location'
                          : 'Recommended Safest Ghats',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _userLocation != null
                          ? 'Ranked by lowest crowd rush & shortest distance from your GPS location.'
                          : 'Enable location to rank safest ghats closest to you.',
                      style: const TextStyle(fontSize: 11, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: _locatingUser ? null : _detectUserLocation,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: const Size(0, 28),
                      side: BorderSide(
                        color: _userLocation != null
                            ? AppColors.safeGreen
                            : AppColors.govBorder,
                      ),
                      foregroundColor: _userLocation != null
                          ? AppColors.safeGreen
                          : AppColors.linkBlue,
                    ),
                    icon: _locatingUser
                        ? const SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location, size: 13),
                    label: Text(
                      _userLocation != null ? 'GPS On' : 'Near Me',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: widget.onOpenGhats,
                    child: const Text(
                      'View All',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...topRecommended.map((g) {
            final density = _densityFor(g);
            final comfort = GhatSafetyHelper.comfortLabel(density);
            final color = GhatSafetyHelper.accentColor(density);
            final cardBg = GhatSafetyHelper.cardBgColor(density);
            final cardBorder = GhatSafetyHelper.cardBorderColor(density);
            final distKm = _userLocation != null
                ? LocationService.distanceKm(
                    _userLocation!.lat, _userLocation!.lng, g.lat, g.lng)
                : null;
            final ghatServices =
                _serviceItems.where((s) => s.ghatId == g.id).toList();

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: cardBg,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  onTap: () => _openGhatDetailsSheet(g),
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: cardBorder, width: 1.3),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.name,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.govText,
                                    ),
                                  ),
                                  Text(
                                    distKm != null
                                        ? '${g.districtFull} • ${distKm.toStringAsFixed(1)} km away'
                                        : g.districtFull,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.govMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '$comfort • ${density.toStringAsFixed(0)}%',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Directions in Google Maps',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              onPressed: () =>
                                  LocationService.openGoogleMapsDirections(
                                destLat: g.lat,
                                destLng: g.lng,
                                origin: _userLocation,
                              ),
                              icon: const Icon(
                                Icons.directions_rounded,
                                size: 18,
                                color: AppColors.govNavy,
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded,
                                size: 18, color: AppColors.govMuted),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _miniFacilityChip(Icons.water_drop_outlined, 'Water'),
                            _miniFacilityChip(Icons.medical_services_outlined, 'Medical'),
                            _miniFacilityChip(Icons.wc_rounded, 'Bio-Toilets'),
                            _miniFacilityChip(Icons.directions_bus_outlined, 'Shuttle'),
                            _miniFacilityChip(
                              Icons.support_agent_outlined,
                              '${ghatServices.length} Services',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _miniFacilityChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: AppColors.govTeal),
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
      ),
    );
  }

  Widget _buildServicesDirectorySection(double width) {
    final cols = width >= 920
        ? 3
        : width >= 560
            ? 2
            : 1;
    const spacing = 10.0;
    final cardW = ((width - (width >= 680 ? 40 : 28) - spacing * (cols - 1) - 28 - 0.5) / cols)
        .floorToDouble();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: GovStyles.govCardDecoration(borderRadius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pilgrim Facilities & Ghat Services',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tap any category to view all locations, timings, availability, and helplines.',
                      style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: kServiceCategories.map((cat) {
              final count =
                  _serviceItems.where((s) => s.category == cat.id).length;
              return SizedBox(
                width: cardW,
                child: Material(
                  color: AppColors.govSurfaceAlt,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    onTap: () => widget.onOpenServices?.call(category: cat.id),
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: AppColors.govBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: cat.accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _catIcon(cat.id),
                              size: 18,
                              color: cat.accentColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        cat.label,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.govText,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                            color: AppColors.govBorder),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: GovStyles.tabular(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: cat.accentColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  cat.description,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.govMuted,
                                    height: 1.35,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  void _openGhatDetailsSheet(GhatData ghat) {
    final density = _densityFor(ghat);
    final comfort = GhatSafetyHelper.comfortLabel(density);
    final color = GhatSafetyHelper.accentColor(density);
    final distKm = _userLocation != null
        ? LocationService.distanceKm(
            _userLocation!.lat, _userLocation!.lng, ghat.lat, ghat.lng)
        : null;
    final ghatServices =
        _serviceItems.where((s) => s.ghatId == ghat.id).toList();
    final ghatPoints =
        kServiceLocationPoints.where((p) => p.ghatId == ghat.id).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          initialChildSize: 0.68,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ghat.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.govText,
                          ),
                        ),
                        Text(
                          distKm != null
                              ? '${ghat.districtFull} • ${distKm.toStringAsFixed(1)} km away'
                              : ghat.districtFull,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.govMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$comfort (${density.toStringAsFixed(0)}%)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => LocationService.openGoogleMapsDirections(
                    destLat: ghat.lat,
                    destLng: ghat.lng,
                    origin: _userLocation,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.govNavy,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.directions_rounded, size: 17),
                  label: const Text('Navigate in Google Maps'),
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (density / 100).clamp(0.0, 1.0),
                  minHeight: 7,
                  backgroundColor: AppColors.govSurfaceMuted,
                  color: color,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'FACILITIES & SERVICES AVAILABLE AT THIS GHAT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: AppColors.govMuted,
                ),
              ),
              const SizedBox(height: 8),
              ...ghatServices.map((srv) {
                final cat = kServiceCategories
                    .where((c) => c.id == srv.category)
                    .firstOrNull;
                final accent = cat?.accentColor ?? AppColors.govTeal;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.govSurfaceAlt,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.govBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(_catIcon(srv.category), size: 15, color: accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              srv.title,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.govText,
                              ),
                            ),
                          ),
                          Text(
                            srv.metricValue,
                            style: GovStyles.tabular(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        srv.notes,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.govSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${srv.assignedUnit} • Helpline: ${srv.contact}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.govMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              if (ghatPoints.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '${ghatPoints.length} mapped facility points available',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.govMuted,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onOpenServices?.call(ghatId: ghat.id);
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text('Explore All Services at ${ghat.name}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdvisoriesSection(SocketProvider socket) {
    final activeAlerts =
        socket.alerts.where((a) => !a.resolved).take(3).toList();
    if (_advisories.isEmpty && activeAlerts.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: GovStyles.govCardDecoration(borderRadius: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.campaign_rounded,
                    size: 18, color: AppColors.govTeal),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Official Updates from Admin & Ghat Control',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.govText,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.mainStatBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.mainStatBorder),
                  ),
                  child: Text(
                    '${_advisories.length + activeAlerts.length} LIVE',
                    style: GovStyles.tabular(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.emeraldText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ..._advisories.take(4).map((adv) {
              final severity = adv['severity']?.toString() ?? 'info';
              final (badge, bg, fg) = switch (severity) {
                'urgent' => (
                  'URGENT',
                  const Color(0xFFFEF2F2),
                  const Color(0xFFB91C1C)
                ),
                'warning' => (
                  'ADVISORY',
                  const Color(0xFFFFFBEB),
                  const Color(0xFFB45309)
                ),
                _ => (
                  'INFO',
                  const Color(0xFFF0F9FF),
                  const Color(0xFF0369A1)
                ),
              };
              final title = adv['title']?.toString() ?? 'Ghat Update';
              final msg = adv['message']?.toString() ?? '';
              final ghatName = adv['ghatName']?.toString() ?? 'All 12 Ghats';
              final postedBy = adv['postedBy']?.toString() ?? 'Control Room';
              final postedRole = adv['postedRole']?.toString() ?? 'ADMIN';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: fg.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: fg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.govText,
                            ),
                          ),
                        ),
                        Text(
                          ghatName,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                      ],
                    ),
                    if (msg.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        msg,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.govSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'Shared by $postedBy ($postedRole)',
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: AppColors.govMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
            ...activeAlerts.map((alert) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: AppColors.critRed.withValues(alpha: 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 16, color: AppColors.critRed),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${alert.location} • ${alert.severity.toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            alert.message,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.govSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  IconData _catIcon(String id) {
    switch (id) {
      case 'medical':
        return Icons.medical_services_outlined;
      case 'lost-found':
        return Icons.search_rounded;
      case 'water-supply':
        return Icons.water_drop_outlined;
      case 'sanitation':
        return Icons.wc_rounded;
      case 'feeding-rooms':
        return Icons.child_care_outlined;
      case 'rescue':
        return Icons.support_outlined;
      case 'transport':
        return Icons.directions_bus_outlined;
      default:
        return Icons.place_outlined;
    }
  }
}

class _HomeStatSpec {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _HomeStatSpec({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
    this.onTap,
  });
}
