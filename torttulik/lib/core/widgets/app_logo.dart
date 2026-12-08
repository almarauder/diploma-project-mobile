import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
        if (logo != null)
          // тёмно-зелёный квадрат + белые листья из SVG
          Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(size * 0.2),
            decoration: BoxDecoration(
              color: AppColors.green900,
              borderRadius: BorderRadius.circular(size * 0.3),
            ),
            child: SvgPicture.asset(logo, fit: BoxFit.contain),
          )
        else
          SizedBox(
            width: size,
            height: size,
            child: const ImagePlaceholder(label: 'LOGO', iconSize: 20),
          ),
        const SizedBox(width: 10),
        const Text(
          'TortTulik',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.neutral900,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}
