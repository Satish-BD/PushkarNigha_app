import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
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
import '../services/video_analyzer_service.dart';

BoxDecoration _govCardDecoration({Color? borderColor}) {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: borderColor ?? AppColors.govBorderStrong),
    boxShadow: const [
      BoxShadow(color: Color(0x060F172A), blurRadius: 4, offset: Offset(0, 2)),
    ],
  );
}

Widget _govHeaderBanner({
  required String subtitle,
  required String title,
  required bool isWide,
  Widget? trailing,
}) {
  final textBlock = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        subtitle.toUpperCase(),
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: AppColors.govGreen,
          letterSpacing: 1.4,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColors.govText,
          letterSpacing: -0.4,
        ),
      ),
    ],
  );

  return Container(
    padding: EdgeInsets.symmetric(horizontal: isWide ? 22 : 16, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.govBorder),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: isWide || trailing == null
        ? Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: textBlock),
              if (trailing != null) ...[const SizedBox(width: 12), trailing],
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [textBlock, const SizedBox(height: 10), trailing],
          ),
  );
}

Widget _kpiTile({
  required String label,
  required String value,
  required IconData icon,
  required Color color,
  bool compact = false,
}) {
  return Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 14 : 18,
      vertical: compact ? 14 : 16,
    ),
    decoration: _govCardDecoration(),
    child: Row(
      children: [
        Container(
          width: compact ? 40 : 44,
          height: compact ? 40 : 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: compact ? 18 : 20, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF94A3B8),
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: compact ? 19 : 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _tableRiskBadge(String label, String variant) {
  Color bg;
  Color border;
  switch (variant) {
    case 'critical':
      bg = const Color(0xFFEF4444);
      border = AppColors.critRed;
      break;
    case 'busy':
      bg = const Color(0xFFF97316);
      border = AppColors.busyOrange;
      break;
    case 'moderate':
      bg = const Color(0xFFF59E0B);
      border = AppColors.warnOrange;
      break;
    default:
      bg = AppColors.safeGreen;
      border = AppColors.transportEmerald;
  }

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: border),
    ),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        letterSpacing: 0.4,
      ),
    ),
  );
}

class _ColHdr extends StatelessWidget {
  final String text;
  const _ColHdr(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        color: AppColors.govSecondary,
        letterSpacing: 0.6,
      ),
    );
  }
}

// ===========================================================================
// 1. ALERTS SCREEN (matches app/alerts/page.jsx)
// ===========================================================================

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  String _filter = 'Active';
  List<AlertItem> _items = [];
  final Set<String> _locallyResolved = {};
  final Set<String> _locallyAcked = {};
  bool _loading = true;
  Timer? _slaTimer;

  @override
  void initState() {
    super.initState();
    _fetch();
    _slaTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _slaTimer?.cancel();
    super.dispose();
  }

  String _formatTimestamp(String value) {
    if (value.isEmpty) return '--';
    final d = DateTime.tryParse(value);
    return d == null
        ? value
        : DateFormat('dd MMM yyyy, hh:mm a').format(d.toLocal());
  }

  String _formatCountdown(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _ghatLabel(String? ghatId) {
    if (ghatId == null || ghatId.isEmpty || ghatId == 'all') return 'All Ghats';
    return kMonitoredGhats
            .where((g) => g.id == ghatId)
            .map((g) => g.name)
            .firstOrNull ??
        ghatId;
  }

  String _serviceLabel(String? category) {
    if (category == null || category.isEmpty) return 'General';
    if (category == 'all') return 'Ghat-Wide SOS';
    return kServiceCategories
            .where((c) => c.id == category)
            .map((c) => c.shortLabel)
            .firstOrNull ??
        category;
  }

  Future<void> _fetch() async {
    if (mounted) setState(() => _loading = true);
    try {
      final r = await ApiService().get('/api/alerts');
      if (r['alerts'] is List && mounted) {
        _items = (r['alerts'] as List)
            .whereType<Map<String, dynamic>>()
            .map(AlertItem.fromJson)
            .toList();
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  List<AlertItem> _mergedAlerts(SocketProvider socket) {
    final seen = <String>{};
    final combined = <AlertItem>[];
    for (final a in [...socket.alerts, ..._items]) {
      final key = a.id.isNotEmpty
          ? a.id
          : '${a.cameraId}_${a.createdAt}_${a.message}';
      if (seen.add(key)) {
        final isResolved = a.resolved || _locallyResolved.contains(a.id);
        final isAcked = a.acknowledged || _locallyAcked.contains(a.id);
        combined.add(
          a.copyWith(
            resolved: isResolved,
            acknowledged: isAcked,
            acknowledgedAt: isAcked
                ? (a.acknowledgedAt ?? DateTime.now().toIso8601String())
                : a.acknowledgedAt,
          ),
        );
      }
    }
    return combined;
  }

  Future<void> _handleAcknowledge(SocketProvider socket, AlertItem a) async {
    setState(() => _locallyAcked.add(a.id));
    await socket.acknowledgeAlert(a.id);
    if (!mounted) return;
    await _fetch();
  }

  Future<void> _handleResolve(SocketProvider socket, AlertItem a) async {
    setState(() => _locallyResolved.add(a.id));
    await socket.resolveAlert(a.id);
    if (!mounted) return;
    await _fetch();
  }

  Future<void> _openLogIncidentSheet(
    BuildContext context,
    AuthProvider auth,
    SocketProvider socket,
  ) async {
    final titleCtrl = TextEditingController();
    final locationCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    String priority = 'urgent';
    String selectedGhat = auth.userGhatScope ?? kMonitoredGhats.first.id;
    String selectedService =
        auth.userServiceScope ?? kServiceCategories.first.id;
    bool submitting = false;
    String? err;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Log Urgent Field Incident',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Chip(
                        avatar: const Icon(Icons.location_on_outlined, size: 14),
                        label: Text(
                          _ghatLabel(selectedGhat),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Chip(
                        avatar: const Icon(Icons.miscellaneous_services_outlined, size: 14),
                        label: Text(
                          _serviceLabel(selectedService),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (auth.userGhatScope == null) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedGhat,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Ghat', isDense: true),
                      items: kMonitoredGhats
                          .map((g) => DropdownMenuItem(value: g.id, child: Text(g.name)))
                          .toList(),
                      onChanged: (v) => setSheetState(() => selectedGhat = v ?? selectedGhat),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (auth.userServiceScope == null) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedService,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Service Category', isDense: true),
                      items: kServiceCategories
                          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.label)))
                          .toList(),
                      onChanged: (v) => setSheetState(() => selectedService = v ?? selectedService),
                    ),
                    const SizedBox(height: 10),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: priority,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Priority', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'urgent', child: Text('URGENT (Triggers High-Alert Alarm)')),
                      DropdownMenuItem(value: 'high', child: Text('High')),
                      DropdownMenuItem(value: 'medium', child: Text('Medium')),
                    ],
                    onChanged: (v) => setSheetState(() => priority = v ?? 'urgent'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Incident Title *',
                      hintText: 'e.g., Heatstroke collapse near Main Steps',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Sector / Landmark',
                      hintText: 'e.g., Gate 2 Holding Pen',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: msgCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Operational Details *',
                      hintText: 'Describe immediate support needed...',
                      isDense: true,
                    ),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      err!,
                      style: const TextStyle(fontSize: 12, color: AppColors.critRed, fontWeight: FontWeight.w700),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: submitting
                        ? null
                        : () async {
                            if (titleCtrl.text.trim().isEmpty || msgCtrl.text.trim().isEmpty) {
                              setSheetState(() => err = 'Title and details are required.');
                              return;
                            }
                            setSheetState(() {
                              submitting = true;
                              err = null;
                            });
                            final ok = await socket.createFieldAlert(
                              title: titleCtrl.text.trim(),
                              message: msgCtrl.text.trim(),
                              priority: priority,
                              location: locationCtrl.text.trim(),
                              ghatId: selectedGhat,
                              serviceCategory: selectedService,
                            );
                            if (sheetCtx.mounted && ok) {
                              Navigator.pop(sheetCtx);
                            } else if (ctx.mounted) {
                              setSheetState(() {
                                submitting = false;
                                err = 'Failed to dispatch alert. Try again.';
                              });
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.critRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.campaign_outlined, size: 18),
                    label: Text(
                      submitting ? 'Dispatching...' : 'Dispatch Field Alert',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (mounted) await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final socket = context.watch<SocketProvider>();
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;

    final allAlerts = _mergedAlerts(socket);
    final activeCount = allAlerts.where((a) => !a.resolved).length;
    final resolvedCount = allAlerts.where((a) => a.resolved).length;
    final unackedUrgent = allAlerts
        .where((a) => !a.resolved && !a.acknowledged && a.isUrgentOrCritical)
        .toList();
    final filteredAlerts = allAlerts.where((a) {
      return switch (_filter) {
        'Unacked' => !a.resolved && !a.acknowledged,
        'Active' => !a.resolved,
        'Resolved' => a.resolved,
        _ => true,
      };
    }).toList();

    final scopeLabel = auth.isTeamLead
        ? '${_ghatLabel(auth.userGhatScope)} · ${_serviceLabel(auth.userServiceScope)}'
        : (auth.userGhatScope != null ? _ghatLabel(auth.userGhatScope) : null);

    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView(
        padding: EdgeInsets.all(isWide ? 24 : 16),
        children: [
          _govHeaderBanner(
            subtitle: auth.isTeamLead
                ? 'TEAM LEAD FIELD RESPONSE CONSOLE'
                : 'NEURAL PREDICTION & FIELD DISPATCH CONSOLE',
            title: auth.isTeamLead
                ? 'Urgent Ghat & Service Alerts'
                : 'Active AI Incident Vectoring & Field Alerts',
            isWide: isWide,
            trailing: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (scopeLabel != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.govTeal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.govTeal.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      scopeLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govGreen,
                      ),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: () => _openLogIncidentSheet(context, auth, socket),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.critRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 34),
                  ),
                  icon: const Icon(Icons.add_alert, size: 15),
                  label: const Text(
                    'Log Incident',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton.icon(
                  onPressed: _fetch,
                  icon: const Icon(
                    Icons.refresh,
                    size: 15,
                    color: AppColors.govTeal,
                  ),
                  label: const Text(
                    'Refresh',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govTeal,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (unackedUrgent.isNotEmpty) ...[
            const SizedBox(height: 14),
            _persistentUrgentBanner(socket, unackedUrgent),
          ],
          const SizedBox(height: 16),
          if (width >= 640)
            Row(
              children: [
                Expanded(
                  child: _kpiTile(
                    label: 'Unacknowledged',
                    value: '${unackedUrgent.length}',
                    icon: Icons.notification_important_outlined,
                    color: AppColors.critRed,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _kpiTile(
                    label: 'Active Incidents',
                    value: '$activeCount',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.warnOrange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _kpiTile(
                    label: 'Resolved Today',
                    value: '$resolvedCount',
                    icon: Icons.check_circle_outline,
                    color: AppColors.transportEmerald,
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                _kpiTile(
                  label: 'Unacknowledged',
                  value: '${unackedUrgent.length}',
                  icon: Icons.notification_important_outlined,
                  color: AppColors.critRed,
                ),
                const SizedBox(height: 10),
                _kpiTile(
                  label: 'Active Incidents',
                  value: '$activeCount',
                  icon: Icons.warning_amber_rounded,
                  color: AppColors.warnOrange,
                ),
                const SizedBox(height: 10),
                _kpiTile(
                  label: 'Resolved Today',
                  value: '$resolvedCount',
                  icon: Icons.check_circle_outline,
                  color: AppColors.transportEmerald,
                ),
              ],
            ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _govCardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    const Text(
                      'Incident Log',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.govText,
                      ),
                    ),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        textStyle: WidgetStateProperty.all(
                          const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      segments: [
                        ButtonSegment(
                          value: 'Unacked',
                          label: Text('Unacked (${unackedUrgent.length})'),
                        ),
                        const ButtonSegment(value: 'Active', label: Text('Active')),
                        const ButtonSegment(value: 'Resolved', label: Text('Resolved')),
                        const ButtonSegment(value: 'All', label: Text('All')),
                      ],
                      selected: {_filter},
                      onSelectionChanged: (v) =>
                          setState(() => _filter = v.first),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Column(
                        children: [
                          CircularProgressIndicator(color: AppColors.govTeal),
                          SizedBox(height: 10),
                          Text(
                            'Loading alerts...',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (filteredAlerts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          size: 42,
                          color: Color(0xFFCBD5E1),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'No alerts in this view',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.govMuted,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'All assigned sectors are operating within normal parameters.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredAlerts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final a = filteredAlerts[i];
                      final sevUpper = a.severity.toUpperCase();
                      final isHigh = a.isUrgentOrCritical;
                      final isEsc = a.isEscalatedNow();
                      final variant = a.resolved
                          ? 'safe'
                          : isHigh
                              ? 'critical'
                              : 'busy';
                      final accent = a.resolved
                          ? AppColors.safeGreen
                          : isHigh
                              ? AppColors.critRed
                              : AppColors.busyOrange;

                      return Container(
                        decoration: BoxDecoration(
                          color: !a.resolved && !a.acknowledged && isHigh
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: !a.resolved && !a.acknowledged && isHigh
                                ? const Color(0xFFFCA5A5)
                                : AppColors.govBorder,
                          ),
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                width: 5,
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(8),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Icon(
                                            a.resolved
                                                ? Icons.check_circle_outline
                                                : Icons.warning_amber_rounded,
                                            size: 16,
                                            color: a.resolved
                                                ? AppColors.transportEmerald
                                                : accent,
                                          ),
                                          Text(
                                            a.displayTitle,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.govText,
                                            ),
                                          ),
                                          _tableRiskBadge(sevUpper, variant),
                                          if (a.serviceCategory != null && a.serviceCategory!.isNotEmpty)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: AppColors.govBorderStrong),
                                              ),
                                              child: Text(
                                                _serviceLabel(a.serviceCategory),
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.govSecondary,
                                                ),
                                              ),
                                            ),
                                          if (isEsc)
                                            _tableRiskBadge('ESCALATED', 'critical')
                                          else if (!a.resolved && !a.acknowledged && isHigh)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFEF3C7),
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: const Color(0xFFFCD34D)),
                                              ),
                                              child: Text(
                                                'SLA ${_formatCountdown(a.remainingAckSla())}',
                                                style: GovStyles.tabular(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  color: const Color(0xFF92400E),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        a.displayLocation,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.govMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        a.message,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.govSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.access_time,
                                                size: 11,
                                                color: Color(0xFF94A3B8),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _formatTimestamp(a.createdAt),
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  color: Color(0xFF94A3B8),
                                                  fontFamily: 'monospace',
                                                ),
                                              ),
                                            ],
                                          ),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            children: [
                                              if (a.acknowledged && !a.resolved)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFECFDF5),
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(color: const Color(0xFFA7F3D0)),
                                                  ),
                                                  child: const Text(
                                                    'ACKNOWLEDGED',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF047857),
                                                    ),
                                                  ),
                                                ),
                                              if (!a.acknowledged && !a.resolved)
                                                ElevatedButton.icon(
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: AppColors.critRed,
                                                    foregroundColor: Colors.white,
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 11,
                                                      vertical: 7,
                                                    ),
                                                    minimumSize: const Size(0, 32),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                  ),
                                                  onPressed: () => _handleAcknowledge(socket, a),
                                                  icon: const Icon(Icons.notifications_off_outlined, size: 14),
                                                  label: const Text(
                                                    'Acknowledge',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              if (!a.resolved)
                                                ElevatedButton(
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: AppColors.govGreen,
                                                    foregroundColor: Colors.white,
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 7,
                                                    ),
                                                    minimumSize: const Size(0, 32),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                  ),
                                                  onPressed: () => _handleResolve(socket, a),
                                                  child: const Text(
                                                    'Resolve',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                )
                                              else
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFF0FDF4),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: const Text(
                                                    'RESOLVED',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF15803D),
                                                    ),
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
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _persistentUrgentBanner(SocketProvider socket, List<AlertItem> unacked) {
    final top = unacked.first;
    final escalated = top.isEscalatedNow();
    final rem = top.remainingAckSla();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF991B1B), Color(0xFFDC2626)],
        ),
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(color: Color(0x33DC2626), blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Color(0xFFFDE68A), size: 24),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      escalated
                          ? 'ESCALATED TO SUPERVISOR • ${unacked.length} UNACKNOWLEDGED'
                          : 'HIGH ALERT • ACK SLA ${_formatCountdown(rem)} (${unacked.length} PENDING)',
                      style: GovStyles.tabular(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFFDE68A),
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${top.displayTitle} — ${top.displayLocation}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            onPressed: () => _handleAcknowledge(socket, top),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF991B1B),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.check_circle_outline, size: 16),
            label: const Text(
              'ACKNOWLEDGE',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// 2. ANALYTICS SCREEN (matches app/analytics/page.jsx)
// ===========================================================================

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  List<AnalyticsRecord> _history = [];
  bool _loading = true;
  bool? _preferTableView;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    if (mounted) setState(() => _loading = true);
    try {
      final res = await ApiService().get(
        '/api/analytics',
        query: {'limit': 50},
      );
      final raw = res['analytics'] ?? res['history'];
      if (raw is List && mounted) {
        _history = raw
            .whereType<Map<String, dynamic>>()
            .map(AnalyticsRecord.fromJson)
            .toList();
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _refreshAll(SocketProvider socket) async {
    await Future.wait([_fetchHistory(), socket.fetchData()]);
  }

  String _formatTimestamp(String raw) {
    if (raw.isEmpty) return '--';
    final d = DateTime.tryParse(raw);
    return d == null
        ? raw
        : DateFormat('dd/MM/yyyy, hh:mm:ss a').format(d.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<SocketProvider>();
    final fmt = NumberFormat('#,##,###');
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;
    final showTable = _preferTableView ?? isWide;

    final records = _history.isNotEmpty ? _history : socket.analytics;
    final latest = records.isNotEmpty ? records.first : null;
    final totalMale = records.fold<int>(0, (s, r) => s + r.maleCount);
    final totalFemale = records.fold<int>(0, (s, r) => s + r.femaleCount);
    final totalPeople = records.fold<int>(0, (s, r) => s + r.totalPeople);

    final livePeopleVal = latest?.totalPeople ?? socket.summary.totalPeople;
    final uniqueVal = latest?.uniquePeople ?? socket.summary.uniquePeople;
    final riskVal =
        '${(((latest?.riskScore ?? socket.summary.averageRisk)) * 100).toStringAsFixed(0)}%';

    final kpiTiles = [
      _kpiTile(
        label: 'Live People',
        value: '$livePeopleVal',
        icon: Icons.people_outline,
        color: AppColors.govGreen,
        compact: width < 640,
      ),
      _kpiTile(
        label: 'Unique Persons',
        value: '$uniqueVal',
        icon: Icons.bar_chart,
        color: AppColors.govTeal,
        compact: width < 640,
      ),
      _kpiTile(
        label: 'Risk Score',
        value: riskVal,
        icon: Icons.trending_up,
        color: AppColors.warnOrange,
        compact: width < 640,
      ),
      _kpiTile(
        label: 'Total Sessions',
        value: '${records.length}',
        icon: Icons.analytics_outlined,
        color: AppColors.govSecondary,
        compact: width < 640,
      ),
    ];

    return RefreshIndicator(
      onRefresh: () => _refreshAll(socket),
      child: ListView(
        padding: EdgeInsets.all(isWide ? 24 : 16),
        children: [
          _govHeaderBanner(
            subtitle: 'AI ANALYTICS ENGINE',
            title: 'Crowd Analytics & Demographics',
            isWide: isWide,
            trailing: TextButton.icon(
              onPressed: () => _refreshAll(socket),
              icon: const Icon(
                Icons.refresh,
                size: 15,
                color: AppColors.govTeal,
              ),
              label: const Text(
                'Refresh',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govTeal,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (width >= 900)
            Row(
              children: [
                for (var i = 0; i < kpiTiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: kpiTiles[i]),
                ],
              ],
            )
          else
            Column(
              children: [
                Row(
                  children: [
                    Expanded(child: kpiTiles[0]),
                    const SizedBox(width: 10),
                    Expanded(child: kpiTiles[1]),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: kpiTiles[2]),
                    const SizedBox(width: 10),
                    Expanded(child: kpiTiles[3]),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 16),
          // Demographics Summary (3 cards)
          if (width >= 640)
            Row(
              children: [
                Expanded(
                  child: _demographicCard(
                    title: 'Total Male Entries',
                    value: fmt.format(totalMale),
                    iconColor: const Color(0xFF3B82F6),
                    valueColor: const Color(0xFF2563EB),
                    bgTint: const Color(0xFFEFF6FF),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _demographicCard(
                    title: 'Total Female Entries',
                    value: fmt.format(totalFemale),
                    iconColor: const Color(0xFFEC4899),
                    valueColor: const Color(0xFFEC4899),
                    bgTint: const Color(0xFFFDF2F8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _demographicCard(
                    title: 'Total Logged',
                    value: fmt.format(totalPeople),
                    iconColor: AppColors.govMuted,
                    valueColor: const Color(0xFF334155),
                    bgTint: const Color(0xFFF1F5F9),
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                _demographicCard(
                  title: 'Total Male Entries',
                  value: fmt.format(totalMale),
                  iconColor: const Color(0xFF3B82F6),
                  valueColor: const Color(0xFF2563EB),
                  bgTint: const Color(0xFFEFF6FF),
                ),
                const SizedBox(height: 10),
                _demographicCard(
                  title: 'Total Female Entries',
                  value: fmt.format(totalFemale),
                  iconColor: const Color(0xFFEC4899),
                  valueColor: const Color(0xFFEC4899),
                  bgTint: const Color(0xFFFDF2F8),
                ),
                const SizedBox(height: 10),
                _demographicCard(
                  title: 'Total Logged',
                  value: fmt.format(totalPeople),
                  iconColor: AppColors.govMuted,
                  valueColor: const Color(0xFF334155),
                  bgTint: const Color(0xFFF1F5F9),
                ),
              ],
            ),
          if (records.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildCrowdChartCard(records),
          ],
          const SizedBox(height: 16),
          _buildHistoryTableCard(records.take(40).toList(), showTable),
        ],
      ),
    );
  }

  Widget _demographicCard({
    required String title,
    required String value,
    required Color iconColor,
    required Color valueColor,
    required Color bgTint,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      decoration: _govCardDecoration(),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: bgTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.people_outline, size: 24, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(
            title.toUpperCase(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCrowdChartCard(List<AnalyticsRecord> records) {
    final chartItems = records.take(8).toList().reversed.toList();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Session Telemetry (Total People)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govText,
                ),
              ),
              Text(
                'LATEST 8 SESSIONS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF94A3B8),
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: Color(0xFFF1F5F9), strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (val, _) => Text(
                        val.toInt().toString(),
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.govMuted,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= chartItems.length)
                          return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '#${idx + 1}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.govMuted,
                              fontFamily: 'monospace',
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: chartItems.asMap().entries.map((e) {
                  final r = e.value;
                  final barColor = r.riskScore > 0.7
                      ? AppColors.critRed
                      : r.riskScore > 0.4
                      ? AppColors.busyOrange
                      : AppColors.govTeal;
                  return BarChartGroupData(
                    x: e.key,
                    barRods: [
                      BarChartRodData(
                        toY: r.totalPeople.toDouble(),
                        color: barColor,
                        width: 18,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTableCard(List<AnalyticsRecord> history, bool showTable) {
    return Container(
      decoration: _govCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                const Text(
                  'Analytics History (from YOLO AI)',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.govText,
                  ),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    textStyle: WidgetStateProperty.all(
                      const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.view_agenda_outlined, size: 14),
                      label: Text('Cards'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.table_rows_outlined, size: 14),
                      label: Text('Table'),
                    ),
                  ],
                  selected: {showTable},
                  onSelectionChanged: (v) =>
                      setState(() => _preferTableView = v.first),
                ),
              ],
            ),
          ),
          if (_loading && history.isEmpty)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(color: AppColors.govTeal),
                    SizedBox(height: 10),
                    Text(
                      'Loading analytics...',
                      style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              ),
            )
          else if (history.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 38),
              child: Column(
                children: [
                  Text(
                    'No analytics data yet',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govMuted,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Start app.py to begin streaming AI telemetry.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            )
          else if (showTable)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  const Color(0xFFF8FAFC),
                ),
                headingRowHeight: 42,
                dataRowMinHeight: 46,
                dataRowMaxHeight: 54,
                columnSpacing: 20,
                columns: const [
                  DataColumn(label: _ColHdr('#')),
                  DataColumn(label: _ColHdr('TIMESTAMP')),
                  DataColumn(label: _ColHdr('TOTAL')),
                  DataColumn(label: _ColHdr('UNIQUE')),
                  DataColumn(label: _ColHdr('MALE')),
                  DataColumn(label: _ColHdr('FEMALE')),
                  DataColumn(label: _ColHdr('UNKNOWN')),
                  DataColumn(label: _ColHdr('RISK')),
                ],
                rows: history.asMap().entries.map((entry) {
                  final i = entry.key;
                  final r = entry.value;
                  final variant = r.riskScore > 0.7
                      ? 'critical'
                      : r.riskScore > 0.4
                      ? 'busy'
                      : 'safe';
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          _formatTimestamp(r.timestamp),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.govMuted,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.totalPeople}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.uniquePeople}',
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.maleCount}',
                          style: const TextStyle(
                            color: Color(0xFF2563EB),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.femaleCount}',
                          style: const TextStyle(
                            color: Color(0xFFDB2777),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.unknownGender}',
                          style: const TextStyle(color: Color(0xFF94A3B8)),
                        ),
                      ),
                      DataCell(
                        _tableRiskBadge(
                          '${(r.riskScore * 100).toStringAsFixed(0)}%',
                          variant,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              itemCount: history.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final r = history[index];
                final variant = r.riskScore > 0.7
                    ? 'critical'
                    : r.riskScore > 0.4
                    ? 'busy'
                    : 'safe';
                return Container(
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '#${index + 1} · ${r.cameraId}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.govText,
                              fontFamily: 'monospace',
                            ),
                          ),
                          _tableRiskBadge(
                            '${(r.riskScore * 100).toStringAsFixed(0)}%',
                            variant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatTimestamp(r.timestamp),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.govMuted,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Total: ${r.totalPeople}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Unique: ${r.uniquePeople}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.govSecondary,
                            ),
                          ),
                          Text(
                            'Male: ${r.maleCount}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF2563EB),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Female: ${r.femaleCount}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFDB2777),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Unknown: ${r.unknownGender}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.govMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// 3. CAMERAS SCREEN (matches app/cameras/page.jsx)
// ===========================================================================

class CamerasScreen extends StatefulWidget {
  const CamerasScreen({super.key});

  @override
  State<CamerasScreen> createState() => _CamerasScreenState();
}

class _CamerasScreenState extends State<CamerasScreen> {
  final _idCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _locCtrl = TextEditingController();
  final _rtspCtrl = TextEditingController();

  bool _isSubmitting = false;
  String? _formStatusType; // 'success' | 'error'
  String? _formStatusMessage;

  // Command Center Stream Simulator state
  bool _isSimulatorActive = false;
  Timer? _simTimer;
  final _rng = math.Random();
  int _simTotal = 0;
  int _simUnique = 0;
  int _simMale = 0;
  int _simFemale = 0;
  double _simRisk = 0.0;

  @override
  void dispose() {
    _simTimer?.cancel();
    _idCtrl.dispose();
    _nameCtrl.dispose();
    _locCtrl.dispose();
    _rtspCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final camId = _idCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final loc = _locCtrl.text.trim();
    if (camId.isEmpty || name.isEmpty || loc.isEmpty) {
      setState(() {
        _formStatusType = 'error';
        _formStatusMessage = 'Please fill in all required fields.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formStatusType = null;
      _formStatusMessage = null;
    });

    try {
      final res = await ApiService().post(
        '/api/cameras',
        data: {
          'cameraId': camId.toLowerCase().replaceAll(RegExp(r'\s+'), '_'),
          'name': name,
          'location': loc,
          'rtspUrl': _rtspCtrl.text.trim().isEmpty
              ? null
              : _rtspCtrl.text.trim(),
          'status': 'active',
        },
      );
      if (!mounted) return;
      if (res['success'] == true) {
        _idCtrl.clear();
        _nameCtrl.clear();
        _locCtrl.clear();
        _rtspCtrl.clear();
        setState(() {
          _formStatusType = 'success';
          _formStatusMessage = 'Camera registered to AI pipeline successfully!';
        });
        await context.read<SocketProvider>().fetchData();
      } else {
        setState(() {
          _formStatusType = 'error';
          _formStatusMessage =
              res['message']?.toString() ??
              res['error']?.toString() ??
              'Failed to register camera.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _formStatusType = 'error';
          _formStatusMessage = 'Network connection error.';
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _startSimulator() async {
    try {
      await ApiService().post(
        '/api/cameras',
        data: {
          'cameraId': 'local_webcam',
          'name': 'ICCC Local Webcam Stream',
          'location': 'Command Center Desk 1',
          'rtspUrl': 'webcam://stream',
          'status': 'active',
        },
      );
      if (!mounted) return;
      context.read<SocketProvider>().fetchData();
      setState(() => _isSimulatorActive = true);
      await _pushSimulatedTick();
      _simTimer?.cancel();
      _simTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
        _pushSimulatedTick();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not register local_webcam simulator node.'),
          ),
        );
      }
    }
  }

  Future<void> _pushSimulatedTick() async {
    final total = _rng.nextInt(20) + 1;
    final unique = total + _rng.nextInt(5);
    final male = (total * 0.55).floor();
    final female = (total * 0.40).floor();
    final unknown = total - male - female;
    final risk = double.parse(
      (total > 15
              ? 0.75 + _rng.nextDouble() * 0.15
              : 0.15 + _rng.nextDouble() * 0.2)
          .toStringAsFixed(2),
    );

    if (mounted) {
      setState(() {
        _simTotal = total;
        _simUnique = unique;
        _simMale = male;
        _simFemale = female;
        _simRisk = risk;
      });
    }

    try {
      await ApiService().post(
        '/api/update',
        data: {
          'camera_id': 'local_webcam',
          'total_people': total,
          'unique_people': unique,
          'male_count': male,
          'female_count': female,
          'unknown_gender': unknown,
          'risk_score': risk,
        },
      );
    } catch (_) {}
  }

  void _stopSimulator() {
    _simTimer?.cancel();
    _simTimer = null;
    setState(() => _isSimulatorActive = false);
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<SocketProvider>();
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 900;

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildActivePipelinesCard(socket.cameras, width),
        const SizedBox(height: 16),
        _buildSimulatorCard(width),
      ],
    );

    final rightColumn = _buildRegisterCameraCard();

    return RefreshIndicator(
      onRefresh: socket.fetchData,
      child: ListView(
        padding: EdgeInsets.all(width >= 720 ? 24 : 16),
        children: [
          _govHeaderBanner(
            subtitle: 'SURVEILLANCE INPUT PIPELINES',
            title: 'Camera Pipeline Management',
            isWide: width >= 720,
            trailing: TextButton.icon(
              onPressed: socket.fetchData,
              icon: const Icon(
                Icons.refresh,
                size: 15,
                color: AppColors.govTeal,
              ),
              label: const Text(
                'Refresh Data',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govTeal,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: leftColumn),
                const SizedBox(width: 18),
                Expanded(flex: 1, child: rightColumn),
              ],
            )
          else ...[
            leftColumn,
            const SizedBox(height: 16),
            rightColumn,
          ],
        ],
      ),
    );
  }

  Widget _buildActivePipelinesCard(List<CameraFeed> cameras, double width) {
    final twoColCards = width >= 640;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Active Pipeline Feeds',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.govText,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.govTeal.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${cameras.length} Active Feeds',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govTeal,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (cameras.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 34),
              child: Column(
                children: [
                  Icon(
                    Icons.videocam_off_outlined,
                    size: 40,
                    color: Color(0xFFCBD5E1),
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No cameras registered',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.govMuted,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Use the registration form or turn on the local simulator.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            )
          else if (twoColCards)
            LayoutBuilder(
              builder: (context, constraints) {
                final itemW = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: cameras
                      .map(
                        (c) =>
                            SizedBox(width: itemW, child: _cameraFeedCard(c)),
                      )
                      .toList(),
                );
              },
            )
          else
            Column(
              children: [
                for (var i = 0; i < cameras.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _cameraFeedCard(cameras[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _cameraFeedCard(CameraFeed c) {
    final statusLower = c.status.toLowerCase();
    final variant = statusLower == 'critical'
        ? 'critical'
        : statusLower == 'warning' || statusLower == 'inactive'
        ? 'busy'
        : 'safe';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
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
                  c.cameraId.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF94A3B8),
                    fontFamily: 'monospace',
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _tableRiskBadge(c.status, variant),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            c.name,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.govText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            c.location,
            style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF94A3B8),
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.govBorder)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    (c.rtspUrl != null && c.rtspUrl!.isNotEmpty)
                        ? c.rtspUrl!
                        : 'Simulated AI Feed',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.govMuted,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${c.peopleCount} live',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.govSecondary,
                      fontFamily: 'monospace',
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

  Widget _buildSimulatorCard(double width) {
    final twoCol = width >= 640;

    final viewport = Container(
      height: 168,
      decoration: BoxDecoration(
        color: _isSimulatorActive
            ? const Color(0xFF071827)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _isSimulatorActive
              ? AppColors.govTeal
              : AppColors.govBorderStrong,
        ),
      ),
      child: _isSimulatorActive
          ? Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'LIVE TELEMETRY STREAMING',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentMint.withValues(alpha: 0.9),
                          fontFamily: 'monospace',
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          _hudStat('PEOPLE', '$_simTotal'),
                          _hudStat('UNIQUE', '$_simUnique'),
                          _hudStat('M / F', '$_simMale / $_simFemale'),
                          _hudStat(
                            'RISK',
                            '${(_simRisk * 100).toStringAsFixed(0)}%',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.critRed,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'LIVE STREAMING',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.camera_alt_outlined,
                    size: 32,
                    color: Color(0xFFCBD5E1),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Stream Standby',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF94A3B8),
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
    );

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.govBorder),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PIPELINE NODE',
                style: TextStyle(
                  fontSize: 9.5,
                  color: Color(0xFF94A3B8),
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'local_webcam',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.govSecondary,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!_isSimulatorActive)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.govGreen, AppColors.govTeal],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: InkWell(
                onTap: _startSimulator,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_arrow, size: 16, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        'Activate Webcam Feed',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFFFEF2F2),
              foregroundColor: const Color(0xFFB91C1C),
              side: const BorderSide(color: Color(0xFFFECACA)),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _stopSimulator,
            icon: const Icon(Icons.stop_circle_outlined, size: 16),
            label: const Text(
              'Shutdown Stream Node',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Command Center WebCam Stream (Simulator)',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.govText,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Demonstrate live capabilities without launching a Python GPU environment. Activating the simulator posts mock YOLO crowd counters to /api/update.',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFF94A3B8),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          if (twoCol)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: viewport),
                const SizedBox(width: 14),
                Expanded(child: controls),
              ],
            )
          else ...[
            viewport,
            const SizedBox(height: 12),
            controls,
          ],
        ],
      ),
    );
  }

  Widget _hudStat(String label, String value) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: Color(0xFF94A3B8),
            fontFamily: 'monospace',
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            color: Colors.white,
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterCameraCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: const Row(
              children: [
                Icon(Icons.add, size: 18, color: AppColors.govGreen),
                SizedBox(width: 8),
                Text(
                  'Register New Camera Node',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.govText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _camLabel('UNIQUE CAMERA ID *'),
          const SizedBox(height: 5),
          TextField(
            controller: _idCtrl,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: _camDeco('e.g. ghat_13'),
          ),
          const SizedBox(height: 12),
          _camLabel('DISPLAY NAME *'),
          const SizedBox(height: 5),
          TextField(
            controller: _nameCtrl,
            style: const TextStyle(fontSize: 13),
            decoration: _camDeco('e.g. VIP Entrance East'),
          ),
          const SizedBox(height: 12),
          _camLabel('PHYSICAL GRID LOCATION *'),
          const SizedBox(height: 5),
          TextField(
            controller: _locCtrl,
            style: const TextStyle(fontSize: 13),
            decoration: _camDeco('e.g. Godavari Ghat Sector A'),
          ),
          const SizedBox(height: 12),
          _camLabel('RTSP STREAM URL (OPTIONAL)'),
          const SizedBox(height: 5),
          TextField(
            controller: _rtspCtrl,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: _camDeco('rtsp://192.168.1.100:554/live'),
          ),
          if (_formStatusMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _formStatusType == 'success'
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _formStatusType == 'success'
                      ? const Color(0xFFBBF7D0)
                      : const Color(0xFFFECACA),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _formStatusType == 'success'
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    size: 16,
                    color: _formStatusType == 'success'
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB91C1C),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _formStatusMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _formStatusType == 'success'
                            ? const Color(0xFF15803D)
                            : const Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.govGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _isSubmitting ? null : _register,
            child: Text(
              _isSubmitting ? 'REGISTERING NODE...' : 'MOUNT PIPELINE NODE',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                fontFamily: 'monospace',
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _camLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: Color(0xFF94A3B8),
        letterSpacing: 0.7,
      ),
    );
  }

  InputDecoration _camDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.govBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.govBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.govTeal, width: 1.5),
      ),
    );
  }
}

// ===========================================================================
// 4. UPLOAD SCREEN (matches app/upload/page.tsx)
// ===========================================================================

class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final _camCtrl = TextEditingController();
  String? _ghatId;
  PlatformFile? _selectedFile;
  double _progress = 0;
  String _status = 'idle'; // idle | uploading | processing | success | error
  String _message = '';

  @override
  void dispose() {
    _camCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['mp4', 'mov', 'avi', 'mkv'],
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.single;
    final ext = f.name.split('.').last.toLowerCase();
    if (!['mp4', 'mov', 'avi', 'mkv'].contains(ext)) {
      setState(() {
        _status = 'error';
        _message = 'Invalid format. Please select a valid video file (MP4, MOV, AVI, or MKV).';
        _selectedFile = null;
      });
      return;
    }
    setState(() {
      _selectedFile = f;
      _status = 'idle';
      _message = '';
    });
  }

  Future<void> _handleUpload() async {
    final f = _selectedFile;
    if (f == null || f.path == null) return;
    final selectedGhat = kMonitoredGhats.firstWhere(
      (g) => g.id == _ghatId,
      orElse: () => kMonitoredGhats.first,
    );
    final cameraId = _camCtrl.text.trim().isEmpty
        ? selectedGhat.camInId
        : _camCtrl.text.trim();

    setState(() {
      _status = 'uploading';
      _progress = 0;
      _message = 'Analyzing video frames & uploading to AI Backend Node...';
    });

    final type = cameraId.toUpperCase().contains('-OUT-') ? 'out' : 'in';
    final analysis = await VideoAnalyzerService.analyzeVideo(f.path!);
    if (!mounted) return;

    try {
      final apiRes = await ApiService().uploadFile(
        '/api/upload',
        filePath: f.path!,
        fileName: f.name,
        fields: {
          'camera_id': cameraId,
          'ghat_id': selectedGhat.id,
          'type': type,
          'people_count': '${analysis.peopleCount}',
          'unique_people': '${analysis.uniquePeople}',
          'male_count': '${analysis.maleCount}',
          'female_count': '${analysis.femaleCount}',
          'unknown_gender': '${analysis.unknownGender}',
        },
        onProgress: (sent, total) {
          if (total > 0 && mounted) {
            setState(() => _progress = (sent / total).clamp(0.0, 1.0));
          }
        },
      );
      if (!mounted) return;
      if (apiRes['success'] == true) {
        setState(() {
          _progress = 1.0;
          _status = 'processing';
          _message = 'Feed synced! Evaluating detected objects & resetting prior baseline...';
        });
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (!mounted) return;
        setState(() {
          _status = 'success';
          _message =
              'Stream synced to ${apiRes['url'] ?? cameraId}. Detected people count: ${analysis.peopleCount}.';
        });
      } else {
        setState(() {
          _status = 'error';
          _message =
              apiRes['error']?.toString() ??
              apiRes['detail']?.toString() ??
              'Server failed to process the uploaded video.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _status = 'error';
          _message = 'Upload failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<AuthProvider>().userGhatScope;
    final ghats = kMonitoredGhats
        .where((g) => scope == null || scope == 'all' || g.id == scope)
        .toList();
    if (ghats.isNotEmpty &&
        (_ghatId == null || !ghats.any((g) => g.id == _ghatId))) {
      _ghatId = ghats.first.id;
      _camCtrl.text = ghats.first.camInId;
    }

    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;

    return ListView(
      padding: EdgeInsets.all(isWide ? 24 : 16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _govHeaderBanner(
                  subtitle: 'SURVEILLANCE VIDEO INGESTION',
                  title: 'Automated AI Video Ingestion',
                  isWide: isWide,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: _govCardDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Upload recorded CCTV footage or simulated crowd movement sequences. The integrated pipeline triggers YOLOv8 detection and unique devotee multi-object indexing (ByteTrack) to live-calculate densities.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.govMuted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (width >= 600)
                        Row(
                          children: [
                            Expanded(child: _ghatDropdown(ghats)),
                            const SizedBox(width: 12),
                            Expanded(child: _cameraIdField()),
                          ],
                        )
                      else ...[
                        _ghatDropdown(ghats),
                        const SizedBox(height: 10),
                        _cameraIdField(),
                      ],
                      const SizedBox(height: 16),
                      if (_status == 'idle')
                        _buildDropzone()
                      else
                        _buildStatusPanel(),
                      if (_selectedFile != null && _status == 'idle') ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFF1F5F9),
                                  foregroundColor: AppColors.govSecondary,
                                  side: const BorderSide(
                                    color: AppColors.govBorder,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: () =>
                                    setState(() => _selectedFile = null),
                                child: const Text(
                                  'CANCEL SELECTION',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.govGreen,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: _handleUpload,
                                icon: const Icon(Icons.play_arrow, size: 16),
                                label: const Text(
                                  'TRIGGER AI PROCESSING',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _ghatDropdown(List<GhatData> ghats) {
    return DropdownButtonFormField<String>(
      key: ValueKey(_ghatId),
      initialValue: _ghatId,
      decoration: InputDecoration(
        labelText: 'Target Ghat Sector',
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: ghats
          .map((g) => DropdownMenuItem(value: g.id, child: Text(g.name)))
          .toList(),
      onChanged: (v) {
        if (v == null) return;
        setState(() {
          _ghatId = v;
          final g = ghats.firstWhere((x) => x.id == v);
          _camCtrl.text = g.camInId;
        });
      },
    );
  }

  Widget _cameraIdField() {
    return TextField(
      controller: _camCtrl,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
      decoration: InputDecoration(
        labelText: 'Camera ID',
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Widget _buildDropzone() {
    final f = _selectedFile;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _pickFile,
        borderRadius: BorderRadius.circular(12),
        child: Container(
        constraints: const BoxConstraints(minHeight: 210),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: f != null
              ? AppColors.govTeal.withValues(alpha: 0.04)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: f != null ? AppColors.govTeal : AppColors.govBorderStrong,
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.govBorder),
              ),
              child: const Icon(
                Icons.cloud_upload_outlined,
                size: 26,
                color: AppColors.govGreen,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              f != null ? f.name : 'Select CCTV video file for ingestion',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.govText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              f != null
                  ? '${(f.size / (1024 * 1024)).toStringAsFixed(2)} MB'
                  : 'Supports MP4, MOV, AVI, or MKV up to 500MB',
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF94A3B8),
                fontFamily: 'monospace',
              ),
            ),
            if (f == null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'BROWSE LOCAL FILES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govSecondary,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildStatusPanel() {
    return Container(
      constraints: const BoxConstraints(minHeight: 210),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_status == 'uploading') ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.analytics_outlined,
                        size: 16,
                        color: AppColors.govTeal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _message,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.govMuted,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${(_progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govTeal,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 10,
                backgroundColor: AppColors.govBorder,
                color: AppColors.govGreen,
              ),
            ),
          ] else if (_status == 'processing') ...[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.govTeal.withValues(alpha: 0.10),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.govTeal.withValues(alpha: 0.3),
                ),
              ),
              child: const Icon(
                Icons.auto_awesome,
                size: 22,
                color: AppColors.govTeal,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'INITIALIZING YOLO MODEL NODE',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.govText,
                fontFamily: 'monospace',
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.govMuted),
            ),
          ] else if (_status == 'success') ...[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: const Icon(
                Icons.check_circle_outline,
                size: 24,
                color: AppColors.transportEmerald,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'AI Ingestion Pipeline Active!',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.govText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.govMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.govGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: () => setState(() {
                _status = 'idle';
                _selectedFile = null;
                _message = '';
              }),
              icon: const Icon(Icons.upload_file, size: 16),
              label: const Text(
                'Upload Another Video',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ] else ...[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Icon(
                Icons.error_outline,
                size: 24,
                color: AppColors.critRed,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Pipeline Halted',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.govText,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                _message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFB91C1C),
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => setState(() => _status = 'idle'),
              child: const Text(
                'SELECT ANOTHER VIDEO',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ===========================================================================
// 5. SETTINGS SCREEN (matches app/settings/page.jsx)
// ===========================================================================

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _urlCtrl = TextEditingController(text: ApiService().baseUrl);
  final Map<String, bool> _pipelines = {
    'Occupancy Vectors Tracking': true,
    'Devotee Pacing & Velocity Engine': true,
    'Weather Calibration Alerts': false,
    'YOLOv8 AI Vision Processing': true,
    'ByteTrack Unique ID Caching': true,
    'Gender Demographic Analytics': true,
  };

  static const Map<String, String> _pipelineDescriptions = {
    'Occupancy Vectors Tracking':
        'Calibrates entry/exit gating limits automatically',
    'Devotee Pacing & Velocity Engine':
        'Alerts if speed falls below 0.3m/s (potential crush warnings)',
    'Weather Calibration Alerts':
        'Triggers alerts based on humidity and river currents indices',
    'YOLOv8 AI Vision Processing':
        'Real-time object detection from RTSP camera feeds',
    'ByteTrack Unique ID Caching':
        'Prevents duplicate counting via multi-object tracking',
    'Gender Demographic Analytics':
        'Male/Female/Unknown classification from AI vision',
  };

  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  bool _savingServer = false;
  bool _pwLoading = false;
  bool _obscureCur = true;
  bool _obscureNext = true;
  String? _pwError;
  String? _pwSuccess;

  @override
  void dispose() {
    _urlCtrl.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _saveServerUrl() async {
    setState(() => _savingServer = true);
    try {
      await ApiService().setBaseUrl(_urlCtrl.text);
      if (!mounted) return;
      context.read<SocketProvider>().connect();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Server URL updated & Socket.IO reconnected'),
          backgroundColor: AppColors.govGreen,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingServer = false);
    }
  }

  Future<void> _changePassword() async {
    setState(() {
      _pwError = null;
      _pwSuccess = null;
    });

    if (_newPassword.text.length < 8) {
      setState(() => _pwError = 'New password must be at least 8 characters.');
      return;
    }
    if (_newPassword.text != _confirmPassword.text) {
      setState(() => _pwError = 'New passwords do not match.');
      return;
    }

    setState(() => _pwLoading = true);
    try {
      final r = await ApiService().post(
        '/api/auth/change-password',
        data: {
          'currentPassword': _currentPassword.text,
          'newPassword': _newPassword.text,
        },
      );
      if (!mounted) return;
      if (r['success'] == true) {
        context.read<AuthProvider>().markPasswordChanged();
        _currentPassword.clear();
        _newPassword.clear();
        _confirmPassword.clear();
        setState(() => _pwSuccess = 'Password changed successfully.');
      } else {
        setState(
          () =>
              _pwError = r['error']?.toString() ?? 'Failed to change password.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _pwError = 'Network error occurred.');
    } finally {
      if (mounted) setState(() => _pwLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<SocketProvider>();
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 900;

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPipelinesCard(),
        const SizedBox(height: 16),
        _buildServerCard(socket.connected),
      ],
    );

    final rightColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildNodeDetailsCard(socket.connected),
        const SizedBox(height: 16),
        _buildPipelineStatusCard(socket.connected),
        const SizedBox(height: 16),
        _buildSecurityCard(),
      ],
    );

    return ListView(
      padding: EdgeInsets.all(width >= 720 ? 24 : 16),
      children: [
        _govHeaderBanner(
          subtitle: 'ICCC NODE CONFIGURATION',
          title: 'System Settings & Calibration',
          isWide: width >= 720,
        ),
        const SizedBox(height: 16),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: leftColumn),
              const SizedBox(width: 18),
              Expanded(flex: 1, child: rightColumn),
            ],
          )
        else ...[
          leftColumn,
          const SizedBox(height: 16),
          rightColumn,
        ],
      ],
    );
  }

  Widget _buildPipelinesCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(bottom: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: const Text(
              'Core AI Model Pipelines',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.govText,
              ),
            ),
          ),
          const SizedBox(height: 14),
          ..._pipelines.entries.map((e) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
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
                          e.key,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.govText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _pipelineDescriptions[e.key] ?? '',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Switch(
                    value: e.value,
                    activeThumbColor: Colors.white,
                    activeTrackColor: AppColors.govGreen,
                    onChanged: (v) => setState(() => _pipelines[e.key] = v),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildServerCard(bool connected) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.dns_outlined, size: 17, color: AppColors.govTeal),
                  SizedBox(width: 8),
                  Text(
                    'Backend Server Connection',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.govText,
                    ),
                  ),
                ],
              ),
              _statusChip(connected ? 'CONNECTED' : 'SYNCING', connected),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'SERVER BASE URL',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _urlCtrl,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.govBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.govBorder),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.govGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _savingServer ? null : _saveServerUrl,
            icon: const Icon(Icons.sync, size: 16),
            label: Text(
              _savingServer ? 'Reconnecting...' : 'Save & Reconnect Socket.IO',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNodeDetailsCard(bool connected) {
    final rows = [
      ('Active Database:', 'Neon PostgreSQL', false),
      ('ORM:', 'Prisma v5.22.0', false),
      ('Security Handshake:', 'SHA-256 HUD Crypt', false),
      ('Inference Latency:', '38ms (Nominal)', true),
      ('AI Model:', 'YOLOv8 + ByteTrack', false),
      (
        'WebSocket:',
        connected ? 'Socket.IO Active' : 'Socket.IO Connecting',
        connected,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.storage_outlined, size: 17, color: AppColors.govTeal),
              SizedBox(width: 8),
              Text(
                'Node Details',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...rows.map(
            (r) => Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFF8FAFC))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    r.$1,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.govMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    r.$2,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                      color: r.$3
                          ? AppColors.transportEmerald
                          : AppColors.govSecondary,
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

  Widget _buildPipelineStatusCard(bool connected) {
    final endpoints = [
      ('API /update', 'LISTENING', true),
      ('API /cameras', 'ACTIVE', true),
      ('API /analytics', 'ACTIVE', true),
      ('API /alerts', 'ACTIVE', true),
      ('WebSocket', connected ? 'ACTIVE' : 'STANDBY', connected),
      ('Prisma ORM', 'ACTIVE', true),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.monitor_heart_outlined,
                size: 17,
                color: AppColors.govTeal,
              ),
              SizedBox(width: 8),
              Text(
                'Pipeline Status',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...endpoints.map(
            (ep) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    ep.$1,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.govMuted,
                      fontFamily: 'monospace',
                    ),
                  ),
                  _statusChip(ep.$2, ep.$3),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: active ? const Color(0x1F10B981) : const Color(0x1FD97706),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: active ? AppColors.transportEmerald : AppColors.warnOrange,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: active ? const Color(0xFF047857) : AppColors.warnOrange,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _govCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, size: 17, color: AppColors.critRed),
              SizedBox(width: 8),
              Text(
                'Security & Password',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.govText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_pwError != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: AppColors.critRed,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _pwError!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_pwSuccess != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    size: 14,
                    color: AppColors.transportEmerald,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _pwSuccess!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF166534),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _secLabel('OLD PASSWORD'),
          const SizedBox(height: 4),
          TextField(
            controller: _currentPassword,
            obscureText: _obscureCur,
            style: const TextStyle(fontSize: 12.5),
            decoration: _secInputDeco(
              suffix: IconButton(
                onPressed: () => setState(() => _obscureCur = !_obscureCur),
                icon: Icon(
                  _obscureCur
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 16,
                  color: AppColors.govMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _secLabel('NEW PASSWORD'),
          const SizedBox(height: 4),
          TextField(
            controller: _newPassword,
            obscureText: _obscureNext,
            style: const TextStyle(fontSize: 12.5),
            decoration: _secInputDeco(
              suffix: IconButton(
                onPressed: () => setState(() => _obscureNext = !_obscureNext),
                icon: Icon(
                  _obscureNext
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 16,
                  color: AppColors.govMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _secLabel('CONFIRM PASSWORD'),
          const SizedBox(height: 4),
          TextField(
            controller: _confirmPassword,
            obscureText: _obscureNext,
            style: const TextStyle(fontSize: 12.5),
            decoration: _secInputDeco(),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.govText,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            onPressed: (_pwLoading || _pwSuccess != null)
                ? null
                : _changePassword,
            icon: const Icon(Icons.lock_outline, size: 14),
            label: Text(
              _pwLoading ? 'Updating...' : 'Change Password',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _secLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
        color: AppColors.govMuted,
        letterSpacing: 1.0,
      ),
    );
  }

  InputDecoration _secInputDeco({Widget? suffix}) {
    return InputDecoration(
      hintText: '••••••••',
      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      suffixIcon: suffix,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: AppColors.govBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: AppColors.govBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: AppColors.authNavy, width: 1.5),
      ),
    );
  }
}
