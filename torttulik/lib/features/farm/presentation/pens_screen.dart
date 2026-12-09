import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_icon.dart';
import '../data/farm_repository.dart';
import '../domain/farm_list_item.dart';
import '../domain/pen.dart';
import 'pen_form_screen.dart';

/// «Загоны и помещения» выбранного хозяйства.
class PensScreen extends StatefulWidget {
  const PensScreen({super.key, required this.farm});

  final FarmListItem farm;

  @override
  State<PensScreen> createState() => _PensScreenState();
}

class _PensScreenState extends State<PensScreen> {
  final _repo = FarmRepository();

  List<Pen>? _items;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.farm.id;
    if (id == null) {
      setState(() {
        _error = 'Не удалось определить хозяйство.';
        _loading = false;
      });
      return;
    }
    try {
      final r = await _repo.loadPens(id);
      if (!mounted) return;
      setState(() {
        _items = r;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить загоны.');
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

  /// Создание (pen == null) или изменение загона — отдельный экран.
  Future<void> _openForm([Pen? pen]) async {
    final r = await context.push<PenFormResult>(
      '/pen-form',
      extra: PenFormArgs(farm: widget.farm, pen: pen),
    );
    if (r == null || !mounted) return;
    final text = switch (r) {
      PenFormResult.deleted => 'Загон удалён',
      PenFormResult.saved => pen == null ? 'Загон создан' : 'Загон обновлён',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    _load();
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
                            'Места содержания',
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
                            widget.farm.name,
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
                ),
              ),
              Expanded(child: _buildBody()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: GestureDetector(
                  onTap: () => _openForm(),
                  child: Container(
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.green600,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      '+ Создать загон',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final items = _items;

    if (_loading && items == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (items == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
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
                _error ?? 'Не удалось загрузить загоны.',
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

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        children: [
          const Text(
            'Загоны и помещения',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.green800,
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(
                child: Text(
                  'Загонов пока нет',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.neutral600,
                  ),
                ),
              ),
            )
          else
            for (final p in items) ...[
              _PenTile(pen: p, onEdit: () => _openForm(p)),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _PenTile extends StatelessWidget {
  const _PenTile({required this.pen, required this.onEdit});

  final Pen pen;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final cap = pen.capacity?.toString() ?? '—';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onEdit,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
        decoration: BoxDecoration(
          color: AppColors.neutral0,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.green700),
        ),
        child: Row(
          children: [
            const AppIcon(
              AppIcons.land_plot,
              size: 28,
              color: AppColors.green600,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pen.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.neutral900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Вместимость: ${pen.occupied} / $cap',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: pen.overfilled
                          ? AppColors.errorText
                          : AppColors.neutral900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const AppIcon(AppIcons.edit, size: 20, color: AppColors.green700),
          ],
        ),
      ),
    );
  }
}
