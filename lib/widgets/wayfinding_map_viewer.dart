import 'package:flutter/material.dart';
import '../services/api_service.dart';

class WayfindingMapMeta {
  final String ghatId;
  final String ghatName;
  final String district;
  final String imageUrl;
  final int version;

  const WayfindingMapMeta({
    required this.ghatId,
    required this.ghatName,
    required this.district,
    required this.imageUrl,
    required this.version,
  });

  factory WayfindingMapMeta.fromJson(Map<String, dynamic> json) {
    return WayfindingMapMeta(
      ghatId: json['ghatId']?.toString() ?? '',
      ghatName: json['ghatName']?.toString() ?? '',
      district: json['district']?.toString() ?? '',
      imageUrl: json['imageUrl']?.toString() ?? '',
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }

  String resolveUrl(String baseUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanPath = imageUrl.startsWith('/') ? imageUrl : '/$imageUrl';
    return '$cleanBase$cleanPath';
  }
}

String _defaultMapImageUrl(String baseUrl, String ghatId) {
  final cleanBase = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  return '$cleanBase/api/wayfinding-maps/${Uri.encodeComponent(ghatId)}';
}

/// Instant, clutter-free full-screen zoomable wayfinding map popup for pilgrims.
/// Shows ONLY the ghat name, close button, and pinch-to-zoom image.
Future<void> showWayfindingImagePopup(
  BuildContext context, {
  required String ghatId,
  required String ghatName,
  String? imageUrl,
  String? baseUrl,
}) {
  final resolvedBase = baseUrl ?? ApiService().baseUrl;
  final resolvedUrl = (imageUrl != null && imageUrl.isNotEmpty)
      ? (imageUrl.startsWith('http')
          ? imageUrl
          : '${resolvedBase.endsWith('/') ? resolvedBase.substring(0, resolvedBase.length - 1) : resolvedBase}${imageUrl.startsWith('/') ? imageUrl : '/$imageUrl'}')
      : _defaultMapImageUrl(resolvedBase, ghatId);

  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    builder: (_) => _SimpleWayfindingPopup(
      ghatName: ghatName,
      imageUrl: resolvedUrl,
    ),
  );
}

class _SimpleWayfindingPopup extends StatefulWidget {
  final String ghatName;
  final String imageUrl;

  const _SimpleWayfindingPopup({
    required this.ghatName,
    required this.imageUrl,
  });

  @override
  State<_SimpleWayfindingPopup> createState() => _SimpleWayfindingPopupState();
}

class _SimpleWayfindingPopupState extends State<_SimpleWayfindingPopup> {
  final TransformationController _transformCtrl = TransformationController();
  int _retryNonce = 0;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = _retryNonce == 0
        ? widget.imageUrl
        : '${widget.imageUrl}${widget.imageUrl.contains('?') ? '&' : '?'}r=$_retryNonce';

    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _transformCtrl,
              minScale: 1.0,
              maxScale: 4.5,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 64, 8, 24),
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    },
                    errorBuilder: (context, error, stack) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.map_outlined,
                                color: Colors.white54,
                                size: 46,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Map not available yet',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextButton.icon(
                                onPressed: () => setState(() => _retryNonce++),
                                icon: const Icon(Icons.refresh_rounded,
                                    color: Colors.white),
                                label: const Text(
                                  'Retry',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.ghatName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Material(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.close_rounded,
                            color: Colors.white, size: 22),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Positioned(
            bottom: 14,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Text(
                  'Pinch to zoom',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lightweight bottom sheet displaying simple ghat map image cards (thumbnail + name only).
Future<void> showQuickWayfindingMapsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _QuickWayfindingMapsSheet(),
  );
}

class _QuickWayfindingMapsSheet extends StatefulWidget {
  const _QuickWayfindingMapsSheet();

  @override
  State<_QuickWayfindingMapsSheet> createState() =>
      _QuickWayfindingMapsSheetState();
}

class _QuickWayfindingMapsSheetState extends State<_QuickWayfindingMapsSheet> {
  List<WayfindingMapMeta> _maps = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/api/wayfinding-maps');
      if (!mounted) return;
      if (res['success'] == true && res['maps'] is List) {
        final parsed = (res['maps'] as List)
            .whereType<Map<String, dynamic>>()
            .map(WayfindingMapMeta.fromJson)
            .where((m) => m.ghatId.isNotEmpty)
            .toList();
        setState(() {
          _maps = parsed;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Unable to load maps right now.';
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load maps right now.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final baseUrl = ApiService().baseUrl;
    final maxHeight = MediaQuery.of(context).size.height * 0.78;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ghat Maps',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(),
                    )
                  : _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh_rounded, size: 16),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        )
                      : _maps.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(36),
                              child: Text(
                                'No ghat maps available yet.',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.all(14),
                              shrinkWrap: true,
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 1.25,
                              ),
                              itemCount: _maps.length,
                              itemBuilder: (context, idx) {
                                final m = _maps[idx];
                                return Material(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  clipBehavior: Clip.antiAlias,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: const BorderSide(
                                        color: Color(0xFFE2E8F0)),
                                  ),
                                  child: InkWell(
                                    onTap: () => showWayfindingImagePopup(
                                      context,
                                      ghatId: m.ghatId,
                                      ghatName: m.ghatName,
                                      imageUrl: m.imageUrl,
                                      baseUrl: baseUrl,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: Image.network(
                                            m.resolveUrl(baseUrl),
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) =>
                                                const ColoredBox(
                                              color: Color(0xFFE2E8F0),
                                              child: Icon(
                                                Icons.map_outlined,
                                                color: Color(0xFF94A3B8),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 6),
                                          child: Text(
                                            m.ghatName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
