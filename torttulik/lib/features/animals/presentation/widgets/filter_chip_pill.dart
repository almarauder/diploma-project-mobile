import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Небольшая «таблетка» для экрана фильтров.
class FilterChipPill extends StatelessWidget {
  const FilterChipPill({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? AppColors.green700 : AppColors.neutral0,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: active ? AppColors.green700 : AppColors.neutral200,
          ),
        ),
        // Row с mainAxisSize.min — чтобы «таблетка» была ровно по ширине текста
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.neutral900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
