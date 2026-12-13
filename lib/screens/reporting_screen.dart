import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/telemetry_models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class ReportingScreen extends StatefulWidget {
  const ReportingScreen({super.key});

  @override
  State<ReportingScreen> createState() => _ReportingScreenState();
}

class _ReportingScreenState extends State<ReportingScreen> {
  final _api = ApiService();
  List<AnalyticsRecord> _records = [];
  bool _loading = true;

  // One-time Sign-in & Security (Change Password) state
  bool _passwordChanged = false;
  bool _securityLoading = true;
  bool _showCurrentPw = false;
  bool _showNextPw = false;
  bool _pwSaving = false;
  String? _pwError;
  String? _pwSuccess;
  bool? _preferTableView;

  final _curPass = TextEditingController();
  final _newPass = TextEditingController();
  final _confPass = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _curPass.dispose();
    _newPass.dispose();
    _confPass.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([_fetchAnalytics(), _fetchSecurityStatus()]);
  }

  Future<void> _fetchAnalytics() async {
    if (mounted) setState(() => _loading = true);
    try {
      final res = await _api.get('/api/analytics', query: {'limit': 50});
      if (!mounted) return;
      final scope = context.read<AuthProvider>().userGhatScope;
      final raw = res['analytics'] ?? res['history'];
      if (raw is List) {
        final all = raw.whereType<Map<String, dynamic>>().map(AnalyticsRecord.fromJson).toList();
        if (scope != null && scope.isNotEmpty && scope != 'all') {
          final allowed = kMonitoredGhats
              .where((g) => g.id == scope)
              .expand((g) => [g.camInId.toLowerCase(), g.camOutId.toLowerCase()])
              .toSet();
          _records = all.where((r) => allowed.contains(r.cameraId.toLowerCase())).toList();
        } else {
          _records = all;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetchSecurityStatus() async {
    try {
      final me = await _api.get('/api/auth/me');
      if (me['success'] == true && me['user'] is Map<String, dynamic> && mounted) {
        _passwordChanged = (me['user'] as Map<String, dynamic>)['passwordChanged'] == true;
      } else if (mounted) {
        _passwordChanged = context.read<AuthProvider>().user?.passwordChanged ?? false;
      }
    } catch (_) {
      if (mounted) {
        _passwordChanged = context.read<AuthProvider>().user?.passwordChanged ?? false;
      }
    } finally {
      if (mounted) setState(() => _securityLoading = false);
    }
  }

  Future<void> _handlePasswordUpdate() async {
    setState(() {
      _pwError = null;
      _pwSuccess = null;
    });

    if (_curPass.text.isEmpty) {
      setState(() => _pwError = 'Please enter your current password.');
      return;
    }
    if (_newPass.text.length < 8) {
      setState(() => _pwError = 'New password must be at least 8 characters long.');
      return;
    }
    if (_newPass.text != _confPass.text) {
      setState(() => _pwError = 'New password and confirm password do not match.');
      return;
    }

    setState(() => _pwSaving = true);
    try {
      final res = await _api.post('/api/auth/change-password', data: {
        'currentPassword': _curPass.text,
        'newPassword': _newPass.text,
      });
      if (!mounted) return;
      if (res['success'] == true) {
        context.read<AuthProvider>().markPasswordChanged();
        _curPass.clear();
        _newPass.clear();
        _confPass.clear();
        setState(() {
          _passwordChanged = true;
          _pwSuccess = 'Password updated successfully.';
        });
      } else {
        final err = res['error']?.toString() ?? 'Failed to update password.';
        setState(() {
          if (err.toLowerCase().contains('already changed')) {
            _passwordChanged = true;
          }
          _pwError = err;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _pwError = 'Network error occurred. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _pwSaving = false);
    }
  }

  String _escapeCsv(Object? value) {
    final s = '${value ?? ''}'.replaceAll('"', '""');
    return '"$s"';
  }

  Future<void> _exportCsv({
    required String title,
    required String filenamePrefix,
    required List<String> headers,
    required List<List<Object?>> rows,
  }) async {
    final buf = StringBuffer();
    buf.writeln(headers.join(','));
    for (final row in rows) {
      buf.writeln(row.map(_escapeCsv).join(','));
    }
    final csvText = buf.toString();
    await Clipboard.setData(ClipboardData(text: csvText));

    String? savedPath;
    if (!kIsWeb) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
        final file = File('${dir.path}/$filenamePrefix-$dateStr.csv');
        await file.writeAsString(csvText);
        savedPath = file.path;
      } catch (_) {}
    }

    if (!mounted) return;
    final msg = savedPath != null
        ? '$title CSV exported (${rows.length} rows) · Copied & saved'
        : '$title CSV copied to clipboard (${rows.length} rows)';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: AppColors.govGreen,
      ),
    );
  }

  void _handleDownloadReport(String type) {
    final scope = context.read<AuthProvider>().userGhatScope;
    if (type == 'Incident Logs') {
      _exportCsv(
        title: 'Incident Logs',
        filenamePrefix: 'pushkara-incident-logs',
        headers: [
          'Camera ID',
          'Total People',
          'Unique People',
          'Male',
          'Female',
          'Density',
          'Risk Score',
          'Timestamp',
        ],
        rows: _records
            .map((r) => [
                  r.cameraId,
                  r.totalPeople,
                  r.uniquePeople,
                  r.maleCount,
                  r.femaleCount,
                  r.density,
                  r.riskScore,
                  r.timestamp.isNotEmpty ? r.timestamp : DateTime.now().toIso8601String(),
                ])
            .toList(),
      );
      return;
    }

    if (type == 'Devotee Flow Statistics') {
      final ghats = kMonitoredGhats
          .where((g) => scope == null || scope.isEmpty || scope == 'all' || g.id == scope)
          .toList();
      _exportCsv(
        title: 'Devotee Flow Statistics',
        filenamePrefix: 'pushkara-devotee-flow',
        headers: ['Ghat', 'District', 'Occupancy', 'Capacity', 'Density %', 'Risk', 'Cameras'],
        rows: ghats
            .map((g) => [g.name, g.district, g.occupancy, g.capacity, g.crowdDensity, g.risk, g.camerasCount])
            .toList(),
      );
      return;
    }

    _showPrintSummaryDialog();
  }

  Future<void> _showPrintSummaryDialog() async {
    final auth = context.read<AuthProvider>();
    final scope = auth.userGhatScope;
    final ghats = kMonitoredGhats
        .where((g) => scope == null || scope.isEmpty || scope == 'all' || g.id == scope)
        .toList();
    final totalEntries = _records.fold<int>(0, (s, r) => s + r.totalPeople);
    final avgRisk = _records.isEmpty
        ? '0.0'
        : (_records.fold<double>(0, (s, r) => s + r.riskScore) / _records.length * 100).toStringAsFixed(1);
    final generatedAt = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final fmt = NumberFormat('#,##,###');

    final summaryBuffer = StringBuffer()
      ..writeln('GOVERNMENT OF ANDHRA PRADESH · PUSHKARA NIGHA ICCC')
      ..writeln('ICCC Daily Shift Monitoring Summary')
      ..writeln('Generated: $generatedAt')
      ..writeln('Operator: ${auth.user?.name ?? 'Operator'} (${auth.user?.role ?? 'supervisor'})')
      ..writeln('--------------------------------------------------')
      ..writeln('Total Records: ${_records.length}')
      ..writeln('Total People Logged: ${fmt.format(totalEntries)}')
      ..writeln('Average Risk Score: $avgRisk%')
      ..writeln('')
      ..writeln('GHAT CROWD SNAPSHOT:');
    for (final g in ghats) {
      summaryBuffer.writeln(
        '- ${g.name} (${g.district}): ${fmt.format(g.occupancy)} / ${fmt.format(g.capacity)} (${g.crowdDensity.toStringAsFixed(1)}%, ${g.risk.toUpperCase()})',
      );
    }

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.govBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.govGreen.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.print_outlined, size: 18, color: AppColors.govGreen),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GOVERNMENT OF ANDHRA PRADESH',
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.govGreen, letterSpacing: 1.2),
                          ),
                          Text(
                            'ICCC Daily Monitoring Summary',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.govText),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dialogCtx),
                      icon: const Icon(Icons.close, size: 18, color: AppColors.govMuted),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Compiled: $generatedAt · Officer: ${auth.user?.name ?? 'Operator'}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.govMuted, fontFamily: 'monospace'),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            _miniMetric('Total Records', '${_records.length}'),
                            _miniMetric('People Logged', fmt.format(totalEntries)),
                            _miniMetric('Avg Risk Score', '$avgRisk%'),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'GHAT FLOW SUMMARY',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.govMuted, letterSpacing: 0.8),
                        ),
                        const SizedBox(height: 8),
                        ...ghats.map(
                          (g) => Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.govBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        g.name,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.govText),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _riskBadge(g.crowdDensity / 100.0, overrideLabel: '${g.crowdDensity.toStringAsFixed(0)}%'),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        g.district,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${fmt.format(g.occupancy)} / ${fmt.format(g.capacity)}',
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, fontFamily: 'monospace'),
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
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(dialogCtx),
                      child: const Text('Close'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.govGreen, foregroundColor: Colors.white),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: summaryBuffer.toString()));
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('ICCC Daily Summary copied for print/export'),
                            backgroundColor: AppColors.govGreen,
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 15),
                      label: const Text('Copy Summary Report'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniMetric(String label, String val) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: AppColors.govMuted, fontWeight: FontWeight.w700)),
          Text(val, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.govText, fontFamily: 'monospace')),
        ],
      ),
    );
  }

  String _formatDensity(String raw) {
    final numVal = double.tryParse(raw);
    if (numVal != null) {
      final pct = numVal <= 1.0 ? numVal * 100.0 : numVal;
      return '${pct.toStringAsFixed(1)}%';
    }
    return raw;
  }

  String _formatTimestamp(String raw) {
    if (raw.isEmpty) return '--';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    return DateFormat('dd/MM/yyyy, hh:mm:ss a').format(d.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##,###');
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;
    final showTable = _preferTableView ?? isWide;

    final totalEntries = _records.fold<int>(0, (s, r) => s + r.totalPeople);
    final avgRisk = _records.isEmpty
        ? '0.0'
        : (_records.fold<double>(0, (s, r) => s + r.riskScore) / _records.length * 100).toStringAsFixed(1);

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: EdgeInsets.all(isWide ? 24 : 16),
        children: [
          _buildHeaderCard(isWide),
          const SizedBox(height: 16),
          _buildKpiRow(
            totalRecords: '${_records.length}',
            totalPeople: fmt.format(totalEntries),
            avgRisk: '$avgRisk%',
            width: width,
          ),
          const SizedBox(height: 16),
          _buildSecurityCard(width),
          const SizedBox(height: 16),
          _buildDownloadSection(width),
          const SizedBox(height: 16),
          _buildRecordsTableCard(showTable),
        ],
      ),
    );
  }

  Widget _buildHeaderCard(bool isWide) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 22 : 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorder),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 3, offset: Offset(0, 1))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ICCC REPORTING MODULE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govGreen,
                    letterSpacing: 1.4,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Crowd Monitoring Command Reports',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                    letterSpacing: -0.4,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh, size: 15, color: AppColors.govTeal),
            label: const Text('Refresh', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govTeal)),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow({
    required String totalRecords,
    required String totalPeople,
    required String avgRisk,
    required double width,
  }) {
    final cards = [
      _ReportKpi('Total Records', totalRecords, Icons.description_outlined, AppColors.govGreen),
      _ReportKpi('Total People Logged', totalPeople, Icons.bar_chart, AppColors.govTeal),
      _ReportKpi('Avg Risk Score', avgRisk, Icons.check_circle_outline, AppColors.warnOrange),
    ];

    if (width >= 640) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: _kpiTile(cards[i])),
          ],
        ],
      );
    }

    return Column(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _kpiTile(cards[i]),
        ],
      ],
    );
  }

  Widget _kpiTile(_ReportKpi item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: _dashboardCardDecoration(),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, size: 22, color: item.color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF94A3B8),
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard(double width) {
    final threeCol = width >= 760;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _dashboardCardDecoration(),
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
                  color: AppColors.govGreen.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.shield_outlined, size: 18, color: AppColors.govGreen),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sign-in & security',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.govText),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Update your temporary operational password once. Minimum 8 characters (Enter Carefully).',
                      style: TextStyle(fontSize: 12, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_securityLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Checking security status...', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
            )
          else if (_passwordChanged)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF059669)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'You have already changed your password.',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF064E3B)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _pwSuccess ?? 'Your one-time password update is complete. Contact your System Admin if you need a reset.',
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF047857)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
            if (_pwError != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, size: 16, color: Color(0xFFB91C1C)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _pwError!,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFB91C1C)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (threeCol)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _currentPwField()),
                  const SizedBox(width: 12),
                  Expanded(child: _newPwField()),
                  const SizedBox(width: 12),
                  Expanded(child: _confirmPwField()),
                ],
              )
            else ...[
              _currentPwField(),
              const SizedBox(height: 10),
              _newPwField(),
              const SizedBox(height: 10),
              _confirmPwField(),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.govGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: _pwSaving ? null : _handlePasswordUpdate,
                  child: Text(
                    _pwSaving ? 'Updating...' : 'Update Password',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F5F9),
                    foregroundColor: AppColors.govSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: _pwSaving
                      ? null
                      : () => setState(() {
                            _curPass.clear();
                            _newPass.clear();
                            _confPass.clear();
                            _pwError = null;
                          }),
                  child: const Text('Cancel', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _currentPwField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Current password', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.govSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _curPass,
          obscureText: !_showCurrentPw,
          decoration: _pwInputDeco(
            hint: '••••••••',
            suffix: IconButton(
              onPressed: () => setState(() => _showCurrentPw = !_showCurrentPw),
              icon: Icon(_showCurrentPw ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 17, color: AppColors.govMuted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _newPwField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('New password', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.govSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _newPass,
          obscureText: !_showNextPw,
          decoration: _pwInputDeco(
            hint: 'Min 8 characters',
            suffix: IconButton(
              onPressed: () => setState(() => _showNextPw = !_showNextPw),
              icon: Icon(_showNextPw ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 17, color: AppColors.govMuted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _confirmPwField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Confirm new password', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.govSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _confPass,
          obscureText: !_showNextPw,
          decoration: _pwInputDeco(hint: 'Re-enter'),
        ),
      ],
    );
  }

  Widget _buildDownloadSection(double width) {
    final docs = [
      _ReportDoc('Incident Logs', 'AI-detected anomalies and manual incident reports', 'CSV'),
      _ReportDoc('Devotee Flow Statistics', 'Ghat-wise entry/exit flow telemetry data', 'CSV'),
      _ReportDoc('ICCC Daily Summary', 'End-of-shift compiled monitoring summary', 'PRINT'),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Download Official Reports',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.govText),
                ),
              ),
              TextButton.icon(
                onPressed: _fetchAnalytics,
                icon: const Icon(Icons.refresh, size: 14, color: AppColors.govTeal),
                label: const Text('Refresh', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.govTeal)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (width >= 680)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < docs.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: _downloadDocCard(docs[i])),
                ],
              ],
            )
          else
            Column(
              children: [
                for (var i = 0; i < docs.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _downloadDocCard(docs[i]),
                ],
              ],
            ),
          const SizedBox(height: 18),
          Center(
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [AppColors.govGreen, AppColors.govTeal]),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.govTeal.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: InkWell(
                  onTap: () => _handleDownloadReport('Devotee Flow Statistics'),
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.refresh, size: 15, color: Colors.white),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Generate Pre-Shift Summary',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _downloadDocCard(_ReportDoc doc) {
    final isPrint = doc.ext == 'PRINT';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () => _handleDownloadReport(doc.title),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.govBorder),
          ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(isPrint ? Icons.print_outlined : Icons.description_outlined, size: 20, color: AppColors.govGreen),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.govGreen.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    doc.ext,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.govGreen,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(doc.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.govText)),
            const SizedBox(height: 4),
            Text(doc.desc, style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8))),
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isPrint ? Icons.print_outlined : Icons.download_outlined, size: 13, color: AppColors.govTeal),
                const SizedBox(width: 5),
                Text(
                  isPrint ? 'Print Summary' : 'Download',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govTeal),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildRecordsTableCard(bool showTable) {
    final visible = _records.take(50).toList();
    return Container(
      decoration: _dashboardCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Live Analytics Records (from YOLO AI)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.govText),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.govTeal.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${visible.length}',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.govTeal),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    textStyle: WidgetStateProperty.all(
                      const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.view_agenda_outlined, size: 14), label: Text('Cards')),
                    ButtonSegment(value: true, icon: Icon(Icons.table_rows_outlined, size: 14), label: Text('Table')),
                  ],
                  selected: {showTable},
                  onSelectionChanged: (v) => setState(() => _preferTableView = v.first),
                ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(color: AppColors.govTeal),
                    SizedBox(height: 10),
                    Text('Loading records...', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
                  ],
                ),
              ),
            )
          else if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: Column(
                children: [
                  Icon(Icons.access_time, size: 42, color: Color(0xFFCBD5E1)),
                  SizedBox(height: 10),
                  Text('No reports compiled yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.govMuted)),
                  SizedBox(height: 4),
                  Text(
                    'Telemetry reports are compiled automatically at the end of each daily smart city monitoring shift.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            )
          else if (showTable)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                headingRowHeight: 42,
                dataRowMinHeight: 48,
                dataRowMaxHeight: 54,
                columnSpacing: 18,
                columns: const [
                  DataColumn(label: _TableHeader('#')),
                  DataColumn(label: _TableHeader('TIMESTAMP')),
                  DataColumn(label: _TableHeader('TOTAL PEOPLE')),
                  DataColumn(label: _TableHeader('UNIQUE ID')),
                  DataColumn(label: _TableHeader('MEN')),
                  DataColumn(label: _TableHeader('WOMEN')),
                  DataColumn(label: _TableHeader('UNKNOWN')),
                  DataColumn(label: _TableHeader('DENSITY')),
                  DataColumn(label: _TableHeader('RISK SCORE')),
                ],
                rows: visible.asMap().entries.map((entry) {
                  final i = entry.key;
                  final r = entry.value;
                  return DataRow(
                    cells: [
                      DataCell(Text('${i + 1}', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8), fontFamily: 'monospace'))),
                      DataCell(Text(_formatTimestamp(r.timestamp), style: const TextStyle(fontSize: 11.5, color: AppColors.govMuted, fontFamily: 'monospace'))),
                      DataCell(Text('${r.totalPeople}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace'))),
                      DataCell(Text('${r.uniquePeople}', style: const TextStyle(fontFamily: 'monospace'))),
                      DataCell(Text('${r.maleCount}', style: const TextStyle(color: Color(0xFF2563EB), fontWeight: FontWeight.w700))),
                      DataCell(Text('${r.femaleCount}', style: const TextStyle(color: Color(0xFFDB2777), fontWeight: FontWeight.w700))),
                      DataCell(Text('${r.unknownGender}', style: const TextStyle(color: AppColors.govMuted))),
                      DataCell(Text(_formatDensity(r.density), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600))),
                      DataCell(_riskBadge(r.riskScore)),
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
              itemCount: visible.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final r = visible[index];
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
                          Expanded(
                            child: Text(
                              '#${index + 1} · ${r.cameraId}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.govText, fontFamily: 'monospace'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _riskBadge(r.riskScore),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatTimestamp(r.timestamp),
                        style: const TextStyle(fontSize: 11, color: AppColors.govMuted, fontFamily: 'monospace'),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text('Total: ${r.totalPeople}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          Text('Unique: ${r.uniquePeople}', style: const TextStyle(fontSize: 12, color: AppColors.govSecondary)),
                          Text('Men: ${r.maleCount}', style: const TextStyle(fontSize: 12, color: Color(0xFF2563EB), fontWeight: FontWeight.w700)),
                          Text('Women: ${r.femaleCount}', style: const TextStyle(fontSize: 12, color: Color(0xFFDB2777), fontWeight: FontWeight.w700)),
                          Text('Unknown: ${r.unknownGender}', style: const TextStyle(fontSize: 12, color: AppColors.govMuted)),
                          Text('Density: ${_formatDensity(r.density)}', style: const TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.w600)),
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

  Widget _riskBadge(double riskScore, {String? overrideLabel}) {
    final bg = riskScore > 0.7
        ? const Color(0xFFEF4444)
        : riskScore > 0.4
            ? const Color(0xFFF97316)
            : AppColors.safeGreen;
    final border = riskScore > 0.7
        ? AppColors.critRed
        : riskScore > 0.4
            ? AppColors.busyOrange
            : AppColors.transportEmerald;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Text(
        overrideLabel ?? '${(riskScore * 100).toStringAsFixed(0)}%',
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFamily: 'monospace',
        ),
      ),
    );
  }

  InputDecoration _pwInputDeco({required String hint, Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      suffixIcon: suffix,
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

  BoxDecoration _dashboardCardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.govBorderStrong),
      boxShadow: const [
        BoxShadow(color: Color(0x060F172A), blurRadius: 4, offset: Offset(0, 2)),
      ],
    );
  }
}

class _ReportKpi {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _ReportKpi(this.label, this.value, this.icon, this.color);
}

class _ReportDoc {
  final String title;
  final String desc;
  final String ext;

  const _ReportDoc(this.title, this.desc, this.ext);
}

class _TableHeader extends StatelessWidget {
  final String text;
  const _TableHeader(this.text);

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
