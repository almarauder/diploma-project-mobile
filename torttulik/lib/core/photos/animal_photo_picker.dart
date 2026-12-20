import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../theme/app_colors.dart';

/// Что выбрал пользователь: новый снимок ([file]) или «удалить фото» ([remove]).
class PhotoChoice {
  const PhotoChoice.picked(XFile this.file) : remove = false;
  const PhotoChoice.removed() : file = null, remove = true;

  final XFile? file;
  final bool remove;
}

/// Нижнее окно «Камера / Галерея / Удалить». null — пользователь закрыл окно или доступа нет.
Future<PhotoChoice?> pickAnimalPhoto(
  BuildContext context, {
  bool hasPhoto = false,
}) async {
  final action = await showModalBottomSheet<_Action>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _PhotoSheet(hasPhoto: hasPhoto),
  );
  if (action == null) return null;
  if (action == _Action.remove) return const PhotoChoice.removed();

  try {
    final file = await ImagePicker().pickImage(
      source: action == _Action.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1600, // фото для телефона без лишнего веса
      imageQuality: 82,
    );
    return file == null ? null : PhotoChoice.picked(file);
  } on PlatformException {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Нет доступа к камере или галерее. Разрешите его в настройках телефона.',
          ),
        ),
      );
    }
    return null;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось получить фото.')),
      );
    }
    return null;
  }
}

enum _Action { camera, gallery, remove }

class _PhotoSheet extends StatelessWidget {
  const _PhotoSheet({required this.hasPhoto});

  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.neutral200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            _Tile(
              icon: const AppIcon(
                AppIcons.camera,
                size: 20,
                color: AppColors.green700,
              ),
              title: 'Сделать снимок',
              onTap: () => Navigator.pop(context, _Action.camera),
            ),
            _Tile(
              icon: const Icon(
                Icons.photo_library_outlined,
                size: 22,
                color: AppColors.green700,
              ),
              title: 'Выбрать из галереи',
              onTap: () => Navigator.pop(context, _Action.gallery),
            ),
            if (hasPhoto)
              _Tile(
                icon: const Icon(
                  Icons.delete_outline,
                  size: 22,
                  color: AppColors.errorText,
                ),
                title: 'Удалить фото',
                danger: true,
                onTap: () => Navigator.pop(context, _Action.remove),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.danger = false,
  });

  final Widget icon;
  final String title;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: danger ? AppColors.errorBg : AppColors.green50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: icon,
            ),
            const SizedBox(width: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: danger ? AppColors.errorText : AppColors.neutral900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
