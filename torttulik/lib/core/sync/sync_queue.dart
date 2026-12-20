import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../farm_widgets/farm_scope.dart';
import '../network/api_client.dart';
import '../photos/animal_photo_store.dart';

enum SyncKind { weight, inspection, animal }

/// Одно действие, которое не удалось отправить сразу (например, нет сети).
class SyncItem {
  SyncItem({
    required this.id,
    required this.kind,
    required this.path,
    required this.body,
    required this.createdAt,
    this.error,
    this.meta = const {},
  });

  final String id;
  final SyncKind kind;
  final String path;
  final Map<String, dynamic> body;
  final DateTime createdAt;

  /// Служебные данные, которые на сервер не уходят (для нового животного:
  /// временный id, вес, который нужно отправить следом).
  final Map<String, dynamic> meta;

  /// Причина последней неудачной отправки; null — ещё ждёт отправки.
  String? error;

  bool get failed => error != null;

  static const lostConnection = 'Во время отправки пропало соединение.';

  /// Сервер отклонил действие (не сеть): само оно не исправится, повторять автоматически бессмысленно.
  bool get rejected => failed && error != lostConnection;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'path': path,
    'body': body,
    'created_at': createdAt.toIso8601String(),
    if (meta.isNotEmpty) 'meta': meta,
    if (error != null) 'error': error,
  };

  static SyncItem? fromJson(dynamic j) {
    if (j is! Map) return null;
    final kind = SyncKind.values.where((k) => k.name == j['kind']).firstOrNull;
    final path = j['path'];
    final body = j['body'];
    if (kind == null || path is! String || body is! Map) return null;
    return SyncItem(
      id: (j['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      kind: kind,
      path: path,
      body: body.cast<String, dynamic>(),
      createdAt: DateTime.tryParse('${j['created_at']}') ?? DateTime.now(),
      error: j['error'] is String ? j['error'] as String : null,
      meta: j['meta'] is Map
          ? (j['meta'] as Map).cast<String, dynamic>()
          : const {},
    );
  }
}

class SyncResult {
  const SyncResult({
    this.sent = 0,
    this.failed = 0,
    this.offline = false,
    this.sessionExpired = false,
  });

  final int sent;
  final int failed;
  final bool offline;
  final bool sessionExpired;
}

/// Офлайн-очередь: взвешивания и осмотры, которые не ушли на сервер.
/// Хранится на телефоне (shared_preferences) и отправляется при синхронизации.
class SyncQueue extends ChangeNotifier {
  SyncQueue._();
  static final instance = SyncQueue._();

  static const _itemsKey = 'sync_queue_items';
  static const _lastKey = 'sync_last_success';

  final List<SyncItem> _items = [];
  DateTime? _lastSync;
  bool _online = true;
  bool _syncing = false;
  Future<void>? _loading;

  List<SyncItem> get items => List.unmodifiable(_items);
  DateTime? get lastSync => _lastSync;
  bool get online => _online;
  bool get syncing => _syncing;

  int get total => _items.length;
  int get failedCount => _items.where((e) => e.failed).length;
  int get weights => _items.where((e) => e.kind == SyncKind.weight).length;
  int get inspections =>
      _items.where((e) => e.kind == SyncKind.inspection).length;
  int get animals => _items.where((e) => e.kind == SyncKind.animal).length;

  /// Загружает очередь с телефона (один раз).
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_itemsKey);
      if (raw != null) {
        final list = jsonDecode(raw);
        if (list is List) {
          _items
            ..clear()
            ..addAll(list.map(SyncItem.fromJson).whereType<SyncItem>());
        }
      }
      _lastSync = DateTime.tryParse(p.getString(_lastKey) ?? '');
    } catch (_) {}
    notifyListeners();
    _updateRetry();
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _itemsKey,
        jsonEncode(_items.map((e) => e.toJson()).toList()),
      );
      if (_lastSync != null)
        await p.setString(_lastKey, _lastSync!.toIso8601String());
    } catch (_) {}
  }

  /// Положить действие в очередь (нет связи с сервером).
  Future<void> enqueue(
    SyncKind kind,
    String path,
    Map<String, dynamic> body, {
    Map<String, dynamic> meta = const {},
  }) async {
    await load();
    _items.add(
      SyncItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        kind: kind,
        path: path,
        body: body,
        createdAt: DateTime.now(),
        meta: meta,
      ),
    );
    _online = false;
    notifyListeners();
    await _save();
    _updateRetry();
  }

  Future<void> remove(String id) async {
    final gone = _items.where((e) => e.id == id).toList();
    _items.removeWhere((e) => e.id == id);
    // отказались от неотправленного животного — фото, снятое для него, тоже не нужно
    for (final it in gone) {
      final temp = it.meta['temp_id'];
      if (it.kind == SyncKind.animal && temp is int) {
        await AnimalPhotoStore.instance.remove(temp);
      }
    }
    notifyListeners();
    await _save();
    _updateRetry();
  }

  // ───────── Автоматическая повторная отправка ─────────

  Timer? _retry;

  /// Пока в очереди есть что отправлять, раз в 30 секунд проверяем связь и отправляем.
  /// Действия с ошибкой сервера (не сеть) не повторяем — они ждут решения пользователя.
  void _updateRetry() {
    final pending = _items.any((e) => !e.rejected);
    if (pending && _retry == null) {
      _retry = Timer.periodic(const Duration(seconds: 30), (_) => _autoSync());
    } else if (!pending) {
      _retry?.cancel();
      _retry = null;
    }
  }

  Future<void> _autoSync() async {
    if (_syncing || !_items.any((e) => !e.rejected)) {
      _updateRetry();
      return;
    }
    if (!await checkOnline()) return;
    await flush(skipFailed: true);
    _updateRetry();
  }

  /// После выхода из аккаунта очередь чужого пользователя отправлять нельзя.
  Future<void> clear() async {
    _items.clear();
    _lastSync = null;
    _updateRetry();
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_itemsKey);
      await p.remove(_lastKey);
    } catch (_) {}
  }

  void setOnline(bool v) {
    if (_online == v) return;
    _online = v;
    notifyListeners();
  }

  /// Лёгкий запрос к серверу — понять, есть ли связь.
  Future<bool> checkOnline() async {
    try {
      await ApiClient.instance.get('/notifications/unread-count');
      _online = true;
    } on ApiException catch (e) {
      _online = e.statusCode != null; // сервер ответил — связь есть
    } catch (_) {
      _online = false;
    }
    notifyListeners();
    return _online;
  }

  /// Отправляет очередь по порядку. [onlyFailed] — только действия с ошибкой.
  Future<SyncResult> flush({
    bool onlyFailed = false,
    bool skipFailed = false,
  }) async {
    await load();
    if (_syncing) return const SyncResult();
    _syncing = true;
    notifyListeners();

    var sent = 0;
    var sentAnimals = 0;
    var failed = 0;
    var offline = false;
    var expired = false;

    for (final it in List.of(_items)) {
      if (onlyFailed && !it.failed) continue;
      if (skipFailed && it.rejected) continue;
      try {
        final response = await ApiClient.instance.post(it.path, body: it.body);
        if (it.kind == SyncKind.animal) {
          await _afterAnimalCreated(it, response);
          sentAnimals++;
        }
        _items.remove(it);
        sent++;
        _online = true;
      } on ApiException catch (e) {
        if (e.statusCode == null) {
          it.error = SyncItem.lostConnection;
          _online = false;
          offline = true;
          break;
        }
        if (e.statusCode == 401) {
          expired = true;
          break;
        }
        it.error = e.message;
        failed++;
      } catch (_) {
        it.error = 'Не удалось отправить.';
        failed++;
      }
    }

    _syncing = false;
    notifyListeners();
    await _save();
    // появились новые животные — обновим числа на карточках хозяйств
    if (sentAnimals > 0) FarmScope.instance.load(force: true);
    return SyncResult(
      sent: sent,
      failed: failed,
      offline: offline,
      sessionExpired: expired,
    );
  }

  /// Животное создано на сервере: отправляем вес, снятый при создании, и переносим фото
  /// со временного id на настоящий.
  Future<void> _afterAnimalCreated(SyncItem it, dynamic created) async {
    final newId = created is Map && created['id'] is int
        ? created['id'] as int
        : null;
    if (newId == null) return;

    final weight = it.meta['weight_kg'];
    if (weight is num) {
      try {
        await ApiClient.instance.post(
          '/animals/$newId/weights',
          body: {
            'weight_kg': weight,
            'measured_at':
                it.meta['measured_at'] ??
                DateTime.now().toUtc().toIso8601String(),
          },
        );
      } catch (_) {
        // вес не критичен: животное уже создано, вес можно добавить вручную
      }
    }

    final temp = it.meta['temp_id'];
    if (temp is int) await AnimalPhotoStore.instance.rekey(temp, newId);
  }

  /// Полная синхронизация: проверить связь → отправить всё → запомнить время.
  Future<SyncResult> syncNow() async {
    await load();
    if (!await checkOnline()) return const SyncResult(offline: true);

    final r = await flush();
    if (!r.offline && !r.sessionExpired) {
      _lastSync = DateTime.now();
      notifyListeners();
      await _save();
    }
    return r;
  }
}
