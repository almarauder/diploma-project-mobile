import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../data/profile_repository.dart';
import '../domain/profile_data.dart';

/// Редактирование профиля. Закрывается с `true`, если данные сохранены.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.data});

  final ProfileData data;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _repo = ProfileRepository();

  late final _name = TextEditingController(text: widget.data.name ?? '');
  late final _email = TextEditingController(text: widget.data.email ?? '');
  DateTime? _birth;
  String? _katoCode;

  List<KatoRegion> _regions = const [];
  bool _saving = false;
  String? _nameError;
  String? _emailError;

  @override
  void initState() {
    super.initState();
    _birth = widget.data.birthDate;
    _katoCode = widget.data.katoCode;
    _loadRegions();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _loadRegions() async {
    try {
      final r = await _repo.regions();
      if (mounted) setState(() => _regions = r);
    } catch (_) {
      // без справочника поле просто покажет сохранённый регион или «Выбрать регион»
    }
  }

  /// Название региона по сохранённому коду: совпадают первые 2 цифры.
  String? get _regionName {
    final code = _katoCode;
    if (code == null || code.length < 2) return null;
    final prefix = code.substring(0, 2);
    for (final r in _regions) {
      if (r.code.startsWith(prefix)) return r.name;
    }
    return null;
  }

  String _dmy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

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
      initialDate: _birth ?? DateTime(now.year - 30, 1, 1),
      firstDate: DateTime(1920),
      lastDate: now,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
            primary: AppColors.green800,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) setState(() => _birth = picked);
  }

  Future<void> _pickRegion() async {
    FocusScope.of(context).unfocus();
    if (_regions.isEmpty) {
      _snack('Справочник регионов ещё не загрузился.');
      _loadRegions();
      return;
    }
    final current = _katoCode == null || _katoCode!.length < 2
        ? null
        : _katoCode!.substring(0, 2);
    final picked = await showModalBottomSheet<KatoRegion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 30, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Регион КАТО',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green800,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _regions.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: AppColors.neutral200),
                  itemBuilder: (_, i) {
                    final r = _regions[i];
                    final selected =
                        current != null && r.code.startsWith(current);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(ctx).pop(r),
                      child: SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.name,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: AppColors.neutral900,
                                ),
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
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _katoCode = picked.code);
  }

  bool _validate() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    String? nameErr;
    String? emailErr;
    if (name.length < 2) nameErr = 'Введите ФИО';
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      emailErr = 'Проверьте адрес почты';
    }
    setState(() {
      _nameError = nameErr;
      _emailError = emailErr;
    });
    return nameErr == null && emailErr == null;
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_validate()) return;

    setState(() => _saving = true);
    try {
      await _repo.update(
        fullName: _name.text.trim(),
        birthDate: _birth,
        email: _email.text.trim(),
        katoCode: _katoCode,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      final unsupported = e.statusCode == 404 || e.statusCode == 405;
      _snack(
        unsupported
            ? 'Сервер пока не поддерживает изменение профиля.'
            : e.message,
      );
    } catch (_) {
      _snack('Не удалось сохранить изменения.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;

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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 30, 20, 16),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: AppColors.neutral0,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.green200),
                        ),
                        child: const Icon(
                          Icons.chevron_left_rounded,
                          size: 28,
                          color: AppColors.green800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Редактирование',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    _PhotoCard(
                      onTap: () =>
                          _snack('Загрузка фото появится в следующей версии.'),
                    ),
                    const SizedBox(height: 16),
                    _Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Личные данные',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.neutral900,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _Field(
                            label: 'ФИО *',
                            controller: _name,
                            error: _nameError,
                            textCapitalization: TextCapitalization.words,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(120),
                            ],
                            onChanged: (_) {
                              if (_nameError != null)
                                setState(() => _nameError = null);
                            },
                          ),
                          const SizedBox(height: 14),
                          _TapField(
                            label: 'Дата рождения',
                            value: _birth == null ? null : _dmy(_birth!),
                            hint: 'Выбрать дату',
                            icon: Icons.calendar_today_outlined,
                            onTap: _pickDate,
                          ),
                          const SizedBox(height: 14),
                          _Field(
                            label: 'Почта',
                            controller: _email,
                            error: _emailError,
                            hint: 'name@example.com',
                            keyboardType: TextInputType.emailAddress,
                            inputFormatters: [
                              FilteringTextInputFormatter.deny(RegExp(r'\s')),
                            ],
                            onChanged: (_) {
                              if (_emailError != null)
                                setState(() => _emailError = null);
                            },
                          ),
                          const SizedBox(height: 14),
                          _TapField(
                            label: 'Регион КАТО',
                            value: _regionName,
                            hint: 'Выбрать регион',
                            icon: Icons.keyboard_arrow_down_rounded,
                            onTap: _pickRegion,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _AccountCard(data: d),
                  ],
                ),
              ),
              _SaveBar(saving: _saving, onTap: _save),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Блоки ─────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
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
      ),
      child: child,
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.green700, AppColors.green900],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: AppColors.green100,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_outline_rounded,
                size: 28,
                color: AppColors.green800,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Добавить фото профиля',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Галерея или Камера',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.green100,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.add, size: 26, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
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

OutlineInputBorder _border(Color c) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(12),
  borderSide: BorderSide(color: c),
);

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.error,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? error;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          cursorColor: AppColors.green800,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.neutral900,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.green50,
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppColors.neutral400,
            ),
            errorText: error,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 15,
            ),
            border: _border(AppColors.green200),
            enabledBorder: _border(AppColors.green200),
            focusedBorder: _border(AppColors.green700),
            errorBorder: _border(AppColors.errorText),
            focusedErrorBorder: _border(AppColors.errorText),
          ),
        ),
      ],
    );
  }
}

/// Поле-кнопка: дата и выпадающий список (открывают пикер/лист).
class _TapField extends StatelessWidget {
  const _TapField({
    required this.label,
    required this.value,
    required this.hint,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String? value;
  final String hint;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.green50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.green200),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value ?? hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: value == null
                          ? FontWeight.w500
                          : FontWeight.w600,
                      color: value == null
                          ? AppColors.neutral400
                          : AppColors.neutral900,
                    ),
                  ),
                ),
                Icon(icon, size: 20, color: AppColors.green800),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.data});

  final ProfileData data;

  @override
  Widget build(BuildContext context) {
    final farmType = data.farmTypeLabel;
    final verified = data.iinVerified;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 20,
                color: AppColors.green800,
              ),
              SizedBox(width: 8),
              Text(
                'Данные аккаунта',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.neutral900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Только для просмотра',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.neutral600,
            ),
          ),
          const SizedBox(height: 8),
          _ReadRow(label: 'Роль', value: data.roleLabel),
          if (farmType != null)
            _ReadRow(label: 'Тип хозяйства', value: farmType),
          if (verified != null)
            _ReadRow(
              label: 'Статус ИИН',
              trailing: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: verified ? AppColors.green100 : AppColors.neutral100,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  verified ? 'Подтверждён' : 'Не подтверждён',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: verified ? AppColors.green800 : AppColors.neutral600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReadRow extends StatelessWidget {
  const _ReadRow({required this.label, this.value, this.trailing});

  final String label;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.neutral900,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child:
                  trailing ??
                  Text(
                    value ?? '—',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.neutral900,
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SaveBar extends StatelessWidget {
  const _SaveBar({required this.saving, required this.onTap});

  final bool saving;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.neutral0,
        border: Border(top: BorderSide(color: AppColors.neutral200)),
      ),
      child: GestureDetector(
        onTap: saving ? null : onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.green700,
            borderRadius: BorderRadius.circular(16),
          ),
          child: saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  'Сохранить изменения',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
        ),
      ),
    );
  }
}
