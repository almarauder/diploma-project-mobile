import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torttulik/core/cache/api_cache.dart';
import 'package:torttulik/core/farm_widgets/farm_scope.dart';
import 'package:torttulik/core/sync/sync_queue.dart';
import 'package:torttulik/features/profile/presentation/widgets/profile_photo_widgets.dart';

import '../../../core/auth/auth_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_icon.dart';
import '../data/profile_repository.dart';
import '../domain/profile_data.dart';

const _pushKey = 'push_enabled';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _repo = ProfileRepository();

  ProfileData? _data;
  bool _loading = true;
  String? _error;

  bool _online = true; // последний запрос к серверу прошёл
  DateTime? _lastSync; // когда данные последний раз успешно загрузились
  bool _syncing = false;

  bool _push = true;

  @override
  void initState() {
    super.initState();
    _load();
    _loadPush();
  }

  Future<void> _loadPush() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) setState(() => _push = p.getBool(_pushKey) ?? true);
    } catch (_) {}
  }

  Future<void> _setPush(bool v) async {
    setState(() => _push = v);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_pushKey, v);
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final d = await _repo.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _online = true;
        _lastSync = DateTime.now();
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _online = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Не удалось загрузить профиль.';
          _online = false;
        });
      }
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

  Future<void> _openEdit() async {
    final d = _data;
    if (d == null) return;
    final saved = await context.push<bool>('/profile-edit', extra: d);
    if (saved == true) _load(); // подтянуть новые данные
  }

  /// Нажатие на карточку «Синхронизация» — обновляем данные с сервера.
  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    await _load();
    if (!mounted) return;
    setState(() => _syncing = false);
    _snack(_online ? 'Данные обновлены.' : 'Нет соединения с сервером.');
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Выйти из аккаунта?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.neutral900,
          ),
        ),
        content: const Text(
          'Чтобы войти снова, понадобится код из SMS.',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.neutral600,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Отмена',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.neutral600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Выйти',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ),
    );
    // после выхода роутер сам откроет экран входа (он слушает AuthStore)
    if (ok == true) {
      await SyncQueue.instance.clear();
      await ApiCache.clear();
      FarmScope.instance.reset();
      await AuthStore.instance.signOut();
    }
  }

  void _about() {
    showAboutDialog(
      context: context,
      applicationName: 'TortTulik',
      applicationVersion: '1.0.0',
      children: const [
        Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text('Учёт скота: животные, здоровье, задачи и вакцинации.'),
        ),
      ],
    );
  }

  void _pickLanguage() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Язык приложения',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(height: 8),
              const _LanguageRow(label: 'Русский', selected: true),
              const Divider(height: 1, color: AppColors.neutral200),
              const _LanguageRow(label: 'Қазақша', note: 'скоро'),
              const Divider(height: 1, color: AppColors.neutral200),
              const _LanguageRow(label: 'English', note: 'скоро'),
            ],
          ),
        ),
      ),
    );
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
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Профиль',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: AppColors.green800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  _EditButton(onTap: () => _openEdit()),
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
    final d = _data;

    if (_loading && d == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(height: 14),
            Text(
              'Загружаем профиль…\nПервый запуск может занять до минуты.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.neutral600,
              ),
            ),
          ],
        ),
      );
    }

    if (d == null) {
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
                _error ?? 'Не удалось загрузить профиль.',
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
              const SizedBox(height: 8),
              // выйти можно и без загрузки данных
              TextButton(
                onPressed: _confirmLogout,
                child: const Text(
                  'Выйти из аккаунта',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.errorText,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final name = d.name ?? AuthStore.instance.userName ?? 'Пользователь';
    final subtitle = [
      d.roleLabel,
      d.phonePretty,
    ].whereType<String>().join(' · ');

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
        children: [
          ProfileAvatar(phone: d.phone),
          const SizedBox(height: 14),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.neutral900,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.neutral900,
            ),
          ),
          const SizedBox(height: 24),
          _SyncCard(onTap: () => context.push('/sync')),
          const SizedBox(height: 16),
          _SettingsCard(
            push: _push,
            onPush: _setPush,
            onLanguage: _pickLanguage,
            onSecurity: () =>
                _snack('Раздел «Безопасность» появится в следующей версии.'),
            onAbout: _about,
          ),
          const SizedBox(height: 24),
          _LogoutButton(onTap: _confirmLogout),
        ],
      ),
    );
  }
}

BoxDecoration _card() => BoxDecoration(
  color: AppColors.neutral0,
  borderRadius: BorderRadius.circular(22),
  border: Border.all(color: AppColors.green200),
  boxShadow: [
    BoxShadow(
      color: AppColors.green900.withAlpha(18),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ],
);

// ───────────────────────── Шапка и аватар ─────────────────────────

class _EditButton extends StatelessWidget {
  const _EditButton({required this.onTap});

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
          boxShadow: [
            BoxShadow(
              color: AppColors.green900.withAlpha(18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const AppIcon(
          AppIcons.edit,
          size: 20,
          color: AppColors.green800,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 112,
        height: 112,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.green100,
          border: Border.all(color: AppColors.green200, width: 1.5),
        ),
        child: const Icon(
          Icons.person_outline_rounded,
          size: 52,
          color: AppColors.green800,
        ),
      ),
    );
  }
}

// ───────────────────────── Синхронизация ─────────────────────────

const _months = [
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

String _lastSyncText(DateTime? d) {
  if (d == null) return 'Ещё не выполнялась';
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $hh:$mm';
}

class _SyncCard extends StatelessWidget {
  const _SyncCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final q = SyncQueue.instance;
    return AnimatedBuilder(
      animation: q,
      builder: (context, _) {
        final parts = <String>[
          if (q.total > 0) '${q.total} в очереди',
          if (q.failedCount > 0)
            '${q.failedCount} ошибк${q.failedCount == 1 ? 'а' : (q.failedCount < 5 ? 'и' : '')}',
        ];
        final summary = parts.isEmpty
            ? 'Всё синхронизировано'
            : parts.join(' · ');

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            decoration: _card(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.sync_rounded,
                      size: 24,
                      color: AppColors.green700,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Синхронизация',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green800,
                        ),
                      ),
                    ),
                    _StatusChip(online: q.online),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            summary,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.neutral900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Последняя: ${_lastSyncText(q.lastSync)}',
                            style: const TextStyle(
                              fontSize: 13,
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
                      color: AppColors.green800,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    final bg = online ? AppColors.green100 : AppColors.neutral100;
    final fg = online ? AppColors.green800 : AppColors.neutral600;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            online ? 'Онлайн' : 'Офлайн',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Основное ─────────────────────────

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.push,
    required this.onPush,
    required this.onLanguage,
    required this.onSecurity,
    required this.onAbout,
  });

  final bool push;
  final ValueChanged<bool> onPush;
  final VoidCallback onLanguage;
  final VoidCallback onSecurity;
  final VoidCallback onAbout;

  @override
  Widget build(BuildContext context) {
    const divider = Divider(height: 1, color: AppColors.neutral200);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Основное',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.neutral900,
            ),
          ),
          const SizedBox(height: 8),
          divider,
          _SettingRow(
            label: 'Push-уведомления',
            trailing: _PushSwitch(value: push, onChanged: onPush),
            onTap: () => onPush(!push),
          ),
          divider,
          _SettingRow(label: 'Язык приложения', onTap: onLanguage),
          divider,
          _SettingRow(label: 'Безопасность', onTap: onSecurity),
          divider,
          _SettingRow(label: 'О приложении', onTap: onAbout),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.label, required this.onTap, this.trailing});

  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 54,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.neutral900,
                ),
              ),
            ),
            trailing ??
                const Icon(
                  Icons.chevron_right,
                  size: 24,
                  color: AppColors.green800,
                ),
          ],
        ),
      ),
    );
  }
}

/// Переключатель как в макете: тёмно-зелёная дорожка и белый «бегунок» с галочкой.
class _PushSwitch extends StatelessWidget {
  const _PushSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 54,
        height: 32,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value ? AppColors.green800 : AppColors.neutral200,
          borderRadius: BorderRadius.circular(16),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: value
                ? const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: AppColors.green800,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.label, this.selected = false, this.note});

  final String label;
  final bool selected;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: note == null
                    ? AppColors.neutral900
                    : AppColors.neutral400,
              ),
            ),
          ),
          if (note != null)
            Text(
              note!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.neutral400,
              ),
            ),
          if (selected)
            const Icon(
              Icons.check_rounded,
              size: 22,
              color: AppColors.green800,
            ),
        ],
      ),
    );
  }
}

// ───────────────────────── Выход ─────────────────────────

class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.errorBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.errorText.withAlpha(90)),
        ),
        child: const Text(
          'Выйти из аккаунта',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.errorText,
          ),
        ),
      ),
    );
  }
}
