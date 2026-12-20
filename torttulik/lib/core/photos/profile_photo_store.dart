import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Фото профиля, сохранённое на этом телефоне.
///
/// Пока на сервере нет эндпоинта для загрузки аватара, фото хранится локально:
/// копия снимка лежит в папке приложения, а связь «аккаунт → файл» — в SharedPreferences.
/// Аккаунт определяется по номеру телефона, поэтому при входе под другим номером
/// чужое фото не покажется.
class ProfilePhotoStore extends ChangeNotifier {
  ProfilePhotoStore._();
  static final instance = ProfilePhotoStore._();

  static const _prefix = 'profile_photo_';

  /// Ключ аккаунта: только цифры телефона; если телефона нет — общий ключ 'me'.
  static String keyFor(String? phone) {
    final d = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    return d.isEmpty ? 'me' : d;
  }

  final Map<String, String> _paths = {};
  Future<void>? _loading;
  String? _folder;

  Future<String> _photosDir() async {
    if (_folder != null) return _folder!;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/profile_photos');
    if (!folder.existsSync()) folder.createSync(recursive: true);
    return _folder = folder.path;
  }

  /// Путь к фото или null, если фото нет.
  String? pathFor(String? phone) => _paths[keyFor(phone)];

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final folder = await _photosDir();
      for (final key in p.getKeys()) {
        if (!key.startsWith(_prefix)) continue;
        final owner = key.substring(_prefix.length);
        final saved = p.getString(key);
        if (saved == null) continue;
        // храним только имя файла: путь к папке приложения на iPhone меняется
        final path = '$folder/${saved.split('/').last}';
        if (File(path).existsSync()) _paths[owner] = path;
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Копирует снимок в папку приложения и привязывает к аккаунту.
  Future<void> save(String? phone, XFile file) async {
    await ensureLoaded();
    final owner = keyFor(phone);
    final folder = await _photosDir();

    // новое имя при каждой замене — иначе Flutter покажет старую картинку из кэша
    final name = '${owner}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final target = '$folder/$name';
    await File(file.path).copy(target);

    final old = _paths[owner];
    _paths[owner] = target;
    final p = await SharedPreferences.getInstance();
    await p.setString('$_prefix$owner', name);
    if (old != null) _deleteQuietly(old);
    notifyListeners();
  }

  Future<void> remove(String? phone) async {
    await ensureLoaded();
    final owner = keyFor(phone);
    final old = _paths.remove(owner);
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$owner');
    if (old != null) _deleteQuietly(old);
    notifyListeners();
  }

  void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}
