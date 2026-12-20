import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/auth/auth_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../data/chat_repository.dart';
import '../domain/chat_attachment.dart';
import '../domain/chat_format.dart';
import '../domain/chat_models.dart';
import 'widgets/chat_attachment_widgets.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/conversations_sheet.dart';

class AiAgentScreen extends StatefulWidget {
  const AiAgentScreen({super.key});

  @override
  State<AiAgentScreen> createState() => _AiAgentScreenState();
}

class _AiAgentScreenState extends State<AiAgentScreen> {
  final _repo = ChatRepository();
  final _input = TextEditingController();
  final _scroll = ScrollController();

  final List<ChatMessage> _messages = [];
  final List<ChatAttachment> _files =
      []; // прикреплено к сообщению, которое ещё не отправлено
  int? _conversationId;
  bool _sending = false;
  bool _loadingHistory = false;

  /// Растёт при «Новом диалоге» / открытии истории: запоздавший ответ от старого диалога игнорируется.
  int _epoch = 0;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ───────────────────────── Действия ─────────────────────────

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _attach() async {
    FocusScope.of(context).unfocus();
    final added = await AttachmentPicker.pick(
      context,
      alreadyHave: _files.length,
    );
    if (added.isEmpty || !mounted) return;
    setState(() => _files.addAll(added));
    for (final f in added) {
      _upload(
        f,
      ); // шаг 1: файлы сразу уходят на сервер, пока человек пишет текст
    }
  }

  /// Шаг 1: POST /chat/attachments. Когда придёт id, файл готов к отправке вместе с сообщением.
  Future<void> _upload(ChatAttachment f) async {
    setState(() {
      f.uploading = true;
      f.error = null;
    });
    var consent = false;
    try {
      f.serverId = await _repo.uploadAttachment(f);
    } on ConsentRequiredException {
      f.error = 'Нужно согласие';
      consent = true;
    } on ApiException catch (e) {
      f.error = e.message;
    } catch (_) {
      f.error = 'Не удалось загрузить';
    } finally {
      f.uploading = false;
    }
    if (!mounted) return;
    setState(() {});
    if (consent) _askConsent();
  }

  /// Файлы ещё грузятся или загрузка не удалась — отправлять нельзя.
  bool get _filesReady => _files.every((f) => f.ready);

  /// Сервер просит согласие на обработку данных ИИ (403 consent_required).
  Future<void> _askConsent() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Согласие на обработку данных',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
          ),
        ),
        content: const Text(
          'Чтобы ИИ-агент мог разбирать ваши файлы, нужно согласие на обработку этих данных искусственным интеллектом.',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.neutral600,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Отмена',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.neutral600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Согласен',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.green700,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await _repo.grantConsent();
    } on ApiException catch (e) {
      _snack(e.message);
      return;
    } catch (_) {
      _snack('Не удалось сохранить согласие.');
      return;
    }
    // согласие есть — повторяем загрузку файлов, которые не прошли
    for (final f in List.of(_files)) {
      if (f.error != null) _upload(f);
    }
  }

  /// [retry] — повторная отправка сообщения, которое не ушло (с теми же файлами).
  Future<void> _send([ChatMessage? retry]) async {
    final text = (retry?.text ?? _input.text).trim();
    final files = List<ChatAttachment>.of(retry?.attachments ?? _files);
    if ((text.isEmpty && files.isEmpty) || _sending) return;
    if (retry == null && !_filesReady) {
      _snack('Дождитесь загрузки файлов.');
      return;
    }

    final epoch = _epoch;
    final userMessage = ChatMessage(
      role: ChatRole.user,
      text: text,
      attachments: files,
    );

    setState(() {
      _messages.add(userMessage);
      _sending = true;
      if (retry == null) {
        _input.clear();
        _files.clear();
      }
    });
    _scrollDown();

    try {
      // шаг 2: само сообщение вместе с id загруженных файлов
      final r = await _repo.send(
        conversationId: _conversationId,
        text: text.isEmpty ? 'Посмотри вложения.' : text,
        attachmentIds: [for (final f in files) f.serverId!],
      );
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _conversationId = r.conversationId;
        _messages.add(
          ChatMessage(
            role: ChatRole.assistant,
            text: r.reply,
            actions: r.actions,
          ),
        );
      });
    } on ConsentRequiredException {
      if (mounted && epoch == _epoch) {
        setState(
          () => _fail(userMessage, 'Нужно согласие на обработку данных'),
        );
        _askConsent();
      }
    } on ApiException catch (e) {
      if (mounted && epoch == _epoch) {
        setState(() => _fail(userMessage, e.message));
      }
    } catch (_) {
      if (mounted && epoch == _epoch) {
        setState(() => _fail(userMessage, 'Не удалось отправить'));
      }
    } finally {
      if (mounted && epoch == _epoch) setState(() => _sending = false);
      if (mounted) _scrollDown();
    }
  }

  void _fail(ChatMessage m, String error) {
    m.failed = true;
    m.error = error;
  }

  void _retry(ChatMessage m) {
    if (_sending) return;
    setState(() => _messages.remove(m));
    _send(m);
  }

  void _newDialog() {
    FocusScope.of(context).unfocus();
    setState(() {
      _epoch++;
      _messages.clear();
      _files.clear();
      _conversationId = null;
      _sending = false;
      _loadingHistory = false;
    });
  }

  Future<void> _resolveAction(PendingAction a, bool confirm) async {
    setState(() {
      a.state = ActionState.working;
      a.error = null;
    });
    try {
      if (confirm) {
        await _repo.confirm(a.id);
      } else {
        await _repo.cancel(a.id);
      }
      if (mounted)
        setState(
          () => a.state = confirm ? ActionState.done : ActionState.cancelled,
        );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          a.state = ActionState.pending;
          a.error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          a.state = ActionState.pending;
          a.error = 'Не удалось выполнить. Попробуйте ещё раз.';
        });
      }
    }
  }

  Future<void> _copy(ChatMessage m) async {
    await Clipboard.setData(ClipboardData(text: m.text));
    _snack('Ответ скопирован');
  }

  Future<void> _share(ChatMessage m) async {
    // на iPad меню «Поделиться» привязывается к месту на экране
    final box = context.findRenderObject() as RenderBox?;
    try {
      await Share.share(
        m.text,
        subject: 'Ответ ИИ-агента TortTulik',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      _snack('Не удалось открыть меню «Поделиться».');
    }
  }

  void _feedback(ChatMessage m, int value) {
    // TODO: отправлять оценку на сервер, когда появится эндпоинт
    setState(() => m.feedback = m.feedback == value ? 0 : value);
  }

  // ───────────────────────── Меню и история ─────────────────────────

  Future<void> _openMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ИИ-агент',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: const Icon(
                  Icons.add_comment_outlined,
                  size: 22,
                  color: AppColors.green700,
                ),
                label: 'Новый диалог',
                onTap: () => Navigator.of(ctx).pop('new'),
              ),
              const Divider(height: 1, color: AppColors.neutral200),
              _MenuTile(
                icon: const AppIcon(
                  AppIcons.dialog,
                  size: 20,
                  color: AppColors.green700,
                ),
                label: 'История диалогов',
                onTap: () => Navigator.of(ctx).pop('history'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'new') _newDialog();
    if (choice == 'history') _openHistory();
  }

  Future<void> _openHistory() async {
    final picked = await showModalBottomSheet<ConversationInfo>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => ConversationsSheet(
        repo: _repo,
        currentId: _conversationId,
        // удалили диалог, который сейчас открыт, — возвращаем экран к приветствию
        onDeleted: (id) {
          if (id == _conversationId && mounted) _newDialog();
        },
      ),
    );
    if (picked == null || !mounted || picked.id == _conversationId) return;
    await _openConversation(picked);
  }

  Future<void> _openConversation(ConversationInfo c) async {
    final epoch = ++_epoch;
    setState(() {
      _loadingHistory = true;
      _sending = false;
      _messages.clear();
      _files.clear();
      _conversationId = c.id;
    });

    try {
      final list = await _repo.messages(c.id);
      if (!mounted || epoch != _epoch) return;
      setState(() => _messages.addAll(list));
      // сразу к последним сообщениям, без анимации
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients)
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    } on ApiException catch (e) {
      if (mounted && epoch == _epoch) {
        setState(() => _conversationId = null);
        _snack(e.message);
      }
    } catch (_) {
      if (mounted && epoch == _epoch) {
        setState(() => _conversationId = null);
        _snack('Не удалось загрузить диалог.');
      }
    } finally {
      if (mounted && epoch == _epoch) setState(() => _loadingHistory = false);
    }
  }

  // ───────────────────────── Экран ─────────────────────────

  String get _firstName {
    final full = (AuthStore.instance.userName ?? '').trim();
    if (full.isEmpty) return 'Пользователь';
    final parts = full.split(RegExp(r'\s+'));
    // «Фамилия Имя Отчество» → имя; если слово одно — оно
    return parts.length >= 2 ? parts[1] : parts[0];
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.green100, AppColors.neutral50],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          // если клавиатура не учтена оболочкой — поднимаем поле ввода сами
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildContent()),
              if (_files.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: AttachmentStrip(
                    files: _files,
                    onRemove: (i) => setState(() => _files.removeAt(i)),
                    onRetry: (i) => _upload(_files[i]),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: ChatInputBar(
                  controller: _input,
                  canSend:
                      (_input.text.trim().isNotEmpty || _files.isNotEmpty) &&
                      _filesReady,
                  sending: _sending,
                  onChanged: (_) => setState(() {}),
                  onSend: _send,
                  onAttach: _attach,
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Text(
                  'Советы ИИ не заменяют осмотр ветеринара',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 8),
      child: Column(
        children: [
          Row(
            children: [
              _RoundButton(
                icon: const Icon(
                  Icons.menu_rounded,
                  size: 22,
                  color: AppColors.green800,
                ),
                onTap: _openMenu,
              ),
              const Expanded(
                child: Text(
                  'ИИ-агент',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green900,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              _RoundButton(
                icon: const AppIcon(
                  AppIcons.dialog,
                  size: 20,
                  color: AppColors.green800,
                ),
                onTap: _openHistory,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            todayHeader(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.neutral900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_loadingHistory) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_messages.isEmpty && !_sending) {
      return ChatWelcome(userName: _firstName);
    }

    final count = _messages.length + (_sending ? 1 : 0);

    return ListView.separated(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: 20),
      itemBuilder: (_, i) {
        if (i == _messages.length) return const ThinkingRow();

        final m = _messages[i];
        if (m.role == ChatRole.user) {
          return UserBubble(message: m, onRetry: () => _retry(m));
        }
        return AssistantMessage(
          message: m,
          onCopy: () => _copy(m),
          onShare: () => _share(m),
          onFeedback: (v) => _feedback(m, v),
          onAction: _resolveAction,
        );
      },
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});

  final Widget icon; // готовая иконка: AppIcon(...) или Icon(...)
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: AppColors.green900.withAlpha(20),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(child: icon),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon; // готовая иконка: AppIcon(...) или Icon(...)
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.green100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(child: icon),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.neutral900,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 22,
              color: AppColors.neutral400,
            ),
          ],
        ),
      ),
    );
  }
}
