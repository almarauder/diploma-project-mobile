import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/farm_widgets/farm_filter.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/tasks_repository.dart';
import '../domain/task_item.dart';

enum _Reminder { none, min15, hour1, day1 }

enum _Repeat { none, daily, weekly, monthly }

String _reminderLabel(_Reminder r) => switch (r) {
  _Reminder.none => 'Без напоминания',
  _Reminder.min15 => 'За 15 минут',
  _Reminder.hour1 => 'За 1 час',
  _Reminder.day1 => 'За 1 день',
};

String _repeatLabel(_Repeat r) => switch (r) {
  _Repeat.none => 'Не повторять',
  _Repeat.daily => 'Каждый день',
  _Repeat.weekly => 'Каждую неделю',
  _Repeat.monthly => 'Каждый месяц',
};

Widget _kindIcon(TaskKind k) => AppIcon(
  switch (k) {
    TaskKind.vaccination => AppIcons.vaccine,
    TaskKind.inspection => AppIcons.stethoscope,
    TaskKind.weighing => AppIcons.weight,
    TaskKind.treatment => AppIcons.heart_pulse,
    TaskKind.other => AppIcons.clipboard,
  },
  size: 18,
  color: AppColors.green700,
);

const _allPens = 'Все загоны';

class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({super.key});

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _repo = TasksRepository();
  final _title = TextEditingController();
  final _notes = TextEditingController();

  TaskKind _kind = TaskKind.vaccination;
  List<String> _places = const [_allPens];
  String _place = _allPens;
  late DateTime _date = dateOnly(DateTime.now());
  late TimeOfDay _time = _nextHour();

  // TODO: в backend (TaskCreate) пока нет полей «напоминание» и «повтор» — на сервер не отправляются
  _Reminder _reminder = _Reminder.hour1;
  _Repeat _repeat = _Repeat.none;

  bool _saving = false;
  String? _error;

  bool get _valid => _title.text.trim().isNotEmpty;

  static TimeOfDay _nextHour() {
    final n = DateTime.now().add(const Duration(hours: 1));
    return TimeOfDay(hour: n.hour, minute: 0);
  }

  @override
  void initState() {
    super.initState();
    _loadPlaces();
  }

  Future<void> _loadPlaces() async {
    try {
      final r = await ApiClient.instance.get('/reference/pens');
      final raw = r is List
          ? r
          : (r is Map && r['items'] is List ? r['items'] as List : const []);

      final selected = FarmFilter.selectedId; // выбранное хозяйство
      final names = <String>[];
      for (final p in raw.whereType<Map>()) {
        // загон без хозяйства относим к первому, как и животных
        final farm = p['farm_id'] ?? FarmFilter.defaultId;
        if (selected != null && farm != null && '$farm' != '$selected')
          continue;
        final name = (p['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) names.add(name);
      }
      names.sort();

      if (!mounted) return;
      setState(() {
        _places = [_allPens, ...names.toSet()];
        if (!_places.contains(_place)) _place = _allPens;
      });
    } catch (_) {
      // Загоны не загрузились — остаётся «Все загоны», форма работает
    }
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}г.';

  String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked != null && mounted) setState(() => _date = dateOnly(picked));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final due = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    );
    // В backend нет поля «место», поэтому кладём его в начало заметки: «Загон №1 · 14 КРС и 13 Коз»
    final note = [
      _place,
      _notes.text.trim(),
    ].where((s) => s.isNotEmpty).join(' · ');

    try {
      await _repo.create(
        title: _title.text.trim(),
        kind: _kind,
        dueAt: due,
        note: note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Задача создана')));
      context.pop(due); // список откроется на дне новой задачи
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Не удалось создать задачу. Попробуйте ещё раз.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.green100, AppColors.neutral50],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 30, 20, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(
                      Icons.arrow_back,
                      color: AppColors.neutral900,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Задачи',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.green800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          formatLongDateRu(DateTime.now()),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.neutral600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _PillDropdown<TaskKind>(
                            label: 'Тип задачи*',
                            value: _kind,
                            items: TaskKind.values,
                            labelOf: (k) => k.label,
                            iconOf: _kindIcon,
                            onChanged: (v) => setState(() => _kind = v),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PillDropdown<String>(
                            label: 'Место*',
                            value: _places.contains(_place) ? _place : _allPens,
                            items: _places,
                            labelOf: (p) => p,
                            onChanged: (v) => setState(() => _place = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    const _Label('Название*'),
                    _PillBox(
                      child: TextField(
                        controller: _title,
                        onChanged: (_) => setState(() {}),
                        textCapitalization: TextCapitalization.sentences,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(255),
                        ],
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.neutral900,
                        ),
                        decoration: const InputDecoration.collapsed(
                          hintText: 'Например: Вакцинация от бруцеллёза',
                          hintStyle: TextStyle(
                            color: AppColors.neutral400,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    const _Label('Заметки'),
                    _PillBox(
                      child: TextField(
                        controller: _notes,
                        textCapitalization: TextCapitalization.sentences,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(900),
                        ],
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.neutral900,
                        ),
                        decoration: const InputDecoration.collapsed(
                          hintText: 'Например: 14 КРС и 13 Коз',
                          hintStyle: TextStyle(
                            color: AppColors.neutral400,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _Label('Дата*'),
                              GestureDetector(
                                onTap: _pickDate,
                                child: _PillBox(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _fmtDate(_date),
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.neutral900,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.calendar_today_outlined,
                                        size: 18,
                                        color: AppColors.neutral900,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _Label('Время*'),
                              GestureDetector(
                                onTap: _pickTime,
                                child: _PillBox(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _fmtTime(_time),
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.neutral900,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.access_time,
                                        size: 20,
                                        color: AppColors.neutral900,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _PillDropdown<_Reminder>(
                            label: 'Напоминание*',
                            value: _reminder,
                            items: _Reminder.values,
                            labelOf: _reminderLabel,
                            onChanged: (v) => setState(() => _reminder = v),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PillDropdown<_Repeat>(
                            label: 'Повтор*',
                            value: _repeat,
                            items: _Repeat.values,
                            labelOf: _repeatLabel,
                            onChanged: (v) => setState(() => _repeat = v),
                          ),
                        ),
                      ],
                    ),

                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.errorText,
                          ),
                        ),
                      ),
                    const SizedBox(height: 36),
                    PrimaryButton(
                      title: 'Создать',
                      showArrow: false,
                      loading: _saving,
                      onPressed: _valid ? _save : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 14, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.neutral600,
        ),
      ),
    );
  }
}

/// Белая «таблетка» поля, как на макете.
class _PillBox extends StatelessWidget {
  const _PillBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: AppColors.green200, width: 1.5),
      ),
      child: child,
    );
  }
}

class _PillDropdown<T> extends StatelessWidget {
  const _PillDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
    this.iconOf,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final Widget Function(T)? iconOf; // стало
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        _PillBox(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              borderRadius: BorderRadius.circular(16),
              dropdownColor: AppColors.neutral0,
              icon: const Icon(
                Icons.keyboard_arrow_down,
                color: AppColors.neutral900,
              ),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.neutral900,
              ),
              selectedItemBuilder: iconOf == null
                  ? null
                  : (context) => [
                      for (final i in items)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                labelOf(i),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            iconOf!(i),
                            const SizedBox(width: 4),
                          ],
                        ),
                    ],
              items: [
                for (final i in items)
                  DropdownMenuItem<T>(
                    value: i,
                    child: Text(
                      labelOf(i),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }
}
