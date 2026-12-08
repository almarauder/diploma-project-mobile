import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';

/// Тёмная карточка хозяйства: название, общее число животных и разбивка по видам.
class FarmSummaryCard extends StatelessWidget {
  const FarmSummaryCard({
    super.key,
    required this.name,
    required this.region,
    required this.total,
    required this.bySpecies,
  });

  final String name;
  final String region;
  final int total;
  final Map<String, int> bySpecies;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withAlpha(180);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.green900, AppColors.green700],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(60),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      region,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: soft,
                      ),
                    ),
                  ],
                ),
              ),
              AppIcon(AppIcons.land_plot, size: 22, color: Color(0xFFB8D8B1)),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$total',
                style: const TextStyle(
                  fontSize: 56,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'животных в хозяйстве',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(height: 1, color: Colors.white.withAlpha(40)),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final e in bySpecies.entries)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${e.value}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        e.key,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: soft,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
