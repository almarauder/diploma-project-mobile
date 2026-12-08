import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';

class AnimalSearchField extends StatelessWidget {
  const AnimalSearchField({
    super.key,
    required this.onChanged,
    required this.onScanTap,
  });

  final ValueChanged<String> onChanged;
  final VoidCallback onScanTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.only(left: 16, right: 6),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.neutral200),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 22, color: AppColors.neutral600),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.neutral900,
              ),
              decoration: const InputDecoration.collapsed(
                hintText: 'Номер бирки или кличка',
                hintStyle: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onScanTap,
            icon: const AppIcon(
              AppIcons.qr_code,
              size: 20,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
