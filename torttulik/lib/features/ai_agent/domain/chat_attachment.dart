/// Файл, прикреплённый к сообщению в чате с ИИ-агентом.
class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.path,
    required this.size,
  });

  final String name;
  final String path; // путь к файлу на телефоне
  final int size; // в байтах

  /// Не больше стольких файлов в одном сообщении.
  static const maxFiles = 5;

  /// Максимальный размер одного файла.
  static const maxBytes = 10 * 1024 * 1024;

  static const imageExtensions = ['jpg', 'jpeg', 'png', 'webp'];

  /// Что принимает сервер (см. backend/chat_attachments.py).
  static const extensions = [
    ...imageExtensions,
    'pdf',
    'docx',
    'xlsx',
    'txt',
    'csv',
  ];

  String get ext =>
      name.contains('.') ? name.split('.').last.toLowerCase() : '';

  bool get isImage => imageExtensions.contains(ext);

  String get sizeText {
    if (size < 1024) return '$size Б';
    if (size < 1024 * 1024) return '${(size / 1024).round()} КБ';
    return '${(size / 1024 / 1024).toStringAsFixed(1)} МБ';
  }
}
