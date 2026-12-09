import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';

enum SyncKind { weight, inspection }

/// Одно действие, которое не удалось отправить сразу (например, нет сети).
class SyncItem {
  SyncItem({
    required this.id,
    required this.kind,
    required this.path,
    required this.body,
    required this.createdAt,
    this.error,
  });

  final String id;
  final SyncKind kind;
  final String path;
  final Map<String, dynamic> body;
  final DateTime createdAt;

  /// Причина последней неудачной отправки; null — ещё ждёт отправки.
  String? error;

  bool get failed => error != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'path': path,
    'body': body,
    'created_at': createdAt.toIso8601String(),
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
    Map<String, dynamic> body,
  ) async {
    await load();
    _items.add(
      SyncItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        kind: kind,
        path: path,
        body: body,
        createdAt: DateTime.now(),
      ),
    );
    _online = false;
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
    await _save();
  }

  /// После выхода из аккаунта очередь чужого пользователя отправлять нельзя.
  Future<void> clear() async {
    _items.clear();
    _lastSync = null;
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
  Future<SyncResult> flush({bool onlyFailed = false}) async {
    await load();
    if (_syncing) return const SyncResult();
    _syncing = true;
    notifyListeners();

    var sent = 0;
    var failed = 0;
    var offline = false;
    var expired = false;

    for (final it in List.of(_items)) {
      if (onlyFailed && !it.failed) continue;
      try {
        await ApiClient.instance.post(it.path, body: it.body);
        _items.remove(it);
        sent++;
        _online = true;
      } on ApiException catch (e) {
        if (e.statusCode == null) {
          it.error = 'Во время отправки пропало соединение.';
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
    return SyncResult(
      sent: sent,
      failed: failed,
      offline: offline,
      sessionExpired: expired,
    );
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
