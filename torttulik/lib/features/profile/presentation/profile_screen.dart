import 'package:flutter/material.dart';

import '../../../core/auth/auth_store.dart';
import '../../auth/data/auth_repository.dart';
import '../../../core/theme/app_colors.dart';

/// Временный экран профиля: имя и кнопка выхода. Позже заменим по макету.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final name = AuthStore.instance.userName;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.person_outline,
            size: 44,
            color: AppColors.neutral400,
          ),
          const SizedBox(height: 12),
          const Text(
            'Профиль',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.green800,
            ),
          ),
          if (name != null) ...[
            const SizedBox(height: 4),
            Text(
              name,
              style: const TextStyle(fontSize: 14, color: AppColors.neutral600),
            ),
          ],
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () =>
                AuthRepository().logout(), // роутер сам вернёт на экран входа
            icon: const Icon(
              Icons.logout,
              size: 18,
              color: AppColors.errorText,
            ),
            label: const Text(
              'Выйти',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
