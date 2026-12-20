import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';
import 'photo_uploader.dart';

/// Фотографии животных.
///
/// Снимок сразу копируется в папку приложения (экран обновляется мгновенно и фото видно без сети),
/// затем уходит на сервер: POST /me/upload-photo?folder=animals → PATCH /animals/{id} {photo_url}.
/// Если связи нет, фото ждёт в очереди и отправляется позже (повтор каждые 45 секунд и при запуске).
/// Животное, созданное без интернета (отрицательный id), получает фото после [rekey].
class AnimalPhotoStore extends ChangeNotifier {
  AnimalPhotoStore._();
  static final instance = AnimalPhotoStore._();

  static const _prefix = 'animal_photo_';
  static const _pendingPrefix = 'animal_pending_photo_';
  static const _migratedKey = 'animal_photos_migrated_v1';

  /// id животного → путь к файлу. В SharedPreferences хранится только имя файла:
  /// на iPhone путь к папке приложения меняется при каждой переустановке и сборке из Xcode.
  final Map<int, String> _paths = {};

  /// id животного → что нужно сделать на сервере: 'up' (загрузить) или 'del' (удалить).
  final Map<int, String> _pending = {};

  /// id → ссылка на сервере, известная в этой сессии ('' — фото удалено).
  final Map<int, String> _remote = {};

  /// Сервер отказался принять фото — до перезапуска показываем снимок с телефона.
  final Set<int> _localOnly = {};

  /// Текст последней ошибки сервера (для сообщения пользователю).
  String? lastError;

  Future<void>? _loading;
  String? _folder;
  Timer? _timer;
  bool _retrying = false;

  Future<String> _photosDir() async {
    if (_folder != null) return _folder!;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/animal_photos');
    if (!folder.existsSync()) folder.createSync(recursive: true);
    return _folder = folder.path;
  }

  /// Путь к снимку на телефоне или null.
  String? pathFor(int animalId) => _paths[animalId];

  /// Ссылка на фото, которую приложение узнало в этой сессии (после загрузки). null — не знаем.
  String? remoteFor(int animalId) => _remote[animalId];

  /// Фото ещё не отправлено на сервер.
  bool isPending(int animalId) => _pending[animalId] == 'up';

  /// Фото удалено, удаление ждёт отправки на сервер.
  bool isDeleted(int animalId) => _pending[animalId] == 'del';

  /// Показывать снимок с телефона, а не картинку с сервера.
  bool prefersLocal(int animalId) =>
      isPending(animalId) || _localOnly.contains(animalId);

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
        final path = '$folder/${saved.split('/').last}';
        if (File(path).existsSync()) _paths[id] = path;
      }

      for (final key in p.getKeys()) {
        if (!key.startsWith(_pendingPrefix)) continue;
        final id = int.tryParse(key.substring(_pendingPrefix.length));
        final kind = p.getString(key);
        if (id != null && kind != null && (kind == 'up' || kind == 'del'))
          _pending[id] = kind;
      }

      // один раз: фото, сделанные до появления загрузки на сервер, отправляем туда
      if (p.getBool(_migratedKey) != true) {
        for (final id in _paths.keys) {
          if (id > 0 && !_pending.containsKey(id)) {
            _pending[id] = 'up';
            await p.setString('$_pendingPrefix$id', 'up');
          }
        }
        await p.setBool(_migratedKey, true);
      }
      notifyListeners();
    } catch (_) {}
    unawaited(retryPending());
  }

  /// Копирует снимок в папку приложения и отправляет на сервер.
  Future<PhotoSync> save(int animalId, XFile file) async {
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

    _localOnly.remove(animalId);
    await _setPending(
      animalId,
      'up',
    ); // обновляет экран: пока ждёт — виден снимок с телефона
    return _push(animalId);
  }

  /// Животное, созданное без интернета, получило настоящий id на сервере:
  /// переносим фото со временного id на него и отправляем.
  Future<void> rekey(int fromId, int toId) async {
    await ensureLoaded();
    final path = _paths.remove(fromId);
    if (path == null) return;
    final kind = _pending[fromId];

    _paths[toId] = path;
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$fromId');
    await p.setString('$_prefix$toId', path.split('/').last);

    if (kind != null) {
      await _setPending(fromId, null);
      await _setPending(toId, kind);
    }
    notifyListeners();
    if (kind != null) unawaited(_push(toId));
  }

  Future<PhotoSync> remove(int animalId) async {
    await ensureLoaded();
    final old = _paths.remove(animalId);
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$animalId');
    if (old != null) _deleteQuietly(old);
    _localOnly.remove(animalId);

    if (animalId <= 0) {
      // животное ещё не на сервере — отправлять нечего
      await _setPending(animalId, null);
      return PhotoSync.uploaded;
    }
    await _setPending(animalId, 'del');
    return _push(animalId);
  }

  /// Отправляет всё, что ждёт в очереди.
  Future<void> retryPending() async {
    if (_retrying) return;
    _retrying = true;
    try {
      for (final id in _pending.keys.toList()) {
        if (id > 0) await _push(id);
      }
    } finally {
      _retrying = false;
    }
    _updateTimer();
  }

  Future<PhotoSync> _push(int id) async {
    final kind = _pending[id];
    if (kind == null) return PhotoSync.uploaded;
    if (id <= 0) return PhotoSync.queued;

    try {
      if (kind == 'up') {
        final path = _paths[id];
        if (path == null || !File(path).existsSync()) {
          await _setPending(id, null);
          return PhotoSync.rejected;
        }
        final url = await PhotoUploader.upload(path, folder: 'animals');
        await ApiClient.instance.patch(
          '/animals/$id',
          body: {'photo_url': url},
        );
        _remote[id] = url;
      } else {
        await ApiClient.instance.patch(
          '/animals/$id',
          body: {'photo_url': null},
        );
        _remote[id] = '';
      }
      await _setPending(id, null);
      return PhotoSync.uploaded;
    } on ApiException catch (e) {
      final s = e.statusCode;
      // сервер ответил отказом (кроме «повторите позже») — повторять бессмысленно
      if (s != null && s < 500 && s != 401 && s != 408 && s != 429) {
        lastError = e.message;
        if (kind == 'up') _localOnly.add(id);
        await _setPending(id, null);
        return PhotoSync.rejected;
      }
      lastError = e.message;
      _updateTimer();
      return PhotoSync.queued;
    } catch (_) {
      _updateTimer();
      return PhotoSync.queued;
    }
  }

  Future<void> _setPending(int id, String? kind) async {
    if (kind == null) {
      _pending.remove(id);
    } else {
      _pending[id] = kind;
    }
    try {
      final p = await SharedPreferences.getInstance();
      if (kind == null) {
        await p.remove('$_pendingPrefix$id');
      } else {
        await p.setString('$_pendingPrefix$id', kind);
      }
    } catch (_) {}
    notifyListeners();
    _updateTimer();
  }

  void _updateTimer() {
    final waiting = _pending.keys.any((id) => id > 0);
    if (waiting && _timer == null) {
      _timer = Timer.periodic(
        const Duration(seconds: 45),
        (_) => retryPending(),
      );
    } else if (!waiting) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}
