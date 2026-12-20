import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_store.dart';
import 'api_client.dart';
import 'api_config.dart';

/// Один файл для загрузки: поле формы, путь на телефоне и имя, под которым он уйдёт на сервер.
typedef UploadFile = ({String field, String filePath, String filename});

/// Отправка файлов (multipart/form-data). Токен и обновление при 401 — как в [ApiClient].
class ApiUpload {
  ApiUpload._();

  // файлы идут дольше обычных запросов, а ИИ ещё и отвечает
  static const _timeout = Duration(minutes: 3);

  static Future<dynamic> postFiles(
    String path, {
    Map<String, String> fields = const {},
    required List<UploadFile> files,
    bool retried = false,
  }) async {
    final uri = Uri.https(apiHost, path);
    final token = AuthStore.instance.accessToken;

    try {
      final req = http.MultipartRequest('POST', uri)
        ..headers['Accept'] = 'application/json'
        ..fields.addAll(fields);
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      for (final f in files) {
        req.files.add(
          await http.MultipartFile.fromPath(
            f.field,
            f.filePath,
            filename: f.filename,
          ),
        );
      }

      final streamed = await req.send().timeout(_timeout);
      final res = await http.Response.fromStream(streamed);

      if (res.statusCode == 401 && !retried) {
        final ok = await AuthStore.instance.refresh();
        if (ok)
          return postFiles(path, fields: fields, files: files, retried: true);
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

  static String? _detail(http.Response res) {
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map && j['detail'] is String) return j['detail'] as String;
    } catch (_) {}
    return null;
  }
}
