import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/service_data.dart';

class MedicalAnalyticsPanel extends StatelessWidget {
  final List<ServiceItem> medicalItems;

  const MedicalAnalyticsPanel({super.key, this.medicalItems = const []});

  @override
  Widget build(BuildContext context) {
    final total = medicalItems.length;
    final operational =
        medicalItems.where((i) => i.status == 'operational').length;
    final busyCamps = medicalItems
        .where((i) => i.status == 'attention' || i.status == 'critical')
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 760 ? 4 : 2;
            const spacing = 10.0;
            final width =
                ((constraints.maxWidth - spacing * (columns - 1) - 0.5) /
                        columns)
                    .floorToDouble();
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: width,
                  child: _kpiCard(
                    label: 'Medical Camps Open',
                    value: '$total',
                    subtitle: '$operational camps normal load',
                    icon: Icons.medical_services_outlined,
                    iconColor: AppColors.critRed,
                    titleColor: AppColors.govMuted,
                    valueColor: AppColors.govText,
                    subtitleColor: const Color(0xFF94A3B8),
                    bg: Colors.white,
                    border: AppColors.govBorder,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _kpiCard(
                    label: 'High-Demand Bays',
                    value: '$busyCamps',
                    subtitle: 'Extra medics & ORS active',
                    icon: Icons.monitor_heart_outlined,
                    iconColor: AppColors.warnOrange,
                    titleColor: const Color(0xFF92400E),
                    valueColor: const Color(0xFF78350F),
                    subtitleColor: const Color(0xFFB45309),
                    bg: const Color(0x66FFFBEB),
                    border: const Color(0xFFFDE68A),
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _kpiCard(
                    label: 'ORS & Hydration Care',
                    value: '12 Ghats',
                    subtitle: 'Free heatstroke & first aid',
                    icon: Icons.health_and_safety_outlined,
                    iconColor: AppColors.transportEmerald,
                    titleColor: const Color(0xFF065F46),
                    valueColor: const Color(0xFF064E3B),
                    subtitleColor: const Color(0xFF047857),
                    bg: const Color(0x66ECFDF5),
                    border: const Color(0xFFA7F3D0),
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _kpiCard(
                    label: '108 Fleet & Doctors',
                    value: '14 / 50',
                    subtitle: '14 ambulances · 50 medics',
                    icon: Icons.local_hospital_outlined,
                    iconColor: AppColors.waterBlue,
                    titleColor: const Color(0xFF075985),
                    valueColor: const Color(0xFF0C4A6E),
                    subtitleColor: const Color(0xFF0369A1),
                    bg: const Color(0x66F0F9FF),
                    border: const Color(0xFFBAE6FD),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0x66FEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xB3FECACA)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 560;
          final titleRow = Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.critRed,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(Icons.medical_services_outlined,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Medical Camps & 108 Ambulance Readiness',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.govText,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Free first-aid camps, ORS heatstroke care & 108 ambulances across all 12 ghats.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.govSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final helplineBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_hospital_outlined,
                    size: 13, color: Color(0xFFB91C1C)),
                SizedBox(width: 5),
                Flexible(
                  child: Text(
                    'FREE 108 EMERGENCY HELPLINE',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ),
              ],
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleRow,
                const SizedBox(height: 8),
                helplineBadge,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: titleRow),
              const SizedBox(width: 10),
              helplineBadge,
            ],
          );
        },
      ),
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color titleColor,
    required Color valueColor,
    required Color subtitleColor,
    required Color bg,
    required Color border,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(icon, size: 15, color: iconColor),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: GovStyles.tabular(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 10, color: subtitleColor),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
