import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../data/tasks_repository.dart';
import '../domain/task_item.dart';
import 'widgets/day_strip.dart';
import 'widgets/task_card.dart';
import 'widgets/task_filter_chip.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _repo = TasksRepository();

  List<TaskItem>? _tasks;
  bool _loading = true;
  String? _error;

  TaskStatus? _status; // null — любые
  TaskKind? _kind; // null — любые
  DateTime? _day = dateOnly(
    DateTime.now(),
  ); // выбранный день; null — без фильтра по дню
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  final Set<String> _completing = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final t = await _repo.loadAll();
      if (!mounted) return;
      setState(() {
        _tasks = t;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить задачи.');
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
      final t = await _repo.loadAll();
      if (mounted) setState(() => _tasks = t);
    } catch (_) {
      _snack('Не удалось обновить задачи.');
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _complete(TaskItem task) async {
    setState(() => _completing.add(task.id));
    try {
      final updated = await _repo.complete(task.id);
      if (!mounted) return;
      setState(() {
        _tasks = [
          for (final t in _tasks ?? const <TaskItem>[])
            t.id == task.id ? updated : t,
        ];
      });
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Не удалось отметить задачу выполненной.');
    } finally {
      if (mounted) setState(() => _completing.remove(task.id));
    }
  }

  Future<void> _openCreate() async {
    final due = await context.push<DateTime>('/home/tasks/new');
    if (due == null || !mounted) return;
    setState(() {
      _day = dateOnly(due);
      _month = DateTime(due.year, due.month);
      _status = null;
    });
    _refresh();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = dateOnly(picked);
      _month = DateTime(picked.year, picked.month);
      _status = null;
    });
  }

  void _resetFilters() {
    final now = DateTime.now();
    setState(() {
      _status = null;
      _kind = null;
      _day = dateOnly(now);
      _month = DateTime(now.year, now.month);
    });
  }

  List<TaskItem> get _visible {
    final today = dateOnly(DateTime.now());
    final list = (_tasks ?? const <TaskItem>[]).where((t) {
      if (_status != null && t.status != _status) return false;
      if (_kind != null && t.kind != _kind) return false;
      if (_day != null) {
        final sameDay = t.dueAt != null && dateOnly(t.dueAt!) == _day;
        // На «сегодня» показываем и просроченные — они ждут выполнения
        final overdueNow = _day == today && t.status == TaskStatus.overdue;
        if (!sameDay && !overdueNow) return false;
      }
      return true;
    }).toList();

    int order(TaskStatus s) => switch (s) {
      TaskStatus.overdue => 0,
      TaskStatus.upcoming => 1,
      TaskStatus.done => 2,
    };

    list.sort((a, b) {
      final byStatus = order(a.status).compareTo(order(b.status));
      if (byStatus != 0) return byStatus;
      final ad = a.dueAt ?? DateTime(2100);
      final bd = b.dueAt ?? DateTime(2100);
      return a.status == TaskStatus.done ? bd.compareTo(ad) : ad.compareTo(bd);
    });
    return list;
  }

  Set<int> get _markedDays => {
    for (final t in _tasks ?? const <TaskItem>[])
      if (t.dueAt != null &&
          t.dueAt!.year == _month.year &&
          t.dueAt!.month == _month.month)
        t.dueAt!.day,
  };

  @override
  Widget build(BuildContext context) {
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
        child: Stack(
          children: [
            Column(
              children: [
                _buildHeader(),
                _buildStatusRow(),
                const SizedBox(height: 10),
                _buildKindRow(),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: DayStrip(
                    month: _month,
                    selected: _day,
                    marked: _markedDays,
                    onSelect: (d) => setState(() {
                      // повторное нажатие на выбранный день снимает фильтр по дню
                      _day = _day == d ? null : d;
                      _status = null;
                    }),
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(child: _buildBody()),
              ],
            ),
            Positioned(
              right: 20,
              bottom: 16,
              child: GestureDetector(
                onTap: _openCreate,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [AppColors.green800, AppColors.green600],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.green900.withAlpha(70),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add, size: 28, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 30, 20, 14),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(Icons.arrow_back, color: AppColors.neutral900),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Задачи',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green800,
                    letterSpacing: -0.5,
                  ),
                ),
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
          GestureDetector(
            onTap: () => context.push('/home/notifications'),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.green700,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.notifications_none_outlined,
                size: 24,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusRow() {
    const items = [
      (TaskStatus.overdue, 'Просрочено'),
      (TaskStatus.upcoming, 'Предстоящее'),
      (TaskStatus.done, 'Выполнено'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          for (final (status, label) in items) ...[
            Expanded(
              child: TaskFilterChip(
                label: label,
                active: _status == status,
                onTap: () => setState(() {
                  _status = _status == status ? null : status;
                  _day =
                      null; // статус и день — разные «срезы», вместе не смешиваем
                }),
              ),
            ),
            const SizedBox(width: 8),
          ],
          _SquareButton(
            icon: AppIcon(
              AppIcons.calendar,
              size: 20,
              color: AppColors.green700,
            ),
            onTap: _pickDate,
          ),
        ],
      ),
    );
  }

  Widget _buildKindRow() {
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 20),
            child: Row(
              children: [
                for (final k in TaskKind.values) ...[
                  TaskFilterChip(
                    label: k.label,
                    active: _kind == k,
                    onTap: () => setState(() => _kind = _kind == k ? null : k),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 20),
          child: _SquareButton(
            icon: AppIcon(AppIcons.filter, size: 20, color: AppColors.green700),
            onTap: _resetFilters,
          ), // сброс всех фильтров
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading && _tasks == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_tasks == null) {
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
              _error ?? 'Не удалось загрузить задачи.',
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
                    'Задач нет',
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
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final t = items[i];
                final canDo = t.canComplete && t.status != TaskStatus.done;
                return TaskCard(
                  task: t,
                  completing: _completing.contains(t.id),
                  onComplete: canDo ? () => _complete(t) : null,
                );
              },
            ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.icon, required this.onTap});

  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        child: icon,
      ),
    );
  }
}
