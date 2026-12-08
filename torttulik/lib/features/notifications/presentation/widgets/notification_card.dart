import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_ru.dart';
import '../../domain/notification_item.dart';

Widget notificationIcon(
  String kind, {
  required double size,
  required Color color,
}) {
  final k = kind.toLowerCase();
  bool has(List<String> words) => words.any(k.contains);

  if (k.contains('sync')) {
    return AppIcon(AppIcons.settings, size: size, color: color);
  }
  if (k.contains('vacc')) {
    return AppIcon(AppIcons.vaccine, size: size, color: color);
  }
  if (has(['login', 'security', 'auth'])) {
    return AppIcon(AppIcons.security, size: size, color: color);
  }
  if (has(['inspect', 'health', 'birth', 'calv'])) {
    return AppIcon(AppIcons.livestock, size: size, color: color);
  }
  if (k.contains('animal')) {
    return AppIcon(AppIcons.livestock, size: size, color: color);
  }
  if (k.contains('task')) {
    return Icon(Icons.task_alt_outlined, size: size, color: color);
  }
  return Icon(Icons.notifications_none_outlined, size: size, color: color);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// «10 мин назад», «2 ч назад», «Сегодня, 08:15», «Вчера, 21:40», «5 октября, 09:00»
String notificationTime(DateTime t) {
  final now = DateTime.now();
  final diff = now.difference(t);
  if (diff.inMinutes < 1) return 'Только что';
  if (diff.inMinutes < 60) return '${diff.inMinutes} мин назад';
  if (diff.inHours < 3) return '${diff.inHours} ч назад';

  final hm =
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  final days = _day(now).difference(_day(t)).inDays;
  if (days == 0) return 'Сегодня, $hm';
  if (days == 1) return 'Вчера, $hm';
  return '${formatDayMonthRu(t)}, $hm';
}

class NotificationCard extends StatelessWidget {
  const NotificationCard({super.key, required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final body = item.body;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: item.isRead ? AppColors.neutral200 : AppColors.green200,
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.green900.withAlpha(12),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.center,
                child: notificationIcon(
                  item.kind,
                  size: 24,
                  color: AppColors.green700,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neutral900,
                      ),
                    ),
                    if (body != null && body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                          color: AppColors.neutral600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // зелёная точка — непрочитанное
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(right: 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: item.isRead
                            ? Colors.transparent
                            : AppColors.green700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      notificationTime(item.createdAt),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: AppColors.neutral600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
