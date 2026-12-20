import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';
import 'photo_uploader.dart';

/// Фото профиля.
///
/// Снимок копируется в папку приложения и уходит на сервер:
/// POST /me/upload-photo → PATCH /me {avatar_url}. Ссылку на фото сервер отдаёт в GET /me (avatar_url),
/// поэтому на другом телефоне аватар подтягивается сам.
/// Аккаунт определяется по номеру телефона: под другим номером чужое фото не покажется.
class ProfilePhotoStore extends ChangeNotifier {
  ProfilePhotoStore._();
  static final instance = ProfilePhotoStore._();

  static const _prefix = 'profile_photo_';
  static const _pendingPrefix = 'profile_pending_photo_';
  static const _migratedKey = 'profile_photos_migrated_v1';

  /// Ключ аккаунта: только цифры телефона; если телефона нет — общий ключ 'me'.
  static String keyFor(String? phone) {
    final d = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    return d.isEmpty ? 'me' : d;
  }

  final Map<String, String> _paths = {};
  final Map<String, String> _pending = {}; // 'up' | 'del'
  final Map<String, String> _remote = {}; // '' — на сервере фото нет
  final Set<String> _localOnly = {};

  String? lastError;

  Future<void>? _loading;
  String? _folder;
  Timer? _timer;
  bool _retrying = false;
  bool _refreshing = false;

  Future<String> _photosDir() async {
    if (_folder != null) return _folder!;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/profile_photos');
    if (!folder.existsSync()) folder.createSync(recursive: true);
    return _folder = folder.path;
  }

  String? pathFor(String? phone) => _paths[keyFor(phone)];
  String? remoteFor(String? phone) => _remote[keyFor(phone)];
  bool isDeleted(String? phone) => _pending[keyFor(phone)] == 'del';
  bool prefersLocal(String? phone) {
    final k = keyFor(phone);
    return _pending[k] == 'up' || _localOnly.contains(k);
  }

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
        final path = '$folder/${saved.split('/').last}';
        if (File(path).existsSync()) _paths[owner] = path;
      }

      for (final key in p.getKeys()) {
        if (!key.startsWith(_pendingPrefix)) continue;
        final owner = key.substring(_pendingPrefix.length);
        final kind = p.getString(key);
        if (kind != null && (kind == 'up' || kind == 'del'))
          _pending[owner] = kind;
      }

      // один раз: фото, выбранное до появления загрузки на сервер, отправляем туда
      if (p.getBool(_migratedKey) != true) {
        for (final owner in _paths.keys) {
          if (!_pending.containsKey(owner)) {
            _pending[owner] = 'up';
            await p.setString('$_pendingPrefix$owner', 'up');
          }
        }
        await p.setBool(_migratedKey, true);
      }
      notifyListeners();
    } catch (_) {}
    unawaited(retryPending());
  }

  /// Спрашивает у сервера ссылку на аватар (GET /me → avatar_url).
  Future<void> refreshRemote() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final r = await ApiClient.instance.get('/me');
      if (r is Map) {
        final phone = r['phone'];
        final owner = keyFor(phone is String ? phone : null);
        final url = r['avatar_url'] ?? r['photo_url'];
        if (!_pending.containsKey(owner)) {
          final value = url is String ? url : '';
          if (_remote[owner] != value) {
            _remote[owner] = value;
            notifyListeners();
          }
        }
      }
    } catch (_) {
      // без связи остаётся то, что есть на телефоне
    } finally {
      _refreshing = false;
    }
  }

  Future<PhotoSync> save(String? phone, XFile file) async {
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

    _localOnly.remove(owner);
    await _setPending(owner, 'up');
    return _push(owner);
  }

  Future<PhotoSync> remove(String? phone) async {
    await ensureLoaded();
    final owner = keyFor(phone);
    final old = _paths.remove(owner);
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$owner');
    if (old != null) _deleteQuietly(old);
    _localOnly.remove(owner);

    await _setPending(owner, 'del');
    return _push(owner);
  }

  Future<void> retryPending() async {
    if (_retrying) return;
    _retrying = true;
    try {
      for (final owner in _pending.keys.toList()) {
        await _push(owner);
      }
    } finally {
      _retrying = false;
    }
    _updateTimer();
  }

  Future<PhotoSync> _push(String owner) async {
    final kind = _pending[owner];
    if (kind == null) return PhotoSync.uploaded;

    try {
      if (kind == 'up') {
        final path = _paths[owner];
        if (path == null || !File(path).existsSync()) {
          await _setPending(owner, null);
          return PhotoSync.rejected;
        }
        final url = await PhotoUploader.upload(path);
        await ApiClient.instance.patch('/me', body: {'avatar_url': url});
        _remote[owner] = url;
      } else {
        await ApiClient.instance.patch('/me', body: {'avatar_url': null});
        _remote[owner] = '';
      }
      await _setPending(owner, null);
      return PhotoSync.uploaded;
    } on ApiException catch (e) {
      final s = e.statusCode;
      lastError = e.message;
      if (s != null && s < 500 && s != 401 && s != 408 && s != 429) {
        if (kind == 'up') _localOnly.add(owner);
        await _setPending(owner, null);
        return PhotoSync.rejected;
      }
      _updateTimer();
      return PhotoSync.queued;
    } catch (_) {
      _updateTimer();
      return PhotoSync.queued;
    }
  }

  Future<void> _setPending(String owner, String? kind) async {
    if (kind == null) {
      _pending.remove(owner);
    } else {
      _pending[owner] = kind;
    }
    try {
      final p = await SharedPreferences.getInstance();
      if (kind == null) {
        await p.remove('$_pendingPrefix$owner');
      } else {
        await p.setString('$_pendingPrefix$owner', kind);
      }
    } catch (_) {}
    notifyListeners();
    _updateTimer();
  }

  void _updateTimer() {
    if (_pending.isNotEmpty && _timer == null) {
      _timer = Timer.periodic(
        const Duration(seconds: 45),
        (_) => retryPending(),
      );
    } else if (_pending.isEmpty) {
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
