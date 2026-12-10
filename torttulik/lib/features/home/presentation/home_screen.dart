import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:torttulik/core/farm_widgets/farm_scope.dart';
import 'package:torttulik/core/widgets/app_icon.dart';
import 'package:torttulik/features/home/presentation/widgets/farm_carousel.dart';

import '../../../core/auth/auth_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_ru.dart';
import '../data/home_repository.dart';
import '../domain/home_data.dart';
import 'widgets/farm_summary_card.dart';
import 'widgets/health_stat_card.dart';
import 'widgets/round_up_card.dart';
import 'widgets/schedule_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = HomeRepository();

  HomeData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    FarmScope.instance.addListener(_onFarmChanged);
  }

  void _onFarmChanged() {
    if (mounted) _refresh();
  }

  @override
  void dispose() {
    FarmScope.instance.removeListener(_onFarmChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _repo.load();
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
    try {
      final d = await _repo.load();
      if (mounted) setState(() => _data = d);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось обновить данные.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final name = _data?.userName ?? AuthStore.instance.userName;
    final greeting = name == null ? 'Здравствуйте' : 'Здравствуйте, $name';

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
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            greeting,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppColors.green800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatLongDateRu(now),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.neutral600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _BellButton(
                      hasUnread: (_data?.unreadNotifications ?? 0) > 0,
                      onTap: () async {
                        await context.push('/home/notifications');
                        _refresh(); // красная точка обновится после чтения
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                ..._buildContent(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildContent() {
    final d = _data;

    if (d == null && _loading) {
      return const [
        SizedBox(height: 120),
        Center(
          child: Column(
            children: [
              CircularProgressIndicator(color: AppColors.primary),
              SizedBox(height: 16),
              Text(
                'Загружаем данные хозяйства…\nПервый запуск может занять до минуты.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
            ],
          ),
        ),
      ];
    }

    if (d == null) {
      return [
        const SizedBox(height: 120),
        Center(
          child: Column(
            children: [
              const AppIcon(
                AppIcons.sync_off,
                size: 40,
                color: AppColors.neutral400,
              ),
              const SizedBox(height: 12),
              Text(
                _error ?? 'Не удалось загрузить данные.',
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
      ];
    }

    final hh = d.syncedAt.hour.toString().padLeft(2, '0');
    final mm = d.syncedAt.minute.toString().padLeft(2, '0');

    return [
      FarmCarousel(
        onTap: () async {
          await context.push('/farm', extra: FarmScope.instance.selectedId);
          _refresh();
        },
        fallback: FarmSummaryCard(
          name: d.farmName,
          region: d.region ?? '',
          total: d.total,
          bySpecies: d.bySpecies,
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: HealthStatCard(
              value: d.healthy,
              label: 'В порядке',
              icon: AppIcons.heart_pulse,
              valueColor: AppColors.successText,
              tinted: true,
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: HealthStatCard(
              value: d.needCheck,
              label: 'Нужен осмотр',
              icon: AppIcons.stethoscope,
              valueColor: AppColors.warningText,
            ),
          ),
        ],
      ),
      const SizedBox(height: 28),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Забота по расписанию',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.green800,
            ),
          ),
          GestureDetector(
            onTap: () async {
              await context.push('/home/tasks');
              _refresh();
            },
            child: const Text(
              'Все задачи →',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      ScheduleCard(tasks: d.tasks),
      const SizedBox(height: 16),
      RoundUpCard(onTap: () => context.go('/scan')),
      const SizedBox(height: 16),
      Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIcon(AppIcons.sync, size: 14, color: AppColors.neutral400),
            const SizedBox(width: 6),
            Text(
              'Данные синхронизированы · сегодня, $hh:$mm',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.neutral600,
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.hasUnread, required this.onTap});

  final bool hasUnread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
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
            const Icon(
              Icons.notifications_none_outlined,
              size: 24,
              color: AppColors.green700,
            ),
            if (hasUnread)
              Positioned(
                top: 11,
                right: 12,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.errorText,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
