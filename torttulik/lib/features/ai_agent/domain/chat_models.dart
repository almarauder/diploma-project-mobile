import 'chat_attachment.dart';

enum ChatRole { user, assistant }

enum ActionState { pending, working, done, cancelled }

/// Действие, которое ИИ предлагает выполнить и ждёт подтверждения (например, создать задачу).
class PendingAction {
  PendingAction({
    required this.id,
    required this.action,
    required this.summary,
  });

  final int id;
  final String action;
  final String summary;

  ActionState state = ActionState.pending;
  String? error;
}

class ChatMessage {
  ChatMessage({
    required this.role,
    required this.text,
    List<PendingAction>? actions,
    this.attachments = const [],
  }) : actions = actions ?? [];

  final ChatRole role;
  final String text;
  final List<PendingAction> actions;

  /// Файлы, прикреплённые к сообщению пользователя (видны только в текущем сеансе).
  final List<ChatAttachment> attachments;

  /// Сообщение пользователя не ушло на сервер.
  bool failed = false;
  String? error;

  /// Оценка ответа: 1 — полезно, -1 — не полезно, 0 — нет. Пока хранится только в приложении.
  int feedback = 0;
}

class ChatReply {
  const ChatReply({
    required this.conversationId,
    required this.reply,
    required this.actions,
  });

  final int conversationId;
  final String reply;
  final List<PendingAction> actions;
}

class ConversationInfo {
  const ConversationInfo({required this.id, this.title, this.updatedAt});

  final int id;
  final String? title;
  final DateTime? updatedAt;
}
