import 'package:flutter/material.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/chat_repository.dart';
import '../../domain/chat_format.dart';
import '../../domain/chat_models.dart';

/// «История» — список прошлых диалогов. Закрывается с выбранным диалогом.
class ConversationsSheet extends StatefulWidget {
  const ConversationsSheet({
    super.key,
    required this.repo,
    this.currentId,
    this.onDeleted,
  });

  final ChatRepository repo;
  final int? currentId;

  /// Вызывается после удаления диалога на сервере (чтобы экран сбросил открытый чат).
  final ValueChanged<int>? onDeleted;

  @override
  State<ConversationsSheet> createState() => _ConversationsSheetState();
}

class _ConversationsSheetState extends State<ConversationsSheet> {
  List<ConversationInfo>? _items;
  String? _error;
  String? _actionError; // ошибка удаления — показываем над списком
  final Set<int> _deleting = {}; // id диалогов, которые удаляются прямо сейчас
  bool _deletingAll = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _items = null;
      _error = null;
    });
    try {
      final r = await widget.repo.conversations();
      if (mounted) setState(() => _items = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить историю.');
    }
  }

  Future<bool> _confirm({
    required String title,
    required String text,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
          ),
        ),
        content: Text(
          text,
          style: const TextStyle(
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
            child: Text(
              action,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _deleteOne(ConversationInfo c) async {
    if (_deleting.contains(c.id) || _deletingAll) return;
    final ok = await _confirm(
      title: 'Удалить диалог?',
      text:
          'Диалог и все его сообщения будут удалены без возможности восстановления.',
      action: 'Удалить',
    );
    if (!ok || !mounted) return;

    setState(() {
      _deleting.add(c.id);
      _actionError = null;
    });
    try {
      await widget.repo.deleteConversation(c.id);
      widget.onDeleted?.call(c.id);
      if (mounted)
        setState(() => _items = _items?.where((e) => e.id != c.id).toList());
    } on ApiException catch (e) {
      if (mounted) setState(() => _actionError = e.message);
    } catch (_) {
      if (mounted) setState(() => _actionError = 'Не удалось удалить диалог.');
    } finally {
      if (mounted) setState(() => _deleting.remove(c.id));
    }
  }

  Future<void> _deleteAll() async {
    final items = _items;
    if (items == null || items.isEmpty || _deletingAll) return;
    final ok = await _confirm(
      title: 'Удалить всю историю?',
      text:
          'Будут удалены все диалоги (${items.length}). Это действие нельзя отменить.',
      action: 'Удалить все',
    );
    if (!ok || !mounted) return;

    setState(() {
      _deletingAll = true;
      _actionError = null;
    });
    // На сервере нет массового удаления — удаляем по одному.
    var failed = 0;
    for (final c in List.of(items)) {
      try {
        await widget.repo.deleteConversation(c.id);
        widget.onDeleted?.call(c.id);
        if (mounted)
          setState(() => _items = _items?.where((e) => e.id != c.id).toList());
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() {
      _deletingAll = false;
      if (failed > 0)
        _actionError =
            'Не удалось удалить диалогов: $failed. Попробуйте ещё раз.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.7;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'История диалогов',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.green800,
                    ),
                  ),
                ),
                if ((_items ?? const []).isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _deletingAll ? null : _deleteAll,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: _deletingAll
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.errorText,
                              ),
                            )
                          : const Text(
                              'Удалить все',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.errorText,
                              ),
                            ),
                    ),
                  ),
              ],
            ),
            if (_actionError != null) ...[
              const SizedBox(height: 6),
              Text(
                _actionError!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.errorText,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Flexible(child: _buildContent()),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final items = _items;

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.neutral600,
              ),
            ),
            TextButton(
              onPressed: _load,
              child: const Text(
                'Повторить',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (items == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'Пока нет сохранённых диалогов.',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.neutral600,
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      itemCount: items.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: AppColors.neutral200),
      itemBuilder: (_, i) {
        final c = items[i];
        final current = c.id == widget.currentId;
        final title = (c.title == null || c.title!.isEmpty)
            ? 'Диалог'
            : c.title!;

        final deleting = _deleting.contains(c.id) || _deletingAll;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: deleting ? null : () => Navigator.of(context).pop(c),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: current ? AppColors.green700 : AppColors.green100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.chat_bubble_outline,
                    size: 20,
                    color: current ? Colors.white : AppColors.green700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.neutral900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        conversationWhen(c.updatedAt),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.neutral600,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: deleting ? null : () => _deleteOne(c),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: _deleting.contains(c.id)
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.errorText,
                              ),
                            )
                          : const Icon(
                              Icons.delete_outline_rounded,
                              size: 22,
                              color: AppColors.errorText,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
