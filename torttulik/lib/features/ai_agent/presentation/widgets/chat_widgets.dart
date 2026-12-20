import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/chat_models.dart';
import 'chat_attachment_widgets.dart';

// ───────────────────────── Приветствие ─────────────────────────

class ChatWelcome extends StatelessWidget {
  const ChatWelcome({super.key, required this.userName});

  final String userName;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.green900,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.green900.withAlpha(60),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Center(
              child: SvgPicture.asset(
                'assets/images/logo.svg',
                width: 46,
                height: 46,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text.rich(
            TextSpan(
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w500,
                color: AppColors.neutral900,
              ),
              children: [
                const TextSpan(text: 'Здравствуйте '),
                TextSpan(
                  text: '$userName!',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.green700,
                  ),
                ),
                const TextSpan(text: '\nЧем вам помочь?'),
              ],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Сообщение пользователя ─────────────────────────

class UserBubble extends StatelessWidget {
  const UserBubble({super.key, required this.message, required this.onRetry});

  final ChatMessage message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width * 0.72;

    return Align(
      alignment: Alignment.centerRight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.green800, AppColors.green600],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.green900.withAlpha(40),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.attachments.isNotEmpty)
                    AttachmentChips(files: message.attachments),
                  if (message.attachments.isNotEmpty && message.text.isNotEmpty)
                    const SizedBox(height: 10),
                  if (message.text.isNotEmpty)
                    Text(
                      message.text,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (message.failed)
            GestureDetector(
              onTap: onRetry,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${message.error ?? 'Не отправлено'} · Повторить',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.errorText,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ───────────────────────── Ответ ИИ ─────────────────────────

class AssistantMessage extends StatelessWidget {
  const AssistantMessage({
    super.key,
    required this.message,
    required this.onCopy,
    required this.onShare,
    required this.onFeedback,
    required this.onAction,
  });

  final ChatMessage message;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final ValueChanged<int> onFeedback; // 1 или -1
  final void Function(PendingAction action, bool confirm) onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.text.trim().isNotEmpty) RichReply(text: message.text),
        for (final a in message.actions) ...[
          const SizedBox(height: 12),
          ActionCard(action: a, onAction: onAction),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            _IconAction(icon: AppIcons.copy, onTap: onCopy),
            _IconAction(icon: AppIcons.share, onTap: onShare),
            _IconAction(
              icon: AppIcons.like,
              active: message.feedback == 1,
              onTap: () => onFeedback(1),
            ),
            _IconAction(
              icon: AppIcons.dislike,
              active: message.feedback == -1,
              activeColor: AppColors.errorText,
              onTap: () => onFeedback(-1),
            ),
          ],
        ),
      ],
    );
  }
}

class _IconAction extends StatefulWidget {
  const _IconAction({
    required this.icon,
    required this.onTap,
    this.active = false,
    this.activeColor = AppColors.green700,
  });

  final String icon; // константа из AppIcons
  final VoidCallback onTap;
  final bool active;
  final Color activeColor;

  @override
  State<_IconAction> createState() => _IconActionState();
}

class _IconActionState extends State<_IconAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final lit = widget.active || _pressed;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: Padding(
        padding: const EdgeInsets.only(right: 14, top: 2, bottom: 2),
        child: AppIcon(
          widget.icon,
          size: 19,
          color: lit ? widget.activeColor : AppColors.neutral400,
        ),
      ),
    );
  }
}

/// Ответ без markdown-библиотеки: понимает **жирный**, маркеры списка и заголовки #.
class RichReply extends StatelessWidget {
  const RichReply({super.key, required this.text});

  final String text;

  static String _clean(String t) => t
      .split('\n')
      .map((line) {
        var s = line.replaceFirst(RegExp(r'^\s*[-*]\s+'), '•  ');
        s = s.replaceFirst(RegExp(r'^\s*#{1,6}\s*'), '');
        return s;
      })
      .join('\n');

  @override
  Widget build(BuildContext context) {
    final parts = _clean(text.trim()).split('**');

    return SelectableText.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 14,
          height: 1.5,
          fontWeight: FontWeight.w500,
          color: AppColors.neutral900,
        ),
        children: [
          for (var i = 0; i < parts.length; i++)
            TextSpan(
              text: parts[i],
              style: i.isOdd
                  ? const TextStyle(fontWeight: FontWeight.w800)
                  : null,
            ),
        ],
      ),
    );
  }
}

// ───────────────────────── Подтверждение действия ─────────────────────────

class ActionCard extends StatelessWidget {
  const ActionCard({super.key, required this.action, required this.onAction});

  final PendingAction action;
  final void Function(PendingAction action, bool confirm) onAction;

  @override
  Widget build(BuildContext context) {
    final working = action.state == ActionState.working;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.green200),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(14),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt_outlined, size: 18, color: AppColors.green700),
              SizedBox(width: 6),
              Text(
                'Нужно подтверждение',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            action.summary,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AppColors.neutral900,
            ),
          ),
          if (action.error != null) ...[
            const SizedBox(height: 8),
            Text(
              action.error!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.errorText,
              ),
            ),
          ],
          const SizedBox(height: 12),
          switch (action.state) {
            ActionState.done => const _ResultChip(text: 'Выполнено', ok: true),
            ActionState.cancelled => const _ResultChip(
              text: 'Отменено',
              ok: false,
            ),
            _ => Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    label: 'Отменить',
                    filled: false,
                    onTap: working ? null : () => onAction(action, false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ActionButton(
                    label: 'Подтвердить',
                    filled: true,
                    loading: working,
                    onTap: working ? null : () => onAction(action, true),
                  ),
                ),
              ],
            ),
          },
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.filled,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final bool filled;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null && !loading ? 0.55 : 1,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: filled ? null : AppColors.green100,
            gradient: filled
                ? const LinearGradient(
                    colors: [AppColors.green800, AppColors.green600],
                  )
                : null,
          ),
          child: loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: filled ? Colors.white : AppColors.green800,
                  ),
                ),
        ),
      ),
    );
  }
}

class _ResultChip extends StatelessWidget {
  const _ResultChip({required this.text, required this.ok});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: ok ? AppColors.successBg : AppColors.neutral100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_outline : Icons.block,
            size: 16,
            color: ok ? AppColors.successText : AppColors.neutral600,
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: ok ? AppColors.successText : AppColors.neutral600,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── «Думает…» ─────────────────────────

class ThinkingRow extends StatefulWidget {
  const ThinkingRow({super.key});

  @override
  State<ThinkingRow> createState() => _ThinkingRowState();
}

class _ThinkingRowState extends State<ThinkingRow> {
  Timer? _timer;
  int _dots = 2;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 420), (_) {
      if (mounted) setState(() => _dots = _dots >= 5 ? 1 : _dots + 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      'Думает${'.' * _dots}',
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: AppColors.neutral400,
      ),
    );
  }
}

// ───────────────────────── Поле ввода ─────────────────────────

class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.canSend,
    required this.sending,
    required this.onChanged,
    required this.onSend,
    required this.onAttach,
  });

  final TextEditingController controller;
  final bool canSend;
  final bool sending;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final enabled = canSend && !sending;

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAttach,
            child: const SizedBox(
              width: 40,
              height: 44,
              child: AppIcon(
                AppIcons.paperclip,
                size: 22,
                color: AppColors.neutral400,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral900,
                ),
                buildCounter:
                    (
                      _, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => null,
                decoration: const InputDecoration.collapsed(
                  hintText: 'Напишите что-то',
                  hintStyle: TextStyle(
                    color: AppColors.neutral400,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: enabled ? onSend : null,
            child: Opacity(
              opacity: enabled ? 1 : 0.45,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.green800, AppColors.green600],
                  ),
                ),
                child: sending
                    ? const Padding(
                        padding: EdgeInsets.all(13),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.arrow_upward,
                        size: 22,
                        color: Colors.white,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
