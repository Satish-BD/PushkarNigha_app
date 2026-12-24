import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/service_location_map.dart';

class WaterSupplyScreen extends StatefulWidget {
  const WaterSupplyScreen({super.key});

  @override
  State<WaterSupplyScreen> createState() => _WaterSupplyScreenState();
}

class _WaterSupplyScreenState extends State<WaterSupplyScreen> {
  final _api = ApiService();

  String _activeTab = 'kiosks'; // kiosks | ghats | recycling
  String _selectedGhat = 'all';
  List<Map<String, dynamic>> _ghatShredders = _buildDefaultGhatShredders();
  bool _loading = false;

  static List<Map<String, dynamic>> _buildDefaultGhatShredders() {
    return List.generate(kMonitoredGhats.length, (idx) {
      final g = kMonitoredGhats[idx];
      final binFillPct = idx == 3 ? 94 : idx == 0 ? 86 : 38 + ((idx * 13) % 45);
      final status = binFillPct >= 90
          ? 'Refill / Bin Clearing'
          : idx == 7
              ? 'Scheduled Check'
              : 'Available';
      return {
        'ghatId': g.id,
        'ghatName': g.name,
        'district': g.district,
        'unitId': 'ECO-${(idx + 1).toString().padLeft(2, '0')}',
        'binFillPct': binFillPct,
        'status': status,
      };
    });
  }

  @override
  void initState() {
    super.initState();
    _fetchWaterMeta();
  }

  Future<void> _fetchWaterMeta() async {
    if (mounted) setState(() => _loading = true);
    try {
      final res = await _api.get('/api/water-shredder');
      if (res['success'] == true &&
          res['ghatShredders'] is List &&
          (res['ghatShredders'] as List).isNotEmpty &&
          mounted) {
        setState(() {
          _ghatShredders = (res['ghatShredders'] as List)
              .whereType<Map<String, dynamic>>()
              .toList();
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final scope = auth.userGhatScope;
    final canBrowseAllGhats = auth.isAdmin || auth.isPilgrim;
    final effectiveGhat = scope ?? _selectedGhat;

    final waterPoints = kServiceLocationPoints
        .where((p) =>
            p.category == 'water-supply' &&
            (effectiveGhat == 'all' || p.ghatId == effectiveGhat))
        .toList();
    final waterItems = buildInitialServiceItems()
        .where((i) =>
            i.category == 'water-supply' &&
            (effectiveGhat == 'all' || i.ghatId == effectiveGhat))
        .toList();

    final availableKiosks =
        waterPoints.where((p) => p.status == 'operational').length;
    final refillKiosks =
        waterPoints.where((p) => p.status != 'operational').length;

    return RefreshIndicator(
      onRefresh: _fetchWaterMeta,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ServiceLocationMap(
            category: 'water-supply',
            selectedGhat: _selectedGhat,
          ),
          const SizedBox(height: 14),
          _headerBanner(),
          const SizedBox(height: 12),
          _kpiRow(
            totalKiosks: waterPoints.length,
            availableKiosks: availableKiosks,
            refillKiosks: refillKiosks,
            ghatCount: canBrowseAllGhats ? kMonitoredGhats.length : 1,
          ),
          const SizedBox(height: 12),
          _ghatFilterRow(scope, canBrowseAllGhats),
          const SizedBox(height: 12),
          _tabBar(canBrowseAllGhats),
          const SizedBox(height: 12),
          if (_activeTab == 'kiosks') ...[
            _kiosksList(waterPoints),
          ] else if (_activeTab == 'ghats') ...[
            _ghatWiseWaterList(waterItems),
          ] else ...[
            _ecoRecyclingPointsList(effectiveGhat),
          ],
        ],
      ),
    );
  }

  Widget _headerBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.waterBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.water_drop_outlined,
                color: AppColors.waterBlue, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Drinking Water & Hydration Stations',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.safeGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'FREE CHILLED RO WATER',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: Color(0xFF047857),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                const Text(
                  'Locate chilled RO drinking water kiosks, hydration tap lines, reserve tankers, and bottle recycling points across all 12 ghats.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.govMuted),
                ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kpiRow({
    required int totalKiosks,
    required int availableKiosks,
    required int refillKiosks,
    required int ghatCount,
  }) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 720 ? 4 : 2;
        const spacing = 10.0;
        final w = ((c.maxWidth - spacing * (cols - 1) - 0.5) / cols)
            .floorToDouble();

        final specs = [
          (
            'RO Water Kiosks',
            '$totalKiosks',
            'Mapped drinking points',
            Icons.local_drink_outlined,
            AppColors.waterBlue,
          ),
          (
            'Full Supply Ready',
            '$availableKiosks',
            'Chilled taps operational',
            Icons.check_circle_outline,
            AppColors.safeGreen,
          ),
          (
            'Refill En Route',
            '$refillKiosks',
            'High demand • Tanker arriving',
            Icons.local_shipping_outlined,
            AppColors.warnOrange,
          ),
          (
            'All Ghats Covered',
            '$ghatCount',
            'Free 24×7 drinking water',
            Icons.place_outlined,
            AppColors.govTeal,
          ),
        ];

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: specs.map((s) {
            return SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: GovStyles.govCardDecoration(borderRadius: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.$1,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.govMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(s.$4, size: 15, color: s.$5),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.$2,
                      style: GovStyles.tabular(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: AppColors.govText,
                      ),
                    ),
                    Text(
                      s.$3,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.govSubtle,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _ghatFilterRow(String? scope, bool canBrowseAllGhats) {
    final ghatOptions = canBrowseAllGhats
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.id == scope).toList();
    final value = scope ?? _selectedGhat;

    return DropdownButtonFormField<String>(
      key: ValueKey('water-ghat-$value-$canBrowseAllGhats'),
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Filter by Ghat',
        prefixIcon: Icon(Icons.place_outlined, size: 17),
        isDense: true,
      ),
      items: [
        if (canBrowseAllGhats)
          const DropdownMenuItem(
            value: 'all',
            child: Text('All 12 Pushkar Ghats'),
          ),
        ...ghatOptions.map(
          (g) => DropdownMenuItem(
            value: g.id,
            child: Text('${g.name} (${g.district})'),
          ),
        ),
      ],
      onChanged: canBrowseAllGhats
          ? (v) => setState(() => _selectedGhat = v ?? 'all')
          : null,
    );
  }

  Widget _tabBar(bool canBrowseAllGhats) {
    final tabs = [
      ('kiosks', 'Water Kiosks & Map', Icons.water_drop_outlined),
      (
        'ghats',
        canBrowseAllGhats ? 'All 12 Ghats Water Status' : 'Assigned Ghat Water Status',
        Icons.temple_hindu_outlined,
      ),
      ('recycling', 'Bottle Recycling Bins', Icons.recycling_rounded),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((t) {
          final active = _activeTab == t.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: active ? AppColors.govNavy : Colors.white,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: () => setState(() => _activeTab = t.$1),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: active ? AppColors.govNavy : AppColors.govBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        t.$3,
                        size: 15,
                        color: active ? Colors.white : AppColors.govSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        t.$2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color:
                              active ? Colors.white : AppColors.govSecondary,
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

  Widget _kiosksList(List<ServiceLocationPoint> points) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Drinking Water Kiosks & Hydration Lines',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.govText,
          ),
        ),
        const SizedBox(height: 8),
        ...points.map((p) {
          final isOk = p.status == 'operational';
          final badgeColor =
              isOk ? AppColors.safeGreen : AppColors.warnOrange;
          final badgeText = isOk ? 'AVAILABLE' : 'REFILL EN ROUTE';
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(13),
            decoration: GovStyles.govCardDecoration(borderRadius: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.waterBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.water_drop_outlined,
                          size: 18, color: AppColors.waterBlue),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.govText,
                            ),
                          ),
                          Text(
                            '${p.ghatName} • ${p.district}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.govMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  p.notes,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.govSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _pill('${p.primaryLabel}: ${p.primaryValue}'),
                    _pill('${p.secondaryLabel}: ${p.secondaryValue}'),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      p.assignedUnit,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.govMuted,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: p.contact));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content:
                                  Text('Water helpline ${p.contact} copied')),
                        );
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.phone_outlined,
                              size: 12, color: AppColors.waterBlue),
                          const SizedBox(width: 4),
                          Text(
                            p.contact,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.waterBlue,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _ghatWiseWaterList(List<ServiceItem> waterItems) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ghat-wise Drinking Water Availability',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.govText,
          ),
        ),
        const SizedBox(height: 8),
        ...waterItems.map((item) {
          final ok = item.status == 'operational';
          final color = ok ? AppColors.safeGreen : AppColors.warnOrange;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: GovStyles.govCardDecoration(borderRadius: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.ghatName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        item.metricValue,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.title} • ${item.notes}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.govSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.assignedUnit} • Helpline: ${item.contact}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.govMuted,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _ecoRecyclingPointsList(String effectiveGhat) {
    final list = effectiveGhat == 'all'
        ? _ghatShredders
        : _ghatShredders
            .where((s) => s['ghatId']?.toString() == effectiveGhat)
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Eco Plastic Bottle Recycling Kiosks',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.govText,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Drop empty plastic water bottles at these eco kiosks near each ghat exit to keep Godavari clean.',
          style: TextStyle(fontSize: 11, color: AppColors.govMuted),
        ),
        const SizedBox(height: 10),
        ...list.map((s) {
          final fill = (s['binFillPct'] as num?)?.toInt() ?? 40;
          final ghatName = s['ghatName']?.toString() ?? 'Ghat';
          final district = s['district']?.toString() ?? '';
          final status = fill >= 90 ? 'Bin Clearing Soon' : 'Drop-off Open';
          final color =
              fill >= 90 ? AppColors.warnOrange : AppColors.transportEmerald;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: GovStyles.govCardDecoration(borderRadius: 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.recycling_rounded, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$ghatName Eco Recycling Point',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                        ),
                      ),
                      Text(
                        '$district • Bin capacity used: $fill%',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.govMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _pill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.govSurfaceAlt,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppColors.govSecondary,
        ),
      ),
    );
  }
}
