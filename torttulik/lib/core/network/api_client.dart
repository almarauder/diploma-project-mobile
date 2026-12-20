import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_store.dart';
import '../cache/api_cache.dart';
import '../farm_widgets/farm_filter.dart';
import 'api_config.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Клиент для iszh_backend. Сам добавляет Bearer-токен и обновляет его при 401.
class ApiClient {
  ApiClient._();
  static final instance = ApiClient._();

  // Render на бесплатном тарифе «просыпается» до минуты — поэтому таймаут большой.
  static const _timeout = Duration(seconds: 60);

  /// GET. По умолчанию ответы про животных, задачи и т.п. сужаются до выбранного хозяйства
  /// (см. [FarmFilter]); `scoped: false` — получить данные всех хозяйств.
  Future<dynamic> get(
    String path, {
    Map<String, String>? query,
    bool auth = true,
    bool scoped = true,
  }) async {
    final farmId = scoped && FarmFilter.applies(path)
        ? FarmFilter.selectedId
        : null;
    if (farmId == null) {
      return _getCached(path, query, auth);
    }

    // Фильтруем у себя, а не параметром farm_id: сервер при таком параметре
    // выбрасывает записи без хозяйства, и они пропадают из всех списков.
    final r = await _getCached(path, query, auth);
    return FarmFilter.filter(r, farmId);
  }

  /// GET с запасным вариантом: если сети нет, отдаём последний сохранённый ответ.
  Future<dynamic> _getCached(
    String path,
    Map<String, String>? query,
    bool auth,
  ) async {
    if (!ApiCache.applies(path))
      return _request('GET', path, query: query, auth: auth);
    try {
      final r = await _request('GET', path, query: query, auth: auth);
      ApiCache.put(path, query, r);
      return r;
    } on ApiException catch (e) {
      if (e.statusCode == null) {
        // statusCode null — до сервера не достучались (нет интернета, таймаут)
        final c = await ApiCache.read(path, query);
        if (c.hit) return c.data;
      }
      rethrow;
    }
  }

  Future<dynamic> post(String path, {Object? body, bool auth = true}) =>
      _request('POST', path, body: body, auth: auth);

  Future<dynamic> patch(String path, {Object? body, bool auth = true}) =>
      _request('PATCH', path, body: body, auth: auth);

  Future<dynamic> delete(String path, {bool auth = true}) =>
      _request('DELETE', path, auth: auth);

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool auth = true,
    bool retried = false,
  }) async {
    final uri = Uri.https(apiHost, path, query);
    final token = AuthStore.instance.accessToken;
    final headers = {
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (auth && token != null) 'Authorization': 'Bearer $token',
    };

    try {
      final Future<http.Response> request = switch (method) {
        'POST' => http.post(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
        'PATCH' => http.patch(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
        'DELETE' => http.delete(uri, headers: headers),
        _ => http.get(uri, headers: headers),
      };
      final res = await request.timeout(_timeout);

      if (res.statusCode == 401 && auth && !retried) {
        final ok = await AuthStore.instance.refresh();
        if (ok) {
          return _request(
            method,
            path,
            query: query,
            body: body,
            auth: auth,
            retried: true,
          );
        }
        if (!AuthStore.instance.isLoggedIn) {
          throw ApiException('Сессия истекла. Войдите снова.', statusCode: 401);
        }
        throw ApiException('Нет соединения с сервером.');
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException(
          _detail(res) ?? 'Ошибка сервера (${res.statusCode})',
          statusCode: res.statusCode,
        );
      }
      if (res.bodyBytes.isEmpty) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    } on TimeoutException {
      throw ApiException('Сервер долго не отвечает. Попробуйте ещё раз.');
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Нет соединения с сервером.');
    }
  }

  String? _detail(http.Response res) {
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map) {
        final d = j['detail'];
        if (d is String) return d;
        // Ошибки проверки данных (422): берём первое сообщение
        if (d is List && d.isNotEmpty) {
          final first = d.first;
          if (first is Map && first['msg'] is String) {
            return 'Проверьте данные: ${first['msg']}';
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
