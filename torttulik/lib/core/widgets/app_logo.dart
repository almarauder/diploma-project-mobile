import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import '../theme/app_colors.dart';
import 'image_placeholder.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    final logo = AppAssets.logo;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: logo != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(logo, fit: BoxFit.contain),
                )
              : const ImagePlaceholder(label: 'LOGO', iconSize: 14),
        ),
        const SizedBox(width: 10),
        const Text(
          'TortTulik',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}
