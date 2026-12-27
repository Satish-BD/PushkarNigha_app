import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/wayfinding_map_viewer.dart';

class GhatsScreen extends StatefulWidget {
  final void Function({String? category, String? ghatId})? onOpenServices;

  const GhatsScreen({super.key, this.onOpenServices});

  @override
  State<GhatsScreen> createState() => _GhatsScreenState();
}

class _GhatsScreenState extends State<GhatsScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  final Map<String, GhatCounterState> _liveStates = {};
  final Map<String, int> _parkingOverrides = {};
  List<ServiceItem> _services = buildInitialServiceItems();

  String _districtFilter = 'all';
  String _comfortFilter = 'all'; // all | peaceful | moderate | busy
  String? _expandedGhatId;
  bool _refreshing = false;
  UserPosition? _userLocation;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _fetchAll();
    _detectLocation();
  }

  Future<void> _detectLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    final res = await LocationService.getCurrentPosition();
    if (!mounted) return;
    setState(() {
      if (res.position != null) {
        _userLocation = res.position;
      }
      _locating = false;
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    if (mounted) setState(() => _refreshing = true);
    try {
      final stateRes = await _api.get('/api/state');
      if (stateRes['success'] == true &&
          stateRes['state'] is Map<String, dynamic> &&
          mounted) {
        final raw = stateRes['state'] as Map<String, dynamic>;
        for (final g in kMonitoredGhats) {
          if (raw[g.id] is Map<String, dynamic>) {
            _liveStates[g.id] = GhatCounterState.fromJson(
              raw[g.id] as Map<String, dynamic>,
              g.capacity,
            );
          }
        }
      }
    } catch (_) {}

    try {
      final srvRes = await _api.get('/api/services');
      if (srvRes['success'] == true && srvRes['items'] is List && mounted) {
        final parsed = (srvRes['items'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ServiceItem.fromJson)
            .toList();
        if (parsed.isNotEmpty) _services = parsed;
      }
    } catch (_) {}

    try {
      final pRes = await _api.get('/api/parking');
      if (pRes['success'] == true &&
          pRes['parking'] is Map<String, dynamic> &&
          mounted) {
        final pMap = pRes['parking'] as Map<String, dynamic>;
        for (final e in pMap.entries) {
          if (e.value is Map) {
            final occ = (e.value['occupiedSpaces'] as num?)?.toInt();
            if (occ != null) _parkingOverrides[e.key] = occ;
          }
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _refreshing = false);
  }

  double _densityFor(GhatData g) =>
      _liveStates[g.id]?.densityPct ?? g.crowdDensity;

  int _crowdFor(GhatData g) => _liveStates[g.id]?.currentCrowd ?? g.occupancy;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##,###', 'en_IN');
    final query = _searchCtrl.text.trim().toLowerCase();

    final filtered = kMonitoredGhats.where((g) {
      if (_districtFilter != 'all' && g.district != _districtFilter) {
        return false;
      }
      final d = _densityFor(g);
      if (_comfortFilter == 'peaceful' && d >= 30) return false;
      if (_comfortFilter == 'moderate' && (d < 30 || d > 55)) return false;
      if (_comfortFilter == 'busy' && d <= 55) return false;
      if (query.isNotEmpty &&
          !'${g.name} ${g.districtFull}'.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList()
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

    return Material(
      color: AppColors.govBg,
      child: RefreshIndicator(
        onRefresh: _fetchAll,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            GovHeaderCard(
              eyebrow: 'GODAVARI PUSHKARALU • BATHING GHATS',
              title: 'All 12 Pushkar Ghats & Facilities',
              description:
                  'Compare crowd comfort across East Godavari, West Godavari & Khammam and inspect facilities at each ghat.',
              trailing: IconButton(
                onPressed: _refreshing ? null : _fetchAll,
                tooltip: 'Refresh crowd & facilities',
                icon: _refreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
            ),
            const SizedBox(height: 12),

            // Location-based Safest Ghat Recommendation Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _userLocation != null
                    ? const Color(0xFFECFDF5)
                    : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _userLocation != null
                      ? AppColors.safeGreen.withValues(alpha: 0.45)
                      : AppColors.govBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _userLocation != null
                        ? Icons.verified_user_outlined
                        : Icons.my_location_outlined,
                    size: 18,
                    color: _userLocation != null
                        ? AppColors.safeGreen
                        : AppColors.linkBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _userLocation != null && filtered.isNotEmpty
                          ? 'Safest nearby: ${filtered.first.name} (${LocationService.distanceKm(_userLocation!.lat, _userLocation!.lng, filtered.first.lat, filtered.first.lng).toStringAsFixed(1)} km • ${_densityFor(filtered.first).toStringAsFixed(0)}% crowd)'
                          : 'Detect your current location to rank safest ghats closest to you.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _locating ? null : _detectLocation,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: _locating
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location, size: 13),
                    label: Text(
                      _userLocation != null ? 'Refresh GPS' : 'Use Location',
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Search & Filters Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: GovStyles.govCardDecoration(borderRadius: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search ghat or location (e.g., Pushkar, Kovvur)...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close, size: 16),
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip('All Districts', _districtFilter == 'all',
                            () => setState(() => _districtFilter = 'all')),
                        ...kDistricts.map((d) => _filterChip(
                              d,
                              _districtFilter == d,
                              () => setState(() => _districtFilter = d),
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip('All Comfort', _comfortFilter == 'all',
                            () => setState(() => _comfortFilter = 'all')),
                        _filterChip(
                            'Peaceful (<30%)',
                            _comfortFilter == 'peaceful',
                            () => setState(() => _comfortFilter = 'peaceful'),
                            accent: AppColors.safeGreen),
                        _filterChip(
                            'Moderate (30–55%)',
                            _comfortFilter == 'moderate',
                            () => setState(() => _comfortFilter = 'moderate'),
                            accent: AppColors.warnOrange),
                        _filterChip(
                            'Busy (>55%)',
                            _comfortFilter == 'busy',
                            () => setState(() => _comfortFilter = 'busy'),
                            accent: AppColors.busyOrange),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (filtered.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: GovStyles.govCardDecoration(borderRadius: 10),
                alignment: Alignment.center,
                child: const Text(
                  'No ghats match your current search or filters.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.govMuted),
                ),
              )
            else
              ...filtered.map((g) {
                final density = _densityFor(g);
                final crowd = _crowdFor(g);
                final comfort = GhatSafetyHelper.comfortLabel(density);
                final color = GhatSafetyHelper.accentColor(density);
                final cardBg = GhatSafetyHelper.cardBgColor(density);
                final cardBorder = GhatSafetyHelper.cardBorderColor(density);
                final distKm = _userLocation != null
                    ? LocationService.distanceKm(
                        _userLocation!.lat, _userLocation!.lng, g.lat, g.lng)
                    : null;
                final isExpanded = _expandedGhatId == g.id;
                final ghatServices =
                    _services.where((s) => s.ghatId == g.id).toList();
                final ghatPoints = kServiceLocationPoints
                    .where((p) => p.ghatId == g.id)
                    .toList();
                final parkingLots = ghatPoints
                    .where((p) =>
                        p.category == 'transport' && p.totalSpaces != null)
                    .toList();

                int? freeSpaces;
                int? totalSpaces;
                if (parkingLots.isNotEmpty) {
                  freeSpaces = 0;
                  totalSpaces = 0;
                  for (final lot in parkingLots) {
                    final t = lot.totalSpaces!;
                    final occ =
                        _parkingOverrides[lot.id] ?? lot.occupiedSpaces ?? 0;
                    totalSpaces = totalSpaces! + t;
                    freeSpaces = freeSpaces! + (t - occ).clamp(0, t);
                  }
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cardBorder, width: 1.4),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => setState(() {
                          _expandedGhatId = isExpanded ? null : g.id;
                        }),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Icon(
                                      Icons.temple_hindu_outlined,
                                      size: 20,
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          g.name,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.govText,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          distKm != null
                                              ? '${g.districtFull} • ${distKm.toStringAsFixed(1)} km away'
                                              : g.districtFull,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.govMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Directions in Google Maps',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => LocationService
                                        .openGoogleMapsDirections(
                                      destLat: g.lat,
                                      destLng: g.lng,
                                      origin: _userLocation,
                                    ),
                                    icon: const Icon(
                                      Icons.directions_rounded,
                                      size: 20,
                                      color: AppColors.govNavy,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                          color: color.withValues(alpha: 0.35)),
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
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (density / 100).clamp(0.0, 1.0),
                                  minHeight: 6,
                                  backgroundColor: AppColors.govSurfaceMuted,
                                  color: color,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 12,
                                runSpacing: 4,
                                children: [
                                  _metaLabel(
                                    Icons.groups_outlined,
                                    'Visitors: ${fmt.format(crowd)} / ${fmt.format(g.capacity)}',
                                  ),
                                  if (freeSpaces != null && totalSpaces != null)
                                    _metaLabel(
                                      Icons.local_parking_rounded,
                                      'Parking: $freeSpaces / $totalSpaces Free',
                                    ),
                                  _metaLabel(
                                    Icons.support_agent_rounded,
                                    '${ghatServices.length} Services Active',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      isExpanded
                                          ? 'Hide facility details'
                                          : 'Tap to see all facilities at this ghat',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.govTeal,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    isExpanded
                                        ? Icons.keyboard_arrow_up
                                        : Icons.keyboard_arrow_down,
                                    size: 18,
                                    color: AppColors.govTeal,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      if (isExpanded) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'FACILITIES & SERVICES DETAILS',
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
                                final accent =
                                    cat?.accentColor ?? AppColors.govTeal;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.govSurfaceAlt,
                                    borderRadius: BorderRadius.circular(8),
                                    border:
                                        Border.all(color: AppColors.govBorder),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(
                                                  alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              cat?.shortLabel ?? srv.category,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            srv.metricValue,
                                            style: GovStyles.tabular(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: accent,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        srv.title,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.govText,
                                        ),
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
                                        'Station: ${srv.assignedUnit} • Helpline: ${srv.contact}',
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
                              const SizedBox(height: 6),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => showWayfindingImagePopup(
                                    context,
                                    ghatId: g.id,
                                    ghatName: g.name,
                                  ),
                                  icon: const Icon(Icons.map_outlined,
                                      size: 16, color: AppColors.govTeal),
                                  label: const Text(
                                    'View Ghat Map',
                                    style: TextStyle(
                                      color: AppColors.govTeal,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () => widget.onOpenServices
                                      ?.call(ghatId: g.id),
                                  icon: const Icon(Icons.location_on_outlined,
                                      size: 16),
                                  label: Text(
                                      'Open Full Services & Map for ${g.name}'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(
    String label,
    bool active,
    VoidCallback onTap, {
    Color accent = AppColors.govNavy,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: active ? accent : AppColors.govSurfaceMuted,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: active ? accent : AppColors.govBorder,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.govSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _metaLabel(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.govTeal),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.govSecondary,
          ),
        ),
      ],
    );
  }
}
