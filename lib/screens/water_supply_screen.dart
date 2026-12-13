import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/service_location_map.dart';

class _DailyWaterTrend {
  final String day;
  final String date;
  final String label;
  final double supplied;

  const _DailyWaterTrend({
    required this.day,
    required this.date,
    required this.label,
    required this.supplied,
  });
}

class _GhatWaterStock {
  final String ghatId;
  final String ghatName;
  final String district;
  final int dispatched;
  final int supplied;

  const _GhatWaterStock({
    required this.ghatId,
    required this.ghatName,
    required this.district,
    required this.dispatched,
    required this.supplied,
  });

  int get remaining => (dispatched - supplied).clamp(0, dispatched);
}

class _SupplierProfile {
  final String id;
  final String name;
  final String assignedGhatId;
  final String assignedGhatName;
  final String vehicleNo;
  final String phone;
  final int allocatedQuota;
  final int suppliedToday;

  const _SupplierProfile({
    required this.id,
    required this.name,
    required this.assignedGhatId,
    required this.assignedGhatName,
    required this.vehicleNo,
    required this.phone,
    required this.allocatedQuota,
    required this.suppliedToday,
  });
}

const int _baselineTotalSupplied = 90000000;
const int _baselineTodaySupplied = 13500000;
const int _baselineActiveGhats = 12;
const int _baselineActiveSuppliers = 45;

const List<_DailyWaterTrend> _initialDailyTrend = [
  _DailyWaterTrend(day: 'Day 1', date: '26 Jun 2027', label: 'Day 1\n26 Jun', supplied: 10500000),
  _DailyWaterTrend(day: 'Day 2', date: '27 Jun 2027', label: 'Day 2\n27 Jun', supplied: 12000000),
  _DailyWaterTrend(day: 'Day 3', date: '28 Jun 2027', label: 'Day 3\n28 Jun', supplied: 13800000),
  _DailyWaterTrend(day: 'Day 4', date: '29 Jun 2027', label: 'Day 4\n29 Jun', supplied: 15200000),
  _DailyWaterTrend(day: 'Day 5', date: '30 Jun 2027', label: 'Day 5\n30 Jun', supplied: 12800000),
  _DailyWaterTrend(day: 'Day 6', date: '01 Jul 2027', label: 'Day 6\n01 Jul', supplied: 12200000),
  _DailyWaterTrend(day: 'Day 7', date: '02 Jul 2027', label: 'Day 7\n02 Jul', supplied: 13500000),
];

const List<int> _ghatSuppliedDistribution = [
  12400000, // Dowleswaram
  9200000,  // Goshpada
  6800000,  // Kotipalli
  15600000, // Pushkar
  5400000,
  6200000,
  4800000,
  7400000,
  4600000,
  6400000,
  6100000,
  5100000,
];

List<_GhatWaterStock> _buildInitialGhatStock() {
  return List.generate(kMonitoredGhats.length, (idx) {
    final g = kMonitoredGhats[idx];
    final supplied = _ghatSuppliedDistribution[idx % _ghatSuppliedDistribution.length];
    final dispatched = idx == 3
        ? supplied + 280000
        : idx == 0
            ? supplied + 560000
            : supplied + 1400000 + (idx % 3) * 450000;
    return _GhatWaterStock(
      ghatId: g.id,
      ghatName: g.name,
      district: g.district,
      dispatched: dispatched,
      supplied: supplied,
    );
  });
}

const List<_SupplierProfile> _initialSuppliers = [
  _SupplierProfile(
    id: 'SUP-101',
    name: 'Godavari Aqua Logistics',
    assignedGhatId: 'ghat-pushkar',
    assignedGhatName: 'Pushkar Ghat',
    vehicleNo: 'AP-05-TC-4412',
    phone: '+91 98491 11201',
    allocatedQuota: 3500000,
    suppliedToday: 2950000,
  ),
  _SupplierProfile(
    id: 'SUP-102',
    name: 'Sri Sai Jal Seva',
    assignedGhatId: 'ghat-dowleswaram',
    assignedGhatName: 'Dowleswaram Ghat',
    vehicleNo: 'AP-05-TC-8820',
    phone: '+91 98491 11209',
    allocatedQuota: 3000000,
    suppliedToday: 2480000,
  ),
  _SupplierProfile(
    id: 'SUP-103',
    name: 'Rajahmundry Pure Springs',
    assignedGhatId: 'ghat-goshpada',
    assignedGhatName: 'Goshpada Ghat',
    vehicleNo: 'AP-05-TC-2190',
    phone: '+91 98491 11215',
    allocatedQuota: 2600000,
    suppliedToday: 2120000,
  ),
  _SupplierProfile(
    id: 'SUP-104',
    name: 'Kovvur Hydration Trust',
    assignedGhatId: 'ghat-kotipalli',
    assignedGhatName: 'Kotipalli Ghat',
    vehicleNo: 'AP-37-TB-5501',
    phone: '+91 98491 11234',
    allocatedQuota: 2200000,
    suppliedToday: 1840000,
  ),
  _SupplierProfile(
    id: 'SUP-105',
    name: 'Narasapur Aqua Fleet',
    assignedGhatId: 'ghat-pushkar',
    assignedGhatName: 'Pushkar Ghat',
    vehicleNo: 'AP-37-TB-9014',
    phone: '+91 98491 11248',
    allocatedQuota: 2800000,
    suppliedToday: 2310000,
  ),
  _SupplierProfile(
    id: 'SUP-106',
    name: 'Konaseema Jal Supply',
    assignedGhatId: 'ghat-dowleswaram',
    assignedGhatName: 'Dowleswaram Ghat',
    vehicleNo: 'AP-05-TD-3377',
    phone: '+91 98491 11260',
    allocatedQuota: 2400000,
    suppliedToday: 1800000,
  ),
];

List<Map<String, dynamic>> _buildDefaultShredderTrend() {
  const ratios = [0.71, 0.74, 0.76, 0.78, 0.75, 0.77, 0.76];
  return List.generate(_initialDailyTrend.length, (i) {
    final d = _initialDailyTrend[i];
    final shredded = (d.supplied * ratios[i % ratios.length]).round();
    return {
      'day': d.day,
      'date': d.date,
      'label': d.label,
      'supplied': d.supplied.toInt(),
      'shredded': shredded,
      'plasticKg': double.parse((shredded * 0.02).toStringAsFixed(1)),
    };
  });
}

List<Map<String, dynamic>> _buildDefaultGhatShredders(List<_GhatWaterStock> stockList) {
  const ratios = [0.78, 0.74, 0.81, 0.76, 0.72, 0.69, 0.8, 0.75, 0.73, 0.77, 0.79, 0.74];
  return List.generate(kMonitoredGhats.length, (idx) {
    final g = kMonitoredGhats[idx];
    final supplied = stockList[idx].supplied;
    final shredded = (supplied * ratios[idx % ratios.length]).round();
    final binFillPct = idx == 3 ? 94 : idx == 0 ? 86 : 38 + ((idx * 13) % 45);
    final status = binFillPct >= 90
        ? 'Bin Full'
        : idx == 7
            ? 'Maintenance'
            : 'Active';
    return {
      'ghatId': g.id,
      'ghatName': g.name,
      'district': g.district,
      'unitId': 'SHR-${(idx + 1).toString().padLeft(2, '0')}',
      'supplied': supplied,
      'shredded': shredded,
      'plasticKg': double.parse((shredded * 0.02).toStringAsFixed(1)),
      'binFillPct': binFillPct,
      'status': status,
    };
  });
}

String _formatAxisCount(double value) {
  if (value >= 10000000) return '${(value / 10000000).toStringAsFixed(1)}Cr';
  if (value >= 100000) return '${(value / 100000).round()}L';
  if (value >= 1000) return '${(value / 1000).round()}K';
  return value.toInt().toString();
}

class WaterSupplyScreen extends StatefulWidget {
  const WaterSupplyScreen({super.key});

  @override
  State<WaterSupplyScreen> createState() => _WaterSupplyScreenState();
}

class _WaterSupplyScreenState extends State<WaterSupplyScreen> {
  final _api = ApiService();
  final NumberFormat _fmt = NumberFormat('#,##,###', 'en_IN');

  String _activeTab = 'overview'; // overview | shredder | stock | suppliers
  late List<_GhatWaterStock> _allGhatStock;
  late List<Map<String, dynamic>> _shredderTrend;
  late List<Map<String, dynamic>> _ghatShredders;
  late Map<String, dynamic> _summary;

  bool _shredderLoading = true;
  String? _shredderError;

  @override
  void initState() {
    super.initState();
    _initDefaults();
    _fetchShredder();
  }

  void _initDefaults() {
    _allGhatStock = _buildInitialGhatStock();
    _shredderTrend = _buildDefaultShredderTrend();
    _ghatShredders = _buildDefaultGhatShredders(_allGhatStock);
    final totalShredded = _shredderTrend.fold<int>(0, (s, e) => s + ((e['shredded'] as num?)?.toInt() ?? 0));
    final plasticKg = double.parse((totalShredded * 0.02).toStringAsFixed(1));
    final co2Kg = double.parse((plasticKg * 1.5).toStringAsFixed(1));
    final rate = double.parse(((totalShredded / _baselineTotalSupplied) * 100).toStringAsFixed(1));
    _summary = {
      'totalBottlesSupplied': _baselineTotalSupplied,
      'totalBottlesShredded': totalShredded,
      'recoveryRatePct': rate,
      'plasticRecycledKg': plasticKg,
      'co2SavedKg': co2Kg,
      'activeShredderUnits': 18,
      'binsFullCount': _ghatShredders.where((s) => s['status'] == 'Bin Full').length,
    };
  }

  Future<void> _fetchShredder() async {
    setState(() {
      _shredderLoading = true;
      _shredderError = null;
    });
    try {
      final res = await _api.get('/api/water-shredder');
      if (res['success'] == true && mounted) {
        setState(() {
          if (res['summary'] is Map<String, dynamic>) {
            _summary = res['summary'] as Map<String, dynamic>;
          }
          if (res['ghatShredders'] is List && (res['ghatShredders'] as List).isNotEmpty) {
            _ghatShredders = (res['ghatShredders'] as List)
                .whereType<Map<String, dynamic>>()
                .toList();
          }
          if (res['dailyTrend'] is List && (res['dailyTrend'] as List).isNotEmpty) {
            _shredderTrend = (res['dailyTrend'] as List)
                .whereType<Map<String, dynamic>>()
                .toList();
          }
        });
      }
    } catch (_) {
      // Keep local seed data if API is offline, only mark brief hint if needed
    } finally {
      if (mounted) setState(() => _shredderLoading = false);
    }
  }

  Future<void> _shredAction(String action, {String? ghatId, int bottlesCount = 500}) async {
    // Optimistic local update
    setState(() {
      if (action == 'reset') {
        _initDefaults();
      } else if (action == 'shred' && ghatId != null) {
        final curShred = (_summary['totalBottlesShredded'] as num?)?.toInt() ?? 0;
        final nextTotal = curShred + bottlesCount;
        final totalSup = (_summary['totalBottlesSupplied'] as num?)?.toInt() ?? _baselineTotalSupplied;
        final plasticKg = double.parse((nextTotal * 0.02).toStringAsFixed(1));
        _summary = {
          ..._summary,
          'totalBottlesShredded': nextTotal,
          'recoveryRatePct': totalSup > 0 ? double.parse(((nextTotal / totalSup) * 100).toStringAsFixed(1)) : 0.0,
          'plasticRecycledKg': plasticKg,
          'co2SavedKg': double.parse((plasticKg * 1.5).toStringAsFixed(1)),
        };
        _ghatShredders = _ghatShredders.map((st) {
          if (st['ghatId'] != ghatId) return st;
          final nextShredded = ((st['shredded'] as num?)?.toInt() ?? 0) + bottlesCount;
          final curFill = (st['binFillPct'] as num?)?.toInt() ?? 0;
          final nextFill = (curFill + ((bottlesCount / 2000) * 25).round()).clamp(0, 100);
          return {
            ...st,
            'shredded': nextShredded,
            'plasticKg': double.parse((nextShredded * 0.02).toStringAsFixed(1)),
            'binFillPct': nextFill,
            'status': nextFill >= 90 ? 'Bin Full' : 'Active',
          };
        }).toList();
      } else if (action == 'empty-bin' && ghatId != null) {
        _ghatShredders = _ghatShredders.map((st) {
          if (st['ghatId'] != ghatId) return st;
          return {...st, 'binFillPct': 5, 'status': 'Active'};
        }).toList();
      }
      _summary['binsFullCount'] = _ghatShredders.where((s) => s['status'] == 'Bin Full').length;
    });

    try {
      final res = await _api.post('/api/water-shredder', data: {
        'action': action,
        'ghatId': ?ghatId,
        if (action == 'shred') 'bottlesCount': bottlesCount,
      });
      if (res['success'] == true && mounted) {
        setState(() {
          if (res['summary'] is Map<String, dynamic>) {
            _summary = res['summary'] as Map<String, dynamic>;
          }
          if (res['ghatShredders'] is List) {
            _ghatShredders = (res['ghatShredders'] as List)
                .whereType<Map<String, dynamic>>()
                .toList();
          }
          if (res['dailyTrend'] is List && (res['dailyTrend'] as List).isNotEmpty) {
            _shredderTrend = (res['dailyTrend'] as List)
                .whereType<Map<String, dynamic>>()
                .toList();
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _handleResetAll() async {
    _initDefaults();
    setState(() {});
    await _fetchShredder();
  }

  String? _readScope(BuildContext context) {
    try {
      return context.watch<AuthProvider>().userGhatScope;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = _readScope(context);
    final scopedStock = scope == null
        ? _allGhatStock
        : _allGhatStock.where((g) => g.ghatId == scope).toList();
    final scopedSuppliers = scope == null
        ? _initialSuppliers
        : _initialSuppliers.where((s) => s.assignedGhatId == scope).toList();
    final scopedShredders = scope == null
        ? _ghatShredders
        : _ghatShredders.where((s) => s['ghatId']?.toString() == scope).toList();

    final totalDispatched = scopedStock.fold<int>(0, (s, g) => s + g.dispatched);
    final totalRemaining = scopedStock.fold<int>(0, (s, g) => s + g.remaining);
    final shortageGhats = scopedStock.where((g) => g.remaining < 700000).length;
    final efficiency = totalDispatched > 0
        ? ((_baselineTotalSupplied / totalDispatched) * 100).round().clamp(0, 100)
        : 0;

    return RefreshIndicator(
      onRefresh: _fetchShredder,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _headerBanner(),
          const SizedBox(height: 14),
          _primaryKpiGrid(shortageGhats, efficiency),
          const SizedBox(height: 14),
          _subModuleTabs(),
          const SizedBox(height: 14),
          if (_activeTab == 'overview') ...[
            ServiceLocationMap(category: 'water-supply', selectedGhat: scope ?? 'all'),
            const SizedBox(height: 14),
            _overviewChartsSection(scopedStock),
            const SizedBox(height: 14),
            _shredderSummarySection(),
          ] else if (_activeTab == 'shredder') ...[
            _shredderStationsSection(scopedShredders),
          ] else if (_activeTab == 'stock') ...[
            _ghatStockSection(scopedStock, totalRemaining),
          ] else ...[
            _supplierMonitoringSection(scopedSuppliers),
          ],
          const SizedBox(height: 14),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 14, color: Color(0xFF94A3B8)),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Illustrative dashboard data, not actual Pushkaralu supply records. Shredder metrics sync with /api/water-shredder.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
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
        boxShadow: [
          BoxShadow(
            color: AppColors.govText.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 540;
          final titleRow = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.waterBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.water_drop_outlined, color: AppColors.waterBlue, size: 20),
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
                          'Pushkaralu Water Management',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.govText),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.safeGreen.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle, size: 7, color: AppColors.safeGreen),
                              SizedBox(width: 4),
                              Text(
                                'LIVE MONITORING',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: Color(0xFF047857),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Daily water bottle distribution (9 Crores capacity), ghat-wise stock levels, supplier monitoring, and plastic bottle shredder recycling.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
            ],
          );

          final resetBtn = OutlinedButton.icon(
            onPressed: _handleResetAll,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.govSecondary,
              side: const BorderSide(color: AppColors.govBorder),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            icon: const Icon(Icons.rotate_left, size: 14),
            label: const Text('Reset', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleRow,
                const SizedBox(height: 10),
                resetBtn,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: titleRow),
              const SizedBox(width: 12),
              resetBtn,
            ],
          );
        },
      ),
    );
  }

  Widget _primaryKpiGrid(int shortageGhats, int efficiency) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 860
            ? 4
            : constraints.maxWidth >= 500
                ? 2
                : 1;
        const spacing = 12.0;
        final width = ((constraints.maxWidth - spacing * (columns - 1) - 0.5) / columns).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: width,
              child: _overviewStatCard(
                label: 'Total bottles supplied',
                value: _fmt.format(_baselineTotalSupplied),
                subtitle: '9 Crores across all Ghats',
                icon: Icons.water_drop_outlined,
                iconBg: const Color(0x1A0284C7),
                iconColor: AppColors.waterBlue,
                glowColors: const [AppColors.govGreen, AppColors.govTeal],
              ),
            ),
            SizedBox(
              width: width,
              child: _overviewStatCard(
                label: "Today's distribution",
                value: _fmt.format(_baselineTodaySupplied),
                subtitle: '1.35 Cr bottles distributed today',
                icon: Icons.calendar_today_outlined,
                iconBg: const Color(0x1A10B981),
                iconColor: AppColors.transportEmerald,
                glowColors: const [AppColors.transportEmerald, AppColors.safeGreen],
              ),
            ),
            SizedBox(
              width: width,
              child: _overviewStatCard(
                label: 'Active Ghats',
                value: '$_baselineActiveGhats',
                subtitle: 'Distribution locations ($shortageGhats low stock)',
                icon: Icons.place_outlined,
                iconBg: const Color(0x1A0D9488),
                iconColor: AppColors.govTeal,
                glowColors: const [AppColors.govGreen, AppColors.govTeal],
              ),
            ),
            SizedBox(
              width: width,
              child: _overviewStatCard(
                label: 'Active suppliers',
                value: '$_baselineActiveSuppliers',
                subtitle: 'Currently registered ($efficiency% stock utilized)',
                icon: Icons.local_shipping_outlined,
                iconBg: const Color(0x1AD97706),
                iconColor: AppColors.warnOrange,
                glowColors: const [AppColors.govGreen, AppColors.govTeal],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _overviewStatCard({
    required String label,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required List<Color> glowColors,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.govMuted,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, size: 16, color: iconColor),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.govText,
                      fontFamily: 'monospace',
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF94A3B8),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Container(
              height: 3,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: glowColors),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _subModuleTabs() {
    const tabs = [
      ('overview', 'Analytics Overview', Icons.bar_chart_rounded),
      ('shredder', 'Plastic Shredder & Recycling', Icons.recycling),
      ('stock', 'Ghat Stock & Shortages', Icons.inventory_2_outlined),
      ('suppliers', 'Supplier Monitoring', Icons.groups_outlined),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((t) {
          final active = _activeTab == t.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: active ? AppColors.govNavy : AppColors.govBorder,
                ),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppColors.govNavy.withValues(alpha: 0.16),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Material(
                color: active ? AppColors.govNavy : Colors.white,
                borderRadius: BorderRadius.circular(7),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _activeTab = t.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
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
                            color: active ? Colors.white : AppColors.govSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _overviewChartsSection(List<_GhatWaterStock> scopedStock) {
    final chartStock = scopedStock.take(8).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 860) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _dailyTrendChartCard()),
              const SizedBox(width: 14),
              Expanded(child: _ghatStockChartCard(chartStock)),
            ],
          );
        }
        return Column(
          children: [
            _dailyTrendChartCard(),
            const SizedBox(height: 14),
            _ghatStockChartCard(chartStock),
          ],
        );
      },
    );
  }

  Widget _dailyTrendChartCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
      ),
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
                      'Daily Distribution Trend',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Day-by-day water bottles supplied with Pushkaralu dates',
                      style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '26 Jun – 02 Jul',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0369A1),
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 220,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: 16500000,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  horizontalInterval: 4000000,
                  verticalInterval: 1,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.govBorder,
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                  getDrawingVerticalLine: (_) => const FlLine(
                    color: Color(0xFFF1F5F9),
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      interval: 4000000,
                      getTitlesWidget: (v, _) => Text(
                        _formatAxisCount(v),
                        style: const TextStyle(fontSize: 9.5, color: AppColors.govMuted),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: 1,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= _initialDailyTrend.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            _initialDailyTrend[i].label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 8.5, color: AppColors.govMuted, height: 1.15),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppColors.govNavy.withValues(alpha: 0.92),
                    getTooltipItems: (spots) => spots.map((s) {
                      final idx = s.x.toInt().clamp(0, _initialDailyTrend.length - 1);
                      final d = _initialDailyTrend[idx];
                      return LineTooltipItem(
                        '${d.day} • ${d.date}\n${_fmt.format(s.y.round())} bottles',
                        const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < _initialDailyTrend.length; i++)
                        FlSpot(i.toDouble(), _initialDailyTrend[i].supplied),
                    ],
                    isCurved: true,
                    color: AppColors.waterBlue,
                    barWidth: 2.2,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.waterBlue.withValues(alpha: 0.35),
                          AppColors.waterBlue.withValues(alpha: 0.02),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Center(
            child: _WaterLegendItem(color: AppColors.waterBlue, label: 'Bottles Supplied'),
          ),
        ],
      ),
    );
  }

  Widget _ghatStockChartCard(List<_GhatWaterStock> chartStock) {
    final maxVal = chartStock.fold<double>(
      16000000,
      (m, g) => g.supplied > m ? g.supplied.toDouble() : m,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
      ),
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
                      'Ghat-wise Distribution & Stock',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Supplied vs remaining bottles across priority Ghats',
                      style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDFA),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '12 Ghats',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F766E),
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                maxY: maxVal * 1.12,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 4000000,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.govBorder,
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      interval: 4000000,
                      getTitlesWidget: (v, _) => Text(
                        _formatAxisCount(v),
                        style: const TextStyle(fontSize: 9.5, color: AppColors.govMuted),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= chartStock.length) return const SizedBox.shrink();
                        final shortName = chartStock[i].ghatName.replaceAll(' Ghat', '').replaceAll(' Main', '');
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: SizedBox(
                            width: 34,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                shortName.length > 7 ? '${shortName.substring(0, 6)}.' : shortName,
                                style: const TextStyle(fontSize: 8.5, color: AppColors.govMuted, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.govNavy.withValues(alpha: 0.92),
                    getTooltipItem: (group, _, rod, rodIdx) {
                      final g = chartStock[group.x];
                      final label = rodIdx == 0 ? 'Supplied' : 'Remaining';
                      return BarTooltipItem(
                        '${g.ghatName}\n$label: ${_fmt.format(rod.toY.round())} bottles',
                        const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                      );
                    },
                  ),
                ),
                barGroups: List.generate(chartStock.length, (i) {
                  final g = chartStock[i];
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: g.supplied.toDouble(),
                        color: AppColors.govTeal,
                        width: chartStock.length <= 2 ? 20 : 10,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                      BarChartRodData(
                        toY: g.remaining.toDouble(),
                        color: const Color(0xFFBAE6FD),
                        width: chartStock.length <= 2 ? 20 : 10,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Wrap(
            spacing: 14,
            alignment: WrapAlignment.center,
            children: [
              _WaterLegendItem(color: AppColors.govTeal, label: 'Supplied', square: true),
              _WaterLegendItem(color: Color(0xFFBAE6FD), label: 'Remaining', square: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _shredderSummarySection() {
    final totalShredded = (_summary['totalBottlesShredded'] as num?)?.toInt() ?? 0;
    final totalSupplied = (_summary['totalBottlesSupplied'] as num?)?.toInt() ?? _baselineTotalSupplied;
    final ratePct = _summary['recoveryRatePct'] ?? 0;
    final activeUnits = _summary['activeShredderUnits'] ?? 18;
    final plasticKg = (_summary['plasticRecycledKg'] as num?)?.toDouble() ?? 0;
    final co2Kg = (_summary['co2SavedKg'] as num?)?.toDouble() ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xCCA7F3D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 580;
              final titleRow = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.safeGreen.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.recycling, size: 18, color: Color(0xFF047857)),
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
                            const Text(
                              'Water Bottle Shredder & Plastic Recycling',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFA7F3D0)),
                              ),
                              child: const Text(
                                'API: /api/water-shredder',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF047857),
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Tracks how many supplied water bottles were shredded and recycled for environmental sustainability.',
                          style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final actions = Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _shredderLoading ? null : _fetchShredder,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.govSecondary,
                      side: const BorderSide(color: AppColors.govBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: Icon(Icons.sync, size: 13, color: _shredderLoading ? AppColors.govMuted : AppColors.govSecondary),
                    label: const Text('Sync API', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _activeTab = 'shredder'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF047857),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                    child: const Text(
                      'View All Stations →',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleRow,
                    const SizedBox(height: 8),
                    actions,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: titleRow),
                  const SizedBox(width: 8),
                  actions,
                ],
              );
            },
          ),
          if (_shredderError != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(_shredderError!, style: const TextStyle(fontSize: 11.5, color: Color(0xFFB91C1C))),
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760 ? 4 : 2;
              const spacing = 10.0;
              final width = ((constraints.maxWidth - spacing * (columns - 1) - 0.5) / columns).floorToDouble();
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: width,
                    child: _miniEcoCard(
                      label: 'Bottles Shredded',
                      value: _fmt.format(totalShredded),
                      subtitle: 'of ${_fmt.format(totalSupplied)} supplied',
                      bg: const Color(0x66ECFDF5),
                      border: const Color(0xFFA7F3D0),
                      titleColor: const Color(0xFF065F46),
                      valueColor: const Color(0xFF064E3B),
                      subColor: const Color(0xCC047857),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _miniEcoCard(
                      label: 'Plastic Recovery Rate',
                      value: '$ratePct%',
                      subtitle: '$activeUnits shredder units active',
                      bg: const Color(0x66F0FDFA),
                      border: const Color(0xFF99F6E4),
                      titleColor: const Color(0xFF115E59),
                      valueColor: const Color(0xFF134E4A),
                      subColor: const Color(0xCC0F766E),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _miniEcoCard(
                      label: 'PET Plastic Recycled',
                      value: '${_fmt.format(plasticKg.round())} kg',
                      subtitle: 'Sent to authorized PET recyclers',
                      bg: const Color(0x66F0F9FF),
                      border: const Color(0xFFBAE6FD),
                      titleColor: const Color(0xFF075985),
                      valueColor: const Color(0xFF0C4A6E),
                      subColor: const Color(0xCC0369A1),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _miniEcoCard(
                      label: 'CO₂ Footprint Saved',
                      value: '${_fmt.format(co2Kg.round())} kg',
                      subtitle: 'Environmental offset achieved',
                      icon: Icons.eco_outlined,
                      bg: const Color(0x80F7FEE7),
                      border: const Color(0xFFD9F99D),
                      titleColor: const Color(0xFF3F6212),
                      valueColor: const Color(0xFF365314),
                      subColor: const Color(0xCC4D7C0F),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                maxY: 16500000,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 4000000,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.govBorder,
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      interval: 4000000,
                      getTitlesWidget: (v, _) => Text(
                        _formatAxisCount(v),
                        style: const TextStyle(fontSize: 9.5, color: AppColors.govMuted),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= _shredderTrend.length) return const SizedBox.shrink();
                        final rawLabel = _shredderTrend[i]['label']?.toString() ??
                            '${_shredderTrend[i]['day'] ?? ''}\n${_shredderTrend[i]['date'] ?? ''}';
                        final cleanLabel = rawLabel.replaceAll(' (', '\n').replaceAll(')', '');
                        return Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            cleanLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 8.5, color: AppColors.govMuted, height: 1.15),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.govNavy.withValues(alpha: 0.92),
                    getTooltipItem: (group, _, rod, rodIdx) {
                      final row = _shredderTrend[group.x];
                      final name = rodIdx == 0 ? 'Supplied' : 'Shredded (Recycled)';
                      return BarTooltipItem(
                        '${row['day'] ?? ''}\n$name: ${_fmt.format(rod.toY.round())} bottles',
                        const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                      );
                    },
                  ),
                ),
                barGroups: List.generate(_shredderTrend.length, (i) {
                  final row = _shredderTrend[i];
                  final sup = (row['supplied'] as num?)?.toDouble() ?? 0;
                  final shr = (row['shredded'] as num?)?.toDouble() ?? 0;
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: sup,
                        color: const Color(0xFF38BDF8),
                        width: 11,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                      BarChartRodData(
                        toY: shr,
                        color: AppColors.safeGreen,
                        width: 11,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Wrap(
            spacing: 14,
            alignment: WrapAlignment.center,
            children: [
              _WaterLegendItem(color: Color(0xFF38BDF8), label: 'Bottles Supplied', square: true),
              _WaterLegendItem(color: AppColors.safeGreen, label: 'Bottles Shredded (Recycled)', square: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniEcoCard({
    required String label,
    required String value,
    required String subtitle,
    IconData? icon,
    required Color bg,
    required Color border,
    required Color titleColor,
    required Color valueColor,
    required Color subColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: titleColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (icon != null) Icon(icon, size: 14, color: titleColor),
            ],
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: valueColor,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 10, color: subColor),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _shredderStationsSection(List<Map<String, dynamic>> stations) {
    final totalShredded = (_summary['totalBottlesShredded'] as num?)?.toInt() ?? 0;
    final totalSupplied = (_summary['totalBottlesSupplied'] as num?)?.toInt() ?? _baselineTotalSupplied;
    final ratePct = _summary['recoveryRatePct'] ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 600;
              final titleCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ghat-wise Plastic Bottle Shredder Stations',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Live API telemetry comparing supplied bottles vs shredded PET bottles across all 12 Ghats.',
                    style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                  ),
                ],
              );

              final actions = Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Text(
                      '${_fmt.format(totalShredded)} / ${_fmt.format(totalSupplied)} shredded ($ratePct%)',
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF047857),
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _shredderLoading ? null : _fetchShredder,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.govSecondary,
                      side: const BorderSide(color: AppColors.govBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.refresh, size: 13),
                    label: const Text('Refresh', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _shredAction('reset'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.govSecondary,
                      side: const BorderSide(color: AppColors.govBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.restart_alt, size: 13),
                    label: const Text('Reset', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ],
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleCol,
                    const SizedBox(height: 10),
                    actions,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleCol),
                  const SizedBox(width: 10),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          if (stations.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No shredder telemetry available for this filter.',
                  style: TextStyle(fontSize: 12, color: AppColors.govMuted),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 900
                    ? 3
                    : constraints.maxWidth >= 600
                        ? 2
                        : 1;
                const spacing = 10.0;
                final width = ((constraints.maxWidth - spacing * (cols - 1) - 0.5) / cols).floorToDouble();
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: stations.map((st) {
                    final ghatId = st['ghatId']?.toString() ?? '';
                    final unitId = st['unitId']?.toString() ?? 'SHR';
                    final ghatName = st['ghatName']?.toString() ?? ghatId;
                    final district = st['district']?.toString() ?? '';
                    final supplied = (st['supplied'] as num?)?.toInt() ?? 0;
                    final shredded = (st['shredded'] as num?)?.toInt() ?? 0;
                    final plasticKg = (st['plasticKg'] as num?)?.toDouble() ?? (shredded * 0.02);
                    final binFillPct = (st['binFillPct'] as num?)?.toInt() ?? 0;
                    final status = st['status']?.toString() ?? 'Active';
                    final recoveryPct = supplied > 0 ? ((shredded / supplied) * 100).round().clamp(0, 100) : 0;

                    return SizedBox(
                      width: width,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAFCFF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: status == 'Bin Full'
                                ? const Color(0xFFFECACA)
                                : status == 'Maintenance'
                                    ? const Color(0xFFFDE68A)
                                    : AppColors.govBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.govNavy,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    unitId,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ghatName,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        district,
                                        style: const TextStyle(fontSize: 10, color: AppColors.govMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                _shredderStatusBadge(status),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: _stationMetric('Supplied', _fmt.format(supplied), AppColors.govSecondary)),
                                Expanded(child: _stationMetric('Shredded', _fmt.format(shredded), const Color(0xFF047857))),
                                Expanded(child: _stationMetric('Recovery', '$recoveryPct%', const Color(0xFF0F766E))),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                alignment: WrapAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'PET: ${_fmt.format(plasticKg.round())} kg',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.govSecondary, fontFamily: 'monospace'),
                                  ),
                                  Text(
                                    'Bin Fill: $binFillPct%',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'monospace',
                                      color: binFillPct >= 90 ? AppColors.critRed : AppColors.govSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: (binFillPct / 100).clamp(0.0, 1.0),
                                minHeight: 6,
                                backgroundColor: AppColors.govBorder,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  binFillPct >= 90
                                      ? AppColors.critRed
                                      : binFillPct >= 75
                                          ? AppColors.warnOrange
                                          : AppColors.safeGreen,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _shredAction('shred', ghatId: ghatId, bottlesCount: 500),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.govGreen,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                    ),
                                    icon: const Icon(Icons.recycling, size: 14),
                                    label: const Text('+500 Shred', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: () => _shredAction('empty-bin', ghatId: ghatId),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.govSecondary,
                                    side: const BorderSide(color: AppColors.govBorderStrong),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                  ),
                                  child: const Text('Empty Bin', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _stationMetric(String label, String val, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, color: AppColors.govMuted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 1),
        Text(
          val,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color, fontFamily: 'monospace'),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _shredderStatusBadge(String status) {
    if (status == 'Bin Full') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, size: 11, color: Color(0xFFB91C1C)),
            SizedBox(width: 3),
            Text('BIN FULL', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C))),
          ],
        ),
      );
    }
    if (status == 'Maintenance') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: const Text(
          'MAINTENANCE',
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline, size: 11, color: Color(0xFF047857)),
          SizedBox(width: 3),
          Text('ACTIVE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
        ],
      ),
    );
  }

  Widget _ghatStockSection(List<_GhatWaterStock> scopedStock, int totalRemaining) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ghat-wise Water Stock & Replenishment',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Track dispatched vs supplied bottles across all 12 Ghats.',
                    style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                  ),
                ],
              ),
              RichText(
                text: TextSpan(
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govSecondary, fontFamily: 'monospace'),
                  children: [
                    const TextSpan(text: 'Total Remaining: '),
                    TextSpan(
                      text: _fmt.format(totalRemaining),
                      style: const TextStyle(color: AppColors.waterBlue, fontWeight: FontWeight.w900),
                    ),
                    const TextSpan(text: ' bottles'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 680) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowHeight: 36,
                      dataRowMinHeight: 42,
                      dataRowMaxHeight: 46,
                      columnSpacing: 20,
                      headingTextStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govMuted,
                      ),
                      columns: const [
                        DataColumn(label: Text('Ghat')),
                        DataColumn(label: Text('District')),
                        DataColumn(label: Text('Dispatched')),
                        DataColumn(label: Text('Supplied')),
                        DataColumn(label: Text('Remaining')),
                        DataColumn(label: Text('Stock Status')),
                      ],
                      rows: scopedStock.map((g) {
                        return DataRow(
                          cells: [
                            DataCell(Text(g.ghatName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.govText))),
                            DataCell(Text(g.district, style: const TextStyle(fontSize: 11.5, color: AppColors.govMuted))),
                            DataCell(Text(_fmt.format(g.dispatched), style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'))),
                            DataCell(Text(_fmt.format(g.supplied), style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', fontWeight: FontWeight.w800, color: Color(0xFF0F766E)))),
                            DataCell(Text(_fmt.format(g.remaining), style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', fontWeight: FontWeight.w800))),
                            DataCell(_stockStatusBadge(g.remaining)),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              }

              return Column(
                children: scopedStock.map((g) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.govBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(g.ghatName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.govText)),
                                  Text(g.district, style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted)),
                                ],
                              ),
                            ),
                            _stockStatusBadge(g.remaining),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: _stationMetric('Dispatched', _fmt.format(g.dispatched), AppColors.govSecondary)),
                            Expanded(child: _stationMetric('Supplied', _fmt.format(g.supplied), const Color(0xFF0F766E))),
                            Expanded(child: _stationMetric('Remaining', _fmt.format(g.remaining), g.remaining < 300000 ? AppColors.critRed : AppColors.govText)),
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _stockStatusBadge(int remaining) {
    if (remaining < 300000) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, size: 11, color: Color(0xFFB91C1C)),
            SizedBox(width: 3),
            Text('CRITICAL SHORTAGE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFB91C1C))),
          ],
        ),
      );
    }
    if (remaining < 700000) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: const Text(
          'LOW STOCK',
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: const Text(
        'OPTIMAL',
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
      ),
    );
  }

  Widget _supplierMonitoringSection(List<_SupplierProfile> suppliers) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Supplier Performance & Distribution Totals',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.govText),
          ),
          const SizedBox(height: 2),
          const Text(
            'Monitor registered suppliers, assigned Ghats, and daily quota utilization.',
            style: TextStyle(fontSize: 11, color: AppColors.govMuted),
          ),
          const SizedBox(height: 14),
          if (suppliers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No suppliers assigned to this ghat.',
                  style: TextStyle(fontSize: 12, color: AppColors.govMuted),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 700) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: DataTable(
                        headingRowHeight: 36,
                        dataRowMinHeight: 50,
                        dataRowMaxHeight: 54,
                        columnSpacing: 18,
                        headingTextStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govMuted,
                        ),
                        columns: const [
                          DataColumn(label: Text('Supplier ID')),
                          DataColumn(label: Text('Organization & Vehicle')),
                          DataColumn(label: Text('Assigned Ghat')),
                          DataColumn(label: Text('Supplied Today')),
                          DataColumn(label: Text('Allocated Quota')),
                          DataColumn(label: Text('Status')),
                        ],
                        rows: suppliers.map((s) {
                          final pct = ((s.suppliedToday / s.allocatedQuota) * 100).round().clamp(0, 100);
                          return DataRow(
                            cells: [
                              DataCell(Text(s.id, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, fontFamily: 'monospace'))),
                              DataCell(
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govText)),
                                    Text('${s.vehicleNo} · ${s.phone}', style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Color(0xFF94A3B8))),
                                  ],
                                ),
                              ),
                              DataCell(Text(s.assignedGhatName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govSecondary))),
                              DataCell(
                                Text(
                                  '${_fmt.format(s.suppliedToday)} ($pct%)',
                                  style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', fontWeight: FontWeight.w800, color: Color(0xFF0369A1)),
                                ),
                              ),
                              DataCell(Text(_fmt.format(s.allocatedQuota), style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: AppColors.govMuted))),
                              DataCell(_activeSupplierBadge()),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  );
                }

                return Column(
                  children: suppliers.map((s) {
                    final pct = ((s.suppliedToday / s.allocatedQuota) * 100).round().clamp(0, 100);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.govBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.govNavy,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  s.id,
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, fontFamily: 'monospace'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s.name,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              _activeSupplierBadge(),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${s.assignedGhatName} · ${s.vehicleNo} · ${s.phone}',
                            style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted, fontFamily: 'monospace'),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Supplied: ${_fmt.format(s.suppliedToday)} ($pct%)',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0369A1), fontFamily: 'monospace'),
                                ),
                                Text(
                                  'Quota: ${_fmt.format(s.allocatedQuota)}',
                                  style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted, fontFamily: 'monospace'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (pct / 100).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: AppColors.govBorder,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.waterBlue),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _activeSupplierBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline, size: 11, color: Color(0xFF047857)),
          SizedBox(width: 3),
          Text('ACTIVE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
        ],
      ),
    );
  }
}

class _WaterLegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool square;

  const _WaterLegendItem({required this.color, required this.label, this.square = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: square ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: square ? BorderRadius.circular(2) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.govSecondary, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
