import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../network/api_client.dart';
import '../theme/app_colors.dart';

/// Колокольчик уведомлений — такой же, как на главном экране:
/// белый квадрат с зелёной рамкой, красная точка только если есть непрочитанные.
/// Сам спрашивает у сервера число непрочитанных и обновляет его после возвращения
/// с экрана уведомлений.
class NotificationBell extends StatefulWidget {
  const NotificationBell({
    super.key,
    this.route = '/home/notifications',
    this.onTap,
  });

  /// Куда вести по нажатию (как на главном экране).
  final String route;

  /// Свой обработчик вместо перехода по [route].
  final Future<void> Function()? onTap;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ApiClient.instance.get('/notifications/unread-count');
      final n = _asCount(r);
      if (mounted && n != _unread) setState(() => _unread = n);
    } catch (_) {
      // нет связи — оставляем как было
    }
  }

  /// Ответ читаем и как число, и как {"count": n}.
  int _asCount(dynamic v) {
    if (v is int) return v;
    if (v is Map) {
      for (final k in ['count', 'unread', 'unread_count', 'total']) {
        final x = v[k];
        if (x is int) return x;
      }
      for (final x in v.values) {
        if (x is int) return x;
      }
    }
    return 0;
  }

  Future<void> _open() async {
    if (widget.onTap != null) {
      await widget.onTap!();
    } else {
      await context.push(widget.route);
    }
    if (mounted) _load(); // точка пропадёт после прочтения
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _open,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.green200),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(
              Icons.notifications_none_outlined,
              size: 24,
              color: AppColors.green700,
            ),
            if (_unread > 0)
              Positioned(
                top: 11,
                right: 12,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.errorText,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
