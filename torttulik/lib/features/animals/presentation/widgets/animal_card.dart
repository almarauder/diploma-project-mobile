import 'package:flutter/material.dart';

import 'package:torttulik/core/photos/animal_photo.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/image_placeholder.dart';
import '../../domain/animal.dart';

class AnimalCard extends StatelessWidget {
  const AnimalCard({super.key, required this.animal, this.onTap});

  final Animal animal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // отрицательный id — животное создано без интернета и ещё не отправлено на сервер
    final pending = (int.tryParse('${animal.id}') ?? 1) < 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.neutral200),
          boxShadow: [
            BoxShadow(
              color: AppColors.green900.withAlpha(14),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            _Photo(animalId: int.tryParse('${animal.id}'), photo: animal.photo),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          animal.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.neutral900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        animal.tag,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${animal.species.label} · ${animal.breed} · ${animal.ageText}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.neutral600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _StatusChip(status: animal.status),
                      if (pending) const _PendingChip(),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              size: 24,
              color: AppColors.neutral900,
            ),
          ],
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.animalId, required this.photo});

  final int? animalId;
  final String? photo;

  @override
  Widget build(BuildContext context) {
    const placeholder = ImagePlaceholder(
      label: 'ФОТО',
      iconSize: 22,
      borderRadius: 16,
    );

    final p = photo;
    // картинка с сервера или из ассетов — если снимка с телефона нет
    final Widget fallback = (p == null || p.isEmpty)
        ? placeholder
        : p.startsWith('http')
        ? Image.network(
            p,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder,
          )
        : Image.asset(
            p,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder,
          );

    // снимок с этого телефона важнее картинки с сервера
    final id = animalId;
    return SizedBox(
      width: 64,
      height: 76,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: id == null
            ? fallback
            : AnimalPhoto(animalId: id, placeholder: fallback),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final AnimalStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      AnimalStatus.healthy => (AppColors.successBg, AppColors.successText),
      AnimalStatus.sick => (AppColors.errorBg, AppColors.errorText),
      AnimalStatus.needsVaccination => (
        AppColors.warningBg,
        AppColors.warningText,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status.label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// Метка «Ждёт отправки» у животного, которое сохранено на телефоне без интернета.
class _PendingChip extends StatelessWidget {
  const _PendingChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: 14, color: AppColors.warningText),
          SizedBox(width: 4),
          Text(
            'Ждёт отправки',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.warningText,
            ),
          ),
        ],
      ),
    );
  }
}
