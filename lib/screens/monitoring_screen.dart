import 'dart:async';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/telemetry_models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/video_analyzer_service.dart';

class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({super.key});

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  final Map<String, GhatCounterState> _states = {};
  final Map<String, CameraFeed> _dbCameras = {};
  final Map<String, bool> _expandedDistricts = {
    'East Godavari': true,
    'West Godavari': true,
    'Khammam': true,
  };

  String _search = '';
  String _districtFilter = 'All';
  String _densityFilter = 'All';
  String _capFilter = 'All';

  Timer? _cameraPollTimer;
  Timer? _syncDebounce;
  bool _syncing = false;
  final Map<String, DateTime> _lastLocalUploadAt = {};
  final Map<String, DateTime> _lastManualEditAt = {};

  @override
  void initState() {
    super.initState();
    for (final g in kMonitoredGhats) {
      _states[g.id] = GhatCounterState(capacity: g.capacity);
    }
    _fetchInitialState();
    _pollCameras();
    _cameraPollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _pollCameras());
  }

  @override
  void dispose() {
    _cameraPollTimer?.cancel();
    _syncDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchInitialState() async {
    try {
      final res = await _api.get('/api/state');
      if (res['success'] == true && res['state'] is Map<String, dynamic> && mounted) {
        final raw = res['state'] as Map<String, dynamic>;
        setState(() {
          for (final g in kMonitoredGhats) {
            if (raw[g.id] is Map<String, dynamic>) {
              _states[g.id] =
                  GhatCounterState.fromJson(raw[g.id] as Map<String, dynamic>, g.capacity);
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _pollCameras() async {
    try {
      final res = await _api.get('/api/cameras');
      if (res['cameras'] is List && mounted) {
        final list = (res['cameras'] as List)
            .whereType<Map<String, dynamic>>()
            .map(CameraFeed.fromJson)
            .toList();
        setState(() {
          for (final c in list) {
            _dbCameras[c.cameraId.toLowerCase()] = c;
          }
          for (final g in kMonitoredGhats) {
            final camIn = _dbCameras[g.camInId.toLowerCase()];
            final camOut = _dbCameras[g.camOutId.toLowerCase()];
            final st = _states[g.id]!;
            final inUploadAt = _lastLocalUploadAt[g.camInId.toLowerCase()];
            final inRecentlyUploaded =
                inUploadAt != null && DateTime.now().difference(inUploadAt).inMilliseconds < 3500;
            final inManualAt = _lastManualEditAt['${g.id}:in'];
            final inCamTs = camIn != null ? DateTime.tryParse(camIn.updatedAt) : null;
            final inBlockedByManual = inManualAt != null &&
                (inCamTs == null || !inCamTs.isAfter(inManualAt));
            if (camIn != null &&
                !inRecentlyUploaded &&
                !inBlockedByManual &&
                ((camIn.rtspUrl?.isNotEmpty ?? false) ||
                    camIn.peopleCount > 0 ||
                    camIn.male > 0 ||
                    camIn.female > 0 ||
                    camIn.unknown > 0)) {
              st.inMen = camIn.male;
              st.inWomen = camIn.female;
              st.inOthers = camIn.unknown;
            }
            final outUploadAt = _lastLocalUploadAt[g.camOutId.toLowerCase()];
            final outRecentlyUploaded =
                outUploadAt != null && DateTime.now().difference(outUploadAt).inMilliseconds < 3500;
            final outManualAt = _lastManualEditAt['${g.id}:out'];
            final outCamTs = camOut != null ? DateTime.tryParse(camOut.updatedAt) : null;
            final outBlockedByManual = outManualAt != null &&
                (outCamTs == null || !outCamTs.isAfter(outManualAt));
            if (camOut != null &&
                !outRecentlyUploaded &&
                !outBlockedByManual &&
                ((camOut.rtspUrl?.isNotEmpty ?? false) ||
                    camOut.peopleCount > 0 ||
                    camOut.male > 0 ||
                    camOut.female > 0 ||
                    camOut.unknown > 0)) {
              st.outMen = camOut.male;
              st.outWomen = camOut.female;
              st.outOthers = camOut.unknown;
            }
          }
        });
      }
    } catch (_) {}
  }

  void _onStateChanged({String? ghatId, String? direction}) {
    if (ghatId != null && direction != null) {
      _lastManualEditAt['$ghatId:$direction'] = DateTime.now();
    }
    setState(() {});
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(milliseconds: 900), () async {
      if (!mounted) return;
      setState(() => _syncing = true);
      try {
        final payload = <String, dynamic>{};
        _states.forEach((k, v) => payload[k] = v.toJson());
        await _api.post('/api/state', data: payload);
      } catch (_) {}
      if (mounted) setState(() => _syncing = false);
    });
  }

  Future<void> _uploadVideo(String camId, String ghatId, String type) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.video);
    if (result == null || result.files.single.path == null) return;
    final file = result.files.single;
    if (!mounted) return;

    _lastLocalUploadAt[camId.toLowerCase()] = DateTime.now();
    // Reset stale counts for this camera direction before analyzing the new clip
    setState(() {
      final st = _states[ghatId];
      if (st != null) {
        if (type == 'out') {
          st.outMen = 0;
          st.outWomen = 0;
          st.outOthers = 0;
        } else {
          st.inMen = 0;
          st.inWomen = 0;
          st.inOthers = 0;
        }
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Analyzing & uploading ${file.name} to $camId...')),
    );

    final analysis = await VideoAnalyzerService.analyzeVideo(file.path!);
    if (!mounted) return;
    setState(() {
      final st = _states[ghatId];
      if (st != null) {
        if (type == 'out') {
          st.outMen = analysis.maleCount;
          st.outWomen = analysis.femaleCount;
          st.outOthers = analysis.unknownGender;
        } else {
          st.inMen = analysis.maleCount;
          st.inWomen = analysis.femaleCount;
          st.inOthers = analysis.unknownGender;
        }
      }
    });

    try {
      final res = await _api.uploadFile(
        '/api/upload',
        filePath: file.path!,
        fileName: file.name,
        fields: {
          'camera_id': camId,
          'ghat_id': ghatId,
          'type': type,
          'people_count': '${analysis.peopleCount}',
          'unique_people': '${analysis.uniquePeople}',
          'male_count': '${analysis.maleCount}',
          'female_count': '${analysis.femaleCount}',
          'unknown_gender': '${analysis.unknownGender}',
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res['success'] == true
                  ? 'Video synced to $camId (Detected: ${analysis.peopleCount})'
                  : 'Upload failed',
            ),
          ),
        );
        _lastLocalUploadAt.remove(camId.toLowerCase());
        _pollCameras();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload error: $e')),
        );
      }
    }
  }

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _search = '';
      _districtFilter = 'All';
      _densityFilter = 'All';
      _capFilter = 'All';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<AuthProvider>().userGhatScope;
    final fmt = NumberFormat('#,##,###');

    final scopedGhats =
        kMonitoredGhats.where((g) => scope == null || g.id == scope).toList();
    final filtered = scopedGhats.where((g) {
      final st = _states[g.id]!;
      final d = st.densityPct;
      if (_search.isNotEmpty &&
          !g.name.toLowerCase().contains(_search.toLowerCase()) &&
          !g.districtFull.toLowerCase().contains(_search.toLowerCase()) &&
          !g.district.toLowerCase().contains(_search.toLowerCase())) {
        return false;
      }
      if (_districtFilter != 'All' && g.district != _districtFilter) return false;
      if (_densityFilter == '<30%' && d >= 30) return false;
      if (_densityFilter == '30-65%' && (d < 30 || d > 65)) return false;
      if (_densityFilter == '>65%' && d <= 65) return false;
      if (_capFilter == '<7k' && st.capacity >= 7000) return false;
      if (_capFilter == '7k-8.5k' && (st.capacity < 7000 || st.capacity > 8500)) return false;
      if (_capFilter == '>8.5k' && st.capacity <= 8500) return false;
      return true;
    }).toList();

    int totalCrowd = 0;
    for (final g in scopedGhats) {
      totalCrowd += _states[g.id]!.currentCrowd;
    }

    String mostCrowded = 'N/A';
    double maxPct = -1;
    String safest = 'N/A';
    double minPct = 999;
    for (final d in kDistricts) {
      final ghats = scopedGhats.where((g) => g.district == d).toList();
      if (ghats.isEmpty) continue;
      final totCap = ghats.fold<int>(0, (s, g) => s + _states[g.id]!.capacity);
      final totCrowd = ghats.fold<int>(0, (s, g) => s + _states[g.id]!.currentCrowd);
      final pct = totCap > 0 ? (totCrowd / totCap) * 100 : 0.0;
      if (pct > maxPct) {
        maxPct = pct;
        mostCrowded = '$d (${pct.toStringAsFixed(1)}%)';
      }
      if (pct < minPct) {
        minPct = pct;
        safest = '$d (${pct.toStringAsFixed(1)}%)';
      }
    }

    return Material(
      color: AppColors.govBg,
      child: RefreshIndicator(
        onRefresh: () async {
          await _fetchInitialState();
          await _pollCameras();
        },
        child: LayoutBuilder(
        builder: (context, viewport) {
          final isTablet = viewport.maxWidth >= 700;
          final isWide = viewport.maxWidth >= 1040;
          final pad = isTablet ? 20.0 : 14.0;

          return ListView(
            padding: EdgeInsets.all(pad),
            children: [
              // ── Command Center Header (.gov-header-card) ──
              GovHeaderCard(
                eyebrow: '✦ AI-ICCC TELEMETRY CORE',
                title: 'Pushkara Crowd Command Center',
                description:
                    'Real-time crowd flow monitors, surveillance grids, sector capacities, and operational metrics.',
                trailing: _syncing
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.govTeal.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.govTeal.withValues(alpha: 0.3)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.govTeal,
                              ),
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Syncing State...',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.govTeal,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.govSurfaceMuted,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppColors.govBorder),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PulseDot(color: AppColors.safeGreen, size: 7),
                            SizedBox(width: 6),
                            Text(
                              'Live Telemetry Active',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.govSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 14),

              // ── Command Controls Bar (.command-controls-bar) ──
              _buildCommandControlsBar(viewport.maxWidth),
              const SizedBox(height: 14),

              // ── 4 Cyber Stat Cards (.cyber-stat-card) ──
              _buildCyberStatsGrid(
                width: viewport.maxWidth,
                totalVisible: filtered.length,
                totalCrowd: fmt.format(totalCrowd),
                mostCrowded: mostCrowded,
                safest: safest,
              ),
              const SizedBox(height: 16),

              // ── Empty State ──
              if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
                  decoration: GovStyles.govCardDecoration(),
                  child: Column(
                    children: [
                      const Icon(Icons.search_off, size: 36, color: AppColors.govSubtle),
                      const SizedBox(height: 10),
                      const Text(
                        'No matching sectors detected',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govSlate700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Your search or filters do not match any active Godavari ghats. Try refining your parameters.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: AppColors.govSubtle),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _resetFilters,
                        icon: const Icon(Icons.restart_alt, size: 15),
                        label: const Text('Reset Filters'),
                      ),
                    ],
                  ),
                ),

              // ── Collapsible District Groups ──
              ...kDistricts.map((dist) {
                final ghats = filtered.where((g) => g.district == dist).toList();
                if (ghats.isEmpty) return const SizedBox.shrink();
                final expanded = _expandedDistricts[dist] ?? true;
                final distCrowd = ghats.fold<int>(0, (s, g) => s + _states[g.id]!.currentCrowd);
                final distCap = ghats.fold<int>(0, (s, g) => s + _states[g.id]!.capacity);
                final distAvgOcc =
                    distCap > 0 ? ((distCrowd / distCap) * 100).toStringAsFixed(1) : '0.0';

                return Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Light Slate District Group Header (.area-section-header)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Material(
                          color: AppColors.govSurfaceAlt,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: const BorderSide(color: AppColors.govBorder),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => setState(() => _expandedDistricts[dist] = !expanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 14,
                                      runSpacing: 6,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '$dist District',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.govText,
                                          ),
                                        ),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 4,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            _districtMetaChip(
                                              Icons.layers_outlined,
                                              'Sectors:',
                                              '${ghats.length}',
                                            ),
                                            const Text('|',
                                                style: TextStyle(color: AppColors.govBorderStrong)),
                                            _districtMetaChip(
                                              Icons.people_outline,
                                              'Crowd:',
                                              fmt.format(distCrowd),
                                            ),
                                            const Text('|',
                                                style: TextStyle(color: AppColors.govBorderStrong)),
                                            _districtMetaChip(
                                              Icons.show_chart,
                                              'Occupancy:',
                                              '$distAvgOcc%',
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  AnimatedRotation(
                                    turns: expanded ? 0.0 : -0.25,
                                    duration: const Duration(milliseconds: 200),
                                    child: const Icon(
                                      Icons.keyboard_arrow_down,
                                      size: 20,
                                      color: AppColors.govSubtle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      if (expanded)
                        _buildDistrictCardsGrid(
                          ghats: ghats,
                          twoCols: isWide && ghats.length > 1,
                        ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _buildDistrictCardsGrid({required List<GhatData> ghats, required bool twoCols}) {
    if (!twoCols) {
      return Column(
        children: ghats.map((g) => _buildCardForGhat(g)).toList(),
      );
    }
    final rows = <List<GhatData>>[];
    for (var i = 0; i < ghats.length; i += 2) {
      rows.add(ghats.sublist(i, math.min(i + 2, ghats.length)));
    }
    return Column(
      children: rows.map((row) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildCardForGhat(row[0])),
            const SizedBox(width: 14),
            if (row.length > 1)
              Expanded(child: _buildCardForGhat(row[1]))
            else
              const Expanded(child: SizedBox.shrink()),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildCardForGhat(GhatData g) {
    return _GhatMonitorCard(
      ghat: g,
      state: _states[g.id]!,
      camIn: _dbCameras[g.camInId.toLowerCase()],
      camOut: _dbCameras[g.camOutId.toLowerCase()],
      baseUrl: _api.baseUrl,
      onUploadIn: () => _uploadVideo(g.camInId, g.id, 'in'),
      onUploadOut: () => _uploadVideo(g.camOutId, g.id, 'out'),
      onChanged: () => _onStateChanged(),
      onDirectionChanged: (dir) => _onStateChanged(ghatId: g.id, direction: dir),
    );
  }

  Widget _districtMetaChip(IconData icon, String label, String val) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.govSecondary),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.govSecondary),
        ),
        const SizedBox(width: 3),
        Text(
          val,
          style: GovStyles.tabular(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.govText,
          ),
        ),
      ],
    );
  }

  Widget _buildCommandControlsBar(double width) {
    final searchControl = _controlGroup(
      icon: Icons.search,
      label: 'SEARCH CORE',
      child: TextField(
        controller: _searchCtrl,
        decoration: const InputDecoration(
          hintText: 'Search ghats, districts, sectors...',
          prefixIcon: Icon(Icons.search, size: 15, color: AppColors.govSubtle),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        ),
        onChanged: (v) => setState(() => _search = v.trim()),
      ),
    );

    final districtControl = _controlGroup(
      icon: Icons.location_on_outlined,
      label: 'DISTRICT',
      child: _styledDropdown(
        value: _districtFilter,
        items: const [
          ('All', 'All Districts'),
          ('East Godavari', 'East Godavari'),
          ('West Godavari', 'West Godavari'),
          ('Khammam', 'Khammam'),
        ],
        onChanged: (v) => setState(() => _districtFilter = v),
      ),
    );

    final densityControl = _controlGroup(
      icon: Icons.show_chart,
      label: 'DENSITY STATUS',
      child: _styledDropdown(
        value: _densityFilter,
        items: const [
          ('All', 'All Densities'),
          ('<30%', 'Open Zone (<30%)'),
          ('30-65%', 'Crowded (30%–65%)'),
          ('>65%', 'Highly Crowded (>65%)'),
        ],
        onChanged: (v) => setState(() => _densityFilter = v),
      ),
    );

    final capControl = _controlGroup(
      icon: Icons.people_outline,
      label: 'SECTOR LIMIT',
      child: _styledDropdown(
        value: _capFilter,
        items: const [
          ('All', 'All Capacities'),
          ('<7k', 'Small (<7,000)'),
          ('7k-8.5k', 'Medium (7,000–8,500)'),
          ('>8.5k', 'Large (>8,500)'),
        ],
        onChanged: (v) => setState(() => _capFilter = v),
      ),
    );

    final resetBtn = OutlinedButton.icon(
      onPressed: _resetFilters,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.govSlate700,
        side: const BorderSide(color: AppColors.govSubtle, width: 1.3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      icon: const Icon(Icons.restart_alt, size: 14),
      label: const Text('Reset Filters', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: GovStyles.govCardDecoration(),
      child: width >= 920
          ? Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(width: 230, child: searchControl),
                SizedBox(width: 170, child: districtControl),
                SizedBox(width: 195, child: densityControl),
                SizedBox(width: 185, child: capControl),
                resetBtn,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchControl,
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: districtControl),
                    const SizedBox(width: 8),
                    Expanded(child: densityControl),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: capControl),
                    const SizedBox(width: 8),
                    resetBtn,
                  ],
                ),
              ],
            ),
    );
  }

  Widget _controlGroup({
    required IconData icon,
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12.5, color: AppColors.govText),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govText,
                  letterSpacing: 0.7,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        child,
      ],
    );
  }

  Widget _styledDropdown({
    required String value,
    required List<(String, String)> items,
    required void Function(String) onChanged,
  }) {
    final safeVal = items.any((e) => e.$1 == value)
        ? value
        : (items.isNotEmpty ? items.first.$1 : null);
    return InputDecorator(
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _buildCyberStatsGrid({
    required double width,
    required int totalVisible,
    required String totalCrowd,
    required String mostCrowded,
    required String safest,
  }) {
    final cards = [
      _cyberStatCard(
        icon: Icons.layers_outlined,
        iconBg: AppColors.safeGreen.withValues(alpha: 0.1),
        iconColor: AppColors.transportEmerald,
        label: 'TOTAL MONITORED SECTORS',
        value: '$totalVisible',
      ),
      _cyberStatCard(
        icon: Icons.people_outline,
        iconBg: AppColors.busyOrange.withValues(alpha: 0.1),
        iconColor: AppColors.busyOrange,
        label: 'TOTAL LIVE CROWD',
        value: totalCrowd,
      ),
      _cyberStatCard(
        icon: Icons.warning_amber_rounded,
        iconBg: AppColors.critRed.withValues(alpha: 0.1),
        iconColor: AppColors.critRed,
        label: 'MOST CROWDED DISTRICT',
        value: mostCrowded,
      ),
      _cyberStatCard(
        icon: Icons.show_chart,
        iconBg: AppColors.safeGreen.withValues(alpha: 0.1),
        iconColor: AppColors.transportEmerald,
        label: 'SAFEST DISTRICT',
        value: safest,
      ),
    ];

    if (width >= 900) {
      return Row(
        children: List.generate(cards.length, (i) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < cards.length - 1 ? 10 : 0),
              child: cards[i],
            ),
          );
        }),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }

  Widget _cyberStatCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: GovStyles.govCardDecoration(),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: AppColors.govSubtle,
                    letterSpacing: 0.7,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GovStyles.tabular(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GhatMonitorCard extends StatefulWidget {
  final GhatData ghat;
  final GhatCounterState state;
  final CameraFeed? camIn;
  final CameraFeed? camOut;
  final String baseUrl;
  final VoidCallback onUploadIn;
  final VoidCallback onUploadOut;
  final VoidCallback onChanged;
  final void Function(String direction)? onDirectionChanged;

  const _GhatMonitorCard({
    required this.ghat,
    required this.state,
    this.camIn,
    this.camOut,
    required this.baseUrl,
    required this.onUploadIn,
    required this.onUploadOut,
    required this.onChanged,
    this.onDirectionChanged,
  });

  @override
  State<_GhatMonitorCard> createState() => _GhatMonitorCardState();
}

class _GhatMonitorCardState extends State<_GhatMonitorCard> {
  late final TextEditingController _capCtrl;
  final FocusNode _capFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _capCtrl = TextEditingController(text: '${widget.state.capacity}');
  }

  @override
  void didUpdateWidget(covariant _GhatMonitorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_capFocus.hasFocus && _capCtrl.text != '${widget.state.capacity}') {
      _capCtrl.text = '${widget.state.capacity}';
    }
  }

  @override
  void dispose() {
    _capCtrl.dispose();
    _capFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ghat = widget.ghat;
    final state = widget.state;
    final density = state.densityPct;
    final risk = getRiskLabel(density);
    final fmt = NumberFormat('#,##,###');

    final Color zoneBorderColor;
    final Color zoneBgTint;
    if (density < 30) {
      zoneBorderColor = AppColors.safeGreen;
      zoneBgTint = AppColors.safeGreen.withValues(alpha: 0.055);
    } else if (density <= 65) {
      zoneBorderColor = AppColors.warnOrange;
      zoneBgTint = AppColors.warnOrange.withValues(alpha: 0.055);
    } else {
      zoneBorderColor = AppColors.critRed;
      zoneBgTint = AppColors.critRed.withValues(alpha: 0.055);
    }

    final radialColor = density < 30
        ? AppColors.safeGreen
        : density <= 75
            ? AppColors.warnOrange
            : density <= 90
                ? AppColors.busyOrange
                : AppColors.critRed;

    final progressColor = density < 50
        ? AppColors.safeGreen
        : density <= 80
            ? AppColors.warnOrange
            : AppColors.critRed;

    final riskBadgeStyle = switch (risk) {
      'safe' => ('SAFE ZONE', AppColors.safeBadgeBg, AppColors.safeBadgeText),
      'warn' => ('MODERATE RISK', AppColors.warnBadgeBg, AppColors.warnBadgeText),
      'busy' => ('HIGH DENSITY', AppColors.busyBadgeBg, AppColors.busyOrange),
      _ => ('CRITICAL LIMIT', AppColors.critBadgeBg, AppColors.critBadgeText),
    };

    String? resolveVideoUrl(CameraFeed? cam) {
      final url = cam?.rtspUrl;
      if (url == null || url.isEmpty) return null;
      if (url.startsWith('/')) return '${widget.baseUrl}$url';
      return url;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: density > 65
            ? [
                BoxShadow(
                  color: AppColors.critRed.withValues(alpha: 0.12),
                  blurRadius: 14,
                  offset: const Offset(0, 2),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: zoneBorderColor.withValues(alpha: 0.45),
          width: 1.6,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: zoneBgTint,
          borderRadius: BorderRadius.circular(6),
          border: Border(left: BorderSide(color: zoneBorderColor, width: 6)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Card Header: RadialRing + Name/District + Editable Capacity
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: CustomPaint(
                    painter: _RadialRingPainter(pct: density / 100, color: radialColor),
                    child: Center(
                      child: Text(
                        '${density.round()}%',
                        style: GovStyles.tabular(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ghat.name,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ghat.districtFull,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.govSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: 82,
                      child: TextField(
                        controller: _capCtrl,
                        focusNode: _capFocus,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.right,
                        style: GovStyles.tabular(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.govSecondary,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: AppColors.govSurfaceAlt,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(4),
                            borderSide: const BorderSide(color: AppColors.govBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(4),
                            borderSide: const BorderSide(color: AppColors.govBorder),
                          ),
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v);
                          if (parsed != null && parsed > 0) {
                            state.capacity = parsed;
                            widget.onChanged();
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'CAPACITY',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: AppColors.govSubtle,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Badge Row
            Wrap(
              spacing: 7,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.govMuted.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: AppColors.govSecondary, width: 1.3),
                  ),
                  child: Text(
                    getZoneLabel(density),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: riskBadgeStyle.$2,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: riskBadgeStyle.$3, width: 1.3),
                  ),
                  child: Text(
                    riskBadgeStyle.$1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: riskBadgeStyle.$3,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: AppColors.govTeal.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '✦ AI: ${ghat.aiTrend}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppColors.govTeal,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Dual CCTV Grid (side-by-side on wide cards, stacked on narrow phones)
            LayoutBuilder(
              builder: (context, c) {
                final entryPanel = _CctvPanel(
                  camId: ghat.camInId,
                  title: 'Entry counters',
                  isEntry: true,
                  videoUrl: resolveVideoUrl(widget.camIn),
                  men: state.inMen,
                  women: state.inWomen,
                  others: state.inOthers,
                  uniquePeople: widget.camIn?.uniquePeople,
                  onUpload: widget.onUploadIn,
                  onUpdate: (m, w, o) {
                    state.inMen = m;
                    state.inWomen = w;
                    state.inOthers = o;
                    if (widget.onDirectionChanged != null) {
                      widget.onDirectionChanged!('in');
                    } else {
                      widget.onChanged();
                    }
                  },
                );
                final exitPanel = _CctvPanel(
                  camId: ghat.camOutId,
                  title: 'Exit counters',
                  isEntry: false,
                  videoUrl: resolveVideoUrl(widget.camOut),
                  men: state.outMen,
                  women: state.outWomen,
                  others: state.outOthers,
                  uniquePeople: widget.camOut?.uniquePeople,
                  onUpload: widget.onUploadOut,
                  onUpdate: (m, w, o) {
                    state.outMen = m;
                    state.outWomen = w;
                    state.outOthers = o;
                    if (widget.onDirectionChanged != null) {
                      widget.onDirectionChanged!('out');
                    } else {
                      widget.onChanged();
                    }
                  },
                );

                if (c.maxWidth >= 560) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: entryPanel),
                      const SizedBox(width: 12),
                      Expanded(child: exitPanel),
                    ],
                  );
                }
                return Column(
                  children: [
                    entryPanel,
                    const SizedBox(height: 12),
                    exitPanel,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // Flow Telemetry Panel (.monitor-stats-panel)
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.govSurfaceMuted)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, c) {
                      final boxes = [
                        _statBox('TOTAL ENTERED', fmt.format(state.totalEntered), false),
                        _statBox('TOTAL EXITED', fmt.format(state.totalExited), false),
                        _statBox('CURRENT CROWD', fmt.format(state.currentCrowd), true),
                        _statBox('REMAINING CAP.', fmt.format(state.remainingCapacity), false),
                      ];
                      if (c.maxWidth >= 420) {
                        return Row(
                          children: List.generate(boxes.length, (i) {
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: i < boxes.length - 1 ? 8 : 0),
                                child: boxes[i],
                              ),
                            );
                          }),
                        );
                      }
                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: boxes[0]),
                              const SizedBox(width: 8),
                              Expanded(child: boxes[1]),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: boxes[2]),
                              const SizedBox(width: 8),
                              Expanded(child: boxes[3]),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),

                  // Occupancy bar + text
                  LayoutBuilder(
                    builder: (context, c) {
                      final bar = ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (density / 100).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: AppColors.govBorder,
                          color: progressColor,
                        ),
                      );
                      final txt = Text(
                        '${density.toStringAsFixed(1)}% occupied (${fmt.format(state.currentCrowd)} / ${fmt.format(state.capacity)})',
                        style: GovStyles.tabular(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.govSecondary,
                        ),
                      );
                      if (c.maxWidth < 380) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [bar, const SizedBox(height: 4), txt],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: bar),
                          const SizedBox(width: 10),
                          txt,
                        ],
                      );
                    },
                  ),

                  if (state.isEntryBlocked) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.critRed.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: AppColors.critRed.withValues(alpha: 0.28)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.critDark,
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ENTRY BLOCKED — GHAT FULL (${fmt.format(state.currentCrowd)} / ${fmt.format(state.capacity)})',
                              style: GovStyles.tabular(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.critDark,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Footer timestamp
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.govSurfaceMuted)),
              ),
              child: Text(
                'Telemetry updated: ${ghat.lastUpdated}',
                style: GovStyles.tabular(
                  fontSize: 10,
                  color: AppColors.govSubtle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox(String label, String val, bool isMain) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      decoration: BoxDecoration(
        color: isMain ? AppColors.mainStatBg : AppColors.govSurfaceAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isMain ? AppColors.mainStatBorder : AppColors.govBorder,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: AppColors.govSubtle,
              letterSpacing: 0.7,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          Text(
            val,
            style: GovStyles.tabular(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isMain ? AppColors.govGreen : AppColors.govSlate700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _CctvPanel extends StatefulWidget {
  final String camId;
  final String title;
  final bool isEntry;
  final String? videoUrl;
  final int men;
  final int women;
  final int others;
  final int? uniquePeople;
  final VoidCallback onUpload;
  final void Function(int m, int w, int o) onUpdate;

  const _CctvPanel({
    required this.camId,
    required this.title,
    required this.isEntry,
    this.videoUrl,
    required this.men,
    required this.women,
    required this.others,
    this.uniquePeople,
    required this.onUpload,
    required this.onUpdate,
  });

  @override
  State<_CctvPanel> createState() => _CctvPanelState();
}

class _CctvPanelState extends State<_CctvPanel> with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  late final AnimationController _scanCtrl;
  bool _showBoxes = true;

  @override
  void initState() {
    super.initState();
    _scanCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _initVideo();
  }

  @override
  void didUpdateWidget(covariant _CctvPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _controller?.dispose();
      _controller = null;
      _initVideo();
    }
  }

  void _initVideo() {
    final url = widget.videoUrl;
    if (url != null && url.startsWith('http')) {
      final ctrl = VideoPlayerController.networkUrl(Uri.parse(url));
      _controller = ctrl;
      ctrl
        ..setLooping(true)
        ..setVolume(0)
        ..initialize().then((_) {
          if (mounted && _controller == ctrl) {
            setState(() {});
            ctrl.play();
          }
        }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _scanCtrl.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _openFullscreen() {
    if (_controller == null || !_controller!.value.isInitialized) return;
    showDialog(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: _controller!.value.aspectRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoPlayer(_controller!),
                    _buildAiHudOverlay(fullscreen: true),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 16,
              right: 16,
              child: SafeArea(
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editCountDialog(String label, int current, void Function(int) onSet) async {
    final ctrl = TextEditingController(text: '$current');
    final result = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('${widget.title} · $label', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(labelText: 'Set $label count'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final val = int.tryParse(ctrl.text.trim()) ?? current;
              Navigator.pop(dialogCtx, val.clamp(0, 999999));
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) onSet(result);
  }

  Widget _buildAiHudOverlay({bool fullscreen = false}) {
    final total = widget.men + widget.women + widget.others;
    final unique = (widget.uniquePeople != null && total > 0 && widget.uniquePeople! >= total)
        ? widget.uniquePeople!
        : total;
    final fs = fullscreen ? 11.5 : 8.5;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (_, constraints) {
          final h = constraints.maxHeight;
          final entryTop = h * 0.42;
          final exitBottom = h * 0.20;
          return Stack(
            children: [
              // Green Entry & Red Exit Virtual Lines (dynamic percentages)
              Positioned(
                left: 0,
                right: 0,
                top: entryTop,
                child: Container(height: 1.2, color: const Color(0xCC22C55E)),
              ),
              Positioned(
                left: 0,
                top: entryTop + 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  color: const Color(0xFF22C55E),
                  child: const Text(
                    'ENTRY',
                    style: TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: exitBottom,
                child: Container(height: 1.2, color: const Color(0xCCEF4444)),
              ),
              Positioned(
                left: 0,
                bottom: exitBottom + 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  color: const Color(0xFFEF4444),
                  child: const Text(
                    'EXIT',
                    style: TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.w800),
                  ),
                ),
              ),

              if (fullscreen)
                Positioned(
                  top: 16,
                  left: 16,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: DefaultTextStyle(
                      style: GovStyles.tabular(
                        fontSize: fs,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Visible: $total | Unique: $unique'),
                          Text('M: ${widget.men}  F: ${widget.women}  U: ${widget.others}'),
                          Text(
                            'Density: ${(total > 0 ? (total * 0.01).clamp(0.0, 1.0) : 0.0).toStringAsFixed(2)} | FPS: 29.1',
                            style: GovStyles.tabular(fontSize: fs, color: const Color(0xFFE2E8F0)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Animated YOLOv8 Bounding Boxes (scaled to detected count)
              if (_showBoxes && total > 0)
                AnimatedBuilder(
                  animation: _scanCtrl,
                  builder: (_, _) {
                    final wave = math.sin(_scanCtrl.value * 2 * math.pi);
                    return Stack(
                      children: [
                        _aiBoundingBox(
                          leftFrac: 0.45 + wave * 0.04,
                          topFrac: 0.34 - wave * 0.03,
                          widthFrac: 0.14,
                          heightFrac: 0.36,
                          label: 'ID:1 0.94',
                        ),
                        if (total >= 2)
                          _aiBoundingBox(
                            leftFrac: 0.67 - wave * 0.03,
                            topFrac: 0.41 + wave * 0.02,
                            widthFrac: 0.12,
                            heightFrac: 0.32,
                            label: 'ID:2 0.89',
                          ),
                        if (total >= 3)
                          _aiBoundingBox(
                            leftFrac: 0.25 + wave * 0.03,
                            topFrac: 0.30 + wave * 0.02,
                            widthFrac: 0.15,
                            heightFrac: 0.38,
                            label: 'ID:3 0.85',
                          ),
                      ],
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _aiBoundingBox({
    required double leftFrac,
    required double topFrac,
    required double widthFrac,
    required double heightFrac,
    required String label,
  }) {
    return LayoutBuilder(
      builder: (_, c) {
        return Stack(
          children: [
            Positioned(
              left: c.maxWidth * leftFrac,
              top: c.maxHeight * topFrac,
              width: c.maxWidth * widthFrac,
              height: c.maxHeight * heightFrac,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0x1400FF00),
                      border: Border.all(color: const Color(0xFF00FF00), width: 1.2),
                    ),
                  ),
                  Positioned(
                    top: -11,
                    left: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                      color: const Color(0xFF000080),
                      child: Text(
                        label,
                        style: GovStyles.tabular(
                          color: Colors.white,
                          fontSize: 7.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasVideo = _controller != null && _controller!.value.isInitialized;
    final total = widget.men + widget.women + widget.others;
    final unique = (widget.uniquePeople != null && total > 0 && widget.uniquePeople! >= total)
        ? widget.uniquePeople!
        : total;
    final density = total > 0 ? (total * 0.01).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 3-zone stacked CCTV bezel (header / 16:9 video / telemetry strip — zero overlap)
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF05070A),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF334155), width: 1.5),
            boxShadow: const [
              BoxShadow(color: Color(0x40000000), blurRadius: 8),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // Zone 1: Top Control Strip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: const BoxDecoration(
                  color: Color(0xFF020617),
                  border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PulseDot(color: AppColors.critBright, size: 6),
                          const SizedBox(width: 4),
                          Text(
                            widget.isEntry ? 'LIVE IN' : 'LIVE OUT',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.camId,
                        style: GovStyles.tabular(
                          fontSize: 9,
                          color: Colors.white.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: AppColors.govTeal,
                      borderRadius: BorderRadius.circular(4),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: widget.onUpload,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.upload, size: 11, color: Colors.white),
                              const SizedBox(width: 3),
                              Text(
                                hasVideo ? 'CHANGE' : 'UPLOAD',
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (hasVideo) ...[
                      const SizedBox(width: 4),
                      Material(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(4),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _openFullscreen,
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.fullscreen, size: 13, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Zone 2: Dynamic 16:9 Video Stage (BoxFit.contain prevents cropping/override)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: LayoutBuilder(
                  builder: (_, box) => Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasVideo)
                        FittedBox(
                          fit: BoxFit.contain,
                          child: SizedBox(
                            width: _controller!.value.size.width,
                            height: _controller!.value.size.height,
                            child: VideoPlayer(_controller!),
                          ),
                        )
                      else
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.videocam_off_outlined,
                                  size: 22,
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  widget.videoUrl != null
                                      ? 'Stream Ready (${widget.camId})'
                                      : 'No CCTV feed uploaded',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (hasVideo) Positioned.fill(child: _buildAiHudOverlay()),
                      AnimatedBuilder(
                        animation: _scanCtrl,
                        builder: (_, _) => Positioned(
                          left: 0,
                          right: 0,
                          top: _scanCtrl.value * box.maxHeight,
                          child: IgnorePointer(
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    AppColors.govTeal.withValues(alpha: 0.45),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Zone 3: Dedicated Bottom Telemetry Strip (never overlaps video)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: const BoxDecoration(
                  color: Color(0xFF020617),
                  border: Border(top: BorderSide(color: Color(0xFF1E293B))),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Visible: $total  Unique: $unique',
                      style: GovStyles.tabular(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'M:${widget.men} F:${widget.women} U:${widget.others}',
                      style: GovStyles.tabular(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFCBD5E1),
                      ),
                    ),
                    Text(
                      'Density: ${density.toStringAsFixed(2)} | AI: ON',
                      style: GovStyles.tabular(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accentMint.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Counter Header + Bounding Boxes checkbox
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                widget.title.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govMuted,
                  letterSpacing: 0.8,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              child: InkWell(
                onTap: () => setState(() => _showBoxes = !_showBoxes),
                borderRadius: BorderRadius.circular(4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: Checkbox(
                        value: _showBoxes,
                        activeColor: AppColors.govTeal,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        onChanged: (v) => setState(() => _showBoxes = v ?? true),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'BOUNDING BOXES',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // 3 Counter Controls (Men / Women / Others)
        Row(
          children: [
            _counter(
              'MEN',
              widget.men,
              (v) => widget.onUpdate(v, widget.women, widget.others),
            ),
            const SizedBox(width: 8),
            _counter(
              'WOMEN',
              widget.women,
              (v) => widget.onUpdate(widget.men, v, widget.others),
            ),
            const SizedBox(width: 8),
            _counter(
              'OTHERS',
              widget.others,
              (v) => widget.onUpdate(widget.men, widget.women, v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _counter(String label, int val, void Function(int) onSet) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: AppColors.govMuted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: AppColors.govSubtle, width: 1.4),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                Material(
                  color: AppColors.govSurfaceMuted,
                  child: InkWell(
                    onTap: () => onSet((val - 1).clamp(0, 999999)),
                    child: const SizedBox(
                      width: 24,
                      height: double.infinity,
                      child: Center(
                        child: Text(
                          '−',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.govSlate700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Material(
                    color: Colors.white,
                    child: InkWell(
                      onTap: () => _editCountDialog(label, val, onSet),
                      child: Center(
                        child: Text(
                          '$val',
                          style: GovStyles.tabular(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.govText,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
                Material(
                  color: AppColors.govSurfaceMuted,
                  child: InkWell(
                    onTap: () => onSet(val + 1),
                    child: const SizedBox(
                      width: 24,
                      height: double.infinity,
                      child: Center(
                        child: Text(
                          '+',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.govSlate700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RadialRingPainter extends CustomPainter {
  final double pct;
  final Color color;

  _RadialRingPainter({required this.pct, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 4;
    final bgPaint = Paint()
      ..color = AppColors.govBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * pct.clamp(0.0, 1.0),
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialRingPainter old) =>
      old.pct != pct || old.color != color;
}
