import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../../../core/widgets/image_placeholder.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/animal_card_repository.dart';
import '../domain/animal.dart';
import '../domain/animal_details.dart';
import 'widgets/health_record_sheet.dart';

enum _Section { passport, health, metrics }

String _fmtDate(DateTime? d) =>
    d == null ? 'Без даты' : '${formatDayMonthRu(d)} ${d.year}';

String _fmtKg(double v) =>
    v == v.roundToDouble() ? '${v.toInt()} кг' : '${v.toStringAsFixed(1)} кг';

class AnimalDetailsScreen extends StatefulWidget {
  const AnimalDetailsScreen({super.key, required this.animalId});

  final int animalId;

  @override
  State<AnimalDetailsScreen> createState() => _AnimalDetailsScreenState();
}

class _AnimalDetailsScreenState extends State<AnimalDetailsScreen> {
  final _repo = AnimalCardRepository();

  AnimalDetails? _data;
  bool _loading = true;
  String? _error;
  _Section _section = _Section.passport;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _repo.load(widget.animalId);
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted)
        setState(
          () =>
              _error = e.statusCode == 404 ? 'Животное не найдено.' : e.message,
        );
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить карточку.');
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

  Future<void> _reload() async {
    try {
      final d = await _repo.load(widget.animalId);
      if (mounted) setState(() => _data = d);
    } catch (_) {
      _snack('Не удалось обновить карточку.');
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _edit() =>
      _snack('Редактирование появится позже.'); // TODO: PATCH /animals/{id}

  Future<void> _addHealthRecord() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => HealthRecordSheet(repo: _repo, animalId: widget.animalId),
    );
    if (saved == true && mounted) {
      setState(() => _section = _Section.health);
      _snack('Запись добавлена');
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;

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
            _buildHeader(d),
            Expanded(child: _buildBody(d)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AnimalDetails? d) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 12),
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
                Text(
                  d?.name ?? 'Карточка животного',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green800,
                    letterSpacing: -0.4,
                  ),
                ),
                if (d != null)
                  Text(
                    d.passportNumber,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.neutral600,
                    ),
                  ),
              ],
            ),
          ),
          if (d != null)
            GestureDetector(
              onTap: _edit,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.neutral100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: AppColors.neutral600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(AnimalDetails? d) {
    if (_loading && d == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (d == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: AppColors.neutral400,
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Не удалось загрузить карточку.',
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

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _reload,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Photo(d: d),
                  const SizedBox(height: 16),
                  _buildTabs(),
                  const SizedBox(height: 16),
                  switch (_section) {
                    _Section.passport => _PassportCard(d: d),
                    _Section.health => _HealthTab(d: d),
                    _Section.metrics => _MetricsTab(d: d),
                  },
                ],
              ),
            ),
          ),
        ),
        _buildActions(),
      ],
    );
  }

  Widget _buildTabs() {
    const tabs = [
      (_Section.passport, 'Паспорт'),
      (_Section.health, 'Здоровье'),
      (_Section.metrics, 'Показатели'),
    ];
    return Row(
      children: [
        for (final (section, label) in tabs) ...[
          _TabPill(
            label: label,
            active: _section == section,
            onTap: () => setState(() => _section = section),
          ),
          const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _buildActions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton(
            title: 'Добавить запись здоровья',
            icon: Icons.add,
            onPressed: _addHealthRecord,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SoftButton(
                  label: 'Редактировать',
                  icon: Icons.edit_outlined,
                  filled: true,
                  onTap: _edit,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SoftButton(
                  label: 'Экспорт',
                  icon: Icons.file_download_outlined,
                  filled: false,
                  onTap: () => _snack(
                    'Экспорт появится позже.',
                  ), // TODO: экспорт карточки в PDF
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Фото ─────────────────────────

class _Photo extends StatelessWidget {
  const _Photo({required this.d});

  final AnimalDetails d;

  @override
  Widget build(BuildContext context) {
    final url = d.photoUrl;
    const placeholder = ImagePlaceholder(
      label: 'ФОТО',
      iconSize: 36,
      borderRadius: 0,
    );

    final Color statusBg = switch (d.status) {
      AnimalStatus.healthy => AppColors.green700,
      AnimalStatus.sick => AppColors.errorText,
      AnimalStatus.needsVaccination => AppColors.warningText,
    };

    return AspectRatio(
      aspectRatio: 1.8,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url != null && url.isNotEmpty)
              Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => placeholder,
              )
            else
              placeholder,
            Positioned(
              left: 12,
              bottom: 12,
              child: _PhotoChip(text: d.status.label, color: statusBg),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: _PhotoChip(
                text: d.shortTag,
                color: AppColors.green900.withAlpha(170),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoChip extends StatelessWidget {
  const _PhotoChip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ───────────────────────── Вкладки ─────────────────────────

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: active ? AppColors.green700 : AppColors.neutral100,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: active ? AppColors.green700 : AppColors.neutral200,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.neutral600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Паспорт ─────────────────────────

BoxDecoration _cardDecoration() => BoxDecoration(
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
);

class _PassportCard extends StatelessWidget {
  const _PassportCard({required this.d});

  final AnimalDetails d;

  @override
  Widget build(BuildContext context) {
    final sex = d.sex;
    final kindAndSex = sex == null
        ? d.speciesLabel
        : '${d.speciesLabel} · ${sex.label.toLowerCase()}';
    final farm = d.farmName ?? '—';
    final farmValue = d.region == null ? farm : '$farm · ${d.region}';

    final rows = [
      _InfoRow(
        icon: Icons.pets_outlined,
        label: 'Вид и пол',
        value: kindAndSex,
      ),
      _InfoRow(
        icon: Icons.balance_outlined,
        label: 'Порода · возраст',
        value: '${d.breed} · ${d.ageText}',
      ),
      _InfoRow(
        icon: Icons.layers_outlined,
        label: 'Хозяйство',
        value: farmValue,
      ),
      _InfoRow(
        icon: Icons.sell_outlined,
        label: 'Бирка',
        value: d.passportNumber,
      ),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Паспорт животного',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.neutral900,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.neutral200),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.neutral200),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.green100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: AppColors.green700),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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
    );
  }
}

// ───────────────────────── Здоровье / Показатели ─────────────────────────
// Дизайна этих вкладок пока нет — простые списки из данных карточки.

class _Entry {
  const _Entry(this.title, this.subtitle, {this.trailing});

  final String title;
  final String subtitle;
  final String? trailing;
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.title,
    required this.entries,
    required this.emptyText,
  });

  final String title;
  final List<_Entry> entries;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.neutral900,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.neutral200),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                emptyText,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.neutral600,
                ),
              ),
            )
          else
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.neutral200),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entries[i].title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.neutral900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entries[i].subtitle,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.neutral600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (entries[i].trailing != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.green100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          entries[i].trailing!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.green800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _HealthTab extends StatelessWidget {
  const _HealthTab({required this.d});

  final AnimalDetails d;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ListCard(
          title: 'Вакцинации',
          emptyText: 'Вакцинаций пока нет',
          entries: [
            for (final v in d.vaccinations)
              _Entry(
                v.name,
                _fmtDate(v.doneAt ?? v.plannedAt),
                trailing: v.isDone ? 'Сделана' : 'Запланирована',
              ),
          ],
        ),
        const SizedBox(height: 14),
        _ListCard(
          title: 'Осмотры',
          emptyText: 'Осмотров пока нет',
          entries: [
            for (final i in d.inspections)
              _Entry(
                i.title,
                [
                  _fmtDate(i.date),
                  if (i.result != null && i.result!.isNotEmpty) i.result!,
                  if (i.note != null && i.note!.isNotEmpty) i.note!,
                ].join(' · '),
              ),
          ],
        ),
      ],
    );
  }
}

class _MetricsTab extends StatelessWidget {
  const _MetricsTab({required this.d});

  final AnimalDetails d;

  @override
  Widget build(BuildContext context) {
    final current =
        d.lastWeightKg ?? (d.weights.isEmpty ? null : d.weights.first.kg);

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: _cardDecoration(),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.green100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.balance_outlined,
                  size: 20,
                  color: AppColors.green700,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Текущий вес',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.neutral600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      current == null ? 'Нет данных' : _fmtKg(current),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neutral900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _ListCard(
          title: 'История взвешиваний',
          emptyText: 'Взвешиваний пока нет',
          entries: [
            for (final w in d.weights)
              _Entry(_fmtKg(w.kg), _fmtDate(w.measuredAt)),
          ],
        ),
      ],
    );
  }
}

// ───────────────────────── Кнопки ─────────────────────────

class _SoftButton extends StatelessWidget {
  const _SoftButton({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool filled; // true — светло-зелёная, false — белая
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: filled ? AppColors.green100 : AppColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: filled ? AppColors.green200 : AppColors.neutral200,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppColors.green700),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.green800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
