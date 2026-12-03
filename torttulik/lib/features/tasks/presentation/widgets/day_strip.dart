import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_ru.dart';
import '../../domain/task_item.dart';

/// Полоса дней месяца. Под днём с задачами — точка.
class DayStrip extends StatefulWidget {
  const DayStrip({
    super.key,
    required this.month,
    required this.selected,
    required this.marked,
    required this.onSelect,
  });

  final DateTime month; // любой день нужного месяца
  final DateTime? selected;
  final Set<int> marked; // номера дней месяца, в которых есть задачи
  final ValueChanged<DateTime> onSelect;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  static const _item = 38.0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToSelected();
  }

  @override
  void didUpdateWidget(covariant DayStrip old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month || old.selected != widget.selected)
      _scrollToSelected();
  }

  void _scrollToSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final sel = widget.selected;
      final day =
          (sel != null &&
              sel.month == widget.month.month &&
              sel.year == widget.month.year)
          ? sel.day
          : 1;
      final target = ((day - 1) * _item - 80)
          .clamp(0.0, _scroll.position.maxScrollExtent)
          .toDouble();
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(
      widget.month.year,
      widget.month.month + 1,
      0,
    ).day;
    final today = dateOnly(DateTime.now());
    final sel = widget.selected == null ? null : dateOnly(widget.selected!);

    return Container(
      height: 58,
      padding: const EdgeInsets.only(left: 10, right: 14),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(29),
        border: Border.all(color: AppColors.neutral200),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              itemCount: daysInMonth,
              itemBuilder: (_, i) {
                final date = DateTime(
                  widget.month.year,
                  widget.month.month,
                  i + 1,
                );
                final isSelected = sel == date;
                final isToday = date == today;
                final hasTasks = widget.marked.contains(i + 1);

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onSelect(date),
                  child: SizedBox(
                    width: _item,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? AppColors.green800
                                : AppColors.neutral0,
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.green800
                                  : (isToday
                                        ? AppColors.green700
                                        : AppColors.neutral200),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.neutral900,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasTasks
                                ? AppColors.green700
                                : Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 6),
          Text(
            shortMonthRu(widget.month.month),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.neutral900,
            ),
          ),
        ],
      ),
    );
  }
}
