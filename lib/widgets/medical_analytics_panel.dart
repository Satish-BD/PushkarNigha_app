import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/service_data.dart';

class _MedicalTrendPoint {
  final String label;
  final double heatCases;
  final double firstAid;
  final double resolved;

  const _MedicalTrendPoint({
    required this.label,
    required this.heatCases,
    required this.firstAid,
    required this.resolved,
  });
}

class _GhatMedicalLoad {
  final String name;
  final int treated;
  final int doctors;
  final int ambulances;

  const _GhatMedicalLoad({
    required this.name,
    required this.treated,
    required this.doctors,
    required this.ambulances,
  });
}

const List<_MedicalTrendPoint> _medicalTrendData = [
  _MedicalTrendPoint(label: 'Day 1\n26 Jun', heatCases: 42, firstAid: 28, resolved: 66),
  _MedicalTrendPoint(label: 'Day 2\n27 Jun', heatCases: 55, firstAid: 34, resolved: 84),
  _MedicalTrendPoint(label: 'Day 3\n28 Jun', heatCases: 71, firstAid: 41, resolved: 106),
  _MedicalTrendPoint(label: 'Day 4\n29 Jun', heatCases: 84, firstAid: 49, resolved: 127),
  _MedicalTrendPoint(label: 'Day 5\n30 Jun', heatCases: 63, firstAid: 38, resolved: 96),
  _MedicalTrendPoint(label: 'Day 6\n01 Jul', heatCases: 58, firstAid: 35, resolved: 89),
  _MedicalTrendPoint(label: 'Day 7\n02 Jul', heatCases: 67, firstAid: 40, resolved: 101),
];

const List<_GhatMedicalLoad> _ghatMedicalLoad = [
  _GhatMedicalLoad(name: 'Pushkar', treated: 184, doctors: 14, ambulances: 4),
  _GhatMedicalLoad(name: 'Dowleswaram', treated: 142, doctors: 10, ambulances: 3),
  _GhatMedicalLoad(name: 'Goshpada', treated: 96, doctors: 8, ambulances: 2),
  _GhatMedicalLoad(name: 'Kotipalli', treated: 64, doctors: 6, ambulances: 2),
  _GhatMedicalLoad(name: 'Kovvur', treated: 78, doctors: 7, ambulances: 2),
  _GhatMedicalLoad(name: 'Narasapur', treated: 52, doctors: 5, ambulances: 1),
];

class MedicalAnalyticsPanel extends StatelessWidget {
  final List<ServiceItem> medicalItems;

  const MedicalAnalyticsPanel({super.key, this.medicalItems = const []});

  @override
  Widget build(BuildContext context) {
    final total = medicalItems.length;
    final operational = medicalItems.where((i) => i.status == 'operational').length;
    final triageOpen = medicalItems
        .where((i) => i.status == 'attention' || i.status == 'critical')
        .length;
    final resolvedLocked = medicalItems.where((i) => i.status == 'resolved').length;
    final resolutionRate = total > 0 ? ((resolvedLocked / total) * 100).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 760 ? 4 : 2;
            const spacing = 10.0;
            final width = ((constraints.maxWidth - spacing * (columns - 1) - 0.5) / columns).floorToDouble();
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: width,
                  child: _kpiCard(
                    label: 'Active Camps & Logs',
                    value: '$total',
                    subtitle: '$operational camps operational',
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
                    label: 'Pending Triage',
                    value: '$triageOpen',
                    subtitle: 'Awaiting dispatch / resolution',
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
                    label: 'Closed & Locked',
                    value: '$resolvedLocked',
                    subtitle: '$resolutionRate% finalized (immutable)',
                    icon: Icons.lock_outline,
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
                    subtitle: '14 ambulances · 50 medics deployed',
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
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _trendChart()),
                  const SizedBox(width: 14),
                  Expanded(child: _ghatLoadBarChart()),
                ],
              );
            }
            return Column(
              children: [
                _trendChart(),
                const SizedBox(height: 14),
                _ghatLoadBarChart(),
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
                child: const Icon(Icons.monitor_heart, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Medical & Emergency Triage Analytics',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.govText),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Live camp readiness, 108 ambulance response, and immutable finalized case logs.',
                      style: TextStyle(fontSize: 11, color: AppColors.govSecondary),
                    ),
                  ],
                ),
              ),
            ],
          );

          final lockBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 12, color: Color(0xFFB91C1C)),
                SizedBox(width: 5),
                Flexible(
                  child: Text(
                    'RESOLVED RECORDS LOCKED (NO REOPEN / EDIT)',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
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
                lockBadge,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: titleRow),
              const SizedBox(width: 10),
              lockBadge,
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
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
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
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: titleColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(icon, size: 16, color: iconColor),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: valueColor,
              fontFamily: 'monospace',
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

  Widget _chartCard({
    required Widget child,
    required String title,
    required String subtitle,
    required String badge,
    required Color badgeColor,
    required Color badgeBg,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.govBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.govText)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 10, color: AppColors.govMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _trendChart() {
    return _chartCard(
      title: 'Daily Triage & Treatment Trend',
      subtitle: 'Heat exhaustion, first-aid cases, and finalized closures by date',
      badge: 'DMHO Live',
      badgeColor: const Color(0xFFB91C1C),
      badgeBg: const Color(0xFFFEF2F2),
      child: Column(
        children: [
          SizedBox(
            height: 210,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: 140,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  horizontalInterval: 35,
                  verticalInterval: 1,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.govBorder,
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                  getDrawingVerticalLine: (_) => const FlLine(
                    color: Color(0xFFF1F5F9),
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 35,
                      getTitlesWidget: (value, _) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 9.5, color: AppColors.govMuted),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: 1,
                      getTitlesWidget: (value, _) {
                        final i = value.toInt();
                        if (i < 0 || i >= _medicalTrendData.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            _medicalTrendData[i].label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 8.5, color: AppColors.govMuted, height: 1.15),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppColors.govNavy.withValues(alpha: 0.92),
                    getTooltipItems: (spots) {
                      return spots.map((spot) {
                        final label = switch (spot.barIndex) {
                          0 => 'Heat',
                          1 => 'First Aid',
                          _ => 'Closed',
                        };
                        return LineTooltipItem(
                          '$label: ${spot.y.toInt()}',
                          const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < _medicalTrendData.length; i++)
                        FlSpot(i.toDouble(), _medicalTrendData[i].heatCases),
                    ],
                    isCurved: true,
                    color: AppColors.critRed,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.critRed.withValues(alpha: 0.28),
                          AppColors.critRed.withValues(alpha: 0.02),
                        ],
                      ),
                    ),
                  ),
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < _medicalTrendData.length; i++)
                        FlSpot(i.toDouble(), _medicalTrendData[i].firstAid),
                    ],
                    isCurved: true,
                    color: AppColors.warnOrange,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < _medicalTrendData.length; i++)
                        FlSpot(i.toDouble(), _medicalTrendData[i].resolved),
                    ],
                    isCurved: true,
                    color: AppColors.transportEmerald,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.transportEmerald.withValues(alpha: 0.24),
                          AppColors.transportEmerald.withValues(alpha: 0.02),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 14,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              _LegendItem(color: AppColors.critRed, label: 'Heat / Dehydration'),
              _LegendItem(color: AppColors.warnOrange, label: 'First Aid / Injury'),
              _LegendItem(color: AppColors.transportEmerald, label: 'Closed Cases'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ghatLoadBarChart() {
    return _chartCard(
      title: 'Ghat-wise Medical Load & Staffing',
      subtitle: 'Cumulative devotees treated vs stationed doctors',
      badge: 'Priority Ghats',
      badgeColor: const Color(0xFF0F766E),
      badgeBg: const Color(0xFFF0FDFA),
      child: Column(
        children: [
          SizedBox(
            height: 210,
            child: BarChart(
              BarChartData(
                maxY: 200,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 50,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.govBorder,
                    strokeWidth: 1,
                    dashArray: [3, 3],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 50,
                      getTitlesWidget: (v, _) => Text(
                        v.toInt().toString(),
                        style: const TextStyle(fontSize: 9.5, color: AppColors.govMuted),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= _ghatMedicalLoad.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: SizedBox(
                            width: 44,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _ghatMedicalLoad[i].name,
                                style: const TextStyle(fontSize: 8.5, color: AppColors.govMuted, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.govNavy.withValues(alpha: 0.92),
                    getTooltipItem: (group, _, rod, rodIndex) {
                      final g = _ghatMedicalLoad[group.x];
                      return BarTooltipItem(
                        '${g.name}\nTreated: ${g.treated} · Docs: ${g.doctors} · ${g.ambulances}×108',
                        const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                      );
                    },
                  ),
                ),
                barGroups: List.generate(_ghatMedicalLoad.length, (i) {
                  final g = _ghatMedicalLoad[i];
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: g.treated.toDouble(),
                        color: AppColors.critRed,
                        width: 11,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                      BarChartRodData(
                        toY: g.doctors.toDouble(),
                        color: AppColors.govTeal,
                        width: 11,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 14,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              _LegendItem(color: AppColors.critRed, label: 'Devotees Treated', square: true),
              _LegendItem(color: AppColors.govTeal, label: 'Stationed Doctors', square: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool square;

  const _LegendItem({required this.color, required this.label, this.square = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: square ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: square ? BorderRadius.circular(2) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.govSecondary, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
