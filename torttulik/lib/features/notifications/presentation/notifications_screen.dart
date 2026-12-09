import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../../tasks/presentation/widgets/task_filter_chip.dart';
import '../data/notifications_repository.dart';
import '../domain/notification_item.dart';
import 'widgets/notification_card.dart';

enum _Filter { all, unread, read }

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _repo = NotificationsRepository();

  List<NotificationItem>? _items;
  bool _loading = true;
  String? _error;
  _Filter _filter = _Filter.all;

  int get _unreadCount =>
      (_items ?? const <NotificationItem>[]).where((n) => !n.isRead).length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _repo.loadAll();
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить уведомления.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load();
  }

  Future<void> _refresh() async {
    try {
      final list = await _repo.loadAll();
      if (mounted) setState(() => _items = list);
    } catch (_) {
      _snack('Не удалось обновить уведомления.');
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _setRead(int id, bool read) {
    setState(() {
      _items = [
        for (final n in _items ?? const <NotificationItem>[])
          n.id == id ? n.copyWith(isRead: read) : n,
      ];
    });
  }

  Future<void> _open(NotificationItem n) async {
    // TODO: переход к животному / задаче по n.animalId, когда появятся эти экраны
    if (n.isRead) return;
    _setRead(n.id, true); // сразу, без ожидания сервера
    try {
      await _repo.markRead(n.id);
    } catch (_) {
      _setRead(n.id, false);
      _snack('Не удалось отметить уведомление.');
    }
  }

  Future<void> _readAll() async {
    if (_unreadCount == 0) return;
    final before = _items;
    setState(() {
      _items = [
        for (final n in before ?? const <NotificationItem>[])
          n.copyWith(isRead: true),
      ];
    });
    try {
      await _repo.markAllRead();
    } catch (_) {
      if (mounted) setState(() => _items = before);
      _snack('Не удалось отметить все как прочитанные.');
    }
  }

  List<NotificationItem> get _visible {
    final list = (_items ?? const <NotificationItem>[]).where((n) {
      return switch (_filter) {
        _Filter.all => true,
        _Filter.unread => !n.isRead,
        _Filter.read => n.isRead,
      };
    }).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt)); // новые сверху
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _unreadCount > 0;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.neutral50, AppColors.green50],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ── Шапка ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Уведомления',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppColors.green800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatLongDateRu(DateTime.now()),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.neutral600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.green700,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(
                            Icons.notifications_none_outlined,
                            size: 24,
                            color: Colors.white,
                          ),
                          if (hasUnread)
                            Positioned(
                              top: -1,
                              right: 0,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.green700,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Фильтры ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TaskFilterChip(
                      label: 'Все',
                      active: _filter == _Filter.all,
                      onTap: () => setState(() => _filter = _Filter.all),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 5,
                    child: TaskFilterChip(
                      label: 'Непрочитанное',
                      active: _filter == _Filter.unread,
                      onTap: () => setState(
                        () => _filter = _filter == _Filter.unread
                            ? _Filter.all
                            : _Filter.unread,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TaskFilterChip(
                      label: 'Прочитанное',
                      active: _filter == _Filter.read,
                      onTap: () => setState(
                        () => _filter = _filter == _Filter.read
                            ? _Filter.all
                            : _Filter.read,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _filter = _Filter.all),
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: AppIcon(
                        AppIcons.filter,
                        size: 20,
                        color: AppColors.green700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Отметить все ──
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _readAll,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Text(
                    'Отметить все как прочитанное',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: hasUnread
                          ? AppColors.neutral600
                          : AppColors.neutral400,
                    ),
                  ),
                ),
              ),
            ),

            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _items == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_items == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIcon(
              AppIcons.sync_off,
              size: 40,
              color: AppColors.neutral400,
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Не удалось загрузить уведомления.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.neutral600,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _retry,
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

    final items = _visible;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _refresh,
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 100),
                Center(
                  child: Text(
                    'Уведомлений нет',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.neutral600,
                    ),
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => NotificationCard(
                item: items[i],
                onTap: () => _open(items[i]),
              ),
            ),
    );
  }
}
