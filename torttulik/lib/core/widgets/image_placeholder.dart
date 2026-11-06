import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class ImagePlaceholder extends StatelessWidget {
  const ImagePlaceholder({
    super.key,
    this.label = 'IMAGE',
    this.iconSize = 28,
    this.borderRadius = 12,
  });

  final String label;
  final double iconSize;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.neutral100,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: AppColors.neutral400, width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.image_outlined,
            size: iconSize,
            color: AppColors.neutral400,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.neutral400,
            ),
          ),
        ],
      ),
    );
  }
}
