import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/service_location_map.dart';

const Color _kRose = Color(0xFFDB2777);
const Color _kRoseSoft = Color(0xFFFDF2F8);
const Color _kRoseBorder = Color(0xFFFBCFE8);

const List<String> _kRequestTypes = [
  'Cleaning Needed',
  'Drinking Water / Supplies Low',
  'Women Attendant Requested',
  'AC / Fan / Lighting Issue',
  'Room Full / Waiting',
];

const List<String> _kDefaultAmenities = [
  'Private Curtains',
  'Diaper Table',
  'Drinking Water',
  'Women Attendant',
];

class FeedingRoomsScreen extends StatefulWidget {
  final List<ServiceItem> items;
  final VoidCallback onRefresh;
  final String? initialGhat;

  const FeedingRoomsScreen({
    super.key,
    required this.items,
    required this.onRefresh,
    this.initialGhat,
  });

  @override
  State<FeedingRoomsScreen> createState() => _FeedingRoomsScreenState();
}

class _FeedingRoomsScreenState extends State<FeedingRoomsScreen> {
  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late List<ServiceItem> _localItems;
  String _tabFilter = 'all'; // all | ready | attention | requests | resolved
  late String _ghatFilter;
  bool _showAddForm = false;
  bool _submitting = false;

  String _formRequestType = _kRequestTypes.first;
  String _formPriority = 'high';
  late String _formGhatId;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _localItems = List<ServiceItem>.from(widget.items);
    _ghatFilter = widget.initialGhat ?? 'all';
    _formGhatId = (widget.initialGhat != null && widget.initialGhat != 'all')
        ? widget.initialGhat!
        : kMonitoredGhats.first.id;
  }

  @override
  void didUpdateWidget(covariant FeedingRoomsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items != oldWidget.items) {
      _localItems = List<ServiceItem>.from(widget.items);
    }
    if (widget.initialGhat != oldWidget.initialGhat && widget.initialGhat != null) {
      _ghatFilter = widget.initialGhat!;
      if (widget.initialGhat != 'all') {
        _formGhatId = widget.initialGhat!;
      }
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _contactCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  bool _isPilgrimRequest(ServiceItem item) =>
      item.source?.toLowerCase() == 'pilgrim' ||
      item.metricLabel.toLowerCase().contains('pilgrim');

  Future<void> _callHelpline(String rawPhone) async {
    final ok = await LocationService.openPhoneDialer(rawPhone);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Helpline: $rawPhone')),
      );
    }
  }

  Future<void> _submitRequest(String? scope, bool isUserPortal) async {
    final notes = _notesCtrl.text.trim();
    if (_formRequestType.isEmpty) {
      setState(() => _formError = 'Please select a request type.');
      return;
    }
    setState(() {
      _formError = null;
      _submitting = true;
    });

    final targetGhatId = scope ?? _formGhatId;
    final ghat = kMonitoredGhats.firstWhere(
      (g) => g.id == targetGhatId,
      orElse: () => kMonitoredGhats.first,
    );
    final auth = context.read<AuthProvider>();
    final newId = 'FDR-${100 + (DateTime.now().millisecondsSinceEpoch % 899)}';
    final contact = _contactCtrl.text.trim().isEmpty
        ? '+91 181 / ICCC'
        : _contactCtrl.text.trim();

    final newMap = <String, dynamic>{
      'id': newId,
      'category': 'feeding-rooms',
      'title': '${ghat.name} · $_formRequestType',
      'ghatId': ghat.id,
      'ghatName': ghat.name,
      'district': ghat.district,
      'status': _formPriority == 'urgent' ? 'critical' : 'attention',
      'priority': _formPriority,
      'metricLabel': isUserPortal ? 'Pilgrim Request' : 'Room Status',
      'metricValue': _formRequestType,
      'assignedUnit': 'WCD Women & Child Desk',
      'contact': contact,
      'updatedAt': 'Just Now',
      'notes': notes.isEmpty
          ? 'Assistance requested at ${ghat.name} Mother & Baby Feeding Room.'
          : notes,
      if (isUserPortal) 'source': 'pilgrim',
      if (isUserPortal && auth.user?.name != null)
        'reportedByName': auth.user!.name,
      if (isUserPortal && auth.user?.email != null)
        'reportedByEmail': auth.user!.email,
    };

    final created = ServiceItem.fromJson(newMap);
    setState(() {
      _localItems = [created, ..._localItems];
      _contactCtrl.clear();
      _notesCtrl.clear();
      _formPriority = 'high';
      _formRequestType = _kRequestTypes.first;
      _showAddForm = false;
    });

    try {
      await _api.post('/api/services', data: {'item': newMap});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.govGreen,
            content: Text(
              isUserPortal
                  ? 'Request sent to ${ghat.name} women attendant & supervisor desk.'
                  : 'Feeding room alert $newId logged.',
            ),
          ),
        );
      }
      widget.onRefresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.warnOrange,
            content: Text('Saved locally. Will sync when online.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _updateStatus(ServiceItem item, String nextStatus) async {
    if (item.status == 'resolved' || item.statusLocked) return;
    setState(() {
      _localItems = _localItems.map((e) {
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
      await _api.patch('/api/services', data: {
        'id': item.id,
        'status': nextStatus,
      });
      widget.onRefresh();
    } catch (_) {}
  }

  ({String label, Color fg, Color bg, Color border}) _statusStyle(
    String status, {
    required bool isUserPortal,
  }) {
    switch (status) {
      case 'operational':
        return (
          label: isUserPortal ? 'OPEN & READY' : 'OPERATIONAL',
          fg: const Color(0xFF047857),
          bg: const Color(0xFFECFDF5),
          border: const Color(0xFFA7F3D0),
        );
      case 'critical':
        return (
          label: isUserPortal ? 'URGENT HELP' : 'URGENT',
          fg: const Color(0xFFB91C1C),
          bg: const Color(0xFFFEF2F2),
          border: const Color(0xFFFECACA),
        );
      case 'resolved':
        return (
          label: 'RESOLVED',
          fg: const Color(0xFF475569),
          bg: const Color(0xFFF1F5F9),
          border: const Color(0xFFCBD5E1),
        );
      default:
        return (
          label: isUserPortal ? 'CLEANING / REQUEST' : 'NEEDS ACTION',
          fg: const Color(0xFFB45309),
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isAdmin = false;
    bool isUserPortal = true;
    String? scope;
    try {
      final auth = context.watch<AuthProvider>();
      isAdmin = auth.isAdmin;
      isUserPortal = auth.isPilgrim;
      scope = auth.userGhatScope;
    } catch (_) {}

    final canBrowseAllGhats = isAdmin || isUserPortal;
    final effectiveGhat = scope ?? _ghatFilter;

    final allScoped = _localItems.where((e) {
      if (e.category != 'feeding-rooms') return false;
      if (effectiveGhat != 'all' && e.ghatId != effectiveGhat) return false;
      return true;
    }).toList();

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = allScoped.where((e) {
      if (_tabFilter == 'ready' && e.status != 'operational') return false;
      if (_tabFilter == 'attention' &&
          e.status != 'attention' &&
          e.status != 'critical') {
        return false;
      }
      if (_tabFilter == 'requests' && !_isPilgrimRequest(e)) return false;
      if (_tabFilter == 'resolved' && e.status != 'resolved') return false;

      if (q.isNotEmpty) {
        final haystack =
            '${e.id} ${e.title} ${e.ghatName} ${e.district} ${e.assignedUnit} ${e.notes} ${e.metricValue}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    final readyCount =
        allScoped.where((i) => i.status == 'operational').length;
    final needsActionCount = allScoped
        .where((i) => i.status == 'attention' || i.status == 'critical')
        .length;
    final requestCount = allScoped.where(_isPilgrimRequest).length;
    final resolvedCount = allScoped.where((i) => i.status == 'resolved').length;
    final ghatDeskCount = canBrowseAllGhats
        ? (effectiveGhat == 'all' ? kMonitoredGhats.length : 1)
        : 1;

    return RefreshIndicator(
      onRefresh: () async => widget.onRefresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.govBorderStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ServiceLocationMap(
                  category: 'feeding-rooms',
                  selectedGhat: effectiveGhat,
                ),
                const SizedBox(height: 14),
                _header(isUserPortal),
                if (_showAddForm) ...[
                  const SizedBox(height: 12),
                  _inlineRequestForm(canBrowseAllGhats, scope, isUserPortal),
                ],
                const SizedBox(height: 14),
                _summaryStrip(
                  totalRooms: allScoped.length,
                  readyCount: readyCount,
                  needsActionCount: needsActionCount,
                  attendantDesks: ghatDeskCount,
                ),
                const SizedBox(height: 14),
                _privacyNotice(),
                const SizedBox(height: 14),
                _filterTabs(
                  all: allScoped.length,
                  ready: readyCount,
                  attention: needsActionCount,
                  requests: requestCount,
                  resolved: resolvedCount,
                ),
                const SizedBox(height: 12),
                _filterBar(canBrowseAllGhats, effectiveGhat),
                const SizedBox(height: 14),
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.govBorderStrong),
                    ),
                    child: const Text(
                      'No feeding rooms or requests match the current filter.',
                      style: TextStyle(fontSize: 12, color: AppColors.govMuted),
                    ),
                  )
                else
                  _buildCardsGrid(filtered, isUserPortal: isUserPortal),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(bool isUserPortal) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 540;
        final titleCol = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.child_care_outlined, color: _kRose, size: 20),
                const Text(
                  'Mother & Baby Feeding Rooms',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: _kRoseSoft,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _kRoseBorder),
                  ),
                  child: Text(
                    isUserPortal ? '24×7 PRIVATE & SAFE' : 'LIVE SYNC',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: _kRose,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            const Text(
              'Private curtained nursing cabins, diaper-changing tables, filtered drinking water, and women attendants at every monitored ghat.',
              style: TextStyle(fontSize: 11.5, color: AppColors.govMuted),
            ),
          ],
        );

        final ctaButton = ElevatedButton.icon(
          onPressed: () => setState(() => _showAddForm = !_showAddForm),
          style: ElevatedButton.styleFrom(
            backgroundColor: _kRose,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          icon: Icon(_showAddForm ? Icons.close : Icons.support_agent, size: 15),
          label: Text(
            _showAddForm ? 'Close Form' : 'Request Assistance',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        );

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleCol,
              const SizedBox(height: 10),
              ctaButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: titleCol),
            const SizedBox(width: 10),
            ctaButton,
          ],
        );
      },
    );
  }

  Widget _inlineRequestForm(bool canSelectGhat, String? scope, bool isUserPortal) {
    final ghatOptions = canSelectGhat
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.id == scope).toList();
    final safeGhat = ghatOptions.any((g) => g.id == _formGhatId)
        ? _formGhatId
        : (ghatOptions.isNotEmpty ? ghatOptions.first.id : kMonitoredGhats.first.id);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kRoseSoft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kRoseBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.child_care_outlined, size: 16, color: _kRose),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isUserPortal
                      ? 'Request Feeding Room Assistance (No Photo Required)'
                      : 'Log Feeding Room Maintenance / Alert',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Your request alerts the Women Attendant desk and Ghat Supervisor immediately. For mother & infant privacy, camera/photo upload is disabled.',
            style: TextStyle(fontSize: 10.5, color: AppColors.govMuted),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('fdr-req-type-$_formRequestType'),
            initialValue: _formRequestType,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Request Type',
              isDense: true,
              filled: true,
              fillColor: Colors.white,
            ),
            items: _kRequestTypes
                .map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) => setState(() => _formRequestType = v ?? _kRequestTypes.first),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              final ghatField = DropdownButtonFormField<String>(
                key: ValueKey('fdr-ghat-$safeGhat-$canSelectGhat'),
                initialValue: safeGhat,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Target Ghat',
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                ),
                items: ghatOptions
                    .map((g) => DropdownMenuItem(
                          value: g.id,
                          child: Text('${g.name} (${g.district})', overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: canSelectGhat
                    ? (v) => setState(() => _formGhatId = v ?? safeGhat)
                    : null,
              );
              final priorityField = DropdownButtonFormField<String>(
                key: ValueKey('fdr-priority-$_formPriority'),
                initialValue: _formPriority,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Urgency',
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                ),
                items: const [
                  DropdownMenuItem(value: 'medium', child: Text('Normal')),
                  DropdownMenuItem(value: 'high', child: Text('High')),
                  DropdownMenuItem(value: 'urgent', child: Text('Urgent (Alert Now)')),
                ],
                onChanged: (v) => setState(() => _formPriority = v ?? 'high'),
              );
              if (c.maxWidth >= 500) {
                return Row(
                  children: [
                    Expanded(child: ghatField),
                    const SizedBox(width: 10),
                    Expanded(child: priorityField),
                  ],
                );
              }
              return Column(
                children: [
                  ghatField,
                  const SizedBox(height: 10),
                  priorityField,
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _contactCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Callback Phone (Optional)',
              hintText: 'e.g., +91 98480 12345',
              isDense: true,
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Landmark / Details (Optional)',
              hintText: 'e.g., Cabin #2 needs fresh water or fan check',
              isDense: true,
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          if (_formError != null) ...[
            const SizedBox(height: 8),
            Text(
              _formError!,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.critRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _submitting ? null : () => setState(() => _showAddForm = false),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _submitting ? null : () => _submitRequest(scope, isUserPortal),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kRose,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                icon: const Icon(Icons.send_rounded, size: 15),
                label: Text(
                  _submitting
                      ? 'Sending...'
                      : (isUserPortal ? 'Submit Request' : 'Dispatch & Log'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryStrip({
    required int totalRooms,
    required int readyCount,
    required int needsActionCount,
    required int attendantDesks,
  }) {
    final specs = [
      ('Total Entries', '$totalRooms', 'Rooms & active logs', Icons.meeting_room_outlined, _kRose),
      ('Open & Ready', '$readyCount', 'Private booths ready', Icons.check_circle_outline, AppColors.safeGreen),
      ('Needs Action', '$needsActionCount', 'Cleaning / requests', Icons.cleaning_services_outlined, AppColors.warnOrange),
      ('Women Staff', '$attendantDesks', '24×7 ghat desks', Icons.shield_outlined, AppColors.govTeal),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 700 ? 4 : 2;
        const spacing = 10.0;
        final w = ((c.maxWidth - spacing * (cols - 1) - 0.5) / cols).floorToDouble();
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
                              fontSize: 10.5,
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
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppColors.govText,
                      ),
                    ),
                    Text(
                      s.$3,
                      style: const TextStyle(fontSize: 9.5, color: AppColors.govSubtle),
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

  Widget _privacyNotice() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _kRoseSoft,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: _kRoseBorder),
      ),
      child: const Row(
        children: [
          Icon(Icons.lock_outline, size: 16, color: _kRose),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Privacy Protected: Feeding rooms have no cameras or photo uploads. Women attendants are on duty 24×7. Emergency helpline: +91 181.',
              style: TextStyle(fontSize: 10.5, color: Color(0xFF9D174D), fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterTabs({
    required int all,
    required int ready,
    required int attention,
    required int requests,
    required int resolved,
  }) {
    final tabs = [
      ('all', 'All ($all)'),
      ('ready', 'Open & Ready ($ready)'),
      ('attention', 'Needs Action ($attention)'),
      ('requests', 'Pilgrim Requests ($requests)'),
      ('resolved', 'Resolved ($resolved)'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((t) {
          final active = _tabFilter == t.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: active ? _kRose : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: () => setState(() => _tabFilter = t.$1),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
                  child: Text(
                    t.$2,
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
        }).toList(),
      ),
    );
  }

  Widget _filterBar(bool canBrowseAllGhats, String effectiveGhat) {
    final ghatOptions = canBrowseAllGhats
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.id == effectiveGhat).toList();
    final safeGhat = (canBrowseAllGhats && effectiveGhat == 'all') ||
            ghatOptions.any((g) => g.id == effectiveGhat)
        ? effectiveGhat
        : (ghatOptions.isNotEmpty ? ghatOptions.first.id : 'all');

    return LayoutBuilder(
      builder: (context, c) {
        final searchBox = TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search ghat, cabin, request, or attendant...',
            prefixIcon: Icon(Icons.search, size: 17),
            isDense: true,
          ),
        );
        final ghatBox = DropdownButtonFormField<String>(
          key: ValueKey('fdr-filter-$safeGhat-$canBrowseAllGhats'),
          initialValue: safeGhat,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Ghat',
            prefixIcon: Icon(Icons.place_outlined, size: 16),
            isDense: true,
          ),
          items: [
            if (canBrowseAllGhats)
              const DropdownMenuItem(value: 'all', child: Text('All 12 Monitored Ghats')),
            ...ghatOptions.map(
              (g) => DropdownMenuItem(value: g.id, child: Text(g.name, overflow: TextOverflow.ellipsis)),
            ),
          ],
          onChanged: canBrowseAllGhats
              ? (v) => setState(() => _ghatFilter = v ?? 'all')
              : null,
        );

        if (c.maxWidth >= 600) {
          return Row(
            children: [
              Expanded(flex: 3, child: searchBox),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: ghatBox),
            ],
          );
        }
        return Column(
          children: [
            searchBox,
            const SizedBox(height: 10),
            ghatBox,
          ],
        );
      },
    );
  }

  Widget _buildCardsGrid(List<ServiceItem> items, {required bool isUserPortal}) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 1040 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
        const spacing = 12.0;
        final w = ((c.maxWidth - spacing * (cols - 1) - 0.5) / cols).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map((item) => SizedBox(
                    width: w,
                    child: _roomCard(item, isUserPortal: isUserPortal),
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _roomCard(ServiceItem item, {required bool isUserPortal}) {
    final st = _statusStyle(item.status, isUserPortal: isUserPortal);
    final locked = item.status == 'resolved' || item.statusLocked;
    final isRequest = _isPilgrimRequest(item);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isRequest ? _kRoseBorder : AppColors.govBorderStrong,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.govText.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _kRoseSoft,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.id,
                  style: GovStyles.tabular(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: _kRose,
                  ),
                ),
              ),
              if (isRequest) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'REQUEST',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: st.bg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: st.border),
                ),
                child: Text(
                  st.label,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: st.fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.govText,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 13, color: AppColors.govMuted),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  '${item.ghatName} · ${item.district}',
                  style: const TextStyle(fontSize: 11, color: AppColors.govMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  item.metricLabel,
                  style: const TextStyle(fontSize: 10, color: AppColors.govMuted, fontWeight: FontWeight.w600),
                ),
                Flexible(
                  child: Text(
                    item.metricValue,
                    style: const TextStyle(fontSize: 11, color: AppColors.govText, fontWeight: FontWeight.w800),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: _kDefaultAmenities
                .map(
                  (a) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: _kRoseSoft,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: _kRoseBorder),
                    ),
                    child: Text(
                      a,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF9D174D),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          Text(
            item.notes,
            style: const TextStyle(fontSize: 11, color: AppColors.govSecondary, height: 1.35),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.assignedUnit} · ${item.updatedAt}',
                  style: const TextStyle(fontSize: 9.5, color: AppColors.govSubtle),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Material(
                color: _kRoseSoft,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  onTap: () => _callHelpline(item.contact),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.phone_outlined, size: 12, color: _kRose),
                        const SizedBox(width: 4),
                        Text(
                          'Call ${item.contact.split('/').first.trim()}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _kRose,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!isUserPortal && !locked) ...[
            const Divider(height: 18),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (item.status != 'operational')
                  OutlinedButton(
                    onPressed: () => _updateStatus(item, 'operational'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      minimumSize: const Size(0, 28),
                      foregroundColor: const Color(0xFF047857),
                      side: const BorderSide(color: Color(0xFFA7F3D0)),
                    ),
                    child: const Text('Mark Ready', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                if (item.status != 'attention')
                  OutlinedButton(
                    onPressed: () => _updateStatus(item, 'attention'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      minimumSize: const Size(0, 28),
                      foregroundColor: const Color(0xFFB45309),
                      side: const BorderSide(color: Color(0xFFFDE68A)),
                    ),
                    child: const Text('Needs Cleaning', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ElevatedButton(
                  onPressed: () => _updateStatus(item, 'resolved'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.govGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    minimumSize: const Size(0, 28),
                  ),
                  child: const Text('Resolve', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
