import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Простой GET-клиент для бэкенда iszh_backend.
class ApiClient {
  ApiClient._();
  static final instance = ApiClient._();

  static const _host = 'diploma-project-mobile.onrender.com';

  // Render на бесплатном тарифе «просыпается» до минуты — поэтому таймаут большой.
  static const _timeout = Duration(seconds: 60);

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final uri = Uri.https(_host, path, query);
    try {
      final res = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException('Ошибка сервера (${res.statusCode})');
      }
      return jsonDecode(utf8.decode(res.bodyBytes));
    } on TimeoutException {
      throw ApiException('Сервер долго не отвечает. Попробуйте ещё раз.');
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Нет соединения с сервером.');
    }
  }
}
