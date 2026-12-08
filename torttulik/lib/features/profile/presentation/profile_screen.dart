import 'package:flutter/material.dart';
import 'package:torttulik/core/widgets/app_icon.dart';

import '../../../core/auth/auth_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../data/profile_repository.dart';
import '../domain/profile_data.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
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
      if (mounted) setState(() => _error = 'Не удалось загрузить профиль.');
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
    if (ok == true) await AuthStore.instance.signOut();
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 30, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Профиль',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.green900,
                      letterSpacing: -0.6,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Аккаунт и хозяйства',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.neutral600,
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

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          _UserCard(d: d),
          const SizedBox(height: 14),
          _StatsRow(d: d),
          const SizedBox(height: 24),
          const _SectionTitle('Хозяйства'),
          const SizedBox(height: 12),
          _FarmsCard(farms: d.farms),
          const SizedBox(height: 24),
          const _SectionTitle('Приложение'),
          const SizedBox(height: 12),
          _MenuCard(
            items: [
              _MenuItem(
                icon: Icons.info_outline,
                label: 'О приложении',
                onTap: _about,
              ),
            ],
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
  border: Border.all(color: AppColors.neutral200),
  boxShadow: [
    BoxShadow(
      color: AppColors.green900.withAlpha(14),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ],
);

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: AppColors.green800,
      ),
    );
  }
}

// ───────────────────────── Карточка пользователя ─────────────────────────

/// «АБ» — первые буквы первых двух слов имени.
String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '•';
  return parts.take(2).map((p) => p.substring(0, 1).toUpperCase()).join();
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.d});

  final ProfileData d;

  @override
  Widget build(BuildContext context) {
    final name = d.name ?? AuthStore.instance.userName ?? 'Пользователь';
    final phone = d.phonePretty;
    final iin = d.iinMasked;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _card(),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.green800, AppColors.green600],
                  ),
                ),
                child: Text(
                  _initials(name),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neutral900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (phone != null || iin != null) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: AppColors.neutral200),
            if (phone != null)
              _InfoLine(
                icon: Icons.phone_outlined,
                label: 'Телефон',
                value: phone,
              ),
            if (iin != null)
              _InfoLine(
                icon: Icons.badge_outlined,
                label: 'ИИН / БИН',
                value: iin,
              ),
          ],
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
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
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.green100,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: AppColors.green700),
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
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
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

// ───────────────────────── Счётчики ─────────────────────────

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.d});

  final ProfileData d;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(value: '${d.animalsCount}', label: 'Животных'),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(value: '${d.farms.length}', label: 'Хозяйств'),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            value: '${d.sickCount}',
            label: 'На контроле',
            accent: d.sickCount > 0 ? AppColors.errorText : null,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, this.accent});

  final String value;
  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: accent ?? AppColors.green800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.neutral600,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Хозяйства ─────────────────────────

class _FarmsCard extends StatelessWidget {
  const _FarmsCard({required this.farms});

  final List<ProfileFarm> farms;

  @override
  Widget build(BuildContext context) {
    if (farms.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: _card(),
        child: const Text(
          'Хозяйств пока нет',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.neutral600,
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _card(),
      child: Column(
        children: [
          for (var i = 0; i < farms.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.neutral200),
            _FarmTile(farm: farms[i]),
          ],
        ],
      ),
    );
  }
}

String _animalsText(int n) {
  final mod10 = n % 10;
  final mod100 = n % 100;
  return (mod10 == 1 && mod100 != 11) ? '$n животное' : '$n животных';
}

class _FarmTile extends StatelessWidget {
  const _FarmTile({required this.farm});

  final ProfileFarm farm;

  @override
  Widget build(BuildContext context) {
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
              Icons.agriculture_outlined,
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
                  farm.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.neutral900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _animalsText(farm.animals),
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

// ───────────────────────── Меню и выход ─────────────────────────

class _MenuItem {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.items});

  final List<_MenuItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _card(),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.neutral200),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: items[i].onTap,
              child: Padding(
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
                      child: Icon(
                        items[i].icon,
                        size: 22,
                        color: AppColors.green700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        items[i].label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.neutral900,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 22,
                      color: AppColors.neutral400,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.errorBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.errorText.withAlpha(50),
            width: 1.5,
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.logout, size: 20, color: AppColors.errorText),
            SizedBox(width: 10),
            Text(
              'Выйти из аккаунта',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.errorText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
