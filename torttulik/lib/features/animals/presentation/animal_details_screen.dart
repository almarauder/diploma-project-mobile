import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/sync/sync_queue.dart';
import 'package:torttulik/core/widgets/app_icon.dart';
import 'package:torttulik/features/animals/data/animal_pdf.dart';

import 'package:torttulik/core/photos/animal_photo.dart';
import 'package:torttulik/core/photos/animal_photo_picker.dart';
import 'package:torttulik/core/photos/animal_photo_store.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../../../core/widgets/image_placeholder.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/animal_card_repository.dart';
import '../domain/animal.dart';
import '../domain/animal_details.dart';
import 'widgets/health_record_sheet.dart';
import 'widgets/metrics_tab.dart';
import 'widgets/vaccination_sheet.dart';
import 'widgets/weight_sheet.dart';

enum _Section { passport, health, metrics }

String _fmtDate(DateTime? d) =>
    d == null ? 'Без даты' : '${formatDayMonthRu(d)} ${d.year}';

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

  bool _exporting = false;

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

  Future<void> _export() async {
    final d = _data;
    if (d == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      await AnimalPdf.share(
        d,
      ); // откроется окно «Поделиться / Сохранить / Печать»
    } catch (e, st) {
      debugPrint(
        'PDF export error: $e\n$st',
      ); // полный текст появится в консоли
      _snack('Не удалось создать PDF: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _addHealthRecord() async {
    final before =
        SyncQueue.instance.total; // сколько действий в очереди до сохранения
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
      // если очередь выросла — записи не было связи, она сохранена на телефоне
      _snack(
        SyncQueue.instance.total > before
            ? 'Нет сети: запись сохранена в очередь, отправим при синхронизации'
            : 'Запись добавлена',
      );
      _reload();
    }
  }

  Future<void> _addWeight() async {
    final before = SyncQueue.instance.total;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => WeightSheet(repo: _repo, animalId: widget.animalId),
    );
    if (saved == true && mounted) {
      setState(() => _section = _Section.metrics);
      _snack(
        SyncQueue.instance.total > before
            ? 'Нет сети: измерение сохранено в очередь, отправим при синхронизации'
            : 'Измерение добавлено',
      );
      _reload();
    }
  }

  void _showVaccinations(String title, List<VaccinationRecord> items) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => VaccinationSheet(title: title, items: items),
    );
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
      padding: const EdgeInsets.fromLTRB(8, 20, 20, 12),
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
          // карандаш — только на вкладке «Паспорт», как на макетах
          if (d != null && _section == _Section.passport)
            GestureDetector(
              onTap: _edit,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.neutral100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const AppIcon(
                  AppIcons.edit,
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
                  // большое фото — на «Паспорте», на остальных вкладках — компактная строка
                  if (_section == _Section.passport)
                    _Photo(d: d)
                  else
                    _CompactSummary(d: d),
                  const SizedBox(height: 16),
                  _buildTabs(),
                  const SizedBox(height: 16),
                  switch (_section) {
                    _Section.passport => _PassportCard(d: d),
                    _Section.health => _HealthTab(
                      d: d,
                      onAddRecord: _addHealthRecord,
                      onShowPlan: () => _showVaccinations(
                        'План вакцинации',
                        _planOrder(d.vaccinations),
                      ),
                      onShowDetails: (v) =>
                          _showVaccinations('Детали вакцинации', [v]),
                    ),
                    _Section.metrics => MetricsTab(
                      weights: d.weights,
                      fallbackKg: d.lastWeightKg,
                    ),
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

  /// Сначала ожидающие и просроченные (ближайшие сверху), затем проведённые.
  List<VaccinationRecord> _planOrder(List<VaccinationRecord> all) {
    final pending = all.where((v) => !v.isDone).toList()
      ..sort(
        (a, b) => (a.plannedAt ?? DateTime(2100)).compareTo(
          b.plannedAt ?? DateTime(2100),
        ),
      );
    final done = all
        .where((v) => v.isDone)
        .toList(); // уже отсортированы: новые сверху
    return [...pending, ...done];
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
    final showSecondary = _section == _Section.passport;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton(
            title: _section == _Section.metrics
                ? 'Добавить измерение'
                : 'Добавить запись здоровья',
            icon: Icons.add,
            onPressed: _section == _Section.metrics
                ? _addWeight
                : _addHealthRecord,
          ),
          if (showSecondary) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _SoftButton(
                    label: 'Редактировать',
                    icon: const AppIcon(
                      AppIcons.edit,
                      size: 20,
                      color: AppColors.green700,
                    ),
                    filled: true,
                    onTap: _edit,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SoftButton(
                    label: 'Экспорт',
                    icon: _exporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppColors.green700,
                            ),
                          )
                        : const AppIcon(
                            AppIcons.export,
                            size: 20,
                            color: AppColors.green700,
                          ),
                    filled: false,
                    onTap: _export,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────────────────── Фото ─────────────────────────

class _Photo extends StatelessWidget {
  const _Photo({required this.d});

  final AnimalDetails d;

  Future<void> _change(BuildContext context) async {
    final r = await pickAnimalPhoto(
      context,
      hasPhoto: AnimalPhotoStore.instance.pathFor(d.id) != null,
    );
    if (r == null) return;
    if (r.remove) {
      await AnimalPhotoStore.instance.remove(d.id);
    } else if (r.file != null) {
      await AnimalPhotoStore.instance.save(d.id, r.file!);
    }
  }

  @override
  Widget build(BuildContext context) {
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

    return GestureDetector(
      onTap: () => _change(context),
      child: AspectRatio(
        aspectRatio: 1.8,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimalPhoto(
                animalId: d.id,
                url: d.photoUrl,
                placeholder: placeholder,
              ),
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

/// Компактная шапка вместо большого фото: миниатюра + вид, порода, хозяйство.
class _CompactSummary extends StatelessWidget {
  const _CompactSummary({required this.d});

  final AnimalDetails d;

  @override
  Widget build(BuildContext context) {
    final url = d.photoUrl;
    const placeholder = ImagePlaceholder(
      label: 'ФОТО',
      iconSize: 18,
      borderRadius: 0,
    );

    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 56,
            height: 64,
            child: AnimalPhoto(
              animalId: d.id,
              url: url,
              placeholder: placeholder,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.summaryLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.neutral900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                d.breed,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                d.farmLine,
                maxLines: 1,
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
      ],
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

    final rows = [
      _InfoRow(
        icon: const AppIcon(
          AppIcons.livestock,
          size: 20,
          color: AppColors.green700,
        ),
        label: 'Вид и пол',
        value: kindAndSex,
      ),
      _InfoRow(
        icon: const AppIcon(
          AppIcons.weight,
          size: 20,
          color: AppColors.green700,
        ),
        label: 'Порода · возраст',
        value: '${d.breed} · ${d.ageText}',
      ),
      _InfoRow(
        icon: const AppIcon(
          AppIcons.land_plot,
          size: 20,
          color: AppColors.green700,
        ),
        label: 'Хозяйство',
        value: d.farmLine,
      ),
      _InfoRow(
        icon: const AppIcon(AppIcons.tag, size: 20, color: AppColors.green700),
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

  final Widget icon;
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
            child: Center(child: icon),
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

// ───────────────────────── Здоровье ─────────────────────────

class _HealthTab extends StatelessWidget {
  const _HealthTab({
    required this.d,
    required this.onAddRecord,
    required this.onShowPlan,
    required this.onShowDetails,
  });

  final AnimalDetails d;
  final VoidCallback onAddRecord;
  final VoidCallback onShowPlan;
  final ValueChanged<VaccinationRecord> onShowDetails;

  @override
  Widget build(BuildContext context) {
    // ближайшая невыполненная вакцинация (просроченные — первыми)
    final pending = d.vaccinations.where((v) => !v.isDone).toList()
      ..sort(
        (a, b) => (a.plannedAt ?? DateTime(2100)).compareTo(
          b.plannedAt ?? DateTime(2100),
        ),
      );
    final next = pending.isEmpty ? null : pending.first;
    final last = d.inspections.isEmpty
        ? null
        : d.inspections.first; // уже отсортированы: новые сверху

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Здоровье',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.green800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Состояние на ${_fmtDate(DateTime.now())}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.neutral600,
          ),
        ),
        const SizedBox(height: 14),
        _HealthStatusCard(status: d.status, last: last),
        const SizedBox(height: 24),
        _SectionHeader(
          title: 'Вакцинации',
          action: 'Посмотреть план →',
          onTap: onShowPlan,
        ),
        const SizedBox(height: 12),
        if (next == null)
          const _EmptyCard(text: 'Запланированных вакцинаций нет')
        else
          _VaccinationCard(v: next, onDetails: () => onShowDetails(next)),
        const SizedBox(height: 24),
        _SectionHeader(
          title: 'Осмотры',
          action: '+ Осмотр',
          onTap: onAddRecord,
        ),
        const SizedBox(height: 12),
        _InspectionsCard(items: d.inspections),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.action,
    required this.onTap,
  });

  final String title;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.green800,
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              action,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HealthStatusCard extends StatelessWidget {
  const _HealthStatusCard({required this.status, required this.last});

  final AnimalStatus status;
  final InspectionRecord? last;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg, icon) = switch (status) {
      AnimalStatus.healthy => (
        'В порядке',
        AppColors.successText,
        AppColors.successBg,
        AppIcons.security,
      ),
      AnimalStatus.sick => (
        'Болен',
        AppColors.errorText,
        AppColors.errorBg,
        AppIcons.heart_pulse,
      ),
      AnimalStatus.needsVaccination => (
        'Нужна вакцинация',
        AppColors.warningText,
        AppColors.warningBg,
        AppIcons.vaccine,
      ),
    };
    final l = last;
    final text = l == null
        ? 'Осмотров пока не было'
        : '${l.title} ${_fmtDate(l.date)}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: AppIcon(
                AppIcons.vaccine,
                size: 22,
                color: AppColors.green800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  text,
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
    );
  }
}

class _VaccinationCard extends StatelessWidget {
  const _VaccinationCard({required this.v, required this.onDetails});

  final VaccinationRecord v;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final overdue = v.state == VaccinationState.overdue;
    final accent = overdue ? AppColors.errorText : AppColors.warningText;
    final bg1 = overdue ? AppColors.errorBg : AppColors.warningBg;
    final bg2 = overdue ? const Color(0xFFF5D6D0) : const Color(0xFFF3DFB3);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bg1, bg2],
        ),
        border: Border.all(color: accent.withAlpha(60)),
        boxShadow: [
          BoxShadow(
            color: accent.withAlpha(30),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.green100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.vaccines_outlined,
                  size: 22,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neutral900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vaccinationWhen(v.plannedAt),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      overdue ? 'ПРОСРОЧЕНА' : 'ОЖИДАЕТ ПРОВЕДЕНИЯ',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: accent.withAlpha(210),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: accent.withAlpha(45)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Ветеринар',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  vaccinationVetText(v),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDetails,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 2),
              child: Text(
                'Детали вакцинации →',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.green700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InspectionsCard extends StatelessWidget {
  const _InspectionsCard({required this.items});

  final List<InspectionRecord> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const _EmptyCard(text: 'Осмотров пока нет');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.neutral200),
            _InspectionTile(item: items[i]),
          ],
        ],
      ),
    );
  }
}

class _InspectionTile extends StatelessWidget {
  const _InspectionTile({required this.item});

  final InspectionRecord item;

  @override
  Widget build(BuildContext context) {
    final result = item.result;
    final note = item.note;
    final subtitle = [
      _fmtDate(item.date),
      if (result != null && result.isNotEmpty) result,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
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
              Icons.check_circle_outline,
              size: 22,
              color: AppColors.green700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                ),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    note,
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
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.neutral600,
        ),
      ),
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
  final Widget icon; // готовая иконка: AppIcon(...) или Icon(...)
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
            icon,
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
