import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/auth_repository.dart';

/// Регистрация нового пользователя после подтверждения номера.
/// Дизайн временный — под макет доработаем.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.registrationToken});

  final String registrationToken;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _repo = AuthRepository();
  final _name = TextEditingController();
  final _iin = TextEditingController();

  bool _consent = false;
  bool _loading = false;
  String? _error;

  bool get _valid => _name.text.trim().length >= 2 && _iin.text.length == 12 && _consent;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _repo.register(
        registrationToken: widget.registrationToken,
        fullName: _name.text.trim(),
        iinBin: _iin.text,
        consent: _consent,
      );
      if (mounted) context.go('/home');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось завершить регистрацию. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _iin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.green100, AppColors.neutral0],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(12, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => context.go('/login'),
                      icon: const Icon(Icons.arrow_back, color: AppColors.neutral900),
                    ),
                    const SizedBox(width: 4),
                    const Text('Регистрация',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.green800)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      const Text('Расскажите о себе',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.green800, letterSpacing: -0.5)),
                      const SizedBox(height: 10),
                      const Text('Это нужно один раз, чтобы создать ваш профиль.',
                          style: TextStyle(fontSize: 14, height: 1.45, fontWeight: FontWeight.w500, color: AppColors.neutral600)),
                      const SizedBox(height: 28),
                      _Field(
                        label: 'ФИО',
                        hint: 'Фамилия Имя Отчество',
                        controller: _name,
                        onChanged: (_) => setState(() {}),
                        capitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 18),
                      _Field(
                        label: 'ИИН / БИН',
                        hint: '12 цифр',
                        controller: _iin,
                        onChanged: (_) => setState(() {}),
                        keyboardType: TextInputType.number,
                        formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
                      ),
                      const SizedBox(height: 20),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _consent = !_consent),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: _consent ? AppColors.green700 : AppColors.neutral0,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: _consent ? AppColors.green700 : AppColors.neutral600, width: 1.5),
                              ),
                              child: _consent ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Согласен на обработку персональных данных',
                                style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: AppColors.neutral900),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Text(_error!,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.errorText)),
                        ),
                      const SizedBox(height: 24),
                      PrimaryButton(
                        title: 'Завершить регистрацию',
                        showArrow: false,
                        loading: _loading,
                        onPressed: _valid ? _submit : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    required this.onChanged,
    this.keyboardType,
    this.formatters,
    this.capitalization = TextCapitalization.none,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization capitalization;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.neutral900)),
        const SizedBox(height: 8),
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: AppColors.neutral0,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.green200, width: 1.5),
          ),
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            keyboardType: keyboardType,
            inputFormatters: formatters,
            textCapitalization: capitalization,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.neutral900),
            decoration: InputDecoration.collapsed(
              hintText: hint,
              hintStyle: const TextStyle(color: AppColors.neutral400, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
