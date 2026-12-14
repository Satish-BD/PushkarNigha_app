import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/ghat_data.dart';
import '../models/service_data.dart';
import '../providers/auth_provider.dart';
import '../providers/socket_provider.dart';
import '../services/api_service.dart';

class HelpProfileScreen extends StatefulWidget {
  final void Function({String? category, String? ghatId})? onOpenServices;

  const HelpProfileScreen({super.key, this.onOpenServices});

  @override
  State<HelpProfileScreen> createState() => _HelpProfileScreenState();
}

class _HelpProfileScreenState extends State<HelpProfileScreen> {
  final _api = ApiService();
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _selectedCat = 'medical';
  String _selectedGhatId = kMonitoredGhats.first.id;
  String _selectedPriority = 'high';
  bool _submitting = false;
  String? _submittedRef;
  String? _submitError;

  List<ServiceItem> _myRequests = [];
  bool _loadingRequests = false;
  int _lastServiceVer = -1;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    _fetchMyRequests();
    _syncTimer =
        Timer.periodic(const Duration(seconds: 20), (_) => _fetchMyRequests());
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchMyRequests() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final userEmail = (auth.user?.email ?? '').trim().toLowerCase();
    final userContact = (auth.user?.contactLabel ?? '').trim().toLowerCase();

    if (_myRequests.isEmpty) {
      setState(() => _loadingRequests = true);
    }
    try {
      final res = await _api.get('/api/services');
      if (res['success'] == true && res['items'] is List && mounted) {
        final allItems = (res['items'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ServiceItem.fromJson)
            .toList();

        final mine = allItems.where((item) {
          final isPilgrim =
              item.source == 'pilgrim' || item.id.startsWith('USR-');
          if (!isPilgrim) return false;
          final repEmail = (item.reportedByEmail ?? '').trim().toLowerCase();
          final itemContact = item.contact.trim().toLowerCase();
          if (userEmail.isNotEmpty && repEmail == userEmail) return true;
          if (userContact.isNotEmpty && itemContact == userContact) return true;
          return false;
        }).toList();

        setState(() {
          _myRequests = mine;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRequests = false);
    }
  }

  Future<void> _submitHelpRequest(AuthProvider auth) async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() {
        _submitError = 'Please describe your complaint or help needed.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _submitError = null;
      _submittedRef = null;
    });

    final ghat = kMonitoredGhats.firstWhere(
      (g) => g.id == _selectedGhatId,
      orElse: () => kMonitoredGhats.first,
    );
    final refId = 'USR-${100 + (DateTime.now().millisecondsSinceEpoch % 899)}';
    final isUrgent = _selectedPriority == 'urgent' ||
        _selectedCat == 'medical' ||
        _selectedCat == 'rescue';
    final effectivePriority = isUrgent ? 'urgent' : _selectedPriority;

    final item = ServiceItem(
      id: refId,
      category: _selectedCat,
      title: title,
      ghatId: ghat.id,
      ghatName: ghat.name,
      district: ghat.district,
      status: effectivePriority == 'urgent' ? 'critical' : 'attention',
      priority: effectivePriority,
      metricLabel: 'Pilgrim Complaint',
      metricValue:
          effectivePriority == 'urgent' ? 'Urgent Request' : 'Submitted',
      assignedUnit: 'Ghat Helpdesk',
      contact: auth.user?.contactLabel ?? 'Pilgrim User',
      updatedAt: 'Just Now',
      notes: _notesCtrl.text.trim().isEmpty
          ? 'Submitted via Pilgrim Portal Help & Complaints.'
          : _notesCtrl.text.trim(),
      source: 'pilgrim',
      reportedByName: auth.user?.name,
      reportedByEmail: auth.user?.email,
    );

    try {
      final res =
          await _api.post('/api/services', data: {'item': item.toJson()});
      if (!mounted) return;
      if (res['success'] == true) {
        setState(() {
          _submitting = false;
          _submittedRef = refId;
          _titleCtrl.clear();
          _notesCtrl.clear();
          _myRequests = [item, ..._myRequests.where((r) => r.id != item.id)];
        });
      } else {
        setState(() {
          _submitting = false;
          _submitError = res['error']?.toString() ??
              'Could not send request to Ghat Control Room. Please try again.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError =
            'Network error sending complaint to Admin/Operators. Please check connection.';
      });
    }
  }

  void _copyNumber(String label, String number) {
    Clipboard.setData(ClipboardData(text: number));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label number ($number) copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final socket = context.watch<SocketProvider>();
    if (_lastServiceVer != socket.serviceVersion) {
      _lastServiceVer = socket.serviceVersion;
      if (socket.serviceVersion > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fetchMyRequests());
      }
    }
    final user = auth.user;

    final helplines = [
      (
        '108',
        'Medical & 108 Ambulance',
        'Free emergency ambulance & heatstroke care',
        Icons.local_hospital_outlined,
        AppColors.critRed,
      ),
      (
        '112',
        'Integrated Emergency SOS',
        'Police, Fire & River Emergency Helpline',
        Icons.sos_rounded,
        const Color(0xFFB91C1C),
      ),
      (
        '1098',
        'Childline & Family Care',
        'Missing child assistance & family support',
        Icons.child_care_rounded,
        AppColors.warnOrange,
      ),
      (
        '+91 94401 77812',
        'Lost & Found Central Desk',
        'Reunification booth & QR wristband help',
        Icons.person_search_outlined,
        AppColors.govTeal,
      ),
      (
        '+91 883 244 1122',
        'Free Shuttle & Parking Desk',
        'APSRTC shuttle routes & parking status',
        Icons.directions_bus_outlined,
        AppColors.transportEmerald,
      ),
      (
        '+91 98491 33011',
        'Drinking Water Support',
        'Report low RO kiosk / tanker refill request',
        Icons.water_drop_outlined,
        AppColors.waterBlue,
      ),
    ];

    return Material(
      color: AppColors.govBg,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          GovHeaderCard(
            eyebrow: '24×7 PILGRIM SUPPORT • ANDHRA PRADESH',
            title: 'Helplines, Emergency SOS & Profile',
            description:
                'Tap any helpline to copy the number, request ghat assistance, or review Pushkaralu safety guidance.',
          ),
          const SizedBox(height: 12),

          // Pilgrim Account Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: GovStyles.govCardDecoration(borderRadius: 10),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.govGreen, AppColors.govTeal],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    (user?.name.trim().isNotEmpty == true
                            ? user!.name.trim()[0]
                            : 'P')
                        .toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? 'Pilgrim',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.govText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user?.contactLabel.isNotEmpty == true
                            ? user!.contactLabel
                            : 'OTP Verified Pilgrim',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.govMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => auth.logout(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.critRed,
                    side: const BorderSide(color: Color(0xFFFECACA)),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text('Sign Out'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 24x7 Helplines
          Container(
            padding: const EdgeInsets.all(14),
            decoration: GovStyles.govCardDecoration(borderRadius: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '24×7 Emergency & Facility Helplines',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Tap any card to copy the helpline number immediately.',
                  style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                ),
                const SizedBox(height: 10),
                ...helplines.map((h) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: AppColors.govSurfaceAlt,
                      borderRadius: BorderRadius.circular(9),
                      child: InkWell(
                        onTap: () => _copyNumber(h.$2, h.$1),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: AppColors.govBorder),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: h.$5.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(h.$4, size: 18, color: h.$5),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      h.$2,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.govText,
                                      ),
                                    ),
                                    Text(
                                      h.$3,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.govMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border:
                                      Border.all(color: AppColors.govBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      h.$1,
                                      style: GovStyles.tabular(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: h.$5,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.copy_rounded,
                                        size: 12, color: h.$5),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Request Assistance / Report Facility Issue
          Container(
            padding: const EdgeInsets.all(14),
            decoration: GovStyles.govCardDecoration(borderRadius: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Request Ghat Assistance or Report an Issue',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Need water refill, sanitation cleaning, medical help, or lost & found assistance? Send a quick request to the ghat desk.',
                  style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                ),
                const SizedBox(height: 12),
                if (_submitError != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            size: 18, color: AppColors.critRed),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _submitError!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_submittedRef != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.safeBadgeBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.mainStatBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline,
                            size: 18, color: AppColors.safeBadgeText),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Complaint $_submittedRef sent to Admin & Ghat Operators. Track live status below.',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.safeBadgeText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCat,
                  decoration: const InputDecoration(
                    labelText: 'Service Category',
                    isDense: true,
                  ),
                  items: kServiceCategories
                      .map((c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedCat = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _selectedGhatId,
                  decoration: const InputDecoration(
                    labelText: 'Select Ghat',
                    isDense: true,
                  ),
                  items: kMonitoredGhats
                      .map((g) => DropdownMenuItem(
                            value: g.id,
                            child: Text(g.name),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedGhatId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _selectedPriority,
                  decoration: const InputDecoration(
                    labelText: 'Urgency Level',
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'medium', child: Text('Normal')),
                    DropdownMenuItem(value: 'high', child: Text('High Priority')),
                    DropdownMenuItem(value: 'urgent', child: Text('Urgent / Emergency')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedPriority = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'What do you need? *',
                    hintText: 'e.g., Need drinking water refill near Gate B',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Exact landmark / notes (optional)',
                    hintText: 'e.g., Near north bathing steps',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed:
                        _submitting ? null : () => _submitHelpRequest(auth),
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: Text(
                      _submitting ? 'Sending Request...' : 'Send Help Request',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Live Status of Pilgrim's Submitted Complaints & Requests
          Container(
            padding: const EdgeInsets.all(14),
            decoration: GovStyles.govCardDecoration(borderRadius: 10),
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
                            'My Complaints & Help Requests (Live)',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.govText,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Updates automatically when Admin or Ghat Operators act on your request.',
                            style: TextStyle(fontSize: 11, color: AppColors.govMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _fetchMyRequests,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      color: AppColors.govTeal,
                      tooltip: 'Refresh status',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_loadingRequests && _myRequests.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_myRequests.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.govSurfaceAlt,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.govBorder),
                    ),
                    child: const Text(
                      'No complaints or requests submitted yet. Any request you send above will appear here with live Admin/Operator status.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.govMuted),
                    ),
                  )
                else
                  ..._myRequests.map((req) => _buildMyRequestTile(req)),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Pilgrim Safety Guidelines
          Container(
            padding: const EdgeInsets.all(14),
            decoration: GovStyles.govCardDecoration(borderRadius: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pilgrim Safety & Snanam Guidelines',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.govText,
                  ),
                ),
                const SizedBox(height: 10),
                _tipRow(Icons.water_outlined,
                    'Bathe only inside the marked barricade & life-buoy zones where SDRF teams are stationed.'),
                _tipRow(Icons.qr_code_2_rounded,
                    'Collect a free QR wristband for children & senior citizens at any Lost & Found booth.'),
                _tipRow(Icons.local_drink_outlined,
                    'Stay hydrated — free chilled RO water kiosks & ORS medical bays are available at all 12 ghats.'),
                _tipRow(Icons.directions_bus_outlined,
                    'Park at designated Holding Area Parking Lots and take free APSRTC electric shuttles to the ghat.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyRequestTile(ServiceItem item) {
    final (label, bg, fg) = switch (item.status) {
      'resolved' => ('RESOLVED', const Color(0xFFECFDF5), const Color(0xFF047857)),
      'operational' => ('IN PROGRESS', const Color(0xFFEFF6FF), const Color(0xFF1D4ED8)),
      'critical' => ('URGENT', const Color(0xFFFEF2F2), const Color(0xFFB91C1C)),
      _ => ('PENDING ACTION', const Color(0xFFFFFBEB), const Color(0xFFB45309)),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.govSurfaceAlt,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                item.id,
                style: GovStyles.tabular(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.govMuted,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.ghatName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.govSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            item.title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.govText,
            ),
          ),
          if (item.notes.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.notes,
              style: const TextStyle(fontSize: 11, color: AppColors.govMuted),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Updated: ${item.updatedAt}',
            style: const TextStyle(fontSize: 10, color: AppColors.govMuted),
          ),
        ],
      ),
    );
  }

  Widget _tipRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.govTeal),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.govSecondary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
