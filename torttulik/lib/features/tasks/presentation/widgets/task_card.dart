import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_ru.dart';
import '../../domain/task_item.dart';

const _yellow = Color(0xFFE0B21E);

Widget _kindIcon(TaskKind kind, {required double size, required Color color}) {
  return switch (kind) {
    TaskKind.inspection => AppIcon(
      AppIcons.stethoscope,
      size: size,
      color: color,
    ),
    TaskKind.vaccination => AppIcon(AppIcons.vaccine, size: size, color: color),
    TaskKind.weighing => Icon(
      Icons.monitor_weight_outlined,
      size: size,
      color: color,
    ),
    TaskKind.treatment => Icon(
      Icons.healing_outlined,
      size: size,
      color: color,
    ),
    TaskKind.other => AppIcon(AppIcons.clipboard, size: size, color: color),
  };
}

String _hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// «Вчера, 10:00», «Сегодня, 12:00», «Завтра», «5 октября, 09:00»
String _when(DateTime? due) {
  if (due == null) return 'Без срока';
  final today = dateOnly(DateTime.now());
  final diff = dateOnly(due).difference(today).inDays;
  final day = diff == 0
      ? 'Сегодня'
      : diff == -1
      ? 'Вчера'
      : diff == 1
      ? 'Завтра'
      : formatDayMonthRu(due);
  return (due.hour == 0 && due.minute == 0) ? day : '$day, ${_hhmm(due)}';
}

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    this.completing = false,
    this.onComplete,
  });

  final TaskItem task;
  final bool completing;
  final VoidCallback? onComplete; // null — выполнить нельзя

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = dateOnly(now);

    final Color border;
    final Color badgeBg;
    final Color badgeFg;
    final String badge;

    switch (task.status) {
      case TaskStatus.done:
        border = AppColors.green700;
        badgeBg = AppColors.green700;
        badgeFg = Colors.white;
        badge = 'Выполнено';
      case TaskStatus.overdue:
        final days = task.dueAt == null
            ? 1
            : today.difference(dateOnly(task.dueAt!)).inDays.clamp(1, 9999);
        border = AppColors.errorText;
        badgeBg = AppColors.errorText;
        badgeFg = Colors.white;
        badge = 'Просрочено · $days ${daysWord(days)}';
      case TaskStatus.upcoming:
        if (task.isToday) {
          border = _yellow;
          badgeBg = _yellow;
          badgeFg = Colors.white;
          badge = 'Сегодня';
        } else {
          final diff = task.dueAt == null
              ? null
              : dateOnly(task.dueAt!).difference(today).inDays;
          border = AppColors.neutral200;
          badgeBg = AppColors.green100;
          badgeFg = AppColors.green800;
          badge = diff == null
              ? 'Без срока'
              : diff == 1
              ? 'Завтра'
              : 'Через $diff ${daysWord(diff)}';
        }
    }

    final extra = (task.animalLabel != null && task.animalLabel!.isNotEmpty)
        ? task.animalLabel
        : task.note;
    final subtitle = extra == null || extra.isEmpty
        ? _when(task.dueAt)
        : '${_when(task.dueAt)} · $extra';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(12),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _kindIcon(task.kind, size: 26, color: AppColors.neutral900),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: badgeFg,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (task.status == TaskStatus.done)
                Text(
                  task.doneAt == null
                      ? 'Выполнено'
                      : 'Выполнено в ${_hhmm(task.doneAt!)}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                )
              else if (completing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                )
              else if (onComplete != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onComplete,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Выполнить',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.neutral900,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: AppColors.neutral900,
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
