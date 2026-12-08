import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/home_data.dart';

/// Карточка «Забота по расписанию» со списком задач.
class ScheduleCard extends StatelessWidget {
  const ScheduleCard({super.key, required this.tasks});

  final List<HomeTask> tasks;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.neutral200),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(14),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: tasks.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Нет запланированных задач',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.neutral600,
                  ),
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: AppColors.neutral200,
                    ),
                  _TaskTile(task: tasks[i]),
                ],
              ],
            ),
    );
  }
}

Widget _taskIcon(String kind, Color color) {
  final k = kind.toLowerCase();
  if (k.contains('inspect'))
    return AppIcon(AppIcons.stethoscope, size: 22, color: color);

  if (k.contains('vacc'))
    return AppIcon(AppIcons.vaccine, size: 22, color: color);
  if (k.contains('weigh'))
    return Icon(Icons.monitor_weight_outlined, size: 22, color: color);
  if (k.contains('treat'))
    return Icon(Icons.healing_outlined, size: 22, color: color);
  return Icon(Icons.task_alt_outlined, size: 22, color: color);
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task});

  final HomeTask task;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (task.tone) {
      TaskTone.normal => (AppColors.successText, AppColors.successBg),
      TaskTone.today => (AppColors.warningText, AppColors.warningBg),
      TaskTone.overdue => (AppColors.errorText, AppColors.errorBg),
    };

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: _taskIcon(task.kind, fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.neutral900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  task.subtitle,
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              task.chip,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
