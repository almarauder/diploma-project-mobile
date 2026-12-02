import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class PillItem<T> {
  const PillItem(this.value, this.label);
  final T value;
  final String label;
}

/// Горизонтальный ряд фильтров-«таблеток». Выбранная — тёмно-зелёная.
class FilterPillsRow<T> extends StatelessWidget {
  const FilterPillsRow({
    super.key,
    required this.items,
    required this.isSelected,
    required this.onSelected,
  });

  final List<PillItem<T>> items;
  final bool Function(T value) isSelected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          for (final item in items) ...[
            _Pill(
              label: item.label,
              active: isSelected(item.value),
              onTap: () => onSelected(item.value),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColors.green700 : AppColors.neutral0,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: active ? AppColors.green700 : AppColors.neutral200,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : AppColors.neutral900,
          ),
        ),
      ),
    );
  }
}
