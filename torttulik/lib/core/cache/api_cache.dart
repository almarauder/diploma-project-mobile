import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Копия последних ответов сервера на телефоне — чтобы без интернета открывались формы
/// (виды, породы, загоны, хозяйства) и список животных.
///
/// Используется только когда сети нет: пока связь есть, данные всегда свежие с сервера.
class ApiCache {
  ApiCache._();

  static const _prefix = 'api_cache:';

  /// Что запоминаем: справочники, профиль и список животных.
  static bool applies(String path) =>
      path == '/me' || path == '/animals' || path.startsWith('/reference/');

  static String _key(String path, Map<String, String>? query) {
    final q = (query ?? const {}).entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final qs = q.map((e) => '${e.key}=${e.value}').join('&');
    return '$_prefix$path?$qs';
  }

  static Future<void> put(
    String path,
    Map<String, String>? query,
    dynamic json,
  ) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key(path, query), jsonEncode(json));
    } catch (_) {}
  }

  static Future<({bool hit, dynamic data})> read(
    String path,
    Map<String, String>? query,
  ) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key(path, query));
      if (raw != null) return (hit: true, data: jsonDecode(raw));
    } catch (_) {}
    return (hit: false, data: null);
  }

  /// При выходе из аккаунта: данные прошлого пользователя оставлять нельзя.
  static Future<void> clear() async {
    try {
      final p = await SharedPreferences.getInstance();
      for (final k
          in p.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
        await p.remove(k);
      }
    } catch (_) {}
  }
}
