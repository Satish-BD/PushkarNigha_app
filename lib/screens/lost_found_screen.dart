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
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/service_location_map.dart';

const Map<String, String> _caseTypeLabels = {
  'missing-person': 'Missing Person',
  'found-person': 'Found Person',
  'lost-item': 'Lost Item',
  'found-item': 'Found Item',
};

String _normalizedCaseType(ServiceItem item) {
  final raw = item.caseType?.trim().toLowerCase();
  if (raw == 'missing-person' ||
      raw == 'found-person' ||
      raw == 'lost-item' ||
      raw == 'found-item') {
    return raw!;
  }
  return item.title.toLowerCase().contains('found') ? 'found-item' : 'lost-item';
}

bool _isFoundCaseType(String type) =>
    type == 'found-person' || type == 'found-item';

class LostFoundScreen extends StatefulWidget {
  final List<ServiceItem> items;
  final VoidCallback onRefresh;
  final String? initialGhat;

  const LostFoundScreen({
    super.key,
    required this.items,
    required this.onRefresh,
    this.initialGhat,
  });

  @override
  State<LostFoundScreen> createState() => _LostFoundScreenState();
}

class _LostFoundScreenState extends State<LostFoundScreen> {
  final _api = ApiService();
  final _searchCtrl = TextEditingController();

  // Inline new-case form controllers
  final _titleCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _dressCtrl = TextEditingController();
  final _markCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late List<ServiceItem> _localItems;
  String _caseFilter = 'all';
  late String _ghatFilter;
  bool _showAddForm = false;

  String _formCaseType = 'missing-person';
  String _formPriority = 'high';
  late String _formGhatId;
  String? _formImageUrl;
  String? _formImageName;
  String? _formError;
  String? _imageError;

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
  void didUpdateWidget(covariant LostFoundScreen oldWidget) {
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
    _titleCtrl.dispose();
    _unitCtrl.dispose();
    _ageCtrl.dispose();
    _dressCtrl.dispose();
    _markCtrl.dispose();
    _contactCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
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
      final dataUrl = 'data:image/$mime;base64,${base64Encode(bytes)}';
      return (dataUrl: dataUrl, name: picked.name);
    } catch (_) {
      onError?.call('Could not read the selected image.');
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
      _localItems = _localItems.map((e) {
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
      widget.onRefresh();
    } catch (_) {}
  }

  Future<void> _updateStatus(ServiceItem item, String nextStatus, {Map<String, dynamic>? handoverDetails}) async {
    if (item.status == 'resolved' || item.statusLocked) return;
    setState(() {
      _localItems = _localItems.map((e) {
        if (e.id != item.id) return e;
        return ServiceItem.fromJson({
          ...e.toJson(),
          'status': nextStatus,
          'statusLocked': nextStatus == 'resolved' || e.statusLocked,
          ...?handoverDetails,
          'updatedAt': 'Just Now',
        });
      }).toList();
    });
    try {
      await _api.patch('/api/services', data: {
        'id': item.id,
        'status': nextStatus,
        ...?handoverDetails,
      });
      widget.onRefresh();
    } catch (_) {}
  }

  Future<void> _dialContact(String phone) async {
    final ok = await LocationService.openPhoneDialer(phone);
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: phone));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Contact copied: $phone')),
      );
    }
  }

  Future<void> _submitNewCase(String? scope) async {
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
    final newId = 'LNF-${100 + (DateTime.now().millisecondsSinceEpoch % 899)}';
    final newMap = <String, dynamic>{
      'id': newId,
      'category': 'lost-found',
      'title': _titleCtrl.text.trim(),
      'ghatId': ghat.id,
      'ghatName': ghat.name,
      'district': ghat.district,
      'status': _formPriority == 'urgent' ? 'critical' : 'attention',
      'priority': _formPriority,
      'metricLabel': 'Case Type',
      'metricValue': _caseTypeLabels[_formCaseType] ?? 'Active',
      'assignedUnit': _unitCtrl.text.trim().isEmpty ? 'ICCC Quick Response' : _unitCtrl.text.trim(),
      'contact': _contactCtrl.text.trim().isEmpty ? 'ICCC Desk' : _contactCtrl.text.trim(),
      'updatedAt': 'Just Now',
      'notes': _notesCtrl.text.trim().isEmpty ? 'Logged via Lost & Found Desk.' : _notesCtrl.text.trim(),
      'imageUrl': ?_formImageUrl,
      'imageName': ?_formImageName,
      'caseType': _formCaseType,
      if (_ageCtrl.text.trim().isNotEmpty) 'personAge': _ageCtrl.text.trim(),
      if (_dressCtrl.text.trim().isNotEmpty) 'dressColor': _dressCtrl.text.trim(),
      if (_markCtrl.text.trim().isNotEmpty) 'identificationMark': _markCtrl.text.trim(),
    };

    final created = ServiceItem.fromJson(newMap);
    final updatedList = [created, ..._localItems];
    final postMatches = _computePossibleMatches(updatedList);
    final createdMatched = _isFoundCaseType(_formCaseType) &&
        postMatches.any((m) => m.found.id == created.id);
    setState(() {
      _localItems = updatedList;
      _titleCtrl.clear();
      _unitCtrl.clear();
      _ageCtrl.clear();
      _dressCtrl.clear();
      _markCtrl.clear();
      _contactCtrl.clear();
      _notesCtrl.clear();
      _formImageUrl = null;
      _formImageName = null;
      _imageError = null;
      _showAddForm = false;
    });

    if (createdMatched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.govGreen,
          content: Text(
            'Found report posted! Matching Missing/Lost alert updated with your phone number.',
          ),
        ),
      );
    }

    try {
      await _api.post('/api/services', data: {'item': newMap});
      widget.onRefresh();
    } catch (_) {}
  }

  Future<void> _resetDemo(bool isAdmin) async {
    setState(() => _localItems = buildInitialServiceItems());
    if (isAdmin) {
      try {
        await _api.post('/api/services', data: {'action': 'reset'});
        widget.onRefresh();
      } catch (_) {}
    }
  }

  Future<void> _openHandoverModal(ServiceItem item) async {
    if (item.status == 'resolved' || item.statusLocked) return;

    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          title: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item.id} • ${item.ghatName}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.govMuted, fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Handover Verification & Resolve',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.govText),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(ctx, false),
                icon: const Icon(Icons.close, size: 18, color: AppColors.govMuted),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.govSecondary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Claimant / Guardian Name *',
                    hintText: 'e.g., Srinivas Rao (Father)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Claimant Phone Number *',
                    hintText: '+91 98480...',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Govt ID / Verification Note',
                    hintText: 'e.g., Aadhaar last 4 digits / Wristband matched',
                    isDense: true,
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(fontSize: 11, color: AppColors.critRed, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.govGreen, foregroundColor: Colors.white),
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                  setS(() => error = 'Claimant name and phone number are required.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Confirm Handover & Lock'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      final handoverDetails = {
        'claimantName': nameCtrl.text.trim(),
        'claimantPhone': phoneCtrl.text.trim(),
        'claimantIdProof': idCtrl.text.trim().isEmpty ? 'Verified at Booth' : idCtrl.text.trim(),
      };
      nameCtrl.dispose();
      phoneCtrl.dispose();
      idCtrl.dispose();
      await _updateStatus(item, 'resolved', handoverDetails: handoverDetails);
    } else {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      idCtrl.dispose();
    }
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

  bool _hasImage(ServiceItem item) =>
      item.imageUrl != null && item.imageUrl!.trim().isNotEmpty;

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
          height: height ?? 140,
          child: Center(child: _imageFallback()),
        ),
      );
    }
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        width: double.infinity,
        height: height,
      );
    }
    return SizedBox(height: height ?? 140, child: Center(child: _imageFallback()));
  }

  void _showImagePreview(ServiceItem item) {
    if (!_hasImage(item)) return;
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
                  Expanded(
                    child: Text(item.notes, style: const TextStyle(fontSize: 11.5, color: AppColors.govSecondary)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    item.assignedUnit,
                    style: const TextStyle(fontSize: 11, color: AppColors.govMuted, fontFamily: 'monospace'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPosterModal(ServiceItem item) {
    final caseLabel = _caseTypeLabels[_normalizedCaseType(item)] ?? 'LOST & FOUND';
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFF59E0B), width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                color: const Color(0xFFD97706),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  children: [
                    const Text(
                      'PUSHKARA NIGHA ICCC • PUBLIC HELPDESK ALERT',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: Colors.white),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$caseLabel (${item.id})',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (_hasImage(item)) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 190),
                          child: _buildImageWidget(item.imageUrl!, fit: BoxFit.contain),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.notes,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: AppColors.govSecondary),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.govBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: _posterField('Ghat', item.ghatName)),
                              const SizedBox(width: 8),
                              Expanded(child: _posterField('Age', item.personAge?.isNotEmpty == true ? item.personAge! : 'N/A')),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(child: _posterField('Color / Dress', item.dressColor?.isNotEmpty == true ? item.dressColor! : 'N/A')),
                              const SizedBox(width: 8),
                              Expanded(child: _posterField('Mark', item.identificationMark?.isNotEmpty == true ? item.identificationMark! : 'N/A')),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Text(
                        'Contact: ${item.assignedUnit} • ${item.contact}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF065F46)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            final text =
                                'PUSHKARA NIGHA HELPDESK ALERT ($caseLabel - ${item.id})\n'
                                '${item.title}\n'
                                'Ghat: ${item.ghatName} | Age: ${item.personAge ?? 'N/A'} | Dress: ${item.dressColor ?? 'N/A'}\n'
                                'Notes: ${item.notes}\n'
                                'Contact: ${item.assignedUnit} (${item.contact})';
                            Clipboard.setData(ClipboardData(text: text));
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Alert poster details copied to clipboard')),
                            );
                          },
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.govGreen, foregroundColor: Colors.white),
                          icon: const Icon(Icons.copy_all, size: 15),
                          label: const Text('Copy Alert', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.govSecondary,
                            side: const BorderSide(color: AppColors.govBorder),
                          ),
                          child: const Text('Close', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _posterField(String label, String value) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 11, color: AppColors.govText),
        children: [
          TextSpan(text: '$label: ', style: const TextStyle(color: AppColors.govMuted)),
          TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  void _showCctvDialog(ServiceItem item) {
    final ghat = kMonitoredGhats.firstWhere(
      (g) => g.id == item.ghatId,
      orElse: () => kMonitoredGhats.first,
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        title: Row(
          children: [
            const Icon(Icons.videocam_outlined, color: AppColors.waterBlue, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${ghat.name} CCTV Feeds',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Active surveillance sweep linked for ${item.id}:',
              style: const TextStyle(fontSize: 12, color: AppColors.govSecondary),
            ),
            const SizedBox(height: 10),
            _camInfoRow('Entry Gate Feed', ghat.camInId),
            const SizedBox(height: 6),
            _camInfoRow('Exit Gate Feed', ghat.camOutId),
            const SizedBox(height: 6),
            _camInfoRow('Total Ghat Cameras', '${ghat.camerasCount} AI Cameras Active'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _camInfoRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.govMuted, fontWeight: FontWeight.w600)),
          Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, fontFamily: 'monospace', color: AppColors.waterBlue)),
        ],
      ),
    );
  }

  Widget _imageFallback() {
    return Container(
      padding: const EdgeInsets.all(24),
      color: AppColors.govBg,
      child: const Icon(Icons.broken_image_outlined, size: 36, color: AppColors.govMuted),
    );
  }

  List<({ServiceItem missing, ServiceItem found})> _computePossibleMatches(List<ServiceItem> allItems) {
    const stopWords = {
      'found',
      'lost',
      'missing',
      'near',
      'ghat',
      'with',
      'person',
      'item',
      'from',
      'and',
      'the',
    };
    final lostCases = allItems
        .where((i) => i.category == 'lost-found' && i.status != 'resolved')
        .toList();
    final missingOrLost = lostCases.where((i) {
      final t = _normalizedCaseType(i);
      return t == 'missing-person' || t == 'lost-item';
    }).toList();
    final foundList = lostCases.where((i) => _isFoundCaseType(_normalizedCaseType(i))).toList();

    final matches = <({ServiceItem missing, ServiceItem found})>[];
    for (final m in missingOrLost) {
      final mType = _normalizedCaseType(m);
      final mWords = '${m.title} ${m.dressColor ?? ''} ${m.identificationMark ?? ''} ${m.notes}'
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((w) => w.length >= 3 && !stopWords.contains(w))
          .toSet();
      for (final f in foundList) {
        final fType = _normalizedCaseType(f);
        final compatiblePair = (mType == 'missing-person' && fType == 'found-person') ||
            (mType == 'lost-item' && fType == 'found-item');
        if (!compatiblePair) continue;

        final sameGhat = m.ghatId == f.ghatId;
        final sameAge = (m.personAge?.trim().isNotEmpty ?? false) &&
            (f.personAge?.trim().isNotEmpty ?? false) &&
            m.personAge!.trim() == f.personAge!.trim();
        final fText = '${f.title} ${f.dressColor ?? ''} ${f.identificationMark ?? ''} ${f.notes}'
            .toLowerCase();
        final keywordOverlap = mWords.any(fText.contains);
        if (sameGhat || sameAge || keywordOverlap) {
          matches.add((missing: m, found: f));
        }
      }
    }
    return matches;
  }

  @override
  Widget build(BuildContext context) {
    bool isAdmin = true;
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
    final activeCount = _localItems.where((i) => i.status != 'resolved').length;
    final resolvedCount = _localItems.where((i) => i.status == 'resolved').length;
    final medicalActive = _localItems.where((i) => i.category == 'medical' && i.status != 'resolved').length;
    final lostOpen = _localItems.where((i) => i.category == 'lost-found' && i.status != 'resolved').length;
    final waterAlerts = _localItems
        .where((i) => i.category == 'water-supply' && (i.status == 'attention' || i.status == 'critical'))
        .length;

    final matches = _computePossibleMatches(_localItems);

    final allScopedLnf = _localItems.where((e) {
      if (e.category != 'lost-found') return false;
      if (effectiveGhat != 'all' && e.ghatId != effectiveGhat) return false;
      return true;
    }).toList();

    final q = _searchCtrl.text.trim().toLowerCase();
    final lnfItems = allScopedLnf.where((e) {
      final normType = _normalizedCaseType(e);
      if (_caseFilter == 'found') {
        if (!_isFoundCaseType(normType)) return false;
      } else if (_caseFilter == 'lost') {
        if (_isFoundCaseType(normType)) return false;
      } else if (_caseFilter != 'all' && normType != _caseFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        final haystack =
            '${e.id} ${e.title} ${e.ghatName} ${e.assignedUnit} ${e.notes} ${e.contact} ${e.dressColor ?? ''} ${e.personAge ?? ''} ${e.identificationMark ?? ''}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    final typeCounts = <String, int>{
      'all': allScopedLnf.length,
      'missing-person': allScopedLnf.where((e) => _normalizedCaseType(e) == 'missing-person').length,
      'found-person': allScopedLnf.where((e) => _normalizedCaseType(e) == 'found-person').length,
      'lost-item': allScopedLnf.where((e) => _normalizedCaseType(e) == 'lost-item').length,
      'found-item': allScopedLnf.where((e) => _normalizedCaseType(e) == 'found-item').length,
      'found': allScopedLnf.where((e) => _isFoundCaseType(_normalizedCaseType(e))).length,
      'lost': allScopedLnf.where((e) => !_isFoundCaseType(_normalizedCaseType(e))).length,
    };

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
                ServiceLocationMap(category: 'lost-found', selectedGhat: effectiveGhat),
                const SizedBox(height: 14),
                _header(isAdmin, isUserPortal),
                if (_showAddForm) ...[
                  const SizedBox(height: 12),
                  _inlineLogCaseForm(canBrowseAllGhats, scope, isUserPortal),
                ],
                const SizedBox(height: 14),
                _summaryStrip(activeCount, resolvedCount, medicalActive, lostOpen, waterAlerts),
                if (matches.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _autoMatchBanner(matches),
                ],
                const SizedBox(height: 14),
                _caseTabs(typeCounts),
                const SizedBox(height: 12),
                _filterBar(canBrowseAllGhats, effectiveGhat),
                const SizedBox(height: 14),
                if (lnfItems.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 30),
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
                  _buildCategorizedCards(lnfItems, matches, isUserPortal: isUserPortal),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(bool isAdmin, bool isUserPortal) {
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
                  isUserPortal ? 'Lost & Found & Pilgrim Helpdesk' : 'Lost & Found Reunification Hub',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppColors.govText),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.govTeal.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isUserPortal ? '24×7 HELPDESK' : 'LIVE SYNC',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.govTeal),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              isUserPortal
                  ? 'Find lost family members or belongings, locate helpdesks on the map, or report a missing person/item.'
                  : 'Coordinate missing devotees, found persons, and pilgrim belongings across all ghat helpdesks.',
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
                onPressed: () => _resetDemo(isAdmin),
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
              onPressed: () => setState(() {
                final isMissingActive =
                    _showAddForm && !_isFoundCaseType(_formCaseType);
                if (isMissingActive) {
                  _showAddForm = false;
                } else {
                  _formCaseType = 'missing-person';
                  _showAddForm = true;
                }
              }),
              style: ElevatedButton.styleFrom(
                backgroundColor: (_showAddForm && !_isFoundCaseType(_formCaseType))
                    ? const Color(0xFF92400E)
                    : const Color(0xFFD97706),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              icon: const Icon(Icons.person_search, size: 15),
              label: const Text('Report Missing / Lost', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
            ElevatedButton.icon(
              onPressed: () => setState(() {
                final isFoundActive =
                    _showAddForm && _isFoundCaseType(_formCaseType);
                if (isFoundActive) {
                  _showAddForm = false;
                } else {
                  _formCaseType = 'found-person';
                  _showAddForm = true;
                }
              }),
              style: ElevatedButton.styleFrom(
                backgroundColor: (_showAddForm && _isFoundCaseType(_formCaseType))
                    ? const Color(0xFF065F46)
                    : AppColors.govGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              icon: const Icon(Icons.volunteer_activism_outlined, size: 15),
              label: const Text('Report Found', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
            if (_showAddForm)
              OutlinedButton.icon(
                onPressed: () => setState(() => _showAddForm = false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.govSecondary,
                  side: const BorderSide(color: AppColors.govBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 32),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                icon: const Icon(Icons.close, size: 15),
                label: const Text('Close Form', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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

  Widget _summaryStrip(int active, int resolved, int medicalActive, int lostOpen, int waterAlerts) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 720 ? 4 : 2;
        const spacing = 10.0;
        final width = ((constraints.maxWidth - spacing * (cols - 1) - 0.5) / cols).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: width,
              child: _summaryTile(
                label: 'Active Units / Cases',
                value: '$active',
                sub: '$resolved resolved today',
                bg: const Color(0xB3F8FAFC),
                border: AppColors.govBorder,
                titleColor: AppColors.govMuted,
                valColor: AppColors.govText,
                subColor: const Color(0xFF94A3B8),
              ),
            ),
            SizedBox(
              width: width,
              child: _summaryTile(
                label: 'Medical Aid Active',
                value: '$medicalActive',
                sub: 'Camps & 108 triage',
                bg: const Color(0x66FEF2F2),
                border: const Color(0xB3FECACA),
                titleColor: const Color(0xFFB91C1C),
                valColor: const Color(0xFF991B1B),
                subColor: const Color(0xCCDC2626),
              ),
            ),
            SizedBox(
              width: width,
              child: _summaryTile(
                label: 'Lost & Found Open',
                value: '$lostOpen',
                sub: 'Reunification booths',
                bg: const Color(0x66FFFBEB),
                border: const Color(0xB3FDE68A),
                titleColor: const Color(0xFFB45309),
                valColor: const Color(0xFF92400E),
                subColor: const Color(0xCCD97706),
              ),
            ),
            SizedBox(
              width: width,
              child: _summaryTile(
                label: 'Water Supply Alerts',
                value: '$waterAlerts',
                sub: 'Tankers & RO kiosks',
                bg: const Color(0x66F0F9FF),
                border: const Color(0xB3BAE6FD),
                titleColor: const Color(0xFF0369A1),
                valColor: const Color(0xFF075985),
                subColor: const Color(0xCC0284C7),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _summaryTile({
    required String label,
    required String value,
    required String sub,
    required Color bg,
    required Color border,
    required Color titleColor,
    required Color valColor,
    required Color subColor,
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
          Text(sub, style: TextStyle(fontSize: 10, color: subColor), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _autoMatchBanner(List<({ServiceItem missing, ServiceItem found})> matches) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF6EE7B7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.auto_awesome, size: 16, color: Color(0xFF047857)),
              SizedBox(width: 6),
              Text(
                'Found Match Alerts — Call Directly',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF065F46),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...matches.map((m) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${m.missing.title} (${m.missing.id}) ↔ Found: ${m.found.title} (${m.found.ghatName})',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF064E3B),
                      ),
                    ),
                    InkWell(
                      onTap: () => _dialContact(m.found.contact),
                      borderRadius: BorderRadius.circular(5),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.govGreen,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.call, size: 12, color: Colors.white),
                            const SizedBox(width: 4),
                            Text(
                              'Call ${m.found.contact}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _inlineLogCaseForm(bool canSelectGhat, String? scope, bool isUserPortal) {
    final ghatList = canSelectGhat
        ? kMonitoredGhats
        : kMonitoredGhats.where((g) => g.id == scope).toList();
    final selectedFormGhat = ghatList.any((g) => g.id == _formGhatId)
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
                _isFoundCaseType(_formCaseType)
                    ? 'REPORT FOUND PERSON OR FOUND ITEM'
                    : 'REPORT MISSING PERSON OR LOST ITEM',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: _isFoundCaseType(_formCaseType)
                      ? AppColors.govGreen
                      : const Color(0xFFB45309),
                ),
              ),
              Text(
                _isFoundCaseType(_formCaseType)
                    ? 'Automatically notifies matching Missing/Lost reports with your phone number'
                    : (isUserPortal
                        ? 'Notifies ghat helpdesk booths immediately'
                        : 'Synced live across ICCC & Ghat Booths'),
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
                      key: ValueKey('lnf-type-$_formCaseType'),
                      initialValue: _formCaseType,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Case Type', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'missing-person', child: Text('Missing Person', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'found-person', child: Text('Found Person', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'lost-item', child: Text('Lost Item', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'found-item', child: Text('Found Item', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setState(() => _formCaseType = v ?? 'missing-person'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('lnf-ghat-$selectedFormGhat'),
                      initialValue: selectedFormGhat,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Target Ghat', isDense: true),
                      items: ghatList
                          .map((g) => DropdownMenuItem(value: g.id, child: Text('${g.name} (${g.district})', overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: canSelectGhat ? (v) => setState(() => _formGhatId = v ?? selectedFormGhat) : null,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('lnf-prio-$_formPriority'),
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
                        labelText: 'Assigned Unit / Booth',
                        hintText: 'e.g., Helpdesk Booth #2',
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
              final cols = constraints.maxWidth >= 600 ? 3 : 1;
              const spacing = 10.0;
              final w = (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: w,
                    child: TextField(
                      controller: _ageCtrl,
                      decoration: const InputDecoration(labelText: 'Age (if person)', hintText: 'e.g., 7 or 68', isDense: true),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: TextField(
                      controller: _dressCtrl,
                      decoration: const InputDecoration(labelText: 'Dress / Item Color', hintText: 'e.g., Yellow Kurta / Black Bag', isDense: true),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: TextField(
                      controller: _markCtrl,
                      decoration: const InputDecoration(labelText: 'Identification Mark / QR', hintText: 'e.g., Blue wristband / Scar', isDense: true),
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
                  hintText: 'e.g., Missing Child near Main Steps / Found Aadhaar Bag',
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
          TextField(
            controller: _notesCtrl,
            decoration: const InputDecoration(
              labelText: 'Operational Notes',
              hintText: 'Last seen landmark, language spoken, locker number...',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          // Identification Photo Upload Box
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
                        tooltip: 'Remove photo',
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (_formError != null) ...[
            const SizedBox(height: 8),
            Text(_formError!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.critRed)),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: () => _submitNewCase(scope),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.govTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              icon: const Icon(Icons.send, size: 14),
              label: Text(
                isUserPortal ? 'Submit Report' : 'Dispatch & Log',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _caseTabs(Map<String, int> counts) {
    final tabs = [
      ('all', 'All (${counts['all'] ?? 0})', AppColors.govNavy),
      ('found', 'Found — 2 Types (${counts['found'] ?? 0})', AppColors.govGreen),
      ('lost', 'Missing & Lost (${counts['lost'] ?? 0})', const Color(0xFFD97706)),
      ('missing-person', 'Missing Person (${counts['missing-person'] ?? 0})', const Color(0xFFB91C1C)),
      ('found-person', 'Found Person (${counts['found-person'] ?? 0})', const Color(0xFF047857)),
      ('lost-item', 'Lost Item (${counts['lost-item'] ?? 0})', const Color(0xFFB45309)),
      ('found-item', 'Found Item (${counts['found-item'] ?? 0})', AppColors.govTeal),
    ];
    return Container(
      padding: const EdgeInsets.only(bottom: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.govBorder)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: tabs.map((t) {
            final active = _caseFilter == t.$1;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: active ? t.$3 : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _caseFilter = t.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    child: Text(
                      t.$2,
                      style: TextStyle(
                        fontSize: 11.5,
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
      ),
    );
  }

  Widget _buildCategorizedCards(
    List<ServiceItem> items,
    List<({ServiceItem missing, ServiceItem found})> matches, {
    required bool isUserPortal,
  }) {
    if (_caseFilter != 'all' && _caseFilter != 'found' && _caseFilter != 'lost') {
      return _buildCardsGrid(items, matches, isUserPortal: isUserPortal);
    }

    final foundPersons =
        items.where((e) => _normalizedCaseType(e) == 'found-person').toList();
    final foundItems =
        items.where((e) => _normalizedCaseType(e) == 'found-item').toList();
    final missingPersons =
        items.where((e) => _normalizedCaseType(e) == 'missing-person').toList();
    final lostItems =
        items.where((e) => _normalizedCaseType(e) == 'lost-item').toList();

    final sections = <Widget>[];
    void addSection({
      required String title,
      required String subtitle,
      required IconData icon,
      required Color accent,
      required List<ServiceItem> list,
    }) {
      if (list.isEmpty) return;
      if (sections.isNotEmpty) sections.add(const SizedBox(height: 16));
      sections.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$title (${list.length})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.govMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      sections.add(_buildCardsGrid(list, matches, isUserPortal: isUserPortal));
    }

    if (_caseFilter == 'found' || _caseFilter == 'all') {
      addSection(
        title: 'Found Type 1 • Found Persons',
        subtitle: 'People located at ghat booths — tap phone number to call directly.',
        icon: Icons.how_to_reg_outlined,
        accent: const Color(0xFF047857),
        list: foundPersons,
      );
      addSection(
        title: 'Found Type 2 • Found Items',
        subtitle: 'Bags, phones, documents & belongings held safely — tap to call finder/booth.',
        icon: Icons.inventory_2_outlined,
        accent: AppColors.govTeal,
        list: foundItems,
      );
    }
    if (_caseFilter == 'lost' || _caseFilter == 'all') {
      addSection(
        title: 'Missing Persons',
        subtitle: 'Active missing pilgrim alerts — any Found match displays below with finder phone.',
        icon: Icons.person_search_outlined,
        accent: const Color(0xFFB91C1C),
        list: missingPersons,
      );
      addSection(
        title: 'Lost Items',
        subtitle: 'Reported lost belongings — tap phone number to contact owner or helpdesk.',
        icon: Icons.work_off_outlined,
        accent: const Color(0xFFB45309),
        list: lostItems,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: sections,
    );
  }

  Widget _buildCardsGrid(
    List<ServiceItem> items,
    List<({ServiceItem missing, ServiceItem found})> matches, {
    required bool isUserPortal,
  }) {
    return LayoutBuilder(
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
          children: items
              .map(
                (item) => SizedBox(
                  width: width,
                  child: _lostFoundCard(
                    item,
                    matches,
                    isUserPortal: isUserPortal,
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _filterBar(bool isAdmin, String effectiveGhat) {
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
            hintText: 'Search by ID, ghat, age, dress color, or notes...',
            hintStyle: TextStyle(fontSize: 12),
            prefixIcon: Icon(Icons.search, size: 17),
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
                  key: ValueKey('lnf-filter-ghat-$safeGhatValue'),
                  initialValue: safeGhatValue,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [
                    if (isAdmin) const DropdownMenuItem(value: 'all', child: Text('All 12 Monitored Ghats', overflow: TextOverflow.ellipsis)),
                    ...ghatOptions.map((g) => DropdownMenuItem(value: g.id, child: Text(g.name, overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: isAdmin ? (v) => setState(() => _ghatFilter = v ?? 'all') : null,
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

  Widget _lostFoundCard(
    ServiceItem item,
    List<({ServiceItem missing, ServiceItem found})> matches, {
    bool isUserPortal = true,
  }) {
    final st = _statusStyle(item.status, isUserPortal: isUserPortal);
    final locked = item.status == 'resolved' || item.statusLocked;
    final normType = _normalizedCaseType(item);
    final caseLabel = _caseTypeLabels[normType] ?? 'Lost & Found';
    final isFound = _isFoundCaseType(normType);
    final typeAccent = isFound ? const Color(0xFF047857) : const Color(0xFFB45309);
    final matchedFound = !isFound
        ? matches.where((m) => m.missing.id == item.id).map((m) => m.found).toList()
        : const <ServiceItem>[];
    final matchedMissing = isFound
        ? matches.where((m) => m.found.id == item.id).map((m) => m.missing).toList()
        : const <ServiceItem>[];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isFound ? const Color(0xFFF6FEF9) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isFound
              ? const Color(0xFFA7F3D0)
              : AppColors.govBorder,
        ),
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
                  color: typeAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(
                  normType == 'found-person'
                      ? Icons.how_to_reg_outlined
                      : normType == 'found-item'
                          ? Icons.inventory_2_outlined
                          : normType == 'lost-item'
                              ? Icons.work_off_outlined
                              : Icons.person_search_outlined,
                  size: 17,
                  color: typeAccent,
                ),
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
                          caseLabel,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: typeAccent),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                    Text(
                      item.title,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.govText),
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
          if ((item.personAge?.isNotEmpty ?? false) ||
              (item.dressColor?.isNotEmpty ?? false) ||
              (item.identificationMark?.isNotEmpty ?? false)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                if (item.personAge?.isNotEmpty ?? false)
                  _tagChip('Age: ${item.personAge}', const Color(0xFFF1F5F9), AppColors.govSecondary, AppColors.govBorder),
                if (item.dressColor?.isNotEmpty ?? false)
                  _tagChip(item.dressColor!, const Color(0xFFFFFBEB), const Color(0xFF92400E), const Color(0x99FDE68A)),
                if (item.identificationMark?.isNotEmpty ?? false)
                  _tagChip(item.identificationMark!, const Color(0xFFF0F9FF), const Color(0xFF075985), const Color(0x99BAE6FD)),
              ],
            ),
          ],
          const SizedBox(height: 7),
          Text(
            item.notes,
            style: const TextStyle(fontSize: 11, color: AppColors.govSecondary, height: 1.35),
          ),
          if (matchedFound.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...matchedFound.map((f) => Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF6EE7B7)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.mark_chat_read_outlined, size: 14, color: Color(0xFF047857)),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Found Report Match (${f.id} • ${f.ghatName})',
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${f.title} — ${f.notes}',
                        style: const TextStyle(fontSize: 10.5, color: Color(0xFF064E3B)),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () => _dialContact(f.contact),
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.govGreen,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.call, size: 12, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                'Call Finder: ${f.contact}',
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
          if (matchedMissing.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...matchedMissing.map((m) => Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFFCD34D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Possible Match: ${m.title} (${m.id})',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                      ),
                      const SizedBox(height: 5),
                      InkWell(
                        onTap: () => _dialContact(m.contact),
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD97706),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.call, size: 12, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                'Call Reporter: ${m.contact}',
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
          if (item.claimantName != null && item.claimantName!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_user_outlined, size: 14, color: Color(0xFF059669)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Handed over to ${item.claimantName}${item.claimantPhone != null && item.claimantPhone!.isNotEmpty ? ' (${item.claimantPhone})' : ''}',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF064E3B)),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (_hasImage(item))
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
                        height: 132,
                        child: _buildImageWidget(item.imageUrl!, fit: BoxFit.cover, height: 132),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                                  Icon(Icons.zoom_in, size: 13, color: Colors.white),
                                  SizedBox(width: 4),
                                  Text('Inspect Photo', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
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
                                    Icon(Icons.add_photo_alternate_outlined, size: 13, color: Color(0xFFFDE68A)),
                                    SizedBox(width: 4),
                                    Text('Replace', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFFDE68A))),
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
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined, size: 15, color: Color(0xFF92400E)),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Upload Identification Image',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(4),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _showPosterModal(item),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.share_outlined, size: 11, color: AppColors.govSecondary),
                            SizedBox(width: 3),
                            Text('Notice', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.govSecondary)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!isUserPortal) ...[
                    const SizedBox(width: 6),
                    Material(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(4),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _showCctvDialog(item),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.videocam_outlined, size: 11, color: Color(0xFF0369A1)),
                              SizedBox(width: 3),
                              Text('CCTV', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF0369A1))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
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
              if (!isUserPortal)
                InkWell(
                  onTap: () => _dialContact(item.contact),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.call, size: 11, color: AppColors.linkBlue),
                        const SizedBox(width: 3),
                        Text(
                          item.contact,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.linkBlue,
                            decoration: TextDecoration.underline,
                            fontFamily: 'monospace',
                          ),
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
                  'Updated ${item.updatedAt}',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontFamily: 'monospace'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              if (isUserPortal)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () => _dialContact(item.contact),
                      borderRadius: BorderRadius.circular(5),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: const Color(0xFFA7F3D0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.call, size: 12, color: Color(0xFF047857)),
                            const SizedBox(width: 4),
                            Text(
                              'Call ${item.contact}',
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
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
                        onTap: () => _openHandoverModal(item),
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

  Widget _tagChip(String label, Color bg, Color text, Color border) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: text),
      ),
    );
  }

  _LnfStatusStyle _statusStyle(String status, {bool isUserPortal = false}) {
    switch (status) {
      case 'critical':
        return _LnfStatusStyle(
          isUserPortal ? 'URGENT HELP' : 'URGENT',
          const Color(0xFFB91C1C),
          const Color(0x1FEF4444),
          const Color(0x52EF4444),
        );
      case 'attention':
        return _LnfStatusStyle(
          isUserPortal ? 'ACTIVE CASE' : 'NEEDS ACTION',
          const Color(0xFFB45309),
          const Color(0x24F59E0B),
          const Color(0x59F59E0B),
        );
      case 'resolved':
        return _LnfStatusStyle(
          isUserPortal ? 'REUNITED' : 'RESOLVED',
          const Color(0xFF475569),
          const Color(0x1F64748B),
          const Color(0x4064748B),
        );
      default:
        return _LnfStatusStyle(
          isUserPortal ? 'BOOTH OPEN' : 'OPERATIONAL',
          const Color(0xFF047857),
          const Color(0x1F10B981),
          const Color(0x4D10B981),
        );
    }
  }
}

class _LnfStatusStyle {
  final String label;
  final Color color;
  final Color bg;
  final Color border;

  const _LnfStatusStyle(this.label, this.color, this.bg, this.border);
}
