import 'package:flutter/material.dart';

class AppColors {
  static const Color govNavy = Color(0xFF071827);
  static const Color govNavyLight = Color(0xFF0B2A3E);
  static const Color govGreen = Color(0xFF0B6B53);
  static const Color govTeal = Color(0xFF0D9488);
  static const Color accentMint = Color(0xFF2DD4BF);

  static const Color govBg = Color(0xFFF4F6F9);
  static const Color govCard = Color(0xFFFFFFFF);
  static const Color govSurfaceAlt = Color(0xFFF8FAFC);
  static const Color govSurfaceMuted = Color(0xFFF1F5F9);
  static const Color govBorder = Color(0xFFE2E8F0);
  static const Color govBorderStrong = Color(0xFFCBD5E1);

  static const Color govText = Color(0xFF0F172A);
  static const Color govSlate700 = Color(0xFF334155);
  static const Color govSecondary = Color(0xFF475569);
  static const Color govMuted = Color(0xFF64748B);
  static const Color govSubtle = Color(0xFF94A3B8);

  static const Color safeGreen = Color(0xFF10B981);
  static const Color warnOrange = Color(0xFFD97706);
  static const Color warnAmber = Color(0xFFF59E0B);
  static const Color busyOrange = Color(0xFFEA580C);
  static const Color busyBright = Color(0xFFF97316);
  static const Color critRed = Color(0xFFDC2626);
  static const Color critBright = Color(0xFFEF4444);
  static const Color critDark = Color(0xFFB91C1C);
  static const Color emeraldText = Color(0xFF047857);

  static const Color safeBadgeBg = Color(0xFFE6F4EA);
  static const Color safeBadgeText = Color(0xFF137333);
  static const Color warnBadgeBg = Color(0xFFFEF7E0);
  static const Color warnBadgeText = Color(0xFFB06000);
  static const Color busyBadgeBg = Color(0xFFFFF0E6);
  static const Color critBadgeBg = Color(0xFFFCE8E6);
  static const Color critBadgeText = Color(0xFFC5221F);

  static const Color mainStatBg = Color(0xFFF0FDF4);
  static const Color mainStatBorder = Color(0xFFBBF7D0);

  static const Color authNavy = Color(0xFF172554);
  static const Color authBlue = Color(0xFF1E3A8A);

  static const Color waterBlue = Color(0xFF0284C7);
  static const Color rescuePurple = Color(0xFF7C3AED);
  static const Color transportEmerald = Color(0xFF059669);
  static const Color indigoOperator = Color(0xFF4F46E5);
  static const Color linkBlue = Color(0xFF2563EB);
}

class GovStyles {
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle tabular({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: tabularFigures,
    );
  }

  static BoxDecoration govCardDecoration({
    Color color = AppColors.govCard,
    Color borderColor = AppColors.govBorder,
    double borderRadius = 8,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: borderColor),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0A0F172A),
          blurRadius: 4,
          offset: Offset(0, 1),
        ),
      ],
    );
  }

  static BoxDecoration dashboardCardDecoration({
    Color color = AppColors.govCard,
    Color borderColor = AppColors.govBorderStrong,
    double borderRadius = 6,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: borderColor),
      boxShadow: const [
        BoxShadow(
          color: Color(0x080F172A),
          blurRadius: 4,
          offset: Offset(0, 2),
        ),
      ],
    );
  }
}

class AppTheme {
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.govBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.govTeal,
        primary: AppColors.govTeal,
        secondary: AppColors.govNavy,
        surface: AppColors.govCard,
        error: AppColors.critRed,
      ),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          color: AppColors.govText,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        titleLarge: TextStyle(
          color: AppColors.govText,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: AppColors.govText,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        bodyMedium: TextStyle(
          color: AppColors.govText,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          color: AppColors.govSecondary,
          height: 1.4,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.govNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.govCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: AppColors.govBorder),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.govBorder,
        thickness: 1,
        space: 1,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.govSlate700,
          side: const BorderSide(color: AppColors.govBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.govGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        hintStyle: const TextStyle(color: AppColors.govSubtle, fontSize: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.govBorderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.govBorderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.govTeal, width: 1.5),
        ),
      ),
    );
  }
}

/// Animated blinking / pinging status dot matching `.hud-status-dot`,
/// `.heatmap-pulse-dot`, `.cctv-live-dot`, and Tailwind `animate-ping`.
class PulseDot extends StatefulWidget {
  final Color color;
  final double size;
  final bool pingRing;

  const PulseDot({
    super.key,
    required this.color,
    this.size = 6,
    this.pingRing = false,
  });

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.pingRing ? 1500 : 1200),
    )..repeat(reverse: !widget.pingRing);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pingRing) {
      return SizedBox(
        width: widget.size * 2.2,
        height: widget.size * 2.2,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) {
                final scale = 1.0 + (_ctrl.value * 1.15);
                final opacity = (1.0 - _ctrl.value) * 0.7;
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: opacity),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      );
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final opacity = 0.25 + (_ctrl.value * 0.75);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: opacity),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.35),
                blurRadius: 6,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable `.gov-header-card` matching PushkarNigha_WEB pages.
class GovHeaderCard extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String? description;
  final Widget? trailing;

  const GovHeaderCard({
    super.key,
    required this.eyebrow,
    required this.title,
    this.description,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: GovStyles.govCardDecoration(),
      child: LayoutBuilder(
        builder: (context, c) {
          final isNarrow = c.maxWidth < 620;
          final headerText = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: AppColors.govGreen,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.45,
                  color: AppColors.govText,
                  height: 1.2,
                ),
              ),
              if (description != null) ...[
                const SizedBox(height: 4),
                Text(
                  description!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.govSubtle,
                  ),
                ),
              ],
            ],
          );

          if (trailing == null) return headerText;
          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                headerText,
                const SizedBox(height: 10),
                trailing!,
              ],
            );
          }
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: headerText),
              const SizedBox(width: 12),
              trailing!,
            ],
          );
        },
      ),
    );
  }
}

/// Shared rush-level card styling and location-based safety ranking for ghat cards.
class GhatSafetyHelper {
  static Color accentColor(double density) {
    if (density < 30) return AppColors.safeGreen;
    if (density <= 55) return AppColors.warnOrange;
    if (density <= 80) return AppColors.busyOrange;
    return AppColors.critRed;
  }

  static Color cardBgColor(double density) {
    if (density < 30) return const Color(0xFFECFDF5); // Safe / Peaceful green tint
    if (density <= 55) return const Color(0xFFFFFBEB); // Moderate amber tint
    if (density <= 80) return const Color(0xFFFFF7ED); // Busy orange tint
    return const Color(0xFFFEF2F2); // Heavy rush red tint
  }

  static Color cardBorderColor(double density) {
    if (density < 30) return AppColors.safeGreen.withValues(alpha: 0.45);
    if (density <= 55) return AppColors.warnOrange.withValues(alpha: 0.45);
    if (density <= 80) return AppColors.busyOrange.withValues(alpha: 0.50);
    return AppColors.critRed.withValues(alpha: 0.55);
  }

  static String comfortLabel(double density) {
    if (density < 30) return 'Peaceful • Safe';
    if (density <= 55) return 'Moderate';
    if (density <= 80) return 'Busy';
    return 'Heavy Rush';
  }

  /// Lower score = safer and closer to the user's current location.
  static double safetyRankScore(double density, double? distanceKm) {
    final rushWeight = density > 55 ? density * 1.6 : density;
    if (distanceKm == null) return rushWeight;
    return rushWeight + (distanceKm * 0.65);
  }
}
