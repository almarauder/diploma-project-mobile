import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_ru.dart';
import '../../domain/animal_details.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// «Завтра, 5 октября · 09:00», «5 октября», «Дата не назначена»
String vaccinationWhen(DateTime? d) {
  if (d == null) return 'Дата не назначена';
  final diff = _day(d).difference(_day(DateTime.now())).inDays;
  final rel = diff == 0
      ? 'Сегодня'
      : diff == 1
      ? 'Завтра'
      : diff == -1
      ? 'Вчера'
      : null;
  final date = formatDayMonthRu(d);
  final head = rel == null ? date : '$rel, $date';
  if (d.hour == 0 && d.minute == 0) return head;
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '$head · $hh:$mm';
}

/// Ветеринар: имя, если backend его отдаёт; иначе — только факт назначения.
String vaccinationVetText(VaccinationRecord v) =>
    v.vetName ?? (v.vetId != null ? 'Назначен' : 'Не назначен');

/// Окно со списком вакцинаций (план) или с подробностями одной.
class VaccinationSheet extends StatelessWidget {
  const VaccinationSheet({super.key, required this.title, required this.items});

  final String title;
  final List<VaccinationRecord> items;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Вакцинаций пока нет',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.neutral600,
                    ),
                  ),
                )
              else
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(height: 1, color: AppColors.neutral200),
                    ),
                  _Block(v: items[i]),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.v});

  final VaccinationRecord v;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = switch (v.state) {
      VaccinationState.done => (
        'Проведена',
        AppColors.successText,
        AppColors.successBg,
      ),
      VaccinationState.pending => (
        'Ожидает',
        AppColors.warningText,
        AppColors.warningBg,
      ),
      VaccinationState.overdue => (
        'Просрочена',
        AppColors.errorText,
        AppColors.errorBg,
      ),
    };

    final when = vaccinationWhen(v.isDone ? v.doneAt : v.plannedAt);
    final cert = v.certificate;
    final note = v.note;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                v.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.neutral900,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          when,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.neutral600,
          ),
        ),
        const SizedBox(height: 10),
        _Line(label: 'Ветеринар', value: vaccinationVetText(v)),
        if (cert != null && cert.isNotEmpty)
          _Line(label: 'Сертификат', value: cert),
        if (note != null && note.isNotEmpty)
          _Line(label: 'Заметка', value: note),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.neutral600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.neutral900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
