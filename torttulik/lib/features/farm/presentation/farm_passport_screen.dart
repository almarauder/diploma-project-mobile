import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/farm_widgets/farm_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../data/farm_repository.dart';
import '../domain/farm_passport.dart';
import 'farm_edit_screen.dart';

/// Паспорт хозяйства. Открывается по нажатию на карточку хозяйства на главной.
class FarmPassportScreen extends StatefulWidget {
  const FarmPassportScreen({super.key, this.farmId});

  /// Какое хозяйство показать; null — первое из списка.
  final int? farmId;

  @override
  State<FarmPassportScreen> createState() => _FarmPassportScreenState();
}

class _FarmPassportScreenState extends State<FarmPassportScreen> {
  final _repo = FarmRepository();

  FarmPassport? _data;
  bool _loading = true;
  String? _error;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadUnread();
  }

  Future<void> _load() async {
    try {
      final d = await _repo.load(
        farmId: widget.farmId ?? FarmScope.instance.selectedId,
      );
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Не удалось загрузить паспорт хозяйства.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadUnread() async {
    try {
      final r = await ApiClient.instance.get('/notifications/unread-count');
      final n = r is int
          ? r
          : (r is Map
                ? (r['count'] ?? r['unread'] ?? r['unread_count'])
                : null);
      if (mounted && n is int) setState(() => _unread = n);
    } catch (_) {}
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load();
  }

  Future<void> _openEdit() async {
    final d = _data;
    if (d == null) return;
    final r = await context.push<FarmEditResult>('/farm-edit', extra: d);
    if (!mounted) return;
    if (r == FarmEditResult.deleted) {
      context.pop(); // хозяйства больше нет — возвращаемся на главную
    } else if (r == FarmEditResult.saved) {
      _load(); // подтянуть новые данные
    }
    FarmScope.instance.load(
      force: true,
    ); // карусель на главной должна увидеть изменения
  }

  Future<void> _openPlaces() async {
    await context.push('/places');
    if (mounted) _load(); // хозяйство могли изменить или удалить
  }

  void _soon(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$what появится в следующей версии.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.green50,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.neutral50, AppColors.green50],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 30, 20, 12),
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
                const Text(
                  'Паспорт хозяйства',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 24,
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
          GestureDetector(
            onTap: () async {
              await context.push('/home/notifications');
              _loadUnread();
            },
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.green800,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.notifications_none_outlined,
                    size: 24,
                    color: Colors.white,
                  ),
                  if (_unread > 0)
                    Positioned(
                      top: 10,
                      right: 11,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.green800,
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
    final d = _data;

    if (_loading && d == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (d == null) {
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
                _error ?? 'Не удалось загрузить паспорт хозяйства.',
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
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              children: [
                _HeadcountCard(d: d),
                if (d.regionName != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 18,
                        color: AppColors.green700,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        d.regionName!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.neutral600,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                const _SingleTab(label: 'Сведения'),
                const SizedBox(height: 22),
                const Text(
                  'Основная информация',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
                const SizedBox(height: 6),
                _InfoRow(label: 'Название', value: d.name),
                _InfoRow(label: 'Тип хозяйства', value: d.typeLabel ?? '—'),
                _InfoRow(
                  label: 'Регион',
                  value: d.regionName ?? '—',
                  last: true,
                ),
                const SizedBox(height: 22),
                const Text(
                  'Связанные разделы',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
                const SizedBox(height: 6),
                _LinkRow(
                  icon: Icons.map_outlined,
                  title: 'Места содержания',
                  subtitle: 'Хозяйства, загоны, пастбища и помещения',
                  onTap: _openPlaces,
                ),
                _LinkRow(
                  icon: Icons.description_outlined,
                  title: 'Управление хозяйством',
                  subtitle: 'Работники, ветеринары и ветеринарные записи',
                  onTap: () => _soon('Раздел «Управление хозяйством»'),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            16 + MediaQuery.of(context).padding.bottom,
          ),
          child: GestureDetector(
            onTap: _openEdit,
            child: Container(
              height: 54,
              decoration: BoxDecoration(
                color: AppColors.green600,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(AppIcons.edit, size: 18, color: Colors.white),
                  SizedBox(width: 10),
                  Text(
                    'Редактировать сведения',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Поголовье ─────────────────────────

String _plural(int n, String one, String few, String many) {
  final m10 = n % 10;
  final m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

class _HeadcountCard extends StatelessWidget {
  const _HeadcountCard({required this.d});

  final FarmPassport d;

  @override
  Widget build(BuildContext context) {
    final species = d.species;
    final white70 = Colors.white.withAlpha(180);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.green900, AppColors.green700],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.green900.withAlpha(60),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Поголовье хозяйства',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white.withAlpha(230),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${d.total}',
                style: const TextStyle(
                  fontSize: 56,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _plural(d.total, 'животное', 'животных', 'животных'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: white70,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${species.length} ${_plural(species.length, 'вид', 'вида', 'видов')} в хозяйстве',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (species.isNotEmpty) ...[
            const SizedBox(height: 16),
            _ProgressBar(species: species),
            const SizedBox(height: 18),
            for (var i = 0; i < species.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _SpeciesCell(share: species[i])),
                  const SizedBox(width: 28),
                  Expanded(
                    child: i + 1 < species.length
                        ? _SpeciesCell(share: species[i + 1])
                        : const SizedBox(),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.species});

  final List<SpeciesShare> species;

  @override
  Widget build(BuildContext context) {
    const alphas = [255, 150, 110, 80];
    return Row(
      children: [
        for (var i = 0; i < species.length; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            flex: species[i].count < 1 ? 1 : species[i].count,
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(
                  alphas[i < alphas.length ? i : alphas.length - 1],
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SpeciesCell extends StatelessWidget {
  const _SpeciesCell({required this.share});

  final SpeciesShare share;

  @override
  Widget build(BuildContext context) {
    final white70 = Colors.white.withAlpha(180);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '${share.count}',
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const Spacer(),
            Text(
              '${share.percent}%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: white70,
              ),
            ),
          ],
        ),
        Text(
          share.label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: white70,
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Сведения ─────────────────────────

class _SingleTab extends StatelessWidget {
  const _SingleTab({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.green700, width: 2)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.green700,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.neutral200)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.neutral600,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.neutral900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 26, color: AppColors.green700),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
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
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 24,
              color: AppColors.neutral600,
            ),
          ],
        ),
      ),
    );
  }
}
