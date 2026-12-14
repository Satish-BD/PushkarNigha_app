import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';
import '../services/api_service.dart';
import '../widgets/medical_analytics_panel.dart';
import '../widgets/service_location_map.dart';
import 'lost_found_screen.dart';
import 'water_supply_screen.dart';

class ServicesScreen extends StatefulWidget {
  final String? initialCategory;
  final String? initialGhat;
  const ServicesScreen({super.key, this.initialCategory, this.initialGhat});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  final Map<String, int> _parkingOverrides = {};

  // Inline Log Request form state
  final _titleCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _showAddForm = false;
  late String _formCategory;
  String _formPriority = 'high';
  late String _formGhatId;
  String? _formImageUrl;
  String? _formImageName;
  String? _formError;
  String? _imageError;

  late String _activeCat;
  List<ServiceItem> _items = buildInitialServiceItems();
  bool _loading = false;
  int _lastServiceVer = -1;
  int _lastParkingVer = -1;
  String _selectedGhat = 'all';
  bool _scopeApplied = false;
  String? _lastScope;

  static const List<String> _mapCategories = [
    'all',
    'medical',
    'sanitation',
    'rescue',
    'transport',
  ];

  @override
  void initState() {
    super.initState();
    _activeCat = widget.initialCategory ?? 'all';
    _formCategory = _activeCat != 'all' ? _activeCat : 'medical';
    _selectedGhat = widget.initialGhat ?? 'all';
    _formGhatId = (widget.initialGhat != null && widget.initialGhat != 'all')
        ? widget.initialGhat!
        : kMonitoredGhats.first.id;
    _fetchAll();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.read<AuthProvider>().userGhatScope;
    if (!_scopeApplied || _lastScope != scope) {
      _scopeApplied = true;
      _lastScope = scope;
      if (scope != null && scope.isNotEmpty) {
        _selectedGhat = scope;
        _formGhatId = scope;
      } else if (widget.initialGhat != null) {
        _selectedGhat = widget.initialGhat!;
        if (widget.initialGhat != 'all') {
          _formGhatId = widget.initialGhat!;
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant ServicesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != oldWidget.initialCategory ||
        widget.initialGhat != oldWidget.initialGhat) {
      setState(() {
        _activeCat = widget.initialCategory ?? 'all';
        if (_activeCat != 'all') {
          _formCategory = _activeCat;
        }
        if (widget.initialGhat != null) {
          _selectedGhat = widget.initialGhat!;
          if (widget.initialGhat != 'all') {
            _formGhatId = widget.initialGhat!;
          }
        }
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _unitCtrl.dispose();
    _contactCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    if (_items.isEmpty) setState(() => _loading = true);
    try {
      final res = await _api.get('/api/services');
      if (res['success'] == true && res['items'] is List && (res['items'] as List).isNotEmpty) {
        _items = (res['items'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ServiceItem.fromJson)
            .toList();
      } else if (_items.isEmpty) {
        _items = buildInitialServiceItems();
      }
    } catch (_) {
      if (_items.isEmpty) _items = buildInitialServiceItems();
    }

    try {
      final pRes = await _api.get('/api/parking');
      if (pRes['success'] == true && pRes['parking'] is Map<String, dynamic>) {
        final pMap = pRes['parking'] as Map<String, dynamic>;
        for (final entry in pMap.entries) {
          final value = entry.value;
          if (value is Map) {
            final occ = (value['occupiedSpaces'] as num?)?.toInt();
            if (occ != null) _parkingOverrides[entry.key] = occ;
          }
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _updateStatus(ServiceItem item, String nextStatus) async {
    if (item.status == 'resolved' || item.statusLocked) return;
    setState(() {
      _items = _items.map((e) {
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
      await _api.patch('/api/services', data: {'id': item.id, 'status': nextStatus});
    } catch (_) {}
  }

  Future<void> _resetServices() async {
    setState(() => _items = buildInitialServiceItems());
    try {
      await _api.post('/api/services', data: {'action': 'reset'});
    } catch (_) {}
    await _fetchAll();
  }

  Future<void> _adjustParking(ServiceLocationPoint point, int delta) async {
    final total = point.totalSpaces ?? 0;
    final current = _parkingOverrides[point.id] ?? point.occupiedSpaces ?? 0;
    final next = (current + delta).clamp(0, total);
    setState(() => _parkingOverrides[point.id] = next);
    try {
      await _api.patch('/api/parking', data: {'lotId': point.id, 'occupiedSpaces': next});
    } catch (_) {}
  }

  Future<({String dataUrl, String name})?> _pickImageDataUrl({void Function(String)? onError}) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return null;
      final picked = result.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null || bytes.isEmpty) {
        onError?.call('Could not process the selected image.');
        return null;
      }
      if (bytes.lengthInBytes > 10 * 1024 * 1024) {
        onError?.call('Image size must be under 10 MB.');
        return null;
      }
      final ext = (picked.extension ?? 'jpeg').toLowerCase();
      final mime = switch (ext) {
        'png' => 'png',
        'webp' => 'webp',
        'gif' => 'gif',
        _ => 'jpeg',
      };
      return (dataUrl: 'data:image/$mime;base64,${base64Encode(bytes)}', name: picked.name);
    } catch (_) {
      onError?.call('Could not process the selected image.');
      return null;
    }
  }

  Future<void> _pickFormImage() async {
    setState(() => _imageError = null);
    final res = await _pickImageDataUrl(onError: (err) {
      if (mounted) setState(() => _imageError = err);
    });
    if (res != null && mounted) {
      setState(() {
        _formImageUrl = res.dataUrl;
        _formImageName = res.name;
      });
    }
  }

  Future<void> _attachCardImage(ServiceItem item) async {
    if (item.status == 'resolved' || item.statusLocked) return;
    final res = await _pickImageDataUrl(onError: (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      }
    });
    if (res == null || !mounted) return;

    setState(() {
      _items = _items.map((e) {
        if (e.id != item.id) return e;
        return ServiceItem.fromJson({
          ...e.toJson(),
          'imageUrl': res.dataUrl,
          'imageName': res.name,
          'updatedAt': 'Just Now',
        });
      }).toList();
    });

    try {
      await _api.patch('/api/services', data: {
        'id': item.id,
        'imageUrl': res.dataUrl,
        'imageName': res.name,
      });
    } catch (_) {}
  }

  Future<void> _submitInlineForm(String? scope) async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _formError = 'Title / summary is required.');
      return;
    }
    setState(() => _formError = null);

    final targetGhatId = scope ?? _formGhatId;
    final ghat = kMonitoredGhats.firstWhere(
      (g) => g.id == targetGhatId,
      orElse: () => kMonitoredGhats.first,
    );
    const prefixMap = {
      'medical': 'MED',
      'lost-found': 'LNF',
      'water-supply': 'WAT',
      'sanitation': 'SAN',
      'rescue': 'RES',
      'transport': 'TRN',
    };
    final prefix = prefixMap[_formCategory] ?? 'SRV';
    final newId = '$prefix-${100 + (DateTime.now().millisecondsSinceEpoch % 899)}';
    final newItemMap = <String, dynamic>{
      'id': newId,
      'category': _formCategory,
      'title': _titleCtrl.text.trim(),
      'ghatId': ghat.id,
      'ghatName': ghat.name,
      'district': ghat.district,
      'status': _formPriority == 'urgent' ? 'critical' : 'attention',
      'priority': _formPriority,
      'metricLabel': 'Dispatch Status',
      'metricValue': 'Queued',
      'assignedUnit': _unitCtrl.text.trim().isEmpty ? 'ICCC Quick Response' : _unitCtrl.text.trim(),
      'contact': _contactCtrl.text.trim().isEmpty ? 'ICCC Desk' : _contactCtrl.text.trim(),
      'updatedAt': 'Just Now',
      'notes': _notesCtrl.text.trim().isEmpty ? 'Logged via Ghat Services Hub.' : _notesCtrl.text.trim(),
      if (_formCategory == 'lost-found' && _formImageUrl != null) 'imageUrl': _formImageUrl,
      if (_formCategory == 'lost-found' && _formImageName != null) 'imageName': _formImageName,
    };

    final newItem = ServiceItem.fromJson(newItemMap);
    setState(() {
      _items = [newItem, ..._items];
      _titleCtrl.clear();
      _unitCtrl.clear();
      _contactCtrl.clear();
      _notesCtrl.clear();
      _formImageUrl = null;
      _formImageName = null;
      _imageError = null;
      _showAddForm = false;
    });

    try {
      await _api.post('/api/services', data: {'item': newItemMap});
    } catch (_) {}
  }

  String _effectiveGhat(String? scope) => scope ?? _selectedGhat;

  List<ServiceItem> _applySearch(List<ServiceItem> source) {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source.where((item) {
      final haystack =
          '${item.id} ${item.title} ${item.ghatName} ${item.assignedUnit} ${item.notes}'.toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<SocketProvider>();
    if (_lastServiceVer != socket.serviceVersion || _lastParkingVer != socket.parkingVersion) {
      _lastServiceVer = socket.serviceVersion;
      _lastParkingVer = socket.parkingVersion;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchAll();
      });
    }

    final auth = context.watch<AuthProvider>();
    final scope = auth.userGhatScope;
    final isAdmin = auth.isAdmin;
    final isUserPortal = auth.isPilgrim;
    final canBrowseAllGhats = isAdmin || isUserPortal;
    final scopedItems = _items.where((i) => scope == null || i.ghatId == scope).toList();

    final counts = <String, int>{'all': scopedItems.length};
    for (final cat in kServiceCategories) {
      counts[cat.id] = scopedItems.where((item) => item.category == cat.id).length;
    }

    return Material(
      color: AppColors.govBg,
      child: Column(
        children: [
          _govHeaderBanner(scope, canBrowseAllGhats, isUserPortal),
          _categoryBar(counts),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _buildBody(scopedItems, scope, isAdmin, isUserPortal),
          ),
        ],
      ),
    );
  }

  Widget _govHeaderBanner(String? scope, bool canBrowseAllGhats, bool isUserPortal) {
    final isCategoryPage = _activeCat != 'all';
    final catMeta = kServiceCategories.where((c) => c.id == _activeCat).toList();
    final scopedGhatName = scope != null
        ? kMonitoredGhats
            .firstWhere((g) => g.id == scope, orElse: () => kMonitoredGhats.first)
            .name
        : 'All Ghats';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.govBorder)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 560;
          final leftCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isCategoryPage)
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => setState(() => _activeCat = 'all'),
                        borderRadius: BorderRadius.circular(4),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.arrow_back, size: 12, color: AppColors.govMuted),
                              SizedBox(width: 4),
                              Text(
                                'All Ghat Services',
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.govMuted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Text('/', style: TextStyle(fontSize: 11, color: AppColors.govBorderStrong)),
                    Text(
                      isUserPortal ? 'PILGRIM FACILITIES & RELIEF' : 'ICCC RELIEF & AMENITIES',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: AppColors.govGreen,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  isUserPortal
                      ? 'GODAVARI PUSHKARALU • PILGRIM FACILITIES & SERVICES'
                      : 'GOVERNMENT OF ANDHRA PRADESH • ICCC RELIEF & AMENITIES',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: AppColors.govGreen,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 2),
              Text(
                isCategoryPage && catMeta.isNotEmpty
                    ? catMeta.first.label
                    : (isUserPortal
                        ? 'Ghat Facilities, Relief & Helpdesks'
                        : 'Ghat Public Services & Emergency Dispatch'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govText,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          );

          final syncBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppColors.govBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('●', style: TextStyle(fontSize: 8, color: AppColors.safeGreen)),
                const SizedBox(width: 5),
                Text(
                  canBrowseAllGhats ? 'All 12 Ghats Available' : '$scopedGhatName Connected',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.govMuted),
                ),
              ],
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftCol,
                const SizedBox(height: 6),
                syncBadge,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: leftCol),
              const SizedBox(width: 10),
              syncBadge,
            ],
          );
        },
      ),
    );
  }

  Widget _categoryBar(Map<String, int> counts) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.govBorder)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _categoryPill(
              label: 'All Services',
              count: counts['all'] ?? 0,
              active: _activeCat == 'all',
              activeColor: AppColors.govNavy,
              onTap: () => setState(() => _activeCat = 'all'),
            ),
            ...kServiceCategories.map((cat) {
              final active = _activeCat == cat.id;
              return _categoryPill(
                icon: _categoryIcon(cat.id),
                label: cat.shortLabel,
                count: counts[cat.id] ?? 0,
                active: active,
                activeColor: cat.accentColor,
                recommended: cat.recommended,
                onTap: () => setState(() {
                  _activeCat = cat.id;
                  _formCategory = cat.id;
                }),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _categoryPill({
    IconData? icon,
    required String label,
    required int count,
    required bool active,
    required Color activeColor,
    bool recommended = false,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.25),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: active ? activeColor : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(7),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 14, color: active ? Colors.white : AppColors.govSecondary),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.govSecondary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: active ? Colors.white.withValues(alpha: 0.22) : Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'monospace',
                        color: active ? Colors.white : AppColors.govMuted,
                      ),
                    ),
                  ),
                  if (recommended && !active) ...[
                    const SizedBox(width: 5),
                    const Text(
                      'REC',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: AppColors.govTeal,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _categoryIcon(String id) {
    switch (id) {
      case 'medical':
        return Icons.medical_services_outlined;
      case 'lost-found':
        return Icons.search;
      case 'water-supply':
        return Icons.water_drop_outlined;
      case 'sanitation':
        return Icons.cleaning_services_outlined;
      case 'rescue':
        return Icons.support_outlined;
      case 'transport':
        return Icons.directions_bus_outlined;
      default:
        return Icons.circle_outlined;
    }
  }

  Widget _buildBody(List<ServiceItem> scopedItems, String? scope, bool isAdmin, bool isUserPortal) {
    if (_activeCat == 'water-supply') {
      return const WaterSupplyScreen();
    }
    if (_activeCat == 'lost-found') {
      return LostFoundScreen(
        items: scopedItems,
        onRefresh: _fetchAll,
        initialGhat: _effectiveGhat(scope),
      );
    }

    final effectiveGhat = _effectiveGhat(scope);
    final catItems = scopedItems.where((i) {
      if (_activeCat != 'all' && i.category != _activeCat) return false;
      if (effectiveGhat != 'all' && i.ghatId != effectiveGhat) return false;
      return true;
    }).toList();
    final filtered = _applySearch(catItems);
    final showMap = _mapCategories.contains(_activeCat);

    return RefreshIndicator(
      onRefresh: _fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _hubHeader(isAdmin, isUserPortal, scope),
                const SizedBox(height: 14),
                if (_activeCat != 'medical') ...[
                  _summaryCards(scopedItems),
                  const SizedBox(height: 14),
                ],
                if (_showAddForm) ...[
                  _inlineLogRequestForm(scope, isUserPortal),
                  const SizedBox(height: 14),
                ],
                if (_activeCat == 'medical') ...[
                  MedicalAnalyticsPanel(
                    medicalItems: scopedItems.where((i) => i.category == 'medical').toList(),
                  ),
                  const SizedBox(height: 14),
                ],
                if (showMap) ...[
                  ServiceLocationMap(
                    category: _activeCat,
                    selectedGhat: effectiveGhat,
                    parkingOverrides: _parkingOverrides,
                  ),
                  const SizedBox(height: 14),
                ],
                if (_activeCat == 'transport') ...[
                  _parkingControls(scope, isUserPortal),
                  const SizedBox(height: 14),
                ],
                _filterBar(scope, isAdmin || isUserPortal),
                const SizedBox(height: 14),
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.govBorderStrong),
                    ),
                    child: const Text(
                      'No service records match the current filter.',
                      style: TextStyle(fontSize: 12, color: AppColors.govMuted),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 1040
                          ? 3
                          : constraints.maxWidth >= 640
                              ? 2
                              : 1;
                      const spacing = 12.0;
                      final width = ((constraints.maxWidth - spacing * (cols - 1) - 0.5) / cols).floorToDouble();
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: filtered
                            .map((item) => SizedBox(width: width, child: _serviceCard(item, isUserPortal: isUserPortal)))
                            .toList(),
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

  Widget _hubHeader(bool isAdmin, bool isUserPortal, String? scope) {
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
                Text(
                  isUserPortal ? 'Ghat Facilities & Services Directory' : 'Ghat Public Amenities & Relief Hub',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.govTeal.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isUserPortal ? 'LIVE STATUS' : 'LIVE DISPATCH',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.govTeal),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              isUserPortal
                  ? 'Find Medical Aid, Lost & Found, Drinking Water, Bio-Toilets, River Rescue, and Free Shuttles & Parking across all 12 ghats.'
                  : 'Coordinate Medical Aid, Lost & Found, Water Supply, Sanitation, River Rescue, and Shuttles across all 12 ghats.',
              style: const TextStyle(fontSize: 11.5, color: AppColors.govMuted),
            ),
          ],
        );

        final actions = Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (isAdmin && !isUserPortal)
              OutlinedButton.icon(
                onPressed: _resetServices,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.govSecondary,
                  side: const BorderSide(color: AppColors.govBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  minimumSize: const Size(0, 32),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                icon: const Icon(Icons.rotate_left, size: 14),
                label: const Text('Reset', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
            ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  _showAddForm = !_showAddForm;
                  if (_showAddForm && _activeCat != 'all') {
                    _formCategory = _activeCat;
                  }
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.govGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              icon: Icon(_showAddForm ? Icons.close : Icons.add, size: 15),
              label: Text(
                _showAddForm
                    ? 'Close Form'
                    : (isUserPortal ? 'Request Help' : 'Log Request'),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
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
          children: [
            Expanded(child: titleCol),
            const SizedBox(width: 10),
            actions,
          ],
        );
      },
    );
  }

  Widget _inlineLogRequestForm(String? scope, bool isUserPortal) {
    final ghatList = scope != null
        ? kMonitoredGhats.where((g) => g.id == scope).toList()
        : kMonitoredGhats;
    final safeGhatId = ghatList.any((g) => g.id == _formGhatId)
        ? _formGhatId
        : (ghatList.isNotEmpty ? ghatList.first.id : kMonitoredGhats.first.id);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0x080D9488),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govTeal.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                isUserPortal
                    ? 'REQUEST ASSISTANCE OR REPORT FACILITY ISSUE'
                    : 'NEW SERVICE DISPATCH / INCIDENT LOG',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.govGreen),
              ),
              Text(
                isUserPortal ? 'Sent to nearest Ghat Helpdesk' : 'Synced to ICCC dispatch state',
                style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 720 ? 4 : (constraints.maxWidth >= 460 ? 2 : 1);
              const spacing = 10.0;
              final w = (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: w,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('form-cat-$_formCategory'),
                      initialValue: _formCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Feature Category', isDense: true),
                      items: kServiceCategories
                          .map((cat) => DropdownMenuItem(value: cat.id, child: Text(cat.label, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: _activeCat != 'all'
                          ? null
                          : (v) => setState(() => _formCategory = v ?? 'medical'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('form-ghat-$safeGhatId'),
                      initialValue: safeGhatId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Target Ghat', isDense: true),
                      items: ghatList
                          .map((g) => DropdownMenuItem(value: g.id, child: Text('${g.name} (${g.district})', overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: scope != null ? null : (v) => setState(() => _formGhatId = v ?? safeGhatId),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('form-prio-$_formPriority'),
                      initialValue: _formPriority,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Priority', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('Low')),
                        DropdownMenuItem(value: 'medium', child: Text('Medium')),
                        DropdownMenuItem(value: 'high', child: Text('High')),
                        DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                      ],
                      onChanged: (v) => setState(() => _formPriority = v ?? 'high'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: TextField(
                      controller: _unitCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Assigned Unit / Desk',
                        hintText: 'e.g., 108-EG-05 / RWS Tanker',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 600;
              final titleField = TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title / Summary *',
                  hintText: 'e.g., Ambulance needed near Gate 2 / Missing senior citizen',
                  isDense: true,
                ),
              );
              final contactField = TextField(
                controller: _contactCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Contact Number / Radio',
                  hintText: '+91 98480...',
                  isDense: true,
                ),
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(flex: 2, child: titleField),
                    const SizedBox(width: 10),
                    Expanded(child: contactField),
                  ],
                );
              }
              return Column(
                children: [
                  titleField,
                  const SizedBox(height: 10),
                  contactField,
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 600;
              final notesField = TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Operational Notes',
                  hintText: 'Landmark, description, or resource requirement...',
                  isDense: true,
                ),
              );
              final submitBtn = ElevatedButton.icon(
                onPressed: () => _submitInlineForm(scope),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.govTeal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                icon: const Icon(Icons.send, size: 14),
                label: Text(
                  isUserPortal ? 'Submit Request' : 'Dispatch & Log',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: notesField),
                    const SizedBox(width: 10),
                    submitBtn,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  notesField,
                  const SizedBox(height: 10),
                  submitBtn,
                ],
              );
            },
          ),
          if (_formCategory == 'lost-found') ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x80FFFBEB),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Identification Photo (Person / Item)',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF78350F)),
                          ),
                          Text(
                            'Upload a photo of the missing person, child, or found item for faster ghat verification.',
                            style: TextStyle(fontSize: 10, color: Color(0xFFB45309)),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        onPressed: _pickFormImage,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          minimumSize: const Size(0, 32),
                        ),
                        icon: const Icon(Icons.upload_file, size: 15),
                        label: Text(
                          _formImageUrl != null ? 'Change Photo' : 'Upload Image',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  if (_imageError != null) ...[
                    const SizedBox(height: 6),
                    Text(_imageError!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.critRed)),
                  ],
                  if (_formImageUrl != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SizedBox(
                            width: 56,
                            height: 56,
                            child: _buildImageWidget(_formImageUrl!, fit: BoxFit.cover, height: 56),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _formImageName ?? 'Identification Photo',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govText),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const Text(
                                'Ready to attach to case',
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF047857)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() {
                            _formImageUrl = null;
                            _formImageName = null;
                          }),
                          icon: const Icon(Icons.close, size: 16, color: AppColors.govMuted),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (_formError != null) ...[
            const SizedBox(height: 8),
            Text(_formError!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.critRed)),
          ],
        ],
      ),
    );
  }

  Widget _summaryCards(List<ServiceItem> scopedItems) {
    final active = scopedItems.where((i) => i.status != 'resolved').length;
    final resolved = scopedItems.where((i) => i.status == 'resolved').length;
    final medicalActive = scopedItems
        .where((i) => i.category == 'medical' && i.status != 'resolved')
        .length;
    final lostOpen = scopedItems
        .where((i) => i.category == 'lost-found' && i.status != 'resolved')
        .length;
    final waterAlerts = scopedItems
        .where((i) =>
            i.category == 'water-supply' &&
            (i.status == 'attention' || i.status == 'critical'))
        .length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 720 ? 4 : 2;
        const spacing = 10.0;
        final width = ((constraints.maxWidth - spacing * (columns - 1) - 0.5) / columns).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: width,
              child: _summaryCard(
                label: 'Active Units / Cases',
                value: '$active',
                subtitle: '$resolved resolved today',
                titleColor: AppColors.govMuted,
                valColor: AppColors.govText,
                subColor: const Color(0xFF94A3B8),
                bg: const Color(0xB3F8FAFC),
                border: AppColors.govBorder,
              ),
            ),
            SizedBox(
              width: width,
              child: _summaryCard(
                label: 'Medical Aid Active',
                value: '$medicalActive',
                subtitle: 'Camps & 108 triage',
                titleColor: const Color(0xFFB91C1C),
                valColor: const Color(0xFF991B1B),
                subColor: const Color(0xCCDC2626),
                bg: const Color(0x66FEF2F2),
                border: const Color(0xB3FECACA),
              ),
            ),
            SizedBox(
              width: width,
              child: _summaryCard(
                label: 'Lost & Found Open',
                value: '$lostOpen',
                subtitle: 'Reunification booths',
                titleColor: const Color(0xFFB45309),
                valColor: const Color(0xFF92400E),
                subColor: const Color(0xCCD97706),
                bg: const Color(0x66FFFBEB),
                border: const Color(0xB3FDE68A),
              ),
            ),
            SizedBox(
              width: width,
              child: _summaryCard(
                label: 'Water Supply Alerts',
                value: '$waterAlerts',
                subtitle: 'Tankers & RO kiosks',
                titleColor: const Color(0xFF0369A1),
                valColor: const Color(0xFF075985),
                subColor: const Color(0xCC0284C7),
                bg: const Color(0x66F0F9FF),
                border: const Color(0xB3BAE6FD),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _summaryCard({
    required String label,
    required String value,
    required String subtitle,
    required Color titleColor,
    required Color valColor,
    required Color subColor,
    required Color bg,
    required Color border,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: titleColor), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: valColor, fontFamily: 'monospace')),
          const SizedBox(height: 1),
          Text(subtitle, style: TextStyle(fontSize: 10, color: subColor), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _parkingControls(String? scope, bool isUserPortal) {
    final effectiveGhat = _effectiveGhat(scope);
    final lots = kServiceLocationPoints
        .where((p) =>
            p.category == 'transport' &&
            p.totalSpaces != null &&
            (effectiveGhat == 'all' || p.ghatId == effectiveGhat))
        .toList();

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xB3F8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                isUserPortal
                    ? 'Live Parking Space & Shuttle Availability'
                    : 'Live Parking Lot Occupancy Controls',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.govText),
              ),
              Text(
                isUserPortal
                    ? 'Check free spaces before driving to the ghat'
                    : 'Updates sync live to Admin & Parking Map',
                style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1040
                  ? 3
                  : constraints.maxWidth >= 620
                      ? 2
                      : 1;
              const spacing = 10.0;
              final width = ((constraints.maxWidth - spacing * (cols - 1) - 0.5) / cols).floorToDouble();
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: lots.map((lot) {
                  final total = lot.totalSpaces ?? 0;
                  final occupied = _parkingOverrides[lot.id] ?? lot.occupiedSpaces ?? 0;
                  final available = (total - occupied).clamp(0, total);
                  final occRatio = total > 0 ? (occupied / total).clamp(0.0, 1.0) : 0.0;
                  final badgeColor = occRatio >= 0.9
                      ? AppColors.critRed
                      : occRatio >= 0.7
                          ? AppColors.warnOrange
                          : AppColors.transportEmerald;
                  final badgeText = occRatio >= 0.9
                      ? 'Nearly Full'
                      : occRatio >= 0.7
                          ? 'Filling Fast'
                          : 'Spaces Open';

                  return SizedBox(
                    width: width,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: AppColors.govBorder),
                      ),
                      child: isUserPortal
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        lot.name,
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.govText),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        badgeText,
                                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: badgeColor),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${lot.ghatName} • Shuttle ${lot.secondaryValue}',
                                  style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted),
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: occRatio,
                                    minHeight: 5,
                                    backgroundColor: AppColors.govSurfaceMuted,
                                    color: badgeColor,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '$available / $total Free Spaces',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: badgeColor,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        lot.name,
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$available / $total Free',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.transportEmerald,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [-10, -1, 1, 10].map((d) {
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: AppColors.govBorder),
                                        ),
                                        child: Material(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(4),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: () => _adjustParking(lot, d),
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                                              child: Text(
                                                d > 0 ? '+$d' : '$d',
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  fontFamily: 'monospace',
                                                  color: AppColors.govSecondary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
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

  Widget _filterBar(String? scope, bool isAdmin) {
    final effectiveGhat = _effectiveGhat(scope);
    final ghatOptions = isAdmin
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.id == effectiveGhat).toList();
    final safeGhatValue = (isAdmin && effectiveGhat == 'all') ||
            ghatOptions.any((g) => g.id == effectiveGhat)
        ? effectiveGhat
        : (isAdmin ? 'all' : (ghatOptions.isNotEmpty ? ghatOptions.first.id : 'all'));

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 600;
        final searchBox = TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search by ID, ghat, unit, or description...',
            hintStyle: TextStyle(fontSize: 12),
            prefixIcon: Icon(Icons.search, size: 18),
            isDense: true,
          ),
        );
        final ghatDropdown = Row(
          mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
          children: [
            const Icon(Icons.place_outlined, size: 16, color: AppColors.govMuted),
            const SizedBox(width: 6),
            Expanded(
              flex: wide ? 0 : 1,
              child: SizedBox(
                width: wide ? 230 : null,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('filter-ghat-$safeGhatValue'),
                  initialValue: safeGhatValue,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    if (isAdmin) const DropdownMenuItem(value: 'all', child: Text('All 12 Monitored Ghats', overflow: TextOverflow.ellipsis)),
                    ...ghatOptions.map((g) => DropdownMenuItem(value: g.id, child: Text(g.name, overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: isAdmin ? (v) => setState(() => _selectedGhat = v ?? 'all') : null,
                ),
              ),
            ),
          ],
        );

        if (wide) {
          return Row(
            children: [
              Expanded(child: searchBox),
              const SizedBox(width: 12),
              ghatDropdown,
            ],
          );
        }
        return Column(
          children: [
            searchBox,
            const SizedBox(height: 8),
            ghatDropdown,
          ],
        );
      },
    );
  }

  Uint8List? _decodeDataUri(String uri) {
    try {
      final comma = uri.indexOf(',');
      if (comma < 0) return null;
      return base64Decode(uri.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  Widget _buildImageWidget(String url, {BoxFit fit = BoxFit.cover, double? height}) {
    final trimmed = url.trim();
    final isHttp = trimmed.startsWith('http://') || trimmed.startsWith('https://');
    final isData = trimmed.startsWith('data:image');
    final bytes = isData ? _decodeDataUri(trimmed) : null;

    if (isHttp) {
      return Image.network(
        trimmed,
        fit: fit,
        width: double.infinity,
        height: height,
        errorBuilder: (_, _, _) => SizedBox(
          height: height ?? 130,
          child: const Center(child: Icon(Icons.broken_image_outlined, size: 32, color: AppColors.govMuted)),
        ),
      );
    }
    if (bytes != null) {
      return Image.memory(bytes, fit: fit, width: double.infinity, height: height);
    }
    return SizedBox(
      height: height ?? 130,
      child: const Center(child: Icon(Icons.broken_image_outlined, size: 32, color: AppColors.govMuted)),
    );
  }

  void _showImagePreview(ServiceItem item) {
    if (item.imageUrl == null || item.imageUrl!.trim().isEmpty) return;
    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.id} • ${item.ghatName}',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.govMuted, fontFamily: 'monospace'),
                        ),
                        Text(
                          item.title,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.govText),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.govBorder),
            Container(
              color: const Color(0xFFF8FAFC),
              padding: const EdgeInsets.all(14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: InteractiveViewer(
                  child: _buildImageWidget(item.imageUrl!, fit: BoxFit.contain),
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.govBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text(item.notes, style: const TextStyle(fontSize: 11.5, color: AppColors.govSecondary))),
                  const SizedBox(width: 8),
                  Text(item.assignedUnit, style: const TextStyle(fontSize: 11, color: AppColors.govMuted, fontFamily: 'monospace')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serviceCard(ServiceItem item, {bool isUserPortal = true}) {
    final catMeta = kServiceCategories.where((c) => c.id == item.category);
    final accent = catMeta.isNotEmpty ? catMeta.first.accentColor : AppColors.govTeal;
    final st = _statusStyle(item.status, isUserPortal: isUserPortal);
    final locked = item.status == 'resolved' || item.statusLocked;
    final hasImage = item.imageUrl != null && item.imageUrl!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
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
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(_categoryIcon(item.category), size: 17, color: accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.id,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8), fontFamily: 'monospace'),
                        ),
                        const Text('•', style: TextStyle(fontSize: 10, color: Color(0xFFCBD5E1))),
                        Text(
                          catMeta.isNotEmpty ? catMeta.first.shortLabel : item.category,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.govMuted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                    Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppColors.govText),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: st.bg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: st.border),
                ),
                child: Text(
                  st.label,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: st.color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            item.notes,
            style: const TextStyle(fontSize: 11, color: AppColors.govSecondary, height: 1.35),
          ),
          if (item.category == 'lost-found') ...[
            const SizedBox(height: 8),
            if (hasImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  children: [
                    Material(
                      color: const Color(0xFFF8FAFC),
                      child: InkWell(
                        onTap: () => _showImagePreview(item),
                        child: SizedBox(
                          width: double.infinity,
                          height: 124,
                          child: _buildImageWidget(item.imageUrl!, fit: BoxFit.cover, height: 124),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.black.withValues(alpha: 0.72), Colors.transparent],
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => _showImagePreview(item),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.zoom_in, size: 12, color: Colors.white),
                                    SizedBox(width: 4),
                                    Text('Inspect Photo', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                                  ],
                                ),
                              ),
                            ),
                            if (!locked && !isUserPortal)
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => _attachCardImage(item),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_photo_alternate_outlined, size: 12, color: Color(0xFFFDE68A)),
                                      SizedBox(width: 4),
                                      Text('Replace', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFFFDE68A))),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (!locked && !isUserPortal)
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Material(
                  color: const Color(0x66FFFBEB),
                  borderRadius: BorderRadius.circular(6),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _attachCardImage(item),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_photo_alternate_outlined, size: 14, color: Color(0xFF92400E)),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Upload Identification Image',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.place_outlined, size: 13, color: AppColors.govTeal),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        item.ghatName,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.govText),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                item.metricValue,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.govText, fontFamily: 'monospace'),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  item.assignedUnit,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: item.contact));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Helpline ${item.contact} copied')),
                  );
                },
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.phone_outlined, size: 11, color: AppColors.govTeal),
                      const SizedBox(width: 3),
                      Text(
                        item.contact,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.govTeal, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${item.metricLabel}: ${item.updatedAt}',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontFamily: 'monospace'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              if (isUserPortal)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.govSurfaceAlt,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.govBorder),
                  ),
                  child: Text(
                    item.district,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.govSecondary),
                  ),
                )
              else if (locked)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.govBorder),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline, size: 11, color: AppColors.govMuted),
                      SizedBox(width: 4),
                      Text('Resolved', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.govMuted)),
                    ],
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.status != 'operational')
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Material(
                          color: const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(5),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _updateStatus(item, 'operational'),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Text(
                                'Dispatch',
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF0369A1)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Material(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(5),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _updateStatus(item, 'resolved'),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline, size: 12, color: Color(0xFF047857)),
                              SizedBox(width: 4),
                              Text('Resolve', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  _ServiceStatusStyle _statusStyle(String status, {bool isUserPortal = false}) {
    switch (status) {
      case 'critical':
        return _ServiceStatusStyle(
          isUserPortal ? 'HIGH DEMAND' : 'URGENT',
          const Color(0xFFB91C1C),
          const Color(0x1FEF4444),
          const Color(0x52EF4444),
        );
      case 'attention':
        return _ServiceStatusStyle(
          isUserPortal ? 'ACTIVE / BUSY' : 'NEEDS ACTION',
          const Color(0xFFB45309),
          const Color(0x24F59E0B),
          const Color(0x59F59E0B),
        );
      case 'resolved':
        return const _ServiceStatusStyle('RESOLVED', Color(0xFF475569), Color(0x1F64748B), Color(0x4064748B));
      default:
        return _ServiceStatusStyle(
          isUserPortal ? 'AVAILABLE' : 'OPERATIONAL',
          const Color(0xFF047857),
          const Color(0x1F10B981),
          const Color(0x4D10B981),
        );
    }
  }
}

class _ServiceStatusStyle {
  final String label;
  final Color color;
  final Color bg;
  final Color border;

  const _ServiceStatusStyle(this.label, this.color, this.bg, this.border);
}
