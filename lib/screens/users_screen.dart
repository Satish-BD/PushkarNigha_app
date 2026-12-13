import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../models/telemetry_models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _api = ApiService();
  List<AppUser> _users = [];
  bool _loading = true;
  bool _submitting = false;
  String? _actionUserId;
  bool _showCreate = false;
  bool? _preferTableView;

  String? _bannerMessage;
  String _bannerType = 'success'; // success | error | warning

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  String? _role;
  String? _district;
  String? _ghatId;
  String? _service;

  @override
  void initState() {
    super.initState();
    _emailCtrl.addListener(_onEmailChanged);
    _fetchUsers();
  }

  @override
  void dispose() {
    _emailCtrl.removeListener(_onEmailChanged);
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  void _onEmailChanged() {
    if (mounted) setState(() {});
  }

  bool get _emailAlreadyExists {
    final entered = _emailCtrl.text.trim().toLowerCase();
    if (entered.isEmpty) return false;
    return _users.any((u) => u.email.trim().toLowerCase() == entered);
  }

  void _showNotification(String message, {String type = 'success'}) {
    if (!mounted) return;
    setState(() {
      _bannerMessage = message;
      _bannerType = type;
    });
  }

  Future<void> _fetchUsers() async {
    setState(() => _loading = true);
    try {
      final res = await _api.get('/api/users');
      if (res['users'] is List && mounted) {
        _users = (res['users'] as List)
            .whereType<Map<String, dynamic>>()
            .map(AppUser.fromJson)
            .toList();
      } else if (res['error'] != null && mounted) {
        _showNotification(res['error'].toString(), type: 'error');
      }
    } catch (_) {
      if (mounted) {
        _showNotification('Failed to fetch users. Network error.', type: 'error');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _createUser() async {
    final auth = context.read<AuthProvider>();
    final isSupervisor = auth.isSupervisor;
    final effectiveRole = isSupervisor ? 'team_lead' : _role;
    final effectiveDistrict = isSupervisor
        ? (auth.user?.assignedDistrict?.isNotEmpty == true
            ? auth.user!.assignedDistrict!
            : 'East Godavari')
        : _district;
    final effectiveGhat = (isSupervisor && auth.userGhatScope != null)
        ? auth.userGhatScope!
        : _ghatId;

    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    if (name.isEmpty || email.isEmpty) {
      _showNotification('Please enter full name and official email.', type: 'error');
      return;
    }
    if (_emailAlreadyExists) {
      _showNotification('Already email exists. Please use another email.', type: 'error');
      return;
    }
    if (effectiveRole == null || effectiveDistrict == null || effectiveGhat == null) {
      _showNotification('Please select Role, District, and Ghat.', type: 'error');
      return;
    }
    if (effectiveRole != 'admin' &&
        (effectiveGhat == 'all' || effectiveDistrict == 'All Districts')) {
      _showNotification(
        'Only System Admin has All Ghats access. Select one specific Ghat.',
        type: 'error',
      );
      return;
    }
    if (effectiveRole == 'team_lead' && (_service == null || _service!.isEmpty)) {
      _showNotification('Please select an Assigned Service for the Team Lead.', type: 'error');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await _api.post('/api/users/create', data: {
        'name': name,
        'email': email,
        'role': effectiveRole,
        'password': 'password123',
        'approved': true,
        'district': effectiveRole == 'admin' ? 'All Districts' : effectiveDistrict,
        'ghatId': effectiveRole == 'admin' ? 'all' : effectiveGhat,
        'assignedService': effectiveRole == 'team_lead' ? _service : 'all',
        'serviceCategory': effectiveRole == 'team_lead' ? _service : 'all',
      });
      if (!mounted) return;
      final ok = res['user'] != null || res['_statusCode'] == 200 || res['_statusCode'] == 201;
      if (ok && res['error'] == null) {
        final emailSent = res['emailSent'] != false;
        final tempPw = res['tempPassword']?.toString();
        _showNotification(
          res['message']?.toString() ?? 'User created successfully',
          type: emailSent ? 'success' : 'warning',
        );
        if (!emailSent && tempPw != null && tempPw.isNotEmpty) {
          await _showTempPasswordDialog(name, email, tempPw);
        }
        if (!mounted) return;
        setState(() {
          _showCreate = false;
          _nameCtrl.clear();
          _emailCtrl.clear();
          _role = null;
          _district = null;
          _ghatId = null;
          _service = null;
        });
        await _fetchUsers();
      } else {
        _showNotification(
          res['error']?.toString() ?? 'Failed to create user.',
          type: 'error',
        );
      }
    } catch (_) {
      if (mounted) {
        _showNotification('Network error occurred.', type: 'error');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showTempPasswordDialog(String name, String email, String tempPw) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('One-Time Credentials (Email Not Sent)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Share these login credentials with $name ($email):'),
            const SizedBox(height: 10),
            SelectableText(
              'Email: $email\nTemp Password: $tempPw',
              style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: tempPw));
              Navigator.pop(ctx);
            },
            child: const Text('Copy Password'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _editUser(AppUser u) async {
    final auth = context.read<AuthProvider>();
    final isSupervisor = auth.isSupervisor;
    var role = u.role.isEmpty ? 'operator' : u.role.toLowerCase();
    var district = (u.assignedDistrict == null || u.assignedDistrict!.isEmpty)
        ? 'East Godavari'
        : u.assignedDistrict!;
    var ghatId = (u.assignedGhat == null || u.assignedGhat!.isEmpty)
        ? 'ghat-pushkar'
        : u.assignedGhat!;
    var assignedService = (u.assignedService != null &&
            kServiceCategories.any((c) => c.id == u.assignedService))
        ? u.assignedService!
        : kServiceCategories.first.id;

    if (role == 'admin') {
      district = 'All Districts';
      ghatId = 'all';
    } else {
      if (district == 'All Districts' || !kDistricts.contains(district)) {
        final matched = kMonitoredGhats.where((g) => g.id == ghatId).toList();
        district = matched.isNotEmpty ? matched.first.district : kDistricts.first;
      }
      if (ghatId == 'all' || !kMonitoredGhats.any((g) => g.id == ghatId)) {
        final inDist = kMonitoredGhats.where((g) => g.district == district).toList();
        ghatId = inDist.isNotEmpty ? inDist.first.id : kMonitoredGhats.first.id;
      }
    }

    final knownRoles = {'supervisor', 'admin', 'operator', 'team_lead', 'police', 'analytics'};
    if (!knownRoles.contains(role)) {
      role = 'operator';
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final filteredGhats = (role == 'admin' || district == 'All Districts')
              ? kMonitoredGhats
              : kMonitoredGhats.where((g) => g.district == district).toList();
          final validGhatIds = <String>{
            if (role == 'admin') 'all',
            ...filteredGhats.map((g) => g.id),
          };
          if (!validGhatIds.contains(ghatId)) {
            ghatId = validGhatIds.isNotEmpty ? validGhatIds.first : kMonitoredGhats.first.id;
          }

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.govBorder),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Edit Operator Assignment',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.govText),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${u.name} (${u.email})',
                        style: const TextStyle(fontSize: 12, color: AppColors.govMuted),
                      ),
                      const SizedBox(height: 16),
                      _fieldLabel('ROLE'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        key: ValueKey('edit-role-$role'),
                        initialValue: role,
                        isExpanded: true,
                        decoration: _inputDeco(),
                        items: [
                          const DropdownMenuItem(value: 'team_lead', child: Text('Service Team Lead')),
                          if (!isSupervisor) ...[
                            const DropdownMenuItem(value: 'operator', child: Text('Command Supervisor')),
                            const DropdownMenuItem(value: 'admin', child: Text('System Admin')),
                          ],
                          if (role == 'supervisor')
                            const DropdownMenuItem(value: 'supervisor', child: Text('Command Supervisor (Legacy)')),
                          if (role == 'police')
                            const DropdownMenuItem(value: 'police', child: Text('Police Officer')),
                          if (role == 'analytics')
                            const DropdownMenuItem(value: 'analytics', child: Text('Analytics Team')),
                        ],
                        onChanged: isSupervisor
                            ? null
                            : (v) => setDialogState(() {
                                  role = v ?? role;
                                  if (role == 'admin') {
                                    district = 'All Districts';
                                    ghatId = 'all';
                                  } else {
                                    if (district == 'All Districts') district = 'East Godavari';
                                    if (ghatId == 'all') {
                                      final match = kMonitoredGhats.where((g) => g.district == district);
                                      ghatId = match.isNotEmpty ? match.first.id : 'ghat-pushkar';
                                    }
                                  }
                                }),
                      ),
                      const SizedBox(height: 12),
                      _fieldLabel('DISTRICT'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        key: ValueKey('edit-district-$district-$role'),
                        initialValue: district,
                        isExpanded: true,
                        decoration: _inputDeco(),
                        items: [
                          if (role == 'admin')
                            const DropdownMenuItem(value: 'All Districts', child: Text('All Districts')),
                          const DropdownMenuItem(value: 'East Godavari', child: Text('East Godavari')),
                          const DropdownMenuItem(value: 'West Godavari', child: Text('West Godavari')),
                          const DropdownMenuItem(value: 'Khammam', child: Text('Khammam')),
                        ],
                        onChanged: (role == 'admin' || isSupervisor)
                            ? null
                            : (v) => setDialogState(() {
                                  district = v ?? 'East Godavari';
                                  if (district == 'All Districts') {
                                    ghatId = role == 'admin' ? 'all' : kMonitoredGhats.first.id;
                                  } else {
                                    final match = kMonitoredGhats.where((g) => g.district == district);
                                    ghatId = match.isNotEmpty ? match.first.id : kMonitoredGhats.first.id;
                                  }
                                }),
                      ),
                      const SizedBox(height: 12),
                      _fieldLabel('GHAT'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        key: ValueKey('edit-ghat-$ghatId-$district-$role'),
                        initialValue: ghatId,
                        isExpanded: true,
                        decoration: _inputDeco(),
                        items: [
                          if (role == 'admin')
                            const DropdownMenuItem(value: 'all', child: Text('All Ghats')),
                          ...filteredGhats.map(
                            (g) => DropdownMenuItem(value: g.id, child: Text(g.name)),
                          ),
                        ],
                        onChanged: (role == 'admin' || (isSupervisor && auth.userGhatScope != null))
                            ? null
                            : (v) => setDialogState(() => ghatId = v ?? ghatId),
                      ),
                      if (role == 'team_lead') ...[
                        const SizedBox(height: 12),
                        _fieldLabel('ASSIGNED SERVICE'),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          key: ValueKey('edit-service-$assignedService'),
                          initialValue: assignedService,
                          isExpanded: true,
                          decoration: _inputDeco(),
                          items: kServiceCategories
                              .map((c) => DropdownMenuItem(value: c.id, child: Text(c.label)))
                              .toList(),
                          onChanged: (v) => setDialogState(() => assignedService = v ?? assignedService),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.govSecondary,
                              side: const BorderSide(color: AppColors.govBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('Cancel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.govGreen,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: () async {
                              setState(() => _actionUserId = u.id);
                              try {
                                final r = await _api.patch('/api/users/${u.id}', data: {
                                  'role': role,
                                  'assignedDistrict': role == 'admin' ? 'All Districts' : district,
                                  'assignedGhat': role == 'admin' ? 'all' : ghatId,
                                  'assignedService': role == 'team_lead' ? assignedService : 'all',
                                });
                                if (dialogContext.mounted) Navigator.pop(dialogContext);
                                if (!mounted) return;
                                final ok = r['user'] != null || (r['_statusCode'] == 200 && r['error'] == null);
                                _showNotification(
                                  ok
                                      ? (r['message']?.toString() ?? 'Operator assignment updated.')
                                      : (r['error']?.toString() ?? 'Failed to update operator.'),
                                  type: ok ? 'success' : 'error',
                                );
                                await _fetchUsers();
                              } catch (_) {
                                if (dialogContext.mounted) Navigator.pop(dialogContext);
                                if (mounted) _showNotification('Network error occurred.', type: 'error');
                              } finally {
                                if (mounted) setState(() => _actionUserId = null);
                              }
                            },
                            child: const Text('Save Changes', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmAndDelete(AppUser u) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Operator Account?'),
        content: Text('Permanently remove ${u.name} (${u.email}) from Pushkara Nigha ICCC?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.critRed, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete User'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _action('/api/users/${u.id}', 'DELETE', {}, 'Delete', userId: u.id, refetch: true);
    }
  }

  Future<void> _action(
    String endpoint,
    String method,
    Map<String, dynamic> body,
    String label, {
    required String userId,
    bool refetch = false,
  }) async {
    setState(() => _actionUserId = userId);
    _showNotification('Processing $label...', type: 'success');
    try {
      Map<String, dynamic> res;
      if (method == 'PATCH') {
        res = await _api.patch(endpoint, data: body);
      } else if (method == 'DELETE') {
        res = await _api.delete(endpoint);
      } else {
        res = await _api.post(endpoint, data: body);
      }
      if (!mounted) return;
      final statusCode = (res['_statusCode'] as num?)?.toInt() ?? 200;
      final ok = statusCode >= 200 && statusCode < 300 && res['error'] == null;
      _showNotification(
        ok
            ? (res['message']?.toString() ?? 'Action $label successful.')
            : (res['error']?.toString() ?? 'Failed to perform $label.'),
        type: ok ? (res['emailSent'] == false ? 'warning' : 'success') : 'error',
      );
      if (ok && res['emailSent'] == false && res['tempPassword'] != null) {
        final tempPw = res['tempPassword'].toString();
        if (tempPw.isNotEmpty) {
          await _showTempPasswordDialog('User', label, tempPw);
        }
      }
      if (ok && refetch) {
        await _fetchUsers();
      }
    } catch (_) {
      if (mounted) _showNotification('Network error occurred.', type: 'error');
    } finally {
      if (mounted) setState(() => _actionUserId = null);
    }
  }

  String _lastLoginLabel(String? value) {
    if (value == null || value.isEmpty) return 'Never';
    final d = DateTime.tryParse(value);
    return d == null ? value : DateFormat('dd MMM, hh:mm a').format(d.toLocal());
  }

  String _ghatNameById(String? ghatId, String role) {
    if (role.toLowerCase() == 'admin' || ghatId == null || ghatId.isEmpty || ghatId == 'all') {
      return 'All Ghats';
    }
    for (final g in kMonitoredGhats) {
      if (g.id == ghatId) return g.name;
    }
    return ghatId;
  }

  @override
  Widget build(BuildContext context) {
    final admins = _users.where((u) => u.isAdmin).length;
    final activeCount = _users.where((u) => u.approved).length;
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;
    final showTable = _preferTableView ?? isWide;

    return RefreshIndicator(
      onRefresh: _fetchUsers,
      child: ListView(
        padding: EdgeInsets.all(isWide ? 24 : 16),
        children: [
          _buildHeaderCard(isWide),
          if (_bannerMessage != null) ...[
            const SizedBox(height: 14),
            _buildNotificationBanner(),
          ],
          const SizedBox(height: 16),
          _buildKpiGrid(activeCount, admins, width),
          if (_showCreate) ...[
            const SizedBox(height: 16),
            _buildCreateFormCard(width),
          ],
          const SizedBox(height: 16),
          _buildOperatorsCard(showTable, isWide),
        ],
      ),
    );
  }

  String _serviceLabel(String? svc) {
    if (svc == null || svc.isEmpty || svc == 'all') return 'All Services';
    return kServiceCategories
            .where((c) => c.id == svc)
            .map((c) => c.shortLabel)
            .firstOrNull ??
        svc;
  }

  Widget _buildHeaderCard(bool isWide) {
    final isSupervisor = context.watch<AuthProvider>().isSupervisor;
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isSupervisor ? 'GHAT TEAM LEAD MANAGEMENT' : 'COMMAND SUPERVISOR MANAGEMENT',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.govGreen,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          isSupervisor ? 'Field Team Leads & Service Coverage' : 'User Management & Access Control',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.govText,
            letterSpacing: -0.4,
          ),
        ),
      ],
    );

    final addButton = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppColors.govGreen, AppColors.govTeal]),
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: AppColors.govTeal.withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: InkWell(
          onTap: () => setState(() => _showCreate = !_showCreate),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_showCreate ? Icons.close : Icons.person_add_alt_1, size: 16, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  _showCreate ? 'Close Form' : (isSupervisor ? 'Add Team Lead' : 'Add User'),
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 22 : 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorder),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      child: isWide
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: 12),
                addButton,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleBlock,
                const SizedBox(height: 12),
                addButton,
              ],
            ),
    );
  }

  Widget _buildNotificationBanner() {
    final isSuccess = _bannerType == 'success';
    final isWarning = _bannerType == 'warning';
    final bg = isSuccess
        ? const Color(0xFFF0FDF4)
        : isWarning
            ? const Color(0xFFFEFCE8)
            : const Color(0xFFFEF2F2);
    final border = isSuccess
        ? const Color(0xFFBBF7D0)
        : isWarning
            ? const Color(0xFFFEF08A)
            : const Color(0xFFFECACA);
    final fg = isSuccess
        ? const Color(0xFF15803D)
        : isWarning
            ? const Color(0xFFA16207)
            : const Color(0xFFB91C1C);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(isSuccess ? Icons.check_circle_outline : Icons.error_outline, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _bannerMessage!,
              style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => setState(() => _bannerMessage = null),
            icon: Icon(Icons.close, size: 16, color: fg),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid(int activeCount, int admins, double width) {
    final items = [
      _KpiItem('Total Operators', '${_users.length}', Icons.people_outline, AppColors.govGreen),
      _KpiItem('Active Sessions', '$activeCount', Icons.check_circle_outline, AppColors.transportEmerald),
      _KpiItem('Admin Accounts', '$admins', Icons.shield_outlined, AppColors.govTeal),
    ];

    if (width >= 640) {
      return Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: _kpiCard(items[i])),
          ],
        ],
      );
    }

    return Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _kpiCard(items[i]),
        ],
      ],
    );
  }

  Widget _kpiCard(_KpiItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: _dashboardCardDecoration(),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, size: 20, color: item.color),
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
                    fontSize: 23,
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

  Widget _buildCreateFormCard(double width) {
    final auth = context.watch<AuthProvider>();
    final isSupervisor = auth.isSupervisor;
    final twoCol = width >= 640;

    final nameField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('FULL NAME'),
        const SizedBox(height: 6),
        TextField(
          controller: _nameCtrl,
          decoration: _inputDeco(hint: isSupervisor ? 'Team Lead name' : 'Operator name'),
        ),
      ],
    );

    final emailField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('EMAIL'),
        const SizedBox(height: 6),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: _inputDeco(
            hint: 'operator@iccc.gov.in',
            borderColor: _emailAlreadyExists ? AppColors.critRed : null,
          ),
        ),
        if (_emailAlreadyExists)
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Row(
              children: [
                Icon(Icons.error_outline, size: 14, color: AppColors.critRed),
                SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Already email exists',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.critRed),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    final validRoles = {'operator', 'team_lead', 'admin', 'supervisor'};
    final safeRole = isSupervisor
        ? 'team_lead'
        : (validRoles.contains(_role) ? _role : null);
    final validDistricts = safeRole == 'admin'
        ? {'All Districts', ...kDistricts}
        : kDistricts.toSet();
    final supDistrict = auth.user?.assignedDistrict;
    final safeDistrict = isSupervisor
        ? (validDistricts.contains(supDistrict) ? supDistrict : kDistricts.first)
        : (validDistricts.contains(_district) ? _district : null);
    final availableGhats = (safeDistrict == null || safeDistrict == 'All Districts')
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.district == safeDistrict).toList();
    final ghatItems = <DropdownMenuItem<String>>[
      if (safeRole == 'admin')
        const DropdownMenuItem(value: 'all', child: Text('All Ghats')),
      ...availableGhats.map(
        (g) => DropdownMenuItem(value: g.id, child: Text(g.name)),
      ),
    ];
    final validGhatIds = ghatItems.map((e) => e.value).whereType<String>().toSet();
    final rawGhat = (isSupervisor && auth.userGhatScope != null) ? auth.userGhatScope : _ghatId;
    final safeGhatId = validGhatIds.contains(rawGhat) ? rawGhat : null;
    final safeService = kServiceCategories.any((c) => c.id == _service) ? _service : null;

    final roleField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('ROLE'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: ValueKey('create-role-$safeRole'),
          initialValue: safeRole,
          isExpanded: true,
          hint: const Text('Select Option', style: TextStyle(fontSize: 13)),
          decoration: _inputDeco(),
          items: const [
            DropdownMenuItem(value: 'team_lead', child: Text('Service Team Lead')),
            DropdownMenuItem(value: 'operator', child: Text('Command Supervisor')),
            DropdownMenuItem(value: 'admin', child: Text('System Admin')),
          ],
          onChanged: isSupervisor
              ? null
              : (v) {
                  if (v == null) return;
                  setState(() {
                    _role = v;
                    if (v == 'admin') {
                      _district = 'All Districts';
                      _ghatId = 'all';
                      _service = null;
                    } else {
                      if (_district == 'All Districts') _district = null;
                      if (_ghatId == 'all') _ghatId = null;
                      if (v != 'team_lead') _service = null;
                    }
                  });
                },
        ),
      ],
    );

    final districtField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('DISTRICT'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: ValueKey('create-district-$safeDistrict-$safeRole'),
          initialValue: safeDistrict,
          isExpanded: true,
          hint: const Text('Select Option', style: TextStyle(fontSize: 13)),
          decoration: _inputDeco(),
          items: [
            if (safeRole == 'admin')
              const DropdownMenuItem(value: 'All Districts', child: Text('All Districts')),
            const DropdownMenuItem(value: 'East Godavari', child: Text('East Godavari')),
            const DropdownMenuItem(value: 'West Godavari', child: Text('West Godavari')),
            const DropdownMenuItem(value: 'Khammam', child: Text('Khammam')),
          ],
          onChanged: (safeRole == 'admin' || isSupervisor)
              ? null
              : (v) => setState(() {
                    _district = v;
                    _ghatId = safeRole == 'admin' ? 'all' : null;
                  }),
        ),
      ],
    );

    final ghatField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('GHAT'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: ValueKey('create-ghat-$safeGhatId-$safeDistrict-$safeRole'),
          initialValue: safeGhatId,
          isExpanded: true,
          hint: const Text('Select Option', style: TextStyle(fontSize: 13)),
          decoration: _inputDeco(),
          items: ghatItems,
          onChanged: (safeRole == 'admin' || safeDistrict == null || (isSupervisor && auth.userGhatScope != null))
              ? null
              : (v) => setState(() => _ghatId = v),
        ),
      ],
    );

    final serviceField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('ASSIGNED SERVICE'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: ValueKey('create-service-$safeService'),
          initialValue: safeService,
          isExpanded: true,
          hint: const Text('Select Service Category', style: TextStyle(fontSize: 13)),
          decoration: _inputDeco(),
          items: kServiceCategories
              .map((c) => DropdownMenuItem(value: c.id, child: Text(c.label)))
              .toList(),
          onChanged: (v) => setState(() => _service = v),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isSupervisor ? 'Add Ghat Service Team Lead' : 'Add New Operator',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.govText),
          ),
          const SizedBox(height: 14),
          if (twoCol) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: nameField),
                const SizedBox(width: 14),
                Expanded(child: emailField),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: roleField),
                const SizedBox(width: 14),
                Expanded(child: districtField),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: ghatField),
                const SizedBox(width: 14),
                Expanded(child: safeRole == 'team_lead' ? serviceField : const SizedBox.shrink()),
              ],
            ),
          ] else ...[
            nameField,
            const SizedBox(height: 12),
            emailField,
            const SizedBox(height: 12),
            roleField,
            const SizedBox(height: 12),
            districtField,
            const SizedBox(height: 12),
            ghatField,
            if (safeRole == 'team_lead') ...[
              const SizedBox(height: 12),
              serviceField,
            ],
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.govGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: (_submitting || _emailAlreadyExists) ? null : _createUser,
                child: Text(
                  _submitting ? 'Adding...' : (isSupervisor ? 'Add Team Lead' : 'Add Operator'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.govSecondary,
                  side: const BorderSide(color: AppColors.govBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _submitting ? null : () => setState(() => _showCreate = false),
                child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOperatorsCard(bool showTable, bool isWide) {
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
                        'Registered Operators',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.govText),
                        overflow: TextOverflow.ellipsis,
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
                        '${_users.length}',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.govTeal),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Refresh Users',
                      visualDensity: VisualDensity.compact,
                      onPressed: _fetchUsers,
                      icon: const Icon(Icons.refresh, size: 18, color: AppColors.govTeal),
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
              child: Center(child: CircularProgressIndicator(color: AppColors.govTeal)),
            )
          else if (_users.isEmpty)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Column(
                children: [
                  Icon(Icons.people_outline, size: 38, color: Color(0xFFCBD5E1)),
                  SizedBox(height: 8),
                  Text('No operators found.', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.govMuted)),
                ],
              ),
            )
          else if (showTable)
            _buildSurveillanceTable()
          else
            _buildMobileCards(),
        ],
      ),
    );
  }

  Widget _buildSurveillanceTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
        headingRowHeight: 42,
        dataRowMinHeight: 54,
        dataRowMaxHeight: 62,
        dividerThickness: 1,
        columnSpacing: 20,
        columns: const [
          DataColumn(label: _TableHeader('#')),
          DataColumn(label: _TableHeader('NAME')),
          DataColumn(label: _TableHeader('EMAIL')),
          DataColumn(label: _TableHeader('ROLE')),
          DataColumn(label: _TableHeader('SERVICE')),
          DataColumn(label: _TableHeader('DISTRICT')),
          DataColumn(label: _TableHeader('GHAT')),
          DataColumn(label: _TableHeader('STATUS')),
          DataColumn(label: _TableHeader('LAST LOGIN')),
          DataColumn(label: _TableHeader('ACTIONS')),
        ],
        rows: _users.asMap().entries.map((entry) {
          final idx = entry.key;
          final u = entry.value;
          final busy = _actionUserId == u.id;
          return DataRow(
            cells: [
              DataCell(
                Text(
                  '${idx + 1}'.padLeft(2, '0'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              DataCell(
                Text(
                  u.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.govText, fontSize: 13),
                ),
              ),
              DataCell(
                Text(
                  u.email,
                  style: const TextStyle(fontSize: 12, color: AppColors.govMuted, fontFamily: 'monospace'),
                ),
              ),
              DataCell(_roleBadge(u.role)),
              DataCell(
                Text(
                  u.isTeamLead ? _serviceLabel(u.assignedService) : 'All',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.govSecondary),
                ),
              ),
              DataCell(
                Text(
                  u.assignedDistrict ?? 'All Districts',
                  style: const TextStyle(fontSize: 12, color: AppColors.govSecondary),
                ),
              ),
              DataCell(
                Text(
                  _ghatNameById(u.assignedGhat, u.role),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.govText),
                ),
              ),
              DataCell(_statusPill(u.approved)),
              DataCell(
                Text(
                  _lastLoginLabel(u.lastLogin),
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontFamily: 'monospace'),
                ),
              ),
              DataCell(
                busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.govTeal),
                      )
                    : _actionsMenu(u),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMobileCards() {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      itemCount: _users.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final u = _users[index];
        final busy = _actionUserId == u.id;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.govBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.govGreen.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${index + 1}'.padLeft(2, '0'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govGreen,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.govText)),
                        const SizedBox(height: 2),
                        Text(
                          u.email,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.govMuted, fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.all(6),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.govTeal),
                      ),
                    )
                  else
                    _actionsMenu(u),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _roleBadge(u.role),
                  _statusPill(u.approved),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppColors.govBorder),
                    ),
                    child: Text(
                      '${u.assignedDistrict ?? 'All Districts'} · ${_ghatNameById(u.assignedGhat, u.role)}${u.isTeamLead ? ' · ${_serviceLabel(u.assignedService)}' : ''}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.govSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 12, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Last login: ${_lastLoginLabel(u.lastLogin)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontFamily: 'monospace'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _actionsMenu(AppUser u) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 18, color: AppColors.govMuted),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      onSelected: (val) {
        if (val == 'edit') {
          _editUser(u);
        } else if (val == 'resend') {
          _action('/api/users/resend-credentials', 'POST', {'userId': u.id}, 'resend', userId: u.id);
        } else if (val == 'reset') {
          _action('/api/users/reset-password', 'POST', {'userId': u.id}, 'reset', userId: u.id);
        } else if (val == 'toggle') {
          _action(
            u.approved ? '/api/users/disable' : '/api/users/enable',
            'PATCH',
            {'userId': u.id},
            u.approved ? 'disable' : 'enable',
            userId: u.id,
            refetch: true,
          );
        } else if (val == 'delete') {
          _confirmAndDelete(u);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              Icon(Icons.edit_location_alt_outlined, size: 15, color: AppColors.govSecondary),
              SizedBox(width: 8),
              Text('Edit Ghat / Role', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'resend',
          child: Row(
            children: [
              Icon(Icons.mark_email_read_outlined, size: 15, color: AppColors.govSecondary),
              SizedBox(width: 8),
              Text('Resend Credentials', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'reset',
          child: Row(
            children: [
              Icon(Icons.lock_reset, size: 15, color: AppColors.govSecondary),
              SizedBox(width: 8),
              Text('Reset Password', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'toggle',
          child: Row(
            children: [
              Icon(
                u.approved ? Icons.block : Icons.check_circle_outline,
                size: 15,
                color: u.approved ? AppColors.warnOrange : AppColors.transportEmerald,
              ),
              const SizedBox(width: 8),
              Text(
                u.approved ? 'Disable User' : 'Enable User',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: u.approved ? AppColors.warnOrange : AppColors.transportEmerald,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 15, color: AppColors.critRed),
              SizedBox(width: 8),
              Text(
                'Delete User',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.critRed),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roleBadge(String role) {
    final lower = role.toLowerCase();
    final isAdmin = lower == 'admin';
    final isTeamLead = lower == 'team_lead';
    final bg = isAdmin
        ? const Color(0xFFF97316)
        : isTeamLead
            ? AppColors.indigoOperator
            : AppColors.safeGreen;
    final border = isAdmin
        ? AppColors.busyOrange
        : isTeamLead
            ? AppColors.indigoOperator
            : AppColors.transportEmerald;
    final label = isAdmin
        ? 'ADMIN'
        : isTeamLead
            ? 'TEAM LEAD'
            : (lower == 'supervisor' || lower == 'operator')
                ? 'SUPERVISOR'
                : role.toUpperCase();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAdmin
                ? Icons.shield_outlined
                : isTeamLead
                    ? Icons.engineering_outlined
                    : Icons.visibility_outlined,
            size: 11,
            color: Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFF0FDF4) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_circle_outline : Icons.access_time,
            size: 11,
            color: active ? const Color(0xFF15803D) : const Color(0xFF94A3B8),
          ),
          const SizedBox(width: 4),
          Text(
            active ? 'Active' : 'Inactive',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: active ? const Color(0xFF15803D) : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: AppColors.govMuted,
        letterSpacing: 0.7,
      ),
    );
  }

  InputDecoration _inputDeco({String? hint, Color? borderColor}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: borderColor ?? AppColors.govBorder),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: borderColor ?? AppColors.govTeal, width: 1.5),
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

class _KpiItem {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _KpiItem(this.label, this.value, this.icon, this.color);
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
