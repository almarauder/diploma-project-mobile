import 'dart:io';

import 'package:flutter/material.dart';
import 'package:torttulik/core/photos/animal_photo_picker.dart';
import 'package:torttulik/core/photos/profile_photo_store.dart';
import 'package:torttulik/core/theme/app_colors.dart';

/// Круглый аватар: фото профиля или заглушка с силуэтом.
/// [phone] — телефон из профиля (по нему находится фото аккаунта).
class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({super.key, required this.phone, this.size = 112});

  final String? phone;
  final double size;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  @override
  void initState() {
    super.initState();
    ProfilePhotoStore.instance.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;

    return ListenableBuilder(
      listenable: ProfilePhotoStore.instance,
      builder: (context, _) {
        final path = ProfilePhotoStore.instance.pathFor(widget.phone);

        final placeholder = Icon(
          Icons.person_outline_rounded,
          size: size * 0.46,
          color: AppColors.green800,
        );

        return Center(
          child: Container(
            width: size,
            height: size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.green100,
              border: Border.all(color: AppColors.green200, width: 1.5),
            ),
            child: path == null
                ? placeholder
                : Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    cacheWidth: (size * 3).round(),
                    errorBuilder: (_, __, ___) => placeholder,
                  ),
          ),
        );
      },
    );
  }
}

/// Зелёная карточка «Добавить фото профиля» на экране редактирования.
/// Сама открывает выбор «Камера / Галерея / Удалить» и сохраняет фото.
class ProfilePhotoCard extends StatefulWidget {
  const ProfilePhotoCard({super.key, required this.phone});

  final String? phone;

  @override
  State<ProfilePhotoCard> createState() => _ProfilePhotoCardState();
}

class _ProfilePhotoCardState extends State<ProfilePhotoCard> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ProfilePhotoStore.instance.ensureLoaded();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _change() async {
    if (_busy) return;
    final store = ProfilePhotoStore.instance;

    final choice = await pickAnimalPhoto(
      context,
      hasPhoto: store.pathFor(widget.phone) != null,
    );
    if (choice == null || !mounted) return;

    setState(() => _busy = true);
    try {
      if (choice.remove) {
        await store.remove(widget.phone);
        _snack('Фото профиля удалено.');
      } else {
        await store.save(widget.phone, choice.file!);
        _snack('Фото профиля обновлено.');
      }
    } catch (_) {
      _snack('Не удалось сохранить фото.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ProfilePhotoStore.instance,
      builder: (context, _) {
        final has = ProfilePhotoStore.instance.pathFor(widget.phone) != null;

        return GestureDetector(
          onTap: _change,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.green700, AppColors.green900],
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  height: 52,
                  child: _busy
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : ProfileAvatar(phone: widget.phone, size: 52),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        has ? 'Изменить фото профиля' : 'Добавить фото профиля',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        has
                            ? 'Камера, галерея или удалить'
                            : 'Галерея или Камера',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.green100,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  has ? Icons.edit_outlined : Icons.add,
                  size: has ? 22 : 26,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
