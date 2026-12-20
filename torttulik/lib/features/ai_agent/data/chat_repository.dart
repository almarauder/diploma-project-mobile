import '../../../core/network/api_client.dart';
import '../../../core/network/api_upload.dart';
import '../domain/chat_attachment.dart';
import '../domain/chat_models.dart';

class ChatRepository {
  final _api = ApiClient.instance;

  List<Map<String, dynamic>> _list(dynamic v) {
    final raw = v is List
        ? v
        : (v is Map && v['items'] is List ? v['items'] as List : const []);
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  DateTime? _date(dynamic v) =>
      v is String ? DateTime.tryParse(v)?.toLocal() : null;

  /// POST /chat/messages. Без conversation_id сервер создаёт новый диалог.
  Future<ChatReply> send({int? conversationId, required String text}) async {
    final r = await _api.post(
      '/chat/messages',
      body: {
        if (conversationId != null) 'conversation_id': conversationId,
        'text': text,
      },
    );
    final j = (r as Map).cast<String, dynamic>();

    return ChatReply(
      conversationId: j['conversation_id'] as int,
      reply: (j['reply'] as String?) ?? '',
      actions: [
        for (final a in _list(j['pending_actions']))
          PendingAction(
            id: a['id'] as int,
            action: (a['action'] as String?) ?? '',
            summary: (a['summary'] as String?) ?? 'Подтвердите действие',
          ),
      ],
    );
  }

  /// Сообщение с файлами: POST /chat/messages/upload (multipart). Без файлов — обычное [send].
  Future<ChatReply> sendWithFiles({
    int? conversationId,
    required String text,
    required List<ChatAttachment> files,
  }) async {
    if (files.isEmpty) return send(conversationId: conversationId, text: text);

    final r = await ApiUpload.postFiles(
      '/chat/messages/upload',
      fields: {
        if (conversationId != null) 'conversation_id': '$conversationId',
        'text': text,
      },
      files: [
        for (final f in files)
          (field: 'files', filePath: f.path, filename: f.name),
      ],
    );
    final j = (r as Map).cast<String, dynamic>();

    return ChatReply(
      conversationId: j['conversation_id'] as int,
      reply: (j['reply'] as String?) ?? '',
      actions: [
        for (final a in _list(j['pending_actions']))
          PendingAction(
            id: a['id'] as int,
            action: (a['action'] as String?) ?? '',
            summary: (a['summary'] as String?) ?? 'Подтвердите действие',
          ),
      ],
    );
  }

  /// GET /chat/conversations — список диалогов (новые сверху).
  Future<List<ConversationInfo>> conversations() async {
    final r = await _api.get('/chat/conversations');
    final items =
        [
          for (final c in _list(r))
            ConversationInfo(
              id: c['id'] as int,
              title: (c['title'] as String?)?.trim(),
              updatedAt: _date(c['updated_at']),
            ),
        ]..sort(
          (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
            a.updatedAt ?? DateTime(1970),
          ),
        );
    return items;
  }

  /// GET /chat/conversations/{id}/messages — только реплики пользователя и ассистента.
  Future<List<ChatMessage>> messages(int conversationId) async {
    final r = await _api.get('/chat/conversations/$conversationId/messages');
    final result = <ChatMessage>[];
    final items = _list(r)
      ..sort(
        (a, b) => (_date(a['created_at']) ?? DateTime(1970)).compareTo(
          _date(b['created_at']) ?? DateTime(1970),
        ),
      );
    for (final m in items) {
      final role = (m['role'] as String?)?.toLowerCase();
      final text = (m['content'] as String?) ?? '';
      if (text.trim().isEmpty) continue;
      if (role == 'user') {
        result.add(ChatMessage(role: ChatRole.user, text: text));
      } else if (role == 'assistant' ||
          role == 'ai' ||
          role == 'bot' ||
          role == 'model') {
        result.add(ChatMessage(role: ChatRole.assistant, text: text));
      }
    }
    return result;
  }

  /// DELETE /chat/conversations/{id} — удаляет диалог вместе с сообщениями.
  Future<void> deleteConversation(int conversationId) async {
    await _api.delete('/chat/conversations/$conversationId');
  }

  Future<void> confirm(int actionId) async {
    await _api.post(
      '/chat/actions/$actionId/confirm',
      body: <String, dynamic>{},
    );
  }

  Future<void> cancel(int actionId) async {
    await _api.post(
      '/chat/actions/$actionId/cancel',
      body: <String, dynamic>{},
    );
  }
}
