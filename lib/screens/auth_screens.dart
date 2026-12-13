import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class _AuthColors {
  static const Color backdrop = Color(0xFF020617);
  static const Color navyPrimary = AppColors.authNavy; // #172554
  static const Color navyAccent = AppColors.authBlue; // #1E3A8A
  static const Color slate900 = AppColors.govText; // #0F172A
  static const Color slate600 = AppColors.govSecondary; // #475569
  static const Color slate500 = AppColors.govMuted; // #64748B
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate200 = AppColors.govBorder; // #E2E8F0
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color amber50 = Color(0xFFFFFBEB);
  static const Color amber200 = Color(0xFFFDE68A);
  static const Color amber600 = AppColors.warnOrange; // #D97706
  static const Color red50 = Color(0xFFFEF2F2);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red800 = Color(0xFF991B1B);
  static const Color emerald50 = Color(0xFFECFDF5);
  static const Color emerald200 = Color(0xFFA7F3D0);
  static const Color emerald600 = AppColors.transportEmerald; // #059669
  static const Color emerald800 = Color(0xFF065F46);
}

class _SurveillanceBackdrop extends StatelessWidget {
  final Widget child;
  const _SurveillanceBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.3),
          radius: 1.35,
          colors: [Color(0xFF0F172A), Color(0xFF071120), _AuthColors.backdrop],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _SurveillanceGridPainter()),
          ),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

class _SurveillanceGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1;
    const step = 32.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

InputDecoration _webAuthInputDecoration({
  required String hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool hasError = false,
  Color focusColor = _AuthColors.navyPrimary,
}) {
  final borderRadius = BorderRadius.circular(8);
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(
      color: _AuthColors.slate400,
      fontSize: 13.5,
      fontWeight: FontWeight.w400,
    ),
    filled: true,
    fillColor: _AuthColors.slate50,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(
        color: hasError ? const Color(0xFFF87171) : _AuthColors.slate200,
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(
        color: hasError ? const Color(0xFFF87171) : _AuthColors.slate200,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(color: focusColor, width: 1.6),
    ),
  );
}

Widget _authFieldLabel(String text, {TextAlign textAlign = TextAlign.left}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      textAlign: textAlign,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.3,
        color: _AuthColors.slate500,
      ),
    ),
  );
}

Widget _authAlertBanner({required String message, bool isError = true}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: isError ? _AuthColors.red50 : _AuthColors.emerald50,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: isError ? _AuthColors.red200 : _AuthColors.emerald200,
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
                : Icons.check_circle_outline_rounded,
            size: 16,
            color: isError ? AppColors.critRed : _AuthColors.emerald600,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: isError ? _AuthColors.red800 : _AuthColors.emerald800,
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
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _rememberMe = true;
  bool _submitting = false;
  bool _emailError = false;
  bool _passError = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _loadSavedEmail();
  }

  Future<void> _loadSavedEmail() async {
    final saved = await context.read<AuthProvider>().getSavedEmail();
    if (!mounted) return;
    if (saved != null && saved.isNotEmpty && _emailCtrl.text.isEmpty) {
      _emailCtrl.text = saved;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final emailEmpty = _emailCtrl.text.trim().isEmpty;
    final passEmpty = _passCtrl.text.trim().isEmpty;

    if (emailEmpty || passEmpty) {
      setState(() {
        _emailError = emailEmpty;
        _passError = passEmpty;
        _localError = 'Please enter your credentials to continue.';
      });
      return;
    }

    setState(() {
      _emailError = false;
      _passError = false;
      _localError = null;
      _submitting = true;
    });

    await context.read<AuthProvider>().login(
      _emailCtrl.text,
      _passCtrl.text,
      rememberMe: _rememberMe,
    );
    if (mounted) setState(() => _submitting = false);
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
        // Logo & Government Headings (mirrors app/login/page.tsx)
        Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _AuthColors.navyPrimary,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _AuthColors.slate200.withValues(alpha: 0.5),
                ),
                boxShadow: [
                  BoxShadow(
                    color: _AuthColors.navyPrimary.withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Text(
                'PN',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Pushkara Nigha',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _AuthColors.slate900,
                letterSpacing: -0.4,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'AI CROWD COMMAND CENTER',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
                color: _AuthColors.navyAccent,
              ),
            ),
            Container(
              width: 32,
              height: 1,
              margin: const EdgeInsets.symmetric(vertical: 11),
              color: _AuthColors.navyAccent.withValues(alpha: 0.2),
            ),
            const Text(
              'GOVT. OF ANDHRA PRADESH',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: _AuthColors.slate500,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _AuthColors.amber50,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: _AuthColors.amber200),
              ),
              child: const Text(
                'RESTRICTED OPERATIONAL PORTAL',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: _AuthColors.amber600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),

        if (activeError != null)
          _authAlertBanner(message: activeError, isError: true),

        _authFieldLabel('EMAIL ADDRESS'),
        TextField(
          controller: _emailCtrl,
          enabled: !_submitting,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_emailError || _localError != null) {
              setState(() {
                _emailError = false;
                _localError = null;
              });
            }
            context.read<AuthProvider>().clearError();
          },
          decoration: _webAuthInputDecoration(
            hint: 'officer@ap.gov.in',
            hasError: _emailError,
            prefixIcon: const Icon(
              Icons.person_outline_rounded,
              size: 18,
              color: _AuthColors.slate400,
            ),
          ),
        ),
        const SizedBox(height: 14),

        _authFieldLabel('SECURE PASSWORD'),
        TextField(
          controller: _passCtrl,
          enabled: !_submitting,
          obscureText: _obscure,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_passError || _localError != null) {
              setState(() {
                _passError = false;
                _localError = null;
              });
            }
            context.read<AuthProvider>().clearError();
          },

          decoration: _webAuthInputDecoration(
            hint: '••••••••••••',
            hasError: _passError,
            prefixIcon: const Icon(
              Icons.lock_outline_rounded,
              size: 18,
              color: _AuthColors.slate400,
            ),
            suffixIcon: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(52, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: _AuthColors.slate500,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
              child: Text(
                _obscure ? 'SHOW' : 'HIDE',
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: _AuthColors.slate500,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Remember me & Forgot Password
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: _submitting
                      ? null
                      : () => setState(() => _rememberMe = !_rememberMe),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: Checkbox(
                            value: _rememberMe,
                            activeColor: _AuthColors.navyPrimary,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            onChanged: _submitting
                                ? null
                                : (v) =>
                                      setState(() => _rememberMe = v ?? true),
                          ),
                        ),
                        const SizedBox(width: 7),
                        const Text(
                          'Remember me',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _AuthColors.slate600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: _AuthColors.navyAccent,
                ),
                onPressed: _submitting
                    ? null
                    : () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ForgotPasswordScreen(),
                          ),
                        );
                      },
                icon: const Icon(Icons.vpn_key_outlined, size: 13),
                label: const Text(
                  'Forgot Password?',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Submit Button (matches app/login/page.tsx #172554 -> #1E3A8A)
        SizedBox(
          height: 46,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _AuthColors.navyPrimary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _AuthColors.navyPrimary.withValues(
                alpha: 0.7,
              ),
              disabledForegroundColor: Colors.white,
              elevation: 2,
              shadowColor: _AuthColors.navyPrimary.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Authenticating...',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 15),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Secure Authorized Login',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),

        // Security Footer (mirrors app/login/page.tsx lines 174-178)
        Container(
          margin: const EdgeInsets.only(top: 20),
          padding: const EdgeInsets.only(top: 14),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _AuthColors.slate100)),
          ),
          child: const Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 11,
                    color: _AuthColors.slate400,
                  ),
                  SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'AUTHORIZED PERSONNEL ONLY',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                        color: _AuthColors.slate400,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 3),
              Text(
                'AES-256 ENCRYPTION ACTIVE • NODE IP MONITORED',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                  color: _AuthColors.slate400,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: _AuthColors.backdrop,
      body: _SurveillanceBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: isWide
                // Wide / Tablet Split Layout (mirrors LoginLayout.jsx)
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 36,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: _LeftSurveillancePane()),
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
                                      constraints: const BoxConstraints(
                                        maxWidth: 380,
                                      ),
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
                // Mobile Centered White Card (mirrors app/login/page.tsx)
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 425),
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      elevation: 10,
                      shadowColor: Colors.black.withValues(alpha: 0.35),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _AuthColors.slate200.withValues(alpha: 0.7),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 26,
                          vertical: 28,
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

class _LeftSurveillancePane extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [_AuthColors.backdrop, Color(0xFF0A192F), Color(0xFF071827)],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _SurveillanceGridPainter()),
          ),
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top branding bar
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _AuthColors.emerald600,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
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
                            'ICCC Security Network',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'NODE GODAVARI-WEST',
                            style: TextStyle(
                              color: Color(0xFF34D399),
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

                const SizedBox(height: 22),

                // Hero description
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: const Color(0xFF10B981)
                              .withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 7, color: Color(0xFF10B981)),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'ACTIVE COMMAND CENTER',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFF34D399),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Pushkara Nigha',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    const Text(
                      '— AI Crowd Command Preview',
                      style: TextStyle(
                        color: Color(0xFF34D399),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Real-time intelligent telemetry, devotee capacity threshold vectors, and rapid response routing for official smart city corridors.',
                      style: TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 11.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 5 Glassmorphic Preview Cards (mirrors LoginLayout.jsx)
                Column(
                  children: [
                    _glassMetricTile(
                      Icons.location_on_outlined,
                      Color(0xFF60A5FA),
                      'ACTIVE BATHING GHATS',
                      '12 Districts Sectors Monitored',
                    ),
                    const SizedBox(height: 8),
                    _glassMetricTile(
                      Icons.groups_outlined,
                      Color(0xFF34D399),
                      'LIVE DEVOTEE CROWD',
                      '24,340 dev Flow Calibrated',
                    ),
                    const SizedBox(height: 8),
                    _glassMetricTile(
                      Icons.videocam_outlined,
                      Color(0xFFC084FC),
                      'ACTIVE AI VIDEO FEEDS',
                      '112 streaming smart feeds',
                    ),
                    const SizedBox(height: 8),
                    _glassMetricTile(
                      Icons.warning_amber_rounded,
                      Color(0xFFFBBF24),
                      'NEURAL ALERTS CATALOGED',
                      '2 Critical anomalies active',
                    ),
                    const SizedBox(height: 8),
                    _glassMetricTile(
                      Icons.shield_outlined,
                      Color(0xFF22D3EE),
                      'ICCC SECURE NODE STATUS',
                      'Secured • 38ms latency',
                      valueColor: const Color(0xFF34D399),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Integrated Operations Center',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _AuthColors.slate400,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'AP-ICCC NODE 04',
                        style: TextStyle(
                          color: _AuthColors.slate400,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassMetricTile(
    IconData icon,
    Color iconColor,
    String label,
    String value, {
    Color valueColor = Colors.white,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 15, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: _AuthColors.slate400,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _api = ApiService();
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  int _step = 1;
  bool _loading = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  String? _msg;
  String? _err;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    FocusScope.of(context).unfocus();
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() {
        _err = 'Please enter your official email.';
        _msg = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _err = null;
      _msg = null;
    });
    try {
      final res = await _api.post(
        '/api/auth/forgot-password',
        data: {'email': email},
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (res['success'] == true) {
          _step = 2;
          _msg = res['message']?.toString() ?? 'OTP sent to your email.';
        } else {
          _err = res['error']?.toString() ?? 'Failed to request OTP.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'Network error occurred.';
      });
    }
  }

  Future<void> _verifyOtp() async {
    FocusScope.of(context).unfocus();
    final otp = _otpCtrl.text.trim();
    if (otp.isEmpty) {
      setState(() {
        _err = 'Please enter the 6-digit OTP.';
        _msg = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _err = null;
      _msg = null;
    });
    try {
      final res = await _api.post(
        '/api/auth/verify-otp',
        data: {'email': _emailCtrl.text.trim(), 'otp': otp},
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (res['success'] == true) {
          _step = 3;
          _msg = 'OTP Verified.';
        } else {
          _err = res['error']?.toString() ?? 'Invalid OTP.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'Network error occurred.';
      });
    }
  }

  Future<void> _resetPassword() async {
    FocusScope.of(context).unfocus();
    if (_passCtrl.text.length < 8) {
      setState(() {
        _err = 'Password must be at least 8 characters.';
        _msg = null;
      });
      return;
    }
    if (_passCtrl.text != _confirmCtrl.text) {
      setState(() {
        _err = 'Passwords do not match.';
        _msg = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _err = null;
      _msg = null;
    });
    try {
      final res = await _api.post(
        '/api/auth/reset-password',
        data: {
          'email': _emailCtrl.text.trim(),
          'otp': _otpCtrl.text.trim(),
          'newPassword': _passCtrl.text,
        },
      );
      if (!mounted) return;
      setState(() => _loading = false);
      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset successful. Please sign in.'),
          ),
        );
        Navigator.pop(context);
      } else {
        setState(
          () => _err = res['error']?.toString() ?? 'Failed to reset password.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'Network error occurred.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _AuthColors.backdrop,
      body: _SurveillanceBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 425),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _AuthColors.slate200.withValues(alpha: 0.7),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 28,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Header (mirrors app/forgot-password/page.tsx)
                    Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _AuthColors.navyPrimary,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _AuthColors.slate200.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: const Icon(
                            Icons.vpn_key_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Password Recovery',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: _AuthColors.slate900,
                            letterSpacing: -0.4,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'SECURE VERIFICATION PROCESS',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                            color: _AuthColors.navyAccent,
                          ),
                        ),
                        Container(
                          width: 32,
                          height: 1,
                          margin: const EdgeInsets.symmetric(vertical: 11),
                          color: _AuthColors.navyAccent.withValues(alpha: 0.2),
                        ),
                        // 3-step indicator pills
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [1, 2, 3].map((s) {
                            final isCurrent = s == _step;
                            final isDone = s < _step;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              height: 4,
                              width: isCurrent ? 32 : 16,
                              decoration: BoxDecoration(
                                color: isCurrent
                                    ? _AuthColors.navyPrimary
                                    : isDone
                                    ? AppColors.safeGreen
                                    : _AuthColors.slate200,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    if (_err != null)
                      _authAlertBanner(message: _err!, isError: true),
                    if (_msg != null)
                      _authAlertBanner(message: _msg!, isError: false),

                    if (_step == 1) ...[
                      _authFieldLabel('EMAIL ADDRESS'),
                      TextField(
                        controller: _emailCtrl,
                        enabled: !_loading,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _sendOtp(),
                        decoration: _webAuthInputDecoration(
                          hint: 'officer@ap.gov.in',
                          prefixIcon: const Icon(
                            Icons.email_outlined,
                            size: 18,
                            color: _AuthColors.slate400,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _AuthColors.navyPrimary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: _loading ? null : _sendOtp,
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Request OTP',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward_rounded, size: 16),
                                  ],
                                ),
                        ),
                      ),
                    ] else if (_step == 2) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text.rich(
                          TextSpan(
                            text: 'We sent a 6-digit OTP to ',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _AuthColors.slate500,
                            ),
                            children: [
                              TextSpan(
                                text: _emailCtrl.text.trim(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _AuthColors.slate900,
                                ),
                              ),
                              const TextSpan(text: '.'),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      _authFieldLabel(
                        'ENTER OTP CODE',
                        textAlign: TextAlign.center,
                      ),
                      TextField(
                        controller: _otpCtrl,
                        enabled: !_loading,
                        maxLength: 6,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _verifyOtp(),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 10,
                          fontFamily: 'monospace',
                          color: _AuthColors.slate900,
                        ),
                        decoration: _webAuthInputDecoration(hint: '------')
                            .copyWith(
                              counterText: '',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                            ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _AuthColors.navyPrimary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: _loading ? null : _verifyOtp,
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Verify & Continue',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward_rounded, size: 16),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => setState(() {
                                _step = 1;
                                _err = null;
                                _msg = null;
                              }),
                        child: const Text(
                          'Change Email / Resend OTP',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _AuthColors.navyAccent,
                          ),
                        ),
                      ),
                    ] else ...[
                      _authFieldLabel('NEW PASSWORD'),
                      TextField(
                        controller: _passCtrl,
                        enabled: !_loading,
                        obscureText: _obscureNew,
                        textInputAction: TextInputAction.next,
                        decoration: _webAuthInputDecoration(
                          hint: '••••••••',
                          prefixIcon: const Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: _AuthColors.slate400,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureNew
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                              color: _AuthColors.slate400,
                            ),
                            onPressed: () =>
                                setState(() => _obscureNew = !_obscureNew),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _authFieldLabel('CONFIRM PASSWORD'),
                      TextField(
                        controller: _confirmCtrl,
                        enabled: !_loading,
                        obscureText: _obscureConfirm,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _resetPassword(),
                        decoration: _webAuthInputDecoration(
                          hint: '••••••••',
                          prefixIcon: const Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: _AuthColors.slate400,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirm
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                              color: _AuthColors.slate400,
                            ),
                            onPressed: () => setState(
                              () => _obscureConfirm = !_obscureConfirm,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _AuthColors.emerald600,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: _loading ? null : _resetPassword,
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Update Secure Password',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Icon(Icons.lock_outline_rounded, size: 15),
                                  ],
                                ),
                        ),
                      ),
                    ],

                    Container(
                      margin: const EdgeInsets.only(top: 18),
                      padding: const EdgeInsets.only(top: 12),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: _AuthColors.slate100),
                        ),
                      ),
                      child: Center(
                        child: TextButton(
                          onPressed: _loading
                              ? null
                              : () => Navigator.pop(context),
                          child: const Text(
                            'Return to Secure Login',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _AuthColors.slate400,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _curCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confCtrl = TextEditingController();
  bool _loading = false;
  bool _obscureCur = true;
  bool _obscureNew = true;
  bool _obscureConf = true;
  String? _err;

  @override
  void dispose() {
    _curCtrl.dispose();
    _newCtrl.dispose();
    _confCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_curCtrl.text.isEmpty) {
      setState(() => _err = 'Please enter your current temporary password.');
      return;
    }
    if (_newCtrl.text != _confCtrl.text) {
      setState(() => _err = 'New passwords do not match.');
      return;
    }
    if (_newCtrl.text.length < 8) {
      setState(() => _err = 'Password must be at least 8 characters long.');
      return;
    }

    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final res = await ApiService().post(
        '/api/auth/change-password',
        data: {'currentPassword': _curCtrl.text, 'newPassword': _newCtrl.text},
      );
      if (!mounted) return;
      setState(() => _loading = false);
      if (res['success'] == true) {
        await context.read<AuthProvider>().markPasswordChanged();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password updated successfully.')),
        );
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      } else {
        setState(
          () => _err = res['error']?.toString() ?? 'Failed to update password',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'An unexpected error occurred.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    return Scaffold(
      backgroundColor: _AuthColors.slate50,
      appBar: canPop
          ? AppBar(
              backgroundColor: Colors.transparent,
              foregroundColor: _AuthColors.slate900,
              elevation: 0,
              title: const Text(
                'Security Update',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header (mirrors app/change-password/page.jsx)
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.govGreen,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.govGreen.withValues(alpha: 0.25),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Security Update Required',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: _AuthColors.slate900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'For security reasons, authorized personnel must change their temporary password upon first login.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: _AuthColors.slate600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),

                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _AuthColors.slate100),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A)
                              .withValues(alpha: 0.06),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_err != null)
                          _authAlertBanner(message: _err!, isError: true),

                        _authFieldLabel('TEMPORARY PASSWORD'),
                        TextField(
                          controller: _curCtrl,
                          enabled: !_loading,
                          obscureText: _obscureCur,
                          textInputAction: TextInputAction.next,
                          decoration: _webAuthInputDecoration(
                            hint: 'Enter current password',
                            focusColor: AppColors.govTeal,
                            prefixIcon: const Icon(
                              Icons.vpn_key_outlined,
                              size: 18,
                              color: _AuthColors.slate400,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureCur
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: _AuthColors.slate400,
                              ),
                              onPressed: () =>
                                  setState(() => _obscureCur = !_obscureCur),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        _authFieldLabel('NEW PASSWORD'),
                        TextField(
                          controller: _newCtrl,
                          enabled: !_loading,
                          obscureText: _obscureNew,
                          textInputAction: TextInputAction.next,
                          decoration: _webAuthInputDecoration(
                            hint: 'Create new secure password',
                            focusColor: AppColors.govTeal,
                            prefixIcon: const Icon(
                              Icons.shield_outlined,
                              size: 18,
                              color: _AuthColors.slate400,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureNew
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: _AuthColors.slate400,
                              ),
                              onPressed: () =>
                                  setState(() => _obscureNew = !_obscureNew),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        _authFieldLabel('CONFIRM NEW PASSWORD'),
                        TextField(
                          controller: _confCtrl,
                          enabled: !_loading,
                          obscureText: _obscureConf,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          decoration: _webAuthInputDecoration(
                            hint: 'Confirm new password',
                            focusColor: AppColors.govTeal,
                            prefixIcon: const Icon(
                              Icons.shield_outlined,
                              size: 18,
                              color: _AuthColors.slate400,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConf
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: _AuthColors.slate400,
                              ),
                              onPressed: () =>
                                  setState(() => _obscureConf = !_obscureConf),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.govGreen, AppColors.govTeal],
                            ),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.govGreen.withValues(
                                  alpha: 0.25,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: _loading ? null : _submit,
                            child: Text(
                              _loading
                                  ? 'Updating Security Credentials...'
                                  : 'Update Password & Continue',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
