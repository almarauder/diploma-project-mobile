import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Маленькая карточка со статусом: «В порядке» / «Нужен осмотр».
class HealthStatCard extends StatelessWidget {
  const HealthStatCard({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    required this.valueColor,
    this.tinted = false,
  });

  final int value;
  final String label;
  final IconData icon;
  final Color valueColor;
  final bool tinted; // true — светло-зелёный фон, false — белый

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: tinted ? null : AppColors.neutral0,
        gradient: tinted
            ? const LinearGradient(
                colors: [AppColors.green100, AppColors.neutral0],
              )
            : null,
        border: Border.all(
          color: tinted ? AppColors.green200 : AppColors.neutral200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 30,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                ),
              ),
              Icon(icon, size: 24, color: valueColor),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.neutral600,
            ),
          ),
        ],
      ),
    );
  }
}
