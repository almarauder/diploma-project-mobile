import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Фотографии животных, сохранённые на этом телефоне.
///
/// Пока на сервере нет эндпоинта для загрузки файлов, фото хранится локально:
/// копия снимка лежит в папке приложения, а связь «животное → файл» — в SharedPreferences.
/// Когда сервер научится принимать фото, отправку можно добавить в [save], а экраны менять не придётся.
class AnimalPhotoStore extends ChangeNotifier {
  AnimalPhotoStore._();
  static final instance = AnimalPhotoStore._();

  static const _prefix = 'animal_photo_';

  /// id животного → путь к файлу. В SharedPreferences хранится только имя файла:
  /// на iPhone путь к папке приложения меняется при каждой переустановке и сборке из Xcode.
  final Map<int, String> _paths = {};
  Future<void>? _loading;
  String? _folder;

  Future<String> _photosDir() async {
    if (_folder != null) return _folder!;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/animal_photos');
    if (!folder.existsSync()) folder.createSync(recursive: true);
    return _folder = folder.path;
  }

  /// Путь к фото животного или null, если фото нет.
  String? pathFor(int animalId) => _paths[animalId];

  /// Один раз читает сохранённые связи (файлы, которых уже нет, пропускает).
  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final folder = await _photosDir();
      for (final key in p.getKeys()) {
        if (!key.startsWith(_prefix)) continue;
        final id = int.tryParse(key.substring(_prefix.length));
        final saved = p.getString(key);
        if (id == null || saved == null) continue;
        // раньше хранили полный путь — берём из него только имя файла
        final name = saved.split('/').last;
        final path = '$folder/$name';
        if (File(path).existsSync()) _paths[id] = path;
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Копирует снимок в папку приложения и привязывает к животному.
  Future<void> save(int animalId, XFile file) async {
    await ensureLoaded();
    final folder = await _photosDir();

    // новое имя при каждой замене — иначе Flutter покажет старую картинку из кэша
    final name = '${animalId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final target = '$folder/$name';
    await File(file.path).copy(target);

    final old = _paths[animalId];
    _paths[animalId] = target;
    final p = await SharedPreferences.getInstance();
    await p.setString('$_prefix$animalId', name);
    if (old != null) _deleteQuietly(old);
    notifyListeners();
  }

  /// Животное, созданное без интернета, получило настоящий id на сервере:
  /// переносим фото со временного id на него.
  Future<void> rekey(int fromId, int toId) async {
    await ensureLoaded();
    final path = _paths.remove(fromId);
    if (path == null) return;
    _paths[toId] = path;
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$fromId');
    await p.setString('$_prefix$toId', path.split('/').last);
    notifyListeners();
  }

  Future<void> remove(int animalId) async {
    await ensureLoaded();
    final old = _paths.remove(animalId);
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$animalId');
    if (old != null) _deleteQuietly(old);
    notifyListeners();
  }

  void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}
