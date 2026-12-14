import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/auth_provider.dart';

class _PortalAuthColors {
  static const Color backdropTop = Color(0xFF062C30);
  static const Color backdropMid = Color(0xFF071E2E);
  static const Color backdropBottom = Color(0xFF04121E);
  static const Color primaryTeal = AppColors.govGreen;
  static const Color accentTeal = AppColors.govTeal;
  static const Color mint = AppColors.accentMint;
  static const Color slate900 = AppColors.govText;
  static const Color slate600 = AppColors.govSecondary;
  static const Color slate500 = AppColors.govMuted;
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate200 = AppColors.govBorder;
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color red50 = Color(0xFFFEF2F2);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red800 = Color(0xFF991B1B);
  static const Color emerald50 = Color(0xFFECFDF5);
  static const Color emerald200 = Color(0xFFA7F3D0);
  static const Color emerald700 = Color(0xFF047857);
  static const Color emerald800 = Color(0xFF065F46);
}

class _PilgrimBackdrop extends StatelessWidget {
  final Widget child;
  const _PilgrimBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _PortalAuthColors.backdropTop,
            _PortalAuthColors.backdropMid,
            _PortalAuthColors.backdropBottom,
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _SubtleWavePainter()),
          ),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

class _SubtleWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (int i = 0; i < 6; i++) {
      final yBase = size.height * (0.18 + i * 0.14);
      final path = Path()..moveTo(0, yBase);
      path.quadraticBezierTo(
        size.width * 0.35,
        yBase - 26,
        size.width * 0.7,
        yBase + 14,
      );
      path.quadraticBezierTo(
        size.width * 0.88,
        yBase + 26,
        size.width,
        yBase - 6,
      );
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

InputDecoration _portalInputDecoration({
  required String hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool hasError = false,
}) {
  final borderRadius = BorderRadius.circular(10);
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(
      color: _PortalAuthColors.slate400,
      fontSize: 13.5,
      fontWeight: FontWeight.w400,
    ),
    filled: true,
    fillColor: _PortalAuthColors.slate50,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(
        color: hasError ? const Color(0xFFF87171) : _PortalAuthColors.slate200,
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(
        color: hasError ? const Color(0xFFF87171) : _PortalAuthColors.slate200,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: const BorderSide(
        color: _PortalAuthColors.accentTeal,
        width: 1.7,
      ),
    ),
  );
}

Widget _fieldLabel(String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
        color: _PortalAuthColors.slate500,
      ),
    ),
  );
}

Widget _statusBanner({required String message, bool isError = true}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: isError ? _PortalAuthColors.red50 : _PortalAuthColors.emerald50,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(
        color: isError ? _PortalAuthColors.red200 : _PortalAuthColors.emerald200,
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            isError
                ? Icons.warning_amber_rounded
                : Icons.mark_email_read_outlined,
            size: 16,
            color: isError ? AppColors.critRed : _PortalAuthColors.emerald700,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: isError
                  ? _PortalAuthColors.red800
                  : _PortalAuthColors.emerald800,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _contactCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _rememberMe = true;
  bool _submitting = false;
  bool _contactError = false;
  bool _nameError = false;
  bool _otpError = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _loadSavedContact();
  }

  Future<void> _loadSavedContact() async {
    final saved = await context.read<AuthProvider>().getSavedContact();
    if (!mounted) return;
    if (saved != null && saved.isNotEmpty && _contactCtrl.text.isEmpty) {
      _contactCtrl.text = saved;
    }
  }

  @override
  void dispose() {
    _contactCtrl.dispose();
    _nameCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    FocusScope.of(context).unfocus();
    final rawEmail = _contactCtrl.text.trim();
    final rawName = _nameCtrl.text.trim();

    if (rawEmail.isEmpty || !AuthProvider.isValidEmail(rawEmail)) {
      setState(() {
        _contactError = true;
        _nameError = rawName.isEmpty;
        _localError = 'Enter a valid email address (e.g. name@gmail.com).';
      });
      return;
    }

    if (rawName.isEmpty) {
      setState(() {
        _contactError = false;
        _nameError = true;
        _localError = 'Please enter your full name.';
      });
      return;
    }

    setState(() {
      _contactError = false;
      _nameError = false;
      _localError = null;
      _submitting = true;
    });

    final ok = await context.read<AuthProvider>().requestOtp(
          rawEmail,
          name: rawName,
        );
    if (mounted) {
      setState(() {
        _submitting = false;
        if (!ok) _contactError = true;
      });
    }
  }

  Future<void> _verifyOtp() async {
    FocusScope.of(context).unfocus();
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      setState(() {
        _otpError = true;
        _localError = 'Please enter the 6-digit OTP.';
      });
      return;
    }

    setState(() {
      _otpError = false;
      _localError = null;
      _submitting = true;
    });

    final ok = await context.read<AuthProvider>().verifyOtp(
          code,
          name: _nameCtrl.text.trim(),
          rememberMe: _rememberMe,
        );
    if (mounted) {
      setState(() {
        _submitting = false;
        if (!ok) _otpError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isWide = MediaQuery.of(context).size.width >= 900;
    final activeError = _localError ?? auth.error;

    final formCardContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Pilgrim Portal Branding
        Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_PortalAuthColors.primaryTeal, _PortalAuthColors.accentTeal],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: _PortalAuthColors.accentTeal.withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.water_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Pushkara Nigha',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _PortalAuthColors.slate900,
                letterSpacing: -0.4,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'PILGRIM & VISITOR PORTAL',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                color: _PortalAuthColors.accentTeal,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _PortalAuthColors.emerald50,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _PortalAuthColors.emerald200),
              ),
              child: const Text(
                'GODAVARI PUSHKARALU • GOVT. OF ANDHRA PRADESH',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: _PortalAuthColors.emerald700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (activeError != null)
          _statusBanner(message: activeError, isError: true),

        if (!auth.otpSent) ...[
          const Text(
            'Sign in with Email OTP to find ghat crowd comfort, drinking water, medical camps, toilets, parking, and helpdesks.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: _PortalAuthColors.slate600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),

          _fieldLabel('EMAIL ADDRESS *'),
          TextField(
            controller: _contactCtrl,
            enabled: !_submitting,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              setState(() {
                _contactError = false;
                _localError = null;
              });
              context.read<AuthProvider>().clearError();
            },
            decoration: _portalInputDecoration(
              hint: 'name@gmail.com',
              hasError: _contactError,
              prefixIcon: const Icon(
                Icons.alternate_email_rounded,
                size: 18,
                color: _PortalAuthColors.slate400,
              ),
            ),
          ),
          const SizedBox(height: 12),

          _fieldLabel('YOUR NAME *'),
          TextField(
            controller: _nameCtrl,
            enabled: !_submitting,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _sendOtp(),
            onChanged: (_) {
              setState(() {
                _nameError = false;
                _localError = null;
              });
              context.read<AuthProvider>().clearError();
            },
            decoration: _portalInputDecoration(
              hint: 'Enter your full name',
              hasError: _nameError,
              prefixIcon: const Icon(
                Icons.person_outline_rounded,
                size: 18,
                color: _PortalAuthColors.slate400,
              ),
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: _rememberMe,
                  activeColor: _PortalAuthColors.primaryTeal,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _rememberMe = v ?? true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: _submitting
                      ? null
                      : () => setState(() => _rememberMe = !_rememberMe),
                  child: const Text(
                    'Keep me signed in on this device',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _PortalAuthColors.slate600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _PortalAuthColors.primaryTeal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _submitting ? null : _sendOtp,
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.sms_outlined, size: 17),
              label: Text(
                _submitting ? 'Sending OTP...' : 'Send OTP',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ] else ...[
          _statusBanner(
            message:
                'Verification code sent to ${auth.maskedPendingContact}. Please check your email inbox.',
            isError: false,
          ),

          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Text(
                'ENTER 6-DIGIT OTP',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: _PortalAuthColors.slate500,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: _PortalAuthColors.accentTeal,
                ),
                onPressed: _submitting
                    ? null
                    : () {
                        _otpCtrl.clear();
                        setState(() {
                          _otpError = false;
                          _localError = null;
                        });
                        auth.resetOtpFlow();
                      },
                child: const Text(
                  'Change Email',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _otpCtrl,
            enabled: !_submitting,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _verifyOtp(),
            onChanged: (_) {
              if (_otpError || _localError != null) {
                setState(() {
                  _otpError = false;
                  _localError = null;
                });
              }
              context.read<AuthProvider>().clearError();
            },
            style: GovStyles.tabular(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 8,
              color: _PortalAuthColors.slate900,
            ),
            textAlign: TextAlign.center,
            decoration: _portalInputDecoration(
              hint: '• • • • • •',
              hasError: _otpError,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 12),

          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _PortalAuthColors.primaryTeal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _submitting ? null : _verifyOtp,
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.verified_user_outlined, size: 17),
              label: Text(
                _submitting ? 'Verifying...' : 'Verify OTP & Enter Portal',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          Center(
            child: TextButton(
              onPressed: (_submitting || auth.resendCooldownSeconds > 0)
                  ? null
                  : () {
                      _otpCtrl.clear();
                      auth.requestOtp(
                        auth.pendingContact ?? _contactCtrl.text,
                        name: auth.pendingName ?? _nameCtrl.text.trim(),
                      );
                    },
              child: Text(
                auth.resendCooldownSeconds > 0
                    ? 'Resend OTP in ${auth.resendCooldownSeconds}s'
                    : 'Resend OTP',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],

        // Helpful Footer
        Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.only(top: 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _PortalAuthColors.slate100)),
          ),
          child: const Text(
            '24×7 PILGRIM HELPLINE: 112 • MEDICAL: 108 • SAFE BATHING GUIDE',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: _PortalAuthColors.slate400,
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: _PortalAuthColors.backdropBottom,
      body: _PilgrimBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: isWide
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 32,
                            offset: const Offset(0, 16),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Expanded(child: _LeftPilgrimWelcomePane()),
                            Expanded(
                              child: Material(
                                color: Colors.white,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 38,
                                    vertical: 34,
                                  ),
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 380),
                                      child: formCardContent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      elevation: 10,
                      shadowColor: Colors.black.withValues(alpha: 0.3),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _PortalAuthColors.slate200
                                .withValues(alpha: 0.8),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 26,
                        ),
                        child: formCardContent,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _LeftPilgrimWelcomePane extends StatelessWidget {
  const _LeftPilgrimWelcomePane();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            _PortalAuthColors.backdropBottom,
            _PortalAuthColors.backdropMid,
            _PortalAuthColors.backdropTop,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _PortalAuthColors.accentTeal,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'AP',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Godavari Pushkaralu 2027',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'PILGRIM FACILITY GUIDE',
                        style: TextStyle(
                          color: _PortalAuthColors.mint,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Plan a Safe & Peaceful Snanam',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Find less-crowded bathing ghats, free APSRTC shuttles & parking, drinking water kiosks, medical camps, toilets, and lost & found helpdesks near you.',
                  style: TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Column(
              children: [
                _featureTile(
                  Icons.temple_hindu_outlined,
                  const Color(0xFF34D399),
                  '12 PUSHKAR GHATS',
                  'Live crowd comfort & best time to visit',
                ),
                const SizedBox(height: 8),
                _featureTile(
                  Icons.water_drop_outlined,
                  const Color(0xFF38BDF8),
                  'DRINKING WATER & TOILETS',
                  'RO chilled water kiosks & sanitized bio-toilets',
                ),
                const SizedBox(height: 8),
                _featureTile(
                  Icons.directions_bus_outlined,
                  const Color(0xFFA7F3D0),
                  'FREE SHUTTLES & PARKING',
                  'Live parking availability across holding zones',
                ),
                const SizedBox(height: 8),
                _featureTile(
                  Icons.medical_services_outlined,
                  const Color(0xFFFCA5A5),
                  'MEDICAL CAMPS & HELPDESK',
                  '108 ambulances, first-aid & Lost & Found booths',
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              '26 June – 7 July 2027 • East Godavari, West Godavari & Khammam',
              style: TextStyle(
                color: _PortalAuthColors.slate400,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _featureTile(
    IconData icon,
    Color color,
    String title,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 11,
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
