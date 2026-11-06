import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_formatter.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/auth_repository.dart';
import 'widgets/hero_card.dart';
import 'widgets/phone_input.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _controller = TextEditingController();
  final _repo = AuthRepository();
  bool _loading = false;

  String get _digits => KzPhoneFormatter.digitsOf(_controller.text);
  bool get _valid => _digits.length == 10;

  Future<void> _submit() async {
    final phone = '+7$_digits';
    setState(() => _loading = true);
    try {
      await _repo.requestCode(phone);
      // TODO: context.push('/verify', extra: phone);
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Код отправлен на $phone')));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось отправить код. Попробуйте ещё раз.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const hint = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: AppColors.neutral600,
    );

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppLogo(),
                  Text(
                    'СОЗДАНО В KZ',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const HeroCard(
                lines: ['Ближе к стаду.', 'Уверенность каждый день.'],
              ),
              const SizedBox(height: 24),
              const Text(
                'Ваше хозяйство —\nпод контролем',
                style: TextStyle(
                  fontSize: 28,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: AppColors.neutral900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Учёт животных, забота о здоровье\nи умные решения в одном приложении.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  color: AppColors.neutral600,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Номер телефона',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.neutral900,
                ),
              ),
              const SizedBox(height: 8),
              PhoneInput(
                controller: _controller,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              const Text('Отправим код по SMS или в WhatsApp', style: hint),
              const SizedBox(height: 24),
              PrimaryButton(
                title: 'Получить код',
                loading: _loading,
                onPressed: _valid ? _submit : null,
              ),
              const SizedBox(height: 20),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: AppColors.neutral600,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Ваши данные в безопасности',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.neutral600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // TODO: сделать ссылки на условия и политику
              const Center(
                child: Text(
                  'Продолжая, вы принимаете условия использования\nи политику конфиденциальности',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.neutral600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
