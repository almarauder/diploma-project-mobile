import 'dart:io';

import '../network/api_client.dart';
import '../network/api_upload.dart';

/// Чем закончилась отправка фото на сервер.
enum PhotoSync {
  /// Фото на сервере.
  uploaded,

  /// Нет связи или сервер временно недоступен: фото сохранено на телефоне и уйдёт позже.
  queued,

  /// Сервер отказался принять фото (слишком большое, неверный формат…).
  rejected,
}

/// POST /me/upload-photo (multipart, поле `file`) → публичная ссылка на фото.
class PhotoUploader {
  PhotoUploader._();

  /// [folder] — подпапка в хранилище: для фото животных `animals`, для аватара не нужна.
  static Future<String> upload(String filePath, {String? folder}) async {
    final kind = await _sniff(filePath);
    final r = await ApiUpload.postFiles(
      '/me/upload-photo',
      query: folder == null ? null : {'folder': folder},
      files: [
        (
          field: 'file',
          filePath: filePath,
          filename: 'photo.${kind.ext}',
          contentType: kind.mime,
        ),
      ],
    );
    final url = r is Map ? r['url'] : null;
    if (url is! String || url.isEmpty) {
      throw ApiException('Сервер не вернул ссылку на фото.', statusCode: 502);
    }
    return url;
  }

  /// Тип определяем по содержимому: снимок из галереи может быть png/webp, хотя файл называется .jpg.
  static Future<({String ext, String mime})> _sniff(String path) async {
    try {
      final head = <int>[];
      await for (final chunk in File(path).openRead(0, 12)) {
        head.addAll(chunk);
        if (head.length >= 12) break;
      }
      if (head.length >= 4 &&
          head[0] == 0x89 &&
          head[1] == 0x50 &&
          head[2] == 0x4E &&
          head[3] == 0x47) {
        return (ext: 'png', mime: 'image/png');
      }
      if (head.length >= 12 &&
          head[0] == 0x52 &&
          head[1] == 0x49 &&
          head[2] == 0x46 &&
          head[3] == 0x46 &&
          head[8] == 0x57 &&
          head[9] == 0x45 &&
          head[10] == 0x42 &&
          head[11] == 0x50) {
        return (ext: 'webp', mime: 'image/webp');
      }
    } catch (_) {}
    return (ext: 'jpg', mime: 'image/jpeg');
  }
}
