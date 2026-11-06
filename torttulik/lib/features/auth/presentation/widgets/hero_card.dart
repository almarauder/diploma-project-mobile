import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/image_placeholder.dart';

/// Большая карточка с фото и слоганом. Фото — AppAssets.loginHero.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final hero = AppAssets.loginHero;
    return AspectRatio(
      aspectRatio: 332 / 200,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          fit: StackFit.expand,
          children: [
            hero != null
                ? Image.asset(hero, fit: BoxFit.cover)
                : const ImagePlaceholder(
                    label: 'HERO IMAGE',
                    iconSize: 36,
                    borderRadius: 0,
                  ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: const Alignment(0, -0.4),
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.green900.withAlpha(0),
                    AppColors.green900.withAlpha(217),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in lines)
                    Text(
                      l,
                      style: const TextStyle(
                        fontSize: 20,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
