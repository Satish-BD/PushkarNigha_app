import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../models/telemetry_models.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';
import '../services/api_service.dart';
import '../widgets/ghat_map_widget.dart';

class OverviewScreen extends StatefulWidget {
  final void Function({String? category})? onNavigateToServices;

  const OverviewScreen({super.key, this.onNavigateToServices});

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  final Map<String, GhatCounterState> _manualStates = {};
  List<ServiceItem> _serviceItems = buildInitialServiceItems();
  int _lastServiceVer = -1;
  SocketProvider? _socketRef;
  DateTime _lastRefresh = DateTime.now();
  bool _refreshing = false;
  Timer? _syncTimer;

  // Compact GhatServicesHub filter + inline log form state
  String _hubCategory = 'all';
  String _hubGhatFilter = 'all';
  final TextEditingController _hubSearchCtrl = TextEditingController();
  bool _showAddForm = false;
  String _formCat = 'medical';
  String _formGhatId = kMonitoredGhats.first.id;
  String _formPriority = 'high';
  final TextEditingController _formTitleCtrl = TextEditingController();
  final TextEditingController _formUnitCtrl = TextEditingController();
  final TextEditingController _formContactCtrl = TextEditingController();
  final TextEditingController _formNotesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchAll();
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) => _fetchAll());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextSocket = context.read<SocketProvider>();
    if (_socketRef != nextSocket) {
      _socketRef?.removeListener(_onSocketChanged);
      _socketRef = nextSocket;
      _lastServiceVer = nextSocket.serviceVersion;
      _socketRef!.addListener(_onSocketChanged);
    }
  }

  void _onSocketChanged() {
    final ver = _socketRef?.serviceVersion ?? -1;
    if (ver != _lastServiceVer) {
      _lastServiceVer = ver;
      _fetchServices();
    }
  }

  @override
  void dispose() {
    _socketRef?.removeListener(_onSocketChanged);
    _syncTimer?.cancel();
    _hubSearchCtrl.dispose();
    _formTitleCtrl.dispose();
    _formUnitCtrl.dispose();
    _formContactCtrl.dispose();
    _formNotesCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    await Future.wait([_fetchState(), _fetchServices()]);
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
      final res = await ApiService().get('/api/state');
      if (res['success'] == true && res['state'] is Map<String, dynamic> && mounted) {
        final raw = res['state'] as Map<String, dynamic>;
        setState(() {
          for (final g in kMonitoredGhats) {
            if (raw[g.id] is Map<String, dynamic>) {
              _manualStates[g.id] =
                  GhatCounterState.fromJson(raw[g.id] as Map<String, dynamic>, g.capacity);
            }
          }
          _lastRefresh = DateTime.now();
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchServices() async {
    try {
      final res = await ApiService().get('/api/services');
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

  Future<void> _updateServiceStatus(ServiceItem item, String nextStatus) async {
    if (item.status == 'resolved' || item.statusLocked) return;
    setState(() {
      _serviceItems = _serviceItems.map((e) {
        if (e.id != item.id) return e;
        return ServiceItem.fromJson({
          ...e.toJson(),
          'status': nextStatus,
          'statusLocked': nextStatus == 'resolved' || e.statusLocked,
          'updatedAt': 'Just Now',
        });
      }).toList();
    });
    try {
      await ApiService().patch('/api/services', data: {'id': item.id, 'status': nextStatus});
    } catch (_) {}
  }

  Future<void> _createServiceItem() async {
    final title = _formTitleCtrl.text.trim();
    if (title.isEmpty) return;
    final ghat = kMonitoredGhats.firstWhere(
      (g) => g.id == _formGhatId,
      orElse: () => kMonitoredGhats.first,
    );
    const prefixMap = {
      'medical': 'MED',
      'lost-found': 'LNF',
      'water-supply': 'WAT',
      'sanitation': 'SAN',
      'feeding-rooms': 'FDR',
      'rescue': 'RES',
      'transport': 'TRN',
    };
    final prefix = prefixMap[_formCat] ?? 'SRV';
    final id = '$prefix-${100 + math.Random().nextInt(899)}';
    final newItem = ServiceItem(
      id: id,
      category: _formCat,
      title: title,
      ghatId: ghat.id,
      ghatName: ghat.name,
      district: ghat.district,
      status: _formPriority == 'urgent' ? 'critical' : 'attention',
      priority: _formPriority,
      metricLabel: 'Dispatch Status',
      metricValue: 'Queued',
      assignedUnit: _formUnitCtrl.text.trim().isEmpty
          ? 'ICCC Quick Response'
          : _formUnitCtrl.text.trim(),
      contact: _formContactCtrl.text.trim().isEmpty
          ? 'ICCC Desk'
          : _formContactCtrl.text.trim(),
      updatedAt: 'Just Now',
      notes: _formNotesCtrl.text.trim().isEmpty
          ? 'Logged via Ghat Services Hub.'
          : _formNotesCtrl.text.trim(),
    );

    setState(() {
      _serviceItems = [newItem, ..._serviceItems];
      _formTitleCtrl.clear();
      _formUnitCtrl.clear();
      _formContactCtrl.clear();
      _formNotesCtrl.clear();
      _showAddForm = false;
    });
    try {
      await ApiService().post('/api/services', data: {'item': newItem.toJson()});
    } catch (_) {}
  }

  Map<String, GhatCounterState> _computeLiveStates(
    List<GhatData> scopedGhats,
    SocketProvider socket,
  ) {
    final camById = <String, CameraFeed>{};
    for (final c in socket.cameras) {
      camById[c.cameraId.toLowerCase()] = c;
    }
    final liveStates = <String, GhatCounterState>{};

    for (final g in scopedGhats) {
      final camIn = camById[g.camInId.toLowerCase()];
      final camOut = camById[g.camOutId.toLowerCase()];
      final mon = _manualStates[g.id];

      int pickVal(CameraFeed? cam, int? camVal, int? monVal, int fallbackVal) {
        if (cam != null && cam.peopleCount > 0 && camVal != null) return camVal;
        if (monVal != null) return monVal;
        return fallbackVal;
      }

      liveStates[g.id] = GhatCounterState(
        inMen: pickVal(camIn, camIn?.male, mon?.inMen, g.inMen),
        inWomen: pickVal(camIn, camIn?.female, mon?.inWomen, g.inWomen),
        inOthers: pickVal(camIn, camIn?.unknown, mon?.inOthers, g.inOthers),
        outMen: pickVal(camOut, camOut?.male, mon?.outMen, g.outMen),
        outWomen: pickVal(camOut, camOut?.female, mon?.outWomen, g.outWomen),
        outOthers: pickVal(camOut, camOut?.unknown, mon?.outOthers, g.outOthers),
        capacity: mon?.capacity ?? g.capacity,
      );
    }
    return liveStates;
  }

  /// Mirrors app/page.jsx risk logic (safe | moderate | busy | critical)
  String _overviewRisk(GhatData g, double density, bool hasAlert) {
    if (hasAlert) return 'critical';
    if (density < 30) return 'safe';
    if (density <= 55) return 'moderate';
    if (density <= 80) return 'busy';
    return 'critical';
  }

  Color _heatmapColor(double density) {
    if (density < 30) return AppColors.safeGreen;
    if (density < 55) return AppColors.warnAmber;
    if (density < 70) return AppColors.busyBright;
    return AppColors.critBright;
  }

  Color _overviewRiskSolidColor(String risk) {
    switch (risk) {
      case 'safe':
        return AppColors.safeGreen;
      case 'moderate':
        return AppColors.warnAmber;
      case 'busy':
        return AppColors.busyBright;
      default:
        return AppColors.critBright;
    }
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<SocketProvider>();
    final auth = context.watch<AuthProvider>();
    final scope = auth.userGhatScope;
    final fmt = NumberFormat('#,##,###');

    final scopedGhats = scope == null
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.id == scope).toList();
    final liveStates = _computeLiveStates(scopedGhats, socket);

    int totalCrowd = 0;
    int highRisk = 0;
    int nominal = 0;
    int totalCams = 0;

    final ranked = <MapEntry<GhatData, double>>[];
    final alertMap = <String, bool>{};
    for (final g in scopedGhats) {
      final st = liveStates[g.id]!;
      totalCrowd += st.currentCrowd;
      totalCams += g.camerasCount;
      final d = st.densityPct;
      if (d > 65) highRisk++;
      if (d < 30) nominal++;
      final hasAlert = socket.alerts.any(
        (a) => !a.resolved && (a.cameraId == g.camInId || a.cameraId == g.camOutId),
      );
      alertMap[g.id] = hasAlert;
      ranked.add(MapEntry(g, d));
    }
    ranked.sort((a, b) => b.value.compareTo(a.value));
    final top5 = ranked.take(5).toList();

    final operatorName = (auth.user?.name.trim().isNotEmpty == true)
        ? auth.user!.name.trim()
        : 'System Operator';
    final operatorInitials = operatorName
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();

    return Material(
      color: AppColors.govBg,
      child: RefreshIndicator(
        onRefresh: () => _manualRefresh(socket),
        child: LayoutBuilder(
        builder: (context, viewport) {
          final isTablet = viewport.maxWidth >= 680;
          final isWideDesktop = viewport.maxWidth >= 1040;
          final pagePad = isTablet ? 20.0 : 14.0;

          return ListView(
            padding: EdgeInsets.all(pagePad),
            children: [
              // ── Top Government Header Card (.gov-header-card) ──
              GovHeaderCard(
                eyebrow: 'GOVERNMENT OF ANDHRA PRADESH',
                title: 'AI Crowd Management and Reporting Platform',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.govSurfaceMuted,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.govBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PulseDot(color: AppColors.safeGreen, size: 7),
                          const SizedBox(width: 6),
                          Text(
                            'Synced ${DateFormat('hh:mm a').format(_lastRefresh)}',
                            style: GovStyles.tabular(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.govMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        onTap: () => _manualRefresh(socket),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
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
                                  Icons.refresh,
                                  size: 16,
                                  color: AppColors.govMuted,
                                ),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                      decoration: BoxDecoration(
                        color: AppColors.govSurfaceMuted,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.govBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [AppColors.govGreen, AppColors.govTeal],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              operatorInitials.isEmpty ? 'OP' : operatorInitials,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Text(
                              operatorName,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.govSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── 3-Column Event Info Bar (.gov-info-bar) ──
              _buildGovInfoBar(viewport.maxWidth),
              const SizedBox(height: 16),

              // ── 6 KPI Stat Cards Grid (.overview-stat-card) ──
              _buildKpiGrid(
                width: viewport.maxWidth,
                items: [
                  _KpiSpec(
                    label: 'Active Ghats',
                    value: '${scopedGhats.length}',
                    sub: '12 Total monitored',
                    icon: Icons.layers_outlined,
                    glowType: _GlowType.teal,
                  ),
                  _KpiSpec(
                    label: 'Live Active Crowd',
                    value: fmt.format(totalCrowd),
                    sub: 'Real-time devotee flow',
                    icon: Icons.people_outline,
                    glowType: _GlowType.teal,
                  ),
                  _KpiSpec(
                    label: 'Active AI Feeds',
                    value: '$totalCams',
                    sub: 'Streaming smart grids',
                    icon: Icons.videocam_outlined,
                    glowType: _GlowType.teal,
                  ),
                  _KpiSpec(
                    label: 'High Risk Sectors',
                    value: '$highRisk',
                    sub: 'Occupancy exceeding 65%',
                    icon: Icons.warning_amber_rounded,
                    glowType: _GlowType.red,
                  ),
                  _KpiSpec(
                    label: 'Nominal Zones',
                    value: '$nominal',
                    sub: 'Under 30% utilization',
                    icon: Icons.verified_user_outlined,
                    glowType: _GlowType.green,
                  ),
                  _KpiSpec(
                    label: 'Active AI Alerts',
                    value: '${socket.alerts.length}',
                    sub: 'Anomalies cataloged',
                    icon: Icons.memory,
                    glowType: _GlowType.teal,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── ROW 1: Live Map (2/3) + Priority Ghats & System Status (1/3) ──
              if (isWideDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: _buildMapCard(
                        scopedGhats: scopedGhats,
                        liveStates: liveStates,
                        alertMap: alertMap,
                        mapHeight: 500,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 1,
                      child: Column(
                        children: [
                          _buildPriorityCard(top5, liveStates, alertMap, fmt),
                          const SizedBox(height: 14),
                          _buildSystemStatusCard(),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                _buildMapCard(
                  scopedGhats: scopedGhats,
                  liveStates: liveStates,
                  alertMap: alertMap,
                  mapHeight: isTablet ? 440 : 360,
                ),
                const SizedBox(height: 14),
                if (isTablet)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _buildPriorityCard(top5, liveStates, alertMap, fmt),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 2,
                        child: _buildSystemStatusCard(),
                      ),
                    ],
                  )
                else ...[
                  _buildPriorityCard(top5, liveStates, alertMap, fmt),
                  const SizedBox(height: 14),
                  _buildSystemStatusCard(),
                ],
              ],
              const SizedBox(height: 16),

              // ── 12 Ghat Live Surveillance Table ──
              _buildSurveillanceTableCard(
                scopedGhats: scopedGhats,
                liveStates: liveStates,
                alertMap: alertMap,
                totalCams: totalCams,
                totalCrowd: totalCrowd,
                fmt: fmt,
              ),
              const SizedBox(height: 16),

              // ── Live Devotee Density Heatmap Matrix ──
              _buildHeatmapCard(
                width: viewport.maxWidth,
                scopedGhats: scopedGhats,
                liveStates: liveStates,
                fmt: fmt,
              ),
              const SizedBox(height: 16),

              // ── Ghat Public Amenities & Relief Hub (Compact) ──
              _buildCompactServicesHub(
                width: viewport.maxWidth,
                scope: scope,
              ),
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _buildGovInfoBar(double width) {
    final stacked = width < 640;
    const cols = [
      ('EVENT WINDOW', '26 Jun 2027 to 7 Jul 2027 (12 days)'),
      ('OPERATING MODEL', 'ICCC led, field verified'),
      ('PUBLIC OUTPUT', 'Approved advisories only'),
    ];
    return Container(
      decoration: GovStyles.govCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: stacked
          ? Column(
              children: List.generate(cols.length, (i) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    border: i < cols.length - 1
                        ? const Border(bottom: BorderSide(color: AppColors.govBorder))
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cols[i].$1,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govSubtle,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cols[i].$2,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            )
          : IntrinsicHeight(
              child: Row(
                children: List.generate(cols.length, (i) {
                  return Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        border: i < cols.length - 1
                            ? const Border(right: BorderSide(color: AppColors.govBorder))
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            cols[i].$1,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppColors.govSubtle,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            cols[i].$2,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
    );
  }

  Widget _buildKpiGrid({required double width, required List<_KpiSpec> items}) {
    final cols = width >= 1220 ? 6 : (width >= 680 ? 3 : 2);
    final rows = <List<_KpiSpec>>[];
    for (var i = 0; i < items.length; i += cols) {
      rows.add(items.sublist(i, math.min(i + cols, items.length)));
    }
    return Column(
      children: List.generate(rows.length, (r) {
        final rowItems = rows[r];
        return Padding(
          padding: EdgeInsets.only(bottom: r < rows.length - 1 ? 10 : 0),
          child: Row(
            children: List.generate(cols, (c) {
              if (c >= rowItems.length) {
                return const Expanded(child: SizedBox.shrink());
              }
              final kpi = rowItems[c];
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: c < cols - 1 ? 10 : 0),
                  child: _kpiStatCard(kpi),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  Widget _kpiStatCard(_KpiSpec kpi) {
    final gradientColors = switch (kpi.glowType) {
      _GlowType.red => const [AppColors.critRed, AppColors.critBright],
      _GlowType.green => const [AppColors.transportEmerald, AppColors.safeGreen],
      _GlowType.teal => const [AppColors.govGreen, AppColors.govTeal],
    };

    return Container(
      decoration: GovStyles.govCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        kpi.label,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.govMuted,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppColors.govGreen.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(kpi.icon, size: 15, color: AppColors.govGreen),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    kpi.value,
                    style: GovStyles.tabular(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  kpi.sub,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: AppColors.govSubtle,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Container(
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: gradientColors),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapCard({
    required List<GhatData> scopedGhats,
    required Map<String, GhatCounterState> liveStates,
    required Map<String, bool> alertMap,
    required double mapHeight,
  }) {
    return Container(
      decoration: GovStyles.dashboardCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.govSurfaceMuted)),
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final narrow = c.maxWidth < 520;
                final left = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const PulseDot(color: AppColors.govTeal, size: 8, pingRing: true),
                    const Text(
                      'LIVE GODAVARI PUSHKAR GHAT MAP',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                        letterSpacing: -0.2,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.govTeal.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Real-time GIS Command Overlay',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govTeal,
                        ),
                      ),
                    ),
                  ],
                );
                const right = Text(
                  'ICCC DIRECT ACTIVE FEED',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.govSubtle,
                    letterSpacing: 0.4,
                  ),
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [left, const SizedBox(height: 6), right],
                  );
                }
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 8),
                    right,
                  ],
                );
              },
            ),
          ),
          GhatMapWidget(
            ghats: scopedGhats,
            liveStates: liveStates,
            alertGhatIds: alertMap,
            height: mapHeight,
            onOpenServiceCategory: (cat) =>
                widget.onNavigateToServices?.call(category: cat),
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityCard(
    List<MapEntry<GhatData, double>> top5,
    Map<String, GhatCounterState> liveStates,
    Map<String, bool> alertMap,
    NumberFormat fmt,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GovStyles.dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.critRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: AppColors.critRed,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Highest Priority Ghats',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      'Crowd density and occupancy monitoring',
                      style: TextStyle(fontSize: 11, color: AppColors.govSubtle),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...top5.map((entry) {
            final g = entry.key;
            final st = liveStates[g.id]!;
            final d = entry.value;
            final risk = _overviewRisk(g, d, alertMap[g.id] == true);
            final riskColor = _overviewRiskSolidColor(risk);
            final barColor = risk == 'safe'
                ? AppColors.safeGreen
                : risk == 'moderate'
                    ? AppColors.warnOrange
                    : AppColors.critRed;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.govSurfaceAlt,
                borderRadius: BorderRadius.circular(6),
                border: Border(
                  left: BorderSide(color: riskColor, width: 3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              g.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            Text(
                              g.district,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: AppColors.govSubtle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: riskColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${d.toStringAsFixed(1)}%',
                          style: GovStyles.tabular(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (d / 100).clamp(0.0, 1.0),
                            minHeight: 7,
                            backgroundColor: AppColors.govBorder,
                            color: barColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${fmt.format(st.currentCrowd)} / ${fmt.format(st.capacity)}',
                        style: GovStyles.tabular(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSystemStatusCard() {
    const rows = [
      ('AI Model Accuracy', '97.4%', AppColors.transportEmerald),
      ('Inference Latency', '38ms', AppColors.transportEmerald),
      ('Online Sensors', '112', AppColors.govText),
      ('Incidents Resolved', '18 today', AppColors.govText),
      ('Citizen Reports', '96 received', AppColors.govText),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GovStyles.dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'System Status',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),
          ...List.generate(rows.length, (i) {
            final r = rows[i];
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: i < rows.length - 1
                    ? const Border(bottom: BorderSide(color: AppColors.govSurfaceAlt))
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      r.$1,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.govMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    r.$2,
                    style: GovStyles.tabular(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: r.$3,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSurveillanceTableCard({
    required List<GhatData> scopedGhats,
    required Map<String, GhatCounterState> liveStates,
    required Map<String, bool> alertMap,
    required int totalCams,
    required int totalCrowd,
    required NumberFormat fmt,
  }) {
    return Container(
      decoration: GovStyles.dashboardCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.govSurfaceMuted)),
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final narrow = c.maxWidth < 680;
                final left = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.monitor_heart, size: 17, color: AppColors.govGreen),
                    const Text(
                      '12 GHAT LIVE SURVEILLANCE LIST',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.safeGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PulseDot(color: AppColors.safeGreen, size: 6),
                          SizedBox(width: 5),
                          Text(
                            'ICCC Core Active',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emeraldText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final right = Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Monitored: ${scopedGhats.length}',
                      style: GovStyles.tabular(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govSlate700,
                      ),
                    ),
                    const Text('|', style: TextStyle(color: AppColors.govBorderStrong, fontSize: 11)),
                    Text(
                      'Cameras: $totalCams',
                      style: GovStyles.tabular(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govSlate700,
                      ),
                    ),
                    const Text('|', style: TextStyle(color: AppColors.govBorderStrong, fontSize: 11)),
                    Text(
                      'Live Crowd: ${fmt.format(totalCrowd)}',
                      style: GovStyles.tabular(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govSlate700,
                      ),
                    ),
                  ],
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [left, const SizedBox(height: 6), right],
                  );
                }
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 10),
                    right,
                  ],
                );
              },
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: const WidgetStatePropertyAll(AppColors.govSurfaceAlt),
              headingRowHeight: 38,
              dataRowMinHeight: 42,
              dataRowMaxHeight: 46,
              horizontalMargin: 14,
              columnSpacing: 18,
              dividerThickness: 0.7,
              headingTextStyle: const TextStyle(
                color: AppColors.govSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 10,
                letterSpacing: 0.6,
              ),
              columns: const [
                DataColumn(label: Text('#')),
                DataColumn(label: Text('GHAT NAME')),
                DataColumn(label: Text('DISTRICT')),
                DataColumn(label: Text('ZONE STATUS')),
                DataColumn(label: Text('CAPACITY')),
                DataColumn(label: Text('CURRENT CROWD')),
                DataColumn(label: Text('OCCUPANCY %')),
                DataColumn(label: Text('CAMERAS')),
                DataColumn(label: Text('RISK STATUS')),
                DataColumn(label: Text('LAST UPDATED')),
                DataColumn(label: Text('LIVE STATUS')),
              ],
              rows: List.generate(scopedGhats.length, (i) {
                final g = scopedGhats[i];
                final st = liveStates[g.id]!;
                final d = st.densityPct;
                final risk = _overviewRisk(g, d, alertMap[g.id] == true);
                final riskColor = _overviewRiskSolidColor(risk);
                final zoneColor = d < 30
                    ? AppColors.safeGreen
                    : d <= 65
                        ? AppColors.warnAmber
                        : AppColors.critBright;
                final zoneLabel =
                    d < 30 ? 'OPEN ZONE' : (d <= 65 ? 'CROWDED' : 'HIGHLY CROWDED');
                final riskText = risk == 'safe'
                    ? 'SAFE'
                    : risk == 'moderate'
                        ? 'MODERATE'
                        : risk == 'busy'
                            ? 'ELEVATED'
                            : 'CRITICAL';
                final occBarColor = d < 50
                    ? AppColors.safeGreen
                    : d <= 80
                        ? AppColors.warnOrange
                        : AppColors.critRed;
                final overCap = st.isEntryBlocked;

                return DataRow(cells: [
                  DataCell(Text(
                    '${i + 1}'.padLeft(2, '0'),
                    style: GovStyles.tabular(
                      fontSize: 11.5,
                      color: AppColors.govSubtle,
                      fontWeight: FontWeight.w600,
                    ),
                  )),
                  DataCell(Text(
                    g.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: Color(0xFF1E293B),
                    ),
                  )),
                  DataCell(Text(
                    g.district,
                    style: const TextStyle(fontSize: 12, color: AppColors.govMuted),
                  )),
                  DataCell(Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: zoneColor,
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: [
                        BoxShadow(
                          color: zoneColor.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      zoneLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  )),
                  DataCell(Text(
                    fmt.format(st.capacity),
                    style: GovStyles.tabular(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.govSlate700,
                    ),
                  )),
                  DataCell(Text(
                    fmt.format(st.currentCrowd),
                    style: GovStyles.tabular(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.govText,
                    ),
                  )),
                  DataCell(Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 72,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (d / 100).clamp(0.0, 1.0),
                            minHeight: 7,
                            backgroundColor: AppColors.govBorder,
                            color: occBarColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${d.toStringAsFixed(1)}%',
                        style: GovStyles.tabular(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govSecondary,
                        ),
                      ),
                    ],
                  )),
                  DataCell(Text(
                    '${g.camerasCount}',
                    style: GovStyles.tabular(fontSize: 12, color: AppColors.govSlate700),
                  )),
                  DataCell(Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: riskColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      riskText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  )),
                  DataCell(Text(
                    g.lastUpdated,
                    style: GovStyles.tabular(fontSize: 11, color: AppColors.govSubtle),
                  )),
                  DataCell(Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: overCap
                          ? AppColors.critRed.withValues(alpha: 0.1)
                          : AppColors.safeGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PulseDot(
                          color: overCap ? AppColors.critDark : AppColors.emeraldText,
                          size: 5,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          overCap ? 'AT CAPACITY' : 'LIVE',
                          style: TextStyle(
                            color: overCap ? AppColors.critDark : AppColors.emeraldText,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  )),
                ]);
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeatmapCard({
    required double width,
    required List<GhatData> scopedGhats,
    required Map<String, GhatCounterState> liveStates,
    required NumberFormat fmt,
  }) {
    final cols = width >= 1040 ? 4 : (width >= 680 ? 3 : 2);
    final rows = <List<GhatData>>[];
    for (var i = 0; i < scopedGhats.length; i += cols) {
      rows.add(scopedGhats.sublist(i, math.min(i + cols, scopedGhats.length)));
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GovStyles.dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Live Devotee Density Heatmap Matrix',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.govTeal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '✦ Interactive Real-time Map grid',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.govTeal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...List.generate(rows.length, (r) {
            final rowGhats = rows[r];
            return Padding(
              padding: EdgeInsets.only(bottom: r < rows.length - 1 ? 10 : 0),
              child: Row(
                children: List.generate(cols, (c) {
                  if (c >= rowGhats.length) {
                    return const Expanded(child: SizedBox.shrink());
                  }
                  final g = rowGhats[c];
                  final st = liveStates[g.id]!;
                  final d = st.densityPct;
                  final accent = _heatmapColor(d);

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: c < cols - 1 ? 10 : 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.govBorder),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x0A000000),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border(left: BorderSide(color: accent, width: 4)),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              top: 0,
                              right: 0,
                              child: PulseDot(color: accent, size: 6),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Text(
                                    g.name.replaceAll(' Ghat', ''),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.govSecondary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${d.toStringAsFixed(1)}%',
                                  style: GovStyles.tabular(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${fmt.format(st.currentCrowd)} ppl',
                                  style: GovStyles.tabular(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.govMuted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCompactServicesHub({
    required double width,
    required String? scope,
  }) {
    final scopedItems = scope == null
        ? _serviceItems
        : _serviceItems.where((i) => i.ghatId == scope).toList();
    final activeServices = scopedItems.where((i) => i.status != 'resolved').length;
    final resolvedServices = scopedItems.where((i) => i.status == 'resolved').length;
    final medicalActive =
        scopedItems.where((i) => i.category == 'medical' && i.status != 'resolved').length;
    final lostOpen =
        scopedItems.where((i) => i.category == 'lost-found' && i.status != 'resolved').length;
    final waterAlerts = scopedItems
        .where((i) =>
            i.category == 'water-supply' &&
            (i.status == 'attention' || i.status == 'critical'))
        .length;

    final counts = <String, int>{'all': scopedItems.length};
    for (final cat in kServiceCategories) {
      counts[cat.id] = scopedItems.where((i) => i.category == cat.id).length;
    }

    final query = _hubSearchCtrl.text.trim().toLowerCase();
    final filtered = scopedItems.where((item) {
      if (_hubCategory != 'all' && item.category != _hubCategory) return false;
      if (_hubGhatFilter != 'all' && item.ghatId != _hubGhatFilter) return false;
      if (query.isNotEmpty) {
        final hay =
            '${item.id} ${item.title} ${item.ghatName} ${item.assignedUnit} ${item.notes}'
                .toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).take(6).toList();

    final kpiCols = width >= 680 ? 4 : 2;
    final cardCols = width >= 1060 ? 3 : (width >= 680 ? 2 : 1);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GovStyles.dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          LayoutBuilder(
            builder: (context, c) {
              final narrow = c.maxWidth < 620;
              final titleBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Ghat Public Amenities & Relief Hub',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.govTeal.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'LIVE DISPATCH',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.govTeal,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Coordinate Medical Aid, Lost & Found, Water Supply, Sanitation, River Rescue, and Shuttles across all 12 ghats.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.govMuted),
                  ),
                ],
              );

              final actions = Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _showAddForm = !_showAddForm),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.govGreen,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: Icon(_showAddForm ? Icons.close : Icons.add, size: 15),
                    label: Text(_showAddForm ? 'Close Form' : 'Log Request'),
                  ),
                  if (widget.onNavigateToServices != null)
                    OutlinedButton.icon(
                      onPressed: () => widget.onNavigateToServices?.call(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      icon: const Icon(Icons.north_east, size: 14),
                      label: const Text('Full Hub'),
                    ),
                ],
              );

              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [titleBlock, const SizedBox(height: 10), actions],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 12),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // 4 Summary KPI Strip
          _buildServiceSummaryStrip(
            cols: kpiCols,
            activeServices: activeServices,
            resolvedServices: resolvedServices,
            medicalActive: medicalActive,
            lostOpen: lostOpen,
            waterAlerts: waterAlerts,
          ),

          // Inline Add Form
          if (_showAddForm) ...[
            const SizedBox(height: 12),
            _buildInlineAddForm(scope),
          ],

          const SizedBox(height: 12),

          // Category Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _categoryChip(
                  id: 'all',
                  label: 'All Services',
                  count: counts['all'] ?? 0,
                  color: AppColors.govNavy,
                  icon: null,
                  recommended: false,
                ),
                ...kServiceCategories.map((cat) => _categoryChip(
                      id: cat.id,
                      label: cat.shortLabel,
                      count: counts[cat.id] ?? 0,
                      color: cat.accentColor,
                      icon: _catIcon(cat.id),
                      recommended: cat.recommended,
                    )),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Filter Bar
          LayoutBuilder(
            builder: (context, c) {
              final narrow = c.maxWidth < 560;
              final searchField = TextField(
                controller: _hubSearchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search by ID, ghat, unit, or description...',
                  prefixIcon: Icon(Icons.search, size: 16, color: AppColors.govSubtle),
                  isDense: true,
                ),
              );
              final ghatItems = <(String, String)>[
                if (scope == null) ('all', 'All 12 Monitored Ghats'),
                ...(scope == null
                        ? kMonitoredGhats
                        : kMonitoredGhats.where((g) => g.id == scope))
                    .map((g) => (g.id, g.name)),
              ];
              final ghatDropdown = _safeDropdown(
                value: scope ?? _hubGhatFilter,
                items: ghatItems,
                prefixIcon: Icons.location_on_outlined,
                onChanged: scope != null
                    ? null
                    : (v) => setState(() => _hubGhatFilter = v),
              );
              if (narrow) {
                return Column(
                  children: [searchField, const SizedBox(height: 8), ghatDropdown],
                );
              }
              return Row(
                children: [
                  Expanded(flex: 2, child: searchField),
                  const SizedBox(width: 10),
                  Expanded(flex: 1, child: ghatDropdown),
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          // Service Cards Grid
          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.govBorderStrong),
                color: AppColors.govSurfaceAlt,
              ),
              child: const Text(
                'No service records match the current filter.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.govMuted),
              ),
            )
          else
            _buildServiceCardGrid(filtered, cardCols),
        ],
      ),
    );
  }

  Widget _buildServiceSummaryStrip({
    required int cols,
    required int activeServices,
    required int resolvedServices,
    required int medicalActive,
    required int lostOpen,
    required int waterAlerts,
  }) {
    final tiles = [
      (
        'Active Units / Cases',
        '$activeServices',
        '$resolvedServices resolved today',
        const Color(0xFFF8FAFC),
        AppColors.govBorder,
        AppColors.govMuted,
        AppColors.govText,
        AppColors.govSubtle,
      ),
      (
        'Medical Aid Active',
        '$medicalActive',
        'Camps & 108 triage',
        const Color(0xFFFEF2F2),
        const Color(0xFFFECACA),
        const Color(0xFFB91C1C),
        const Color(0xFF991B1B),
        const Color(0xFFDC2626),
      ),
      (
        'Lost & Found Open',
        '$lostOpen',
        'Reunification booths',
        const Color(0xFFFFFBEB),
        const Color(0xFFFDE68A),
        const Color(0xFFB45309),
        const Color(0xFF92400E),
        const Color(0xFFD97706),
      ),
      (
        'Water Supply Alerts',
        '$waterAlerts',
        'Tankers & RO kiosks',
        const Color(0xFFF0F9FF),
        const Color(0xFFBAE6FD),
        const Color(0xFF0369A1),
        const Color(0xFF075985),
        const Color(0xFF0284C7),
      ),
    ];

    final rows = <List<int>>[];
    for (var i = 0; i < tiles.length; i += cols) {
      rows.add(List.generate(
        math.min(cols, tiles.length - i),
        (j) => i + j,
      ));
    }

    return Column(
      children: List.generate(rows.length, (r) {
        final rowIdxs = rows[r];
        return Padding(
          padding: EdgeInsets.only(bottom: r < rows.length - 1 ? 8 : 0),
          child: Row(
            children: List.generate(rowIdxs.length, (c) {
              final t = tiles[rowIdxs[c]];
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: c < rowIdxs.length - 1 ? 8 : 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: t.$4,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: t.$5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.$1,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: t.$6),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.$2,
                          style: GovStyles.tabular(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: t.$7,
                          ),
                        ),
                        Text(
                          t.$3,
                          style: TextStyle(fontSize: 10, color: t.$8.withValues(alpha: 0.85)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  Widget _safeDropdown({
    required String value,
    required List<(String, String)> items,
    String? labelText,
    IconData? prefixIcon,
    void Function(String)? onChanged,
  }) {
    final safeVal = items.any((e) => e.$1 == value)
        ? value
        : (items.isNotEmpty ? items.first.$1 : null);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: labelText,
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, size: 16, color: AppColors.govSubtle)
            : null,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeVal,
          isExpanded: true,
          isDense: true,
          style: const TextStyle(fontSize: 12, color: AppColors.govText),
          items: items
              .map((e) => DropdownMenuItem<String>(
                    value: e.$1,
                    child: Text(e.$2, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: onChanged == null
              ? null
              : (v) {
                  if (v != null) onChanged(v);
                },
        ),
      ),
    );
  }

  Widget _buildInlineAddForm(String? scope) {
    final catDropdown = _safeDropdown(
      value: _formCat,
      labelText: 'Feature Category',
      items: kServiceCategories.map((c) => (c.id, c.label)).toList(),
      onChanged: (v) => setState(() => _formCat = v),
    );
    final ghatDropdown = _safeDropdown(
      value: scope ?? _formGhatId,
      labelText: 'Target Ghat',
      items: (scope == null
              ? kMonitoredGhats
              : kMonitoredGhats.where((g) => g.id == scope))
          .map((g) => (g.id, '${g.name} (${g.district})'))
          .toList(),
      onChanged: scope != null ? null : (v) => setState(() => _formGhatId = v),
    );
    final priorityDropdown = _safeDropdown(
      value: _formPriority,
      labelText: 'Priority',
      items: const [
        ('low', 'Low'),
        ('medium', 'Medium'),
        ('high', 'High'),
        ('urgent', 'Urgent'),
      ],
      onChanged: (v) => setState(() => _formPriority = v),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.govTeal.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govTeal.withValues(alpha: 0.3)),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final isNarrow = c.maxWidth < 520;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'NEW SERVICE DISPATCH / INCIDENT LOG',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govGreen,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 10),
              if (isNarrow) ...[
                catDropdown,
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(flex: 3, child: ghatDropdown),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: priorityDropdown),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(flex: 3, child: catDropdown),
                    const SizedBox(width: 10),
                    Expanded(flex: 3, child: ghatDropdown),
                    const SizedBox(width: 10),
                    Expanded(flex: 2, child: priorityDropdown),
                  ],
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _formTitleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title / Summary *',
                  hintText: 'e.g., Ambulance needed near Gate 2 / Tanker refill',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              if (isNarrow) ...[
                TextField(
                  controller: _formUnitCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Assigned Unit / Desk',
                    hintText: 'e.g., 108-EG-05',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _formContactCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Contact / Radio',
                    hintText: '+91 98480...',
                    isDense: true,
                  ),
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _formUnitCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Assigned Unit / Desk',
                          hintText: 'e.g., 108-EG-05',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _formContactCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Contact / Radio',
                          hintText: '+91 98480...',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              if (isNarrow) ...[
                TextField(
                  controller: _formNotesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Operational Notes',
                    hintText: 'Landmark or resource requirement...',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _createServiceItem,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.govTeal,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    icon: const Icon(Icons.send, size: 14),
                    label: const Text('Dispatch & Log'),
                  ),
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _formNotesCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Operational Notes',
                          hintText: 'Landmark or resource requirement...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _createServiceItem,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.govTeal,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      icon: const Icon(Icons.send, size: 14),
                      label: const Text('Dispatch & Log'),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _categoryChip({
    required String id,
    required String label,
    required int count,
    required Color color,
    required IconData? icon,
    required bool recommended,
  }) {
    final active = _hubCategory == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: active ? color : AppColors.govSurfaceMuted,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _hubCategory = id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 13.5, color: active ? Colors.white : AppColors.govSlate700),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: active ? Colors.white : AppColors.govSlate700,
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: active ? Colors.white.withValues(alpha: 0.22) : Colors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '$count',
                    style: GovStyles.tabular(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.govMuted,
                    ),
                  ),
                ),
                if (recommended && !active) ...[
                  const SizedBox(width: 4),
                  const Text(
                    'REC',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.govTeal,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildServiceCardGrid(List<ServiceItem> items, int cols) {
    if (cols <= 1) {
      return Column(
        children: List.generate(items.length, (i) {
          return Padding(
            padding: EdgeInsets.only(bottom: i < items.length - 1 ? 10 : 0),
            child: _serviceCard(items[i]),
          );
        }),
      );
    }
    final rows = <List<ServiceItem>>[];
    for (var i = 0; i < items.length; i += cols) {
      rows.add(items.sublist(i, math.min(i + cols, items.length)));
    }
    return Column(
      children: List.generate(rows.length, (r) {
        final rowItems = rows[r];
        return Padding(
          padding: EdgeInsets.only(bottom: r < rows.length - 1 ? 10 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: List.generate(cols, (c) {
                if (c >= rowItems.length) {
                  return const Expanded(child: SizedBox.shrink());
                }
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: c < cols - 1 ? 10 : 0),
                    child: _serviceCard(rowItems[c]),
                  ),
                );
              }),
            ),
          ),
        );
      }),
    );
  }

  Widget _serviceCard(ServiceItem item) {
    final catMeta = kServiceCategories.where((c) => c.id == item.category).firstOrNull;
    final accent = catMeta?.accentColor ?? AppColors.govTeal;
    final stStyle = switch (item.status) {
      'operational' => (
          'OPERATIONAL',
          AppColors.safeGreen.withValues(alpha: 0.12),
          AppColors.emeraldText,
          AppColors.safeGreen.withValues(alpha: 0.3),
        ),
      'attention' => (
          'NEEDS ACTION',
          AppColors.warnAmber.withValues(alpha: 0.14),
          const Color(0xFFB45309),
          AppColors.warnAmber.withValues(alpha: 0.35),
        ),
      'critical' => (
          'URGENT',
          AppColors.critBright.withValues(alpha: 0.12),
          AppColors.critDark,
          AppColors.critBright.withValues(alpha: 0.32),
        ),
      _ => (
          'RESOLVED',
          AppColors.govMuted.withValues(alpha: 0.12),
          AppColors.govSecondary,
          AppColors.govMuted.withValues(alpha: 0.25),
        ),
    };

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(_catIcon(item.category), size: 16, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.id} • ${catMeta?.shortLabel ?? item.category}',
                          style: GovStyles.tabular(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.govSubtle,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.govText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: stStyle.$2,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: stStyle.$4),
                    ),
                    child: Text(
                      stStyle.$1,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: stStyle.$3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.notes,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.govSecondary,
                  height: 1.4,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.govSurfaceMuted)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_outlined,
                              size: 12, color: AppColors.govTeal),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              item.ghatName,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.govSlate700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        item.metricValue,
                        style: GovStyles.tabular(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govText,
                        ),
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        item.assignedUnit,
                        style: const TextStyle(fontSize: 10, color: AppColors.govMuted),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        item.contact,
                        style: GovStyles.tabular(fontSize: 10, color: AppColors.govMuted),
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Text(
                        'Updated ${item.updatedAt}',
                        style: GovStyles.tabular(fontSize: 9.5, color: AppColors.govSubtle),
                      ),
                      if (item.status != 'resolved')
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item.status != 'operational')
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Material(
                                  color: const Color(0xFFF0F9FF),
                                  borderRadius: BorderRadius.circular(4),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => _updateServiceStatus(item, 'operational'),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      child: Text(
                                        'Dispatch',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0369A1),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Material(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(4),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _updateServiceStatus(item, 'resolved'),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.check_circle_outline,
                                          size: 11, color: Color(0xFF047857)),
                                      SizedBox(width: 3),
                                      Text(
                                        'Resolve',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF047857),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.govSurfaceMuted,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppColors.govBorder),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline, size: 11, color: AppColors.govMuted),
                              SizedBox(width: 3),
                              Text(
                                'Resolved',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.govMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _catIcon(String id) {
    switch (id) {
      case 'medical':
        return Icons.medical_services_outlined;
      case 'lost-found':
        return Icons.search;
      case 'water-supply':
        return Icons.water_drop_outlined;
      case 'sanitation':
        return Icons.cleaning_services_outlined;
      case 'feeding-rooms':
        return Icons.child_care_outlined;
      case 'rescue':
        return Icons.support;
      case 'transport':
        return Icons.directions_bus_outlined;
      default:
        return Icons.miscellaneous_services;
    }
  }
}

enum _GlowType { teal, red, green }

class _KpiSpec {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final _GlowType glowType;

  const _KpiSpec({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.glowType,
  });
}
