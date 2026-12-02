import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Карточка «Начать обход стада».
class RoundUpCard extends StatelessWidget {
  const RoundUpCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            colors: [AppColors.green100, AppColors.green200.withAlpha(150)],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.green700,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.qr_code_scanner,
                size: 26,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Начать обход стада',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.green800,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Сверьте бирки и отметьте\nсостояние животных',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                      color: AppColors.neutral600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.north_east, size: 20, color: AppColors.primary),
          ],
        ),
      ),
    );
  }
}
