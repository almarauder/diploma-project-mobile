import 'package:flutter/material.dart';

import '../../../core/sync/sync_queue.dart';
import '../../../core/theme/app_colors.dart';

/// «Синхронизация с ИСЖ»: состояние сети, офлайн-очередь и ручная отправка.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _queue = SyncQueue.instance;
  bool _busyAll = false; // идёт «Синхронизировать сейчас»
  bool _busyFailed = false; // идёт «Отправить локальные данные»

  @override
  void initState() {
    super.initState();
    _queue.load().then((_) => _queue.checkOnline());
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _report(SyncResult r) {
    if (r.offline)
      return 'Нет соединения с сервером. Данные сохранены на телефоне.';
    if (r.sessionExpired) return 'Сессия истекла. Войдите снова.';
    if (r.failed > 0) return 'Отправлено: ${r.sent}. С ошибкой: ${r.failed}.';
    if (r.sent > 0) return 'Отправлено: ${r.sent}.';
    return 'Всё синхронизировано.';
  }

  Future<void> _syncNow() async {
    if (_busyAll || _busyFailed) return;
    setState(() => _busyAll = true);
    final r = await _queue.syncNow();
    if (!mounted) return;
    setState(() => _busyAll = false);
    _snack(_report(r));
  }

  Future<void> _sendFailed() async {
    if (_busyAll || _busyFailed) return;
    if (_queue.failedCount == 0) {
      _snack('Нет данных с ошибками.');
      return;
    }
    setState(() => _busyFailed = true);
    final r = await _queue.flush(onlyFailed: true);
    if (!mounted) return;
    setState(() => _busyFailed = false);
    _snack(_report(r));
  }

  Future<void> _discard(SyncItem it) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Удалить из очереди?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
          ),
        ),
        content: const Text(
          'Эти данные не попадут на сервер.',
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
              'Удалить',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await _queue.remove(it.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.green50,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.neutral50, AppColors.green50],
          ),
        ),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _queue,
            builder: (context, _) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).maybePop(),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.neutral0,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.green200),
                          ),
                          child: const Icon(
                            Icons.chevron_left_rounded,
                            size: 28,
                            color: AppColors.green800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Синхронизация с ИСЖ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.green800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                      _NetworkCard(queue: _queue),
                      const SizedBox(height: 16),
                      _QueueCard(queue: _queue, onDiscard: _discard),
                      const SizedBox(height: 16),
                      _PrimaryButton(
                        label: 'Синхронизировать с ИСЖ сейчас',
                        icon: Icons.sync_rounded,
                        busy: _busyAll,
                        onTap: _syncNow,
                      ),
                      const SizedBox(height: 12),
                      _SecondaryButton(
                        label: 'Отправить локальные данные',
                        icon: Icons.file_upload_outlined,
                        busy: _busyFailed,
                        onTap: _sendFailed,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Склонения и даты ─────────────────────────

String _plural(int n, String one, String few, String many) {
  final m10 = n % 10;
  final m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

/// «1 животное, 2 взвешивания и 1 осмотр»
String _breakdown(SyncQueue q) {
  final parts = <String>[
    if (q.animals > 0)
      '${q.animals} ${_plural(q.animals, 'животное', 'животных', 'животных')}',
    if (q.weights > 0)
      '${q.weights} ${_plural(q.weights, 'взвешивание', 'взвешивания', 'взвешиваний')}',
    if (q.inspections > 0)
      '${q.inspections} ${_plural(q.inspections, 'осмотр', 'осмотра', 'осмотров')}',
  ];
  if (parts.length <= 1) return parts.join();
  return '${parts.sublist(0, parts.length - 1).join(', ')} и ${parts.last}';
}

const _months = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

String _when(DateTime? d) {
  if (d == null) return 'Ещё не выполнялась';
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $hh:$mm';
}

BoxDecoration _card() => BoxDecoration(
  color: AppColors.neutral0,
  borderRadius: BorderRadius.circular(22),
  border: Border.all(color: AppColors.green200),
  boxShadow: [
    BoxShadow(
      color: AppColors.green900.withAlpha(18),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ],
);

// ───────────────────────── Состояние сети ─────────────────────────

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({required this.queue});

  final SyncQueue queue;

  @override
  Widget build(BuildContext context) {
    final total = queue.total;
    final online = queue.online;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Состояние сети',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
              ),
              _StatusChip(online: online),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.neutral200),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                '$total',
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      total == 0
                          ? 'Всё отправлено'
                          : _plural(
                              total,
                              'Действие не отправлено',
                              'Действия не отправлены',
                              'Действий не отправлено',
                            ),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neutral900,
                      ),
                    ),
                    if (total > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        _breakdown(queue),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.neutral600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.neutral200),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 20,
                color: AppColors.green800,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Последняя успешная синхронизация',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.neutral600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _when(queue.lastSync),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neutral900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    final bg = online ? AppColors.green100 : AppColors.neutral100;
    final fg = online ? AppColors.green800 : AppColors.neutral600;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            online ? 'Онлайн' : 'Офлайн',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Офлайн-очередь ─────────────────────────

class _QueueCard extends StatelessWidget {
  const _QueueCard({required this.queue, required this.onDiscard});

  final SyncQueue queue;
  final ValueChanged<SyncItem> onDiscard;

  @override
  Widget build(BuildContext context) {
    final items = queue.items;
    final errors = queue.failedCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Офлайн-очередь',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.neutral900,
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Text(
              'Очередь пуста. Все данные уже на сервере.',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.neutral600,
              ),
            )
          else ...[
            if (errors > 0)
              Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: AppColors.errorText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$errors ${_plural(errors, 'ошибка', 'ошибки', 'ошибок')}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.errorText,
                    ),
                  ),
                ],
              ),
            for (final it in items)
              _QueueRow(item: it, onDiscard: () => onDiscard(it)),
          ],
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({required this.item, required this.onDiscard});

  final SyncItem item;
  final VoidCallback onDiscard;

  String get _title => switch (item.kind) {
    SyncKind.weight => 'Взвешивание',
    SyncKind.inspection => 'Осмотр',
    SyncKind.animal => 'Новое животное',
  };

  /// Что именно в очереди: «420 кг, 9 декабря», название осмотра или бирка животного.
  String? get _detail {
    final b = item.body;
    if (item.kind == SyncKind.animal) {
      final tag = b['tag_number'];
      final name = b['name'];
      return [
        if (tag is String && tag.isNotEmpty) tag,
        if (name is String && name.isNotEmpty) name,
      ].join(' · ');
    }
    if (item.kind == SyncKind.weight) {
      final kg = b['weight_kg'];
      final d = DateTime.tryParse('${b['measured_at']}')?.toLocal();
      final kgText = kg is num ? '${kg % 1 == 0 ? kg.toInt() : kg} кг' : null;
      final dText = d == null ? null : '${d.day} ${_months[d.month - 1]}';
      return [kgText, dText].whereType<String>().join(', ');
    }
    final t = b['title'];
    return t is String && t.isNotEmpty ? t : null;
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_title · ${item.failed ? 'не отправлено' : 'ожидает отправки'}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.neutral900,
                  ),
                ),
                if (detail != null && detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      detail,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.neutral900,
                      ),
                    ),
                  ),
                if (item.failed)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.error!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.neutral600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (item.failed)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onDiscard,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(12, 2, 0, 2),
                child: Text(
                  'Удалить',
                  style: TextStyle(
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

// ───────────────────────── Кнопки ─────────────────────────

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.green900,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.white,
                ),
              )
            else
              Icon(icon, size: 20, color: Colors.white),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.green200),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.green800,
                ),
              )
            else
              Icon(icon, size: 20, color: AppColors.green800),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.green800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
