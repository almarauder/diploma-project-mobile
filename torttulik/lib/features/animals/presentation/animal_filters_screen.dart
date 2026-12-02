import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../domain/animal.dart';
import '../domain/animal_filters.dart';
import 'widgets/filter_chip_pill.dart';
import 'widgets/filter_pills_row.dart';

class AnimalFiltersScreen extends StatefulWidget {
  const AnimalFiltersScreen({super.key, required this.args});

  final AnimalFiltersArgs args;

  @override
  State<AnimalFiltersScreen> createState() => _AnimalFiltersScreenState();
}

class _AnimalFiltersScreenState extends State<AnimalFiltersScreen> {
  late AnimalFilters _f = widget.args.initial;

  int get _count => widget.args.animals.where(_f.matches).length;

  int _speciesCount(Species s) =>
      widget.args.animals.where((a) => a.species == s).length;

  void _toggleSpecies(Species s) {
    final next = {..._f.species};
    next.contains(s) ? next.remove(s) : next.add(s);
    setState(() => _f = _f.copyWith(species: next));
  }

  Widget _single<T>({
    required List<PillItem<T?>> items,
    required T? value,
    required ValueChanged<T?> onChanged,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 10,
      children: [
        for (final i in items)
          FilterChipPill(
            label: i.label,
            active: i.value == value,
            onTap: () => onChanged(i.value),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _count;
    final pens = widget.args.pens;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.green100, AppColors.neutral50],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 30, 20, 0),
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
                    const Text(
                      'Фильтры животных',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.green800,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Title('Вид животного'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 10,
                        children: [
                          for (final s in Species.values)
                            if (s != Species.other || _speciesCount(s) > 0)
                              FilterChipPill(
                                label: '${s.label} · ${_speciesCount(s)}',
                                active: _f.species.contains(s),
                                onTap: () => _toggleSpecies(s),
                              ),
                        ],
                      ),

                      const _Title('Пол'),
                      _single<Sex>(
                        value: _f.sex,
                        onChanged: (v) =>
                            setState(() => _f = _f.copyWith(sex: v)),
                        items: const [
                          PillItem<Sex?>(null, 'Любой'),
                          PillItem<Sex?>(Sex.female, 'Самка'),
                          PillItem<Sex?>(Sex.male, 'Самец'),
                        ],
                      ),

                      const _Title('Возраст'),
                      _single<AgeGroup>(
                        value: _f.age,
                        onChanged: (v) =>
                            setState(() => _f = _f.copyWith(age: v)),
                        items: const [
                          PillItem<AgeGroup?>(null, 'Любой'),
                          PillItem<AgeGroup?>(AgeGroup.under1, 'До 1 года'),
                          PillItem<AgeGroup?>(AgeGroup.from1to3, '1–3 года'),
                          PillItem<AgeGroup?>(AgeGroup.over3, 'Старше 3 лет'),
                        ],
                      ),

                      const _Title('Состояние здоровья'),
                      _single<AnimalStatus>(
                        value: _f.status,
                        onChanged: (v) =>
                            setState(() => _f = _f.copyWith(status: v)),
                        items: const [
                          PillItem<AnimalStatus?>(null, 'Любое'),
                          PillItem<AnimalStatus?>(
                            AnimalStatus.healthy,
                            'Здоров',
                          ),
                          PillItem<AnimalStatus?>(AnimalStatus.sick, 'Болен'),
                          PillItem<AnimalStatus?>(
                            AnimalStatus.needsVaccination,
                            'Нужна вакцинация',
                          ),
                        ],
                      ),

                      const _Title('Вакцинации'),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.neutral0,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.neutral200),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.green900.withAlpha(14),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _CheckRow(
                              label: 'Запланированные',
                              value: _f.vaccinationPlanned,
                              onChanged: (v) => setState(
                                () => _f = _f.copyWith(vaccinationPlanned: v),
                              ),
                            ),
                            _CheckRow(
                              label: 'Без запланированной вакцинации',
                              value: _f.noVaccinationPlanned,
                              onChanged: (v) => setState(
                                () => _f = _f.copyWith(noVaccinationPlanned: v),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        decoration: BoxDecoration(
                          color: AppColors.neutral0,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.neutral200),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: pens.contains(_f.pen) ? _f.pen : null,
                            isExpanded: true,
                            borderRadius: BorderRadius.circular(16),
                            dropdownColor: AppColors.neutral0,
                            icon: const Icon(
                              Icons.keyboard_arrow_down,
                              color: AppColors.neutral900,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.neutral900,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Все загоны'),
                              ),
                              for (final p in pens)
                                DropdownMenuItem<String?>(
                                  value: p,
                                  child: Text(p),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _f = _f.copyWith(pen: v)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  children: [
                    PrimaryButton(
                      title: count == 0
                          ? 'Нет подходящих животных'
                          : 'Показать $count ${animalsWord(count)}',
                      showArrow: false,
                      onPressed: count == 0 ? null : () => context.pop(_f),
                    ),
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () => setState(() => _f = const AnimalFilters()),
                      child: Container(
                        height: 56,
                        width: double.infinity,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.neutral0,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.neutral200),
                        ),
                        child: const Text(
                          'Сбросить фильтры',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.green800,
                          ),
                        ),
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

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.green800,
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? AppColors.green700 : AppColors.neutral0,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: value ? AppColors.green700 : AppColors.neutral600,
                  width: 1.5,
                ),
              ),
              child: value
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.neutral900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
