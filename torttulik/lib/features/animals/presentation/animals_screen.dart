import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/farm_widgets/farm_scope.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/network/api_client.dart';
import '../../../core/sync/sync_queue.dart';
import '../../../core/theme/app_colors.dart';
import '../data/animals_repository.dart';
import '../domain/animal.dart';
import '../domain/animal_filters.dart';
import 'widgets/animal_card.dart';
import 'widgets/animal_search_field.dart';
import 'widgets/filter_pills_row.dart';

class AnimalsScreen extends StatefulWidget {
  const AnimalsScreen({super.key});

  @override
  State<AnimalsScreen> createState() => _AnimalsScreenState();
}

class _AnimalsScreenState extends State<AnimalsScreen> {
  final _repo = AnimalsRepository();

  AnimalsData? _data;
  bool _loading = true;
  String? _error;

  String _query = '';
  AnimalFilters _filters = const AnimalFilters();

  List<Animal> get _all => _data?.animals ?? const [];

  // сколько неотправленных животных было в списке при последней загрузке
  int _pendingShown = 0;

  @override
  void initState() {
    super.initState();
    _load();
    FarmScope.instance.addListener(_onFarmChanged);
    SyncQueue.instance.addListener(_onQueueChanged);
  }

  @override
  void dispose() {
    FarmScope.instance.removeListener(_onFarmChanged);
    SyncQueue.instance.removeListener(_onQueueChanged);
    super.dispose();
  }

  int? _lastFarm = FarmScope.instance.selectedId;

  void _onFarmChanged() {
    if (!mounted) return;
    // списки обновляем только при смене хозяйства; изменение чисел на карточке не в счёт
    final id = FarmScope.instance.selectedId;
    if (id == _lastFarm) return;
    _lastFarm = id;
    _filters = const AnimalFilters(); // фильтры прошлого хозяйства не нужны
    _refresh();
  }

  /// Очередь изменилась (животное отправлено на сервер или убрано) — обновляем список.
  void _onQueueChanged() {
    if (mounted && SyncQueue.instance.animals != _pendingShown) _refresh();
  }

  Future<void> _load() async {
    try {
      final d = await _repo.load(includePending: true);
      _pendingShown = SyncQueue.instance.animals;
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить данные.');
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

  Future<void> _refresh() async {
    FarmScope.instance.load(
      force: true,
    ); // числа на карточках хозяйств на главной
    try {
      final d = await _repo.load(includePending: true);
      _pendingShown = SyncQueue.instance.animals;
      if (mounted) setState(() => _data = d);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось обновить список.')),
        );
      }
    }
  }

  List<Animal> get _filtered {
    final q = _query.trim().toLowerCase();
    return _all.where((a) {
      final okQuery =
          q.isEmpty ||
          a.name.toLowerCase().contains(q) ||
          a.tag.toLowerCase().contains(q);
      return okQuery && _filters.matches(a);
    }).toList();
  }

  int _countOf(Species s) => _all.where((a) => a.species == s).length;

  Future<void> _openFilters() async {
    final result = await context.push<AnimalFilters>(
      '/animal-filters',
      extra: AnimalFiltersArgs(
        initial: _filters,
        animals: _all,
        pens: _data?.pens ?? const [],
      ),
    );
    if (result != null && mounted) setState(() => _filters = result);
  }

  void _toggleSpecies(Species? s) {
    if (s == null) {
      setState(() => _filters = _filters.copyWith(species: <Species>{}));
      return;
    }
    final next = {..._filters.species};
    next.contains(s) ? next.remove(s) : next.add(s);
    setState(() => _filters = _filters.copyWith(species: next));
  }

  Future<void> _openAddAnimal() async {
    final added = await context.push<bool>('/animals/new');
    if (added == true) _refresh();
  }

  Future<void> _openAnimal(Animal a) async {
    // отрицательный id — животное создано без интернета и ещё не на сервере
    if ((int.tryParse('${a.id}') ?? 1) < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Животное ещё не отправлено на сервер. Карточка откроется после синхронизации.',
          ),
        ),
      );
      return;
    }
    await context.push('/animals/${a.id}');
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.neutral50, AppColors.green50],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                _buildHeader(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: AnimalSearchField(
                    onChanged: (v) => setState(() => _query = v),
                    onScanTap: () => context.go('/scan'),
                  ),
                ),
                const SizedBox(height: 14),
                FilterPillsRow<Species?>(
                  isSelected: (v) => v == null
                      ? _filters.species.isEmpty
                      : _filters.species.contains(v),
                  onSelected: _toggleSpecies,
                  items: [
                    PillItem(null, 'Все · ${_all.length}'),
                    for (final s in Species.values)
                      if (_countOf(s) > 0 ||
                          s == Species.cattle ||
                          s == Species.sheep ||
                          s == Species.horse ||
                          s == Species.camel)
                        PillItem(s, '${s.label} · ${_countOf(s)}'),
                  ],
                ),
                const SizedBox(height: 10),
                FilterPillsRow<AnimalStatus?>(
                  isSelected: (v) => _filters.status == v,
                  onSelected: (v) =>
                      setState(() => _filters = _filters.copyWith(status: v)),
                  items: const [
                    PillItem(null, 'Любое'),
                    PillItem(AnimalStatus.healthy, 'Здоров'),
                    PillItem(AnimalStatus.sick, 'Болен'),
                    PillItem(AnimalStatus.needsVaccination, 'Нужна вакцинация'),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(child: _buildBody()),
              ],
            ),
            Positioned(
              right: 20,
              bottom: 16,
              child: GestureDetector(
                onTap: _openAddAnimal,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [AppColors.green800, AppColors.green600],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.green900.withAlpha(70),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add, size: 28, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Животные',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _data == null
                      ? 'Загрузка…'
                      : '${_all.length} ${animalsWord(_all.length)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _data == null ? null : _openFilters,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.neutral0,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.green200),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const AppIcon(
                    AppIcons.filter,
                    size: 18,
                    color: AppColors.green700,
                  ),
                  if (!_filters.isEmpty)
                    Positioned(
                      top: 9,
                      right: 10,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.green600,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.neutral0,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _data == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(height: 16),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                'Загружаем животных…\nПервый запуск может занять до минуты.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null && _data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIcon(
              AppIcons.sync_off,
              size: 40,
              color: AppColors.neutral400,
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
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

    final items = _filtered;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _refresh,
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 120),
                Center(
                  child: Text(
                    'Ничего не найдено',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.neutral600,
                    ),
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => AnimalCard(
                animal: items[i],
                onTap: () => _openAnimal(items[i]),
              ),
            ),
    );
  }
}
