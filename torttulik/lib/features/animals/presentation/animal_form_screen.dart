import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/farm_widgets/farm_filter.dart';
import 'package:torttulik/core/photos/animal_photo_picker.dart';
import 'package:torttulik/core/photos/animal_photo_store.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/animal_form_repository.dart';
import '../domain/animal.dart';
import 'widgets/filter_chip_pill.dart';

class AnimalFormScreen extends StatefulWidget {
  const AnimalFormScreen({super.key});

  @override
  State<AnimalFormScreen> createState() => _AnimalFormScreenState();
}

class _AnimalFormScreenState extends State<AnimalFormScreen> {
  final _repo = AnimalFormRepository();
  final _tag = TextEditingController();
  final _name = TextEditingController();
  final _weight = TextEditingController();

  FormRefs? _refs;
  bool _loadingRefs = true;
  String? _refsError;

  RefItem? _species;
  RefItem? _breed;
  Sex? _sex;
  DateTime? _birth;
  bool _healthy = true;
  XFile? _photo; // снимок, выбранный для нового животного

  List<_PenOption> _pens = const [];
  _PenOption? _pen;
  bool _pensLoading = false;
  String? _pensError;

  bool _saving = false;
  String? _error;

  bool get _valid => _tag.text.trim().isNotEmpty && _species != null;

  List<RefItem> get _breedsForSpecies => _refs == null || _species == null
      ? const []
      : _refs!.breeds.where((b) => b.speciesId == _species!.id).toList();

  @override
  void initState() {
    super.initState();
    _loadRefs();
  }

  Future<void> _loadRefs() async {
    try {
      final refs = await _repo.loadRefs();
      if (!mounted) return;
      setState(() {
        _refs = refs;
        _refsError = null;
      });
      _loadPens(); // загоны грузим отдельно: без них форму всё равно можно сохранить
    } on ApiException catch (e) {
      if (mounted) setState(() => _refsError = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _refsError = 'Не удалось загрузить справочники.');
    } finally {
      if (mounted) setState(() => _loadingRefs = false);
    }
  }

  void _retryRefs() {
    setState(() {
      _loadingRefs = true;
      _refsError = null;
    });
    _loadRefs();
  }

  /// Все загоны, которые отдаёт сервер (так же, как на экране «Загоны и помещения»).
  Future<void> _loadPens() async {
    setState(() {
      _pensLoading = true;
      _pensError = null;
    });
    try {
      final api = ApiClient.instance;

      List<Map<String, dynamic>> asList(dynamic r) {
        final raw = r is List
            ? r
            : (r is Map && r['items'] is List ? r['items'] as List : const []);
        return raw
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
      }

      final results = await Future.wait<dynamic>([
        api.get('/reference/pens'),
        api.get('/reference/farms').catchError((_) => <dynamic>[]),
      ]);

      final farms = asList(results[1]);
      final farmNames = <String, String>{
        for (final f in farms)
          '${f['id']}': (f['name'] as String?)?.trim() ?? '',
      };

      final list = <_PenOption>[];
      for (final p in asList(results[0])) {
        final id = p['id'];
        if (id is! int) continue;
        final farmKey = '${p['farm_id']}';

        // только загоны выбранного хозяйства (без хозяйства — как у животных, к первому)
        final sel = FarmFilter.selectedId;
        final owner = p['farm_id'] ?? FarmFilter.defaultId;
        if (sel != null && owner != null && '$owner' != '$sel') continue;

        final name = (p['name'] as String?)?.trim().isNotEmpty == true
            ? (p['name'] as String).trim()
            : 'Загон $id';
        final farmName = farmNames[farmKey];
        list.add(
          _PenOption(
            id,
            // при нескольких хозяйствах подписываем, где загон
            FarmFilter.selectedId == null &&
                    farmNames.length > 1 &&
                    farmName != null &&
                    farmName.isNotEmpty
                ? '$name · $farmName'
                : name,
            p['farm_id'] is int ? p['farm_id'] as int : null,
          ),
        );
      }
      list.sort((a, b) => a.name.compareTo(b.name));

      if (mounted) {
        setState(() {
          _pens = list;
          if (_pen != null && !list.contains(_pen)) _pen = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _pensError = e.message);
    } catch (_) {
      if (mounted) setState(() => _pensError = 'Не удалось загрузить загоны.');
    } finally {
      if (mounted) setState(() => _pensLoading = false);
    }
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? now,
      firstDate: DateTime(1990),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _birth = picked);
  }

  Future<void> _choosePhoto() async {
    final r = await pickAnimalPhoto(context, hasPhoto: _photo != null);
    if (r == null || !mounted) return;
    setState(() => _photo = r.remove ? null : r.file);
  }

  void _soon(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save() async {
    double? weight;
    final raw = _weight.text.trim().replaceAll(',', '.');
    if (raw.isNotEmpty) {
      weight = double.tryParse(raw);
      if (weight == null || weight <= 0 || weight > 3000) {
        setState(() => _error = 'Вес должен быть от 1 до 3000 кг.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final weightSaved = await _repo.create(
        tag: _tag.text.trim(),
        name: _name.text.trim(),
        speciesId: _species!.id,
        breedId: _breed?.id,
        sex: _sex,
        birthDate: _birth,
        healthy: _healthy,
        weightKg: weight,
        // если выбран загон — животное записывается в то хозяйство, где этот загон
        farmId: _pen?.farmId ?? _refs?.farmId,
        ownerId: _refs?.ownerId,
        penId: _pen?.id,
      );
      // фото привязываем к только что созданному животному
      var photoSaved = true;
      final newId = _repo.lastCreatedId;
      if (_photo != null && newId != null) {
        try {
          await AnimalPhotoStore.instance.save(newId, _photo!);
        } catch (_) {
          photoSaved = false;
        }
      }
      if (!mounted) return;
      _soon(
        _repo.lastQueued
            ? 'Нет связи: животное сохранено на телефоне и отправится, когда появится интернет.'
            : !weightSaved
            ? 'Животное добавлено, но вес сохранить не удалось.'
            : !photoSaved
            ? 'Животное добавлено, но фото сохранить не удалось.'
            : 'Животное добавлено',
      );
      context.pop(true); // true — список нужно обновить
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Не удалось сохранить. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _tag.dispose();
    _name.dispose();
    _weight.dispose();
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
                    'Новое животное',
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
    if (_loadingRefs) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_refs == null) {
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
              _refsError ?? 'Не удалось загрузить справочники.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.neutral600,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _retryRefs,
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

    final breeds = _breedsForSpecies;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Фото ──
          GestureDetector(
            onTap: _choosePhoto,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.green800, AppColors.green600],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.green900.withAlpha(40),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 52,
                      height: 52,
                      color: Colors.white,
                      alignment: Alignment.center,
                      child: _photo != null
                          ? Image.file(
                              File(_photo!.path),
                              width: 52,
                              height: 52,
                              fit: BoxFit.cover,
                            )
                          : const AppIcon(
                              AppIcons.camera,
                              size: 20,
                              color: AppColors.green700,
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _photo == null
                              ? 'Добавить фотографию'
                              : 'Фото выбрано',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _photo == null
                              ? 'Чтобы быстрее узнавать животное'
                              : 'Нажмите, чтобы заменить или удалить',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xCCFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _photo == null ? Icons.add : Icons.edit_outlined,
                    size: 22,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ── Бирка ──
          _FieldLabel('Номер бирки'),
          _Box(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tag,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(12),
                      FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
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
                  onTap: () => _soon('Сканер бирок появится позже.'),
                  child: const AppIcon(
                    AppIcons.qr_code,
                    size: 20,
                    color: AppColors.neutral600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Имя ──
          _FieldLabel('Имя'),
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
                    _species = v;
                    _breed = null; // породы зависят от вида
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
                    _FieldLabel('Дата рождения'),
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
                    _FieldLabel('Вес'),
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
                              decoration: const InputDecoration.collapsed(
                                hintText: '0 кг',
                                hintStyle: TextStyle(
                                  color: AppColors.neutral400,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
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
          GestureDetector(
            // пока список пуст (ошибка или нет загонов) — нажатие перезагружает его
            behavior: HitTestBehavior.translucent,
            onTap: _pens.isEmpty && !_pensLoading ? _loadPens : null,
            child: _DropdownField<_PenOption>(
              label: 'Загон',
              hint: _pensLoading
                  ? 'Загружаем…'
                  : _pensError != null
                  ? 'Не удалось загрузить — нажмите ещё раз'
                  : _pens.isEmpty
                  ? 'Нет загонов — нажмите, чтобы обновить'
                  : 'Выберите загон',
              value: _pen,
              items: _pens,
              labelOf: (p) => p.name,
              onChanged: (v) => setState(() => _pen = v),
            ),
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
}

/// Загон в выпадающем списке.
class _PenOption {
  const _PenOption(this.id, this.name, this.farmId);

  final int id;
  final String name;
  final int? farmId;

  // сравнение по id, чтобы выпадающий список не ломался при перезагрузке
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

/// Белая «коробка» поля: одинаковая для текста, даты и списка.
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
