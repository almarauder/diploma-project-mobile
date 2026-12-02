import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Заглушка для экранов, которых ещё нет.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.construction_outlined, size: 40, color: AppColors.neutral400),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.green800)),
          const SizedBox(height: 4),
          const Text('Экран в разработке', style: TextStyle(fontSize: 14, color: AppColors.neutral600)),
        ],
      ),
    );
  }
}
