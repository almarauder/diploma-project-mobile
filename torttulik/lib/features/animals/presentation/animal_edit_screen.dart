import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/farm_widgets/farm_filter.dart';
import 'package:torttulik/core/farm_widgets/farm_scope.dart';
import 'package:torttulik/core/photos/animal_photo.dart';
import 'package:torttulik/core/photos/animal_photo_picker.dart';
import 'package:torttulik/core/photos/animal_photo_store.dart';
import 'package:torttulik/core/widgets/app_icon.dart';
import 'package:torttulik/features/animals/presentation/widgets/animal_edit_repository.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/animal_form_repository.dart';
import '../domain/animal.dart';
import 'widgets/filter_chip_pill.dart';

/// Редактирование животного. Закрывается с `true`, если данные сохранены.
class AnimalEditScreen extends StatefulWidget {
  const AnimalEditScreen({super.key, required this.animalId});

  final int animalId;

  @override
  State<AnimalEditScreen> createState() => _AnimalEditScreenState();
}

class _AnimalEditScreenState extends State<AnimalEditScreen> {
  final _repo = AnimalEditRepository();
  final _formRepo = AnimalFormRepository(); // справочники видов и пород

  final _tag = TextEditingController();
  final _name = TextEditingController();
  final _weight = TextEditingController();

  AnimalEditData? _data;
  FormRefs? _refs;
  bool _loading = true;
  String? _loadError;

  RefItem? _species;
  RefItem? _breed;
  Sex? _sex;
  DateTime? _birth;
  bool _healthy = true;

  List<_PenOption> _pens = const [];
  _PenOption? _pen;
  bool _pensLoading = false;

  bool _saving = false;
  String? _error;

  bool get _valid => _tag.text.trim().isNotEmpty && _species != null;

  List<RefItem> get _breedsForSpecies => _refs == null || _species == null
      ? const []
      : _refs!.breeds.where((b) => b.speciesId == _species!.id).toList();

  @override
  void initState() {
    super.initState();
    AnimalPhotoStore.instance.ensureLoaded();
    _load();
  }

  @override
  void dispose() {
    _tag.dispose();
    _name.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final r = await Future.wait<dynamic>([
        _repo.load(widget.animalId),
        _formRepo.loadRefs(),
      ]);
      final d = r[0] as AnimalEditData;
      final refs = r[1] as FormRefs;
      if (!mounted) return;

      // вид и порода: по id, а если сервер их не прислал — по названию
      RefItem? species;
      for (final s in refs.species) {
        if (s.id == d.speciesId ||
            (d.speciesId == null && s.name == d.speciesName)) {
          species = s;
          break;
        }
      }
      RefItem? breed;
      for (final b in refs.breeds) {
        final same =
            b.id == d.breedId || (d.breedId == null && b.name == d.breedName);
        if (same && (species == null || b.speciesId == species.id)) {
          breed = b;
          break;
        }
      }

      setState(() {
        _data = d;
        _refs = refs;
        _tag.text = d.tag;
        _name.text = d.name;
        _weight.text = d.weightKg == null ? '' : _fmtKg(d.weightKg!);
        _species = species;
        _breed = breed;
        _sex = d.sex;
        _birth = d.birthDate;
        _healthy = d.healthy;
      });
      _loadPens(d);
    } on ApiException catch (e) {
      if (mounted)
        setState(
          () => _loadError = e.statusCode == 404
              ? 'Животное не найдено.'
              : e.message,
        );
    } catch (_) {
      if (mounted)
        setState(() => _loadError = 'Не удалось загрузить данные животного.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Загоны того хозяйства, где стоит животное (текущий загон остаётся в списке всегда).
  Future<void> _loadPens(AnimalEditData d) async {
    setState(() => _pensLoading = true);
    try {
      final r = await ApiClient.instance.get('/reference/pens');
      final raw = r is List
          ? r
          : (r is Map && r['items'] is List ? r['items'] as List : const []);
      final farmId = d.farmId ?? FarmFilter.selectedId ?? FarmFilter.defaultId;

      final list = <_PenOption>[];
      for (final p in raw.whereType<Map>()) {
        final id = p['id'];
        if (id is! int) continue;
        final owner = p['farm_id'] ?? FarmFilter.defaultId;
        if (id != d.penId &&
            farmId != null &&
            owner != null &&
            '$owner' != '$farmId')
          continue;
        final name = (p['name'] as String?)?.trim();
        list.add(
          _PenOption(id, name == null || name.isEmpty ? 'Загон $id' : name),
        );
      }
      list.sort((a, b) => a.name.compareTo(b.name));

      if (!mounted) return;
      setState(() {
        _pens = list;
        _pen = null;
        for (final p in list) {
          if (p.id == d.penId) _pen = p;
        }
      });
    } catch (_) {
      // без списка загонов остальное всё равно можно править
    } finally {
      if (mounted) setState(() => _pensLoading = false);
    }
  }

  String _fmtKg(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  static const _months = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? now,
      firstDate: DateTime(1990),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _birth = picked);
  }

  /// Фото сохраняется сразу (как и при добавлении: пока только на этом телефоне).
  Future<void> _changePhoto() async {
    final store = AnimalPhotoStore.instance;
    final choice = await pickAnimalPhoto(
      context,
      hasPhoto: store.pathFor(widget.animalId) != null,
    );
    if (choice == null || !mounted) return;
    try {
      if (choice.remove) {
        await store.remove(widget.animalId);
        _snack('Фото удалено.');
      } else {
        await store.save(widget.animalId, choice.file!);
        _snack('Фото обновлено.');
      }
    } catch (_) {
      _snack('Не удалось сохранить фото.');
    }
  }

  bool _sameDay(DateTime? a, DateTime? b) =>
      a != null &&
      b != null &&
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day;

  Future<void> _save() async {
    final d = _data;
    if (d == null || _saving || !_valid) return;
    FocusScope.of(context).unfocus();

    double? weight;
    final raw = _weight.text.trim().replaceAll(',', '.');
    if (raw.isNotEmpty) {
      weight = double.tryParse(raw);
      if (weight == null || weight <= 0 || weight > 3000) {
        setState(() => _error = 'Вес должен быть от 1 до 3000 кг.');
        return;
      }
    }

    // отправляем только то, что изменилось
    final changes = <String, dynamic>{};
    final tag = _tag.text.trim();
    if (tag != d.tag) changes['tag_number'] = tag;

    final name = _name.text.trim();
    if (name != d.name) changes['name'] = name.isEmpty ? null : name;

    final speciesChanged = _species!.id != d.speciesId;
    if (speciesChanged) changes['species_id'] = _species!.id;

    if (_breed != null) {
      if (_breed!.id != d.breedId) changes['breed_id'] = _breed!.id;
    } else if (speciesChanged) {
      changes['breed_id'] = null; // порода прежнего вида больше не подходит
    }

    if (_sex != null && _sex != d.sex)
      changes['gender'] = _sex == Sex.male ? 'M' : 'F';
    if (_birth != null && !_sameDay(_birth, d.birthDate)) {
      changes['birth_date'] = AnimalEditRepository.ymd(_birth!);
    }
    if (_healthy != d.healthy)
      changes['health_status'] = _healthy ? 'HEALTHY' : 'SICK';
    if (_pen != null && _pen!.id != d.penId) changes['pen_id'] = _pen!.id;

    final weightChanged =
        weight != null &&
        (d.weightKg == null || (weight - d.weightKg!).abs() > 0.001);

    if (changes.isEmpty && !weightChanged) {
      _snack('Изменений нет.');
      context.pop(false);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (changes.isNotEmpty) await _repo.update(d.id, changes);

      var weightSaved = true;
      if (weightChanged) {
        try {
          await _repo.addWeight(d.id, weight!);
        } catch (_) {
          weightSaved = false;
        }
      }

      // здоровье и вид влияют на счётчики на карточках хозяйств
      FarmScope.instance.load(force: true).catchError((_) {});

      if (!mounted) return;
      _snack(
        weightSaved
            ? 'Изменения сохранены'
            : 'Данные сохранены, но вес записать не удалось.',
      );
      context.pop(true);
    } on ApiException catch (e) {
      final unsupported = e.statusCode == 404 || e.statusCode == 405;
      if (mounted) {
        setState(
          () => _error = unsupported
              ? 'Сервер пока не поддерживает редактирование животных.'
              : e.statusCode == null
              ? 'Нет соединения с сервером. Изменения не сохранены.'
              : e.message,
        );
      }
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Не удалось сохранить. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ───────────────────────── Разметка ─────────────────────────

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
              padding: const EdgeInsets.fromLTRB(8, 20, 20, 0),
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
                    'Редактирование',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.green800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _data == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    final d = _data;
    if (d == null || _refs == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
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
                _loadError ?? 'Не удалось загрузить данные животного.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _load,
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
        ),
      );
    }

    final breeds = _breedsForSpecies;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Summary(
            data: d,
            onPhoto: _changePhoto,
            vaccinationText: _vaccinationText(d),
          ),
          const SizedBox(height: 18),

          // ── Бирка ──
          const _FieldLabel('Номер бирки'),
          _Box(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tag,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(20),
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9 ]'),
                      ),
                    ],
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.neutral900,
                    ),
                    decoration: const InputDecoration.collapsed(
                      hintText: 'KZ0200000007',
                      hintStyle: TextStyle(
                        color: AppColors.neutral400,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => _snack('Сканер бирок появится позже.'),
                  child: const AppIcon(
                    AppIcons.qr_code,
                    size: 20,
                    color: AppColors.green700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Имя ──
          const _FieldLabel('Имя'),
          _Box(
            child: TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.neutral900,
              ),
              decoration: const InputDecoration.collapsed(
                hintText: 'Кличка животного',
                hintStyle: TextStyle(
                  color: AppColors.neutral400,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Вид и пол ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _DropdownField<RefItem>(
                  label: 'Вид',
                  hint: 'Выберите',
                  value: _species,
                  items: _refs!.species,
                  labelOf: (s) => s.name,
                  onChanged: (v) => setState(() {
                    if (v?.id != _species?.id)
                      _breed = null; // породы зависят от вида
                    _species = v;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: _DropdownField<Sex>(
                  label: 'Пол',
                  hint: 'Выберите',
                  value: _sex,
                  items: Sex.values,
                  labelOf: (s) => s.label,
                  onChanged: (v) => setState(() => _sex = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Порода ──
          _DropdownField<RefItem>(
            label: 'Порода',
            hint: _species == null
                ? 'Сначала выберите вид'
                : breeds.isEmpty
                ? 'Нет пород для этого вида'
                : 'Выберите породу',
            value: _breed,
            items: breeds,
            labelOf: (b) => b.name,
            onChanged: (v) => setState(() => _breed = v),
          ),
          const SizedBox(height: 16),

          // ── Дата рождения и вес ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FieldLabel('Дата'),
                    GestureDetector(
                      onTap: _pickDate,
                      child: _Box(
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _birth == null
                                    ? 'дд.мм.гггг'
                                    : _formatDate(_birth!),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: _birth == null
                                      ? AppColors.neutral400
                                      : AppColors.neutral900,
                                ),
                              ),
                            ),
                            const AppIcon(
                              AppIcons.calendar,
                              size: 20,
                              color: AppColors.green700,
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
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FieldLabel('Вес'),
                    _Box(
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _weight,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.,]'),
                                ),
                              ],
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.neutral900,
                              ),
                              decoration: const InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                                hintText: '0',
                                hintStyle: TextStyle(
                                  color: AppColors.neutral400,
                                  fontWeight: FontWeight.w600,
                                ),
                                suffixText: ' кг',
                                suffixStyle: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.neutral900,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(width: 12),

                          const AppIcon(
                            AppIcons.weight,
                            size: 20,
                            color: AppColors.green700,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Загон ──
          _DropdownField<_PenOption>(
            label: 'Загон',
            hint: _pensLoading
                ? 'Загружаем…'
                : _pens.isEmpty
                ? 'Нет загонов'
                : 'Выберите загон',
            value: _pen,
            items: _pens,
            labelOf: (p) => p.name,
            onChanged: (v) => setState(() => _pen = v),
          ),
          const SizedBox(height: 20),

          // ── Состояние ──
          const Text(
            'Состояние животного',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.neutral600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilterChipPill(
                label: 'Здоров',
                active: _healthy,
                onTap: () => setState(() => _healthy = true),
              ),
              const SizedBox(width: 8),
              FilterChipPill(
                label: 'Болен',
                active: !_healthy,
                onTap: () => setState(() => _healthy = false),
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
          const SizedBox(height: 22),
          PrimaryButton(
            title: 'Сохранить',
            showArrow: false,
            loading: _saving,
            onPressed: _valid ? _save : null,
          ),
        ],
      ),
    );
  }

  String? _vaccinationText(AnimalEditData d) {
    final v = d.nextVaccination;
    return v == null ? null : 'Вакцинация ${v.day} ${_months[v.month - 1]}';
  }
}

// ───────────────────────── Шапка с фото ─────────────────────────

class _Summary extends StatelessWidget {
  const _Summary({
    required this.data,
    required this.onPhoto,
    this.vaccinationText,
  });

  final AnimalEditData data;
  final VoidCallback onPhoto;
  final String? vaccinationText;

  @override
  Widget build(BuildContext context) {
    final title = data.name.isNotEmpty
        ? data.name
        : (data.tag.isNotEmpty ? data.tag : 'Без клички');

    final placeholder = Container(
      color: AppColors.green100,
      alignment: Alignment.center,
      child: const AppIcon(
        AppIcons.camera,
        size: 22,
        color: AppColors.green700,
      ),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          // нажатие на фото — заменить или удалить
          GestureDetector(
            onTap: onPhoto,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AnimalPhoto(
                        animalId: data.id,
                        url: data.photoUrl,
                        placeholder: placeholder,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: AppColors.green800,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.neutral0, width: 2),
                      ),
                      child: const Icon(
                        Icons.edit,
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.neutral900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '#${data.id.toString().padLeft(4, '0')}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.green700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${data.speciesLabel} · ${data.breedLabel} · ${data.ageText}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                ),
                if (vaccinationText != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      vaccinationText!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warningText,
                      ),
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

// ───────────────────────── Поля ─────────────────────────

/// Загон в выпадающем списке (сравнение по id).
class _PenOption {
  const _PenOption(this.id, this.name);

  final int id;
  final String name;

  @override
  bool operator ==(Object other) => other is _PenOption && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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

class _Box extends StatelessWidget {
  const _Box({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.green200, width: 1.5),
      ),
      child: child,
    );
  }
}

class _DropdownField<T> extends StatelessWidget {
  const _DropdownField({
    required this.label,
    required this.hint,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final T? value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        _Box(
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
              hint: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.neutral400,
                ),
              ),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.neutral900,
              ),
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
              onChanged: items.isEmpty ? null : onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
