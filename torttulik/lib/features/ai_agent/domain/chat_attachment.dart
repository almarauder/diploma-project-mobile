/// Файл, прикреплённый к сообщению в чате с ИИ-агентом.
///
/// Сначала файл загружается на сервер (POST /chat/attachments) и получает [serverId],
/// потом сообщение отправляется со списком таких id.
class ChatAttachment {
  ChatAttachment({required this.name, required this.path, required this.size});

  final String name;
  final String path; // путь к файлу на телефоне
  final int size; // в байтах

  /// id на сервере; null — файл ещё не загружен.
  int? serverId;

  /// Идёт загрузка на сервер.
  bool uploading = false;

  /// Почему загрузка не удалась; null — ошибки нет.
  String? error;

  bool get ready => serverId != null;

  /// Не больше стольких файлов в одном сообщении.
  static const maxFiles = 5;

  /// Максимальный размер одного файла.
  static const maxBytes = 10 * 1024 * 1024;

  static const imageExtensions = ['jpg', 'jpeg', 'png', 'webp'];

  /// Разрешённые форматы.
  static const extensions = [
    ...imageExtensions,
    'pdf',
    'docx',
    'xlsx',
    'csv',
    'txt',
  ];

  String get ext =>
      name.contains('.') ? name.split('.').last.toLowerCase() : '';

  bool get isImage => imageExtensions.contains(ext);

  /// Тип файла по расширению. Нельзя полагаться на тот, что вернёт выбор файла:
  /// на телефонах он бывает пустым или application/octet-stream, и сервер отказывает.
  String get mimeType => switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'csv' => 'text/csv',
    'txt' => 'text/plain',
    _ => 'application/octet-stream',
  };

  String get sizeText {
    if (size < 1024) return '$size Б';
    if (size < 1024 * 1024) return '${(size / 1024).round()} КБ';
    return '${(size / 1024 / 1024).toStringAsFixed(1)} МБ';
  }
}
