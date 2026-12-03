import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_formatter.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/auth_repository.dart';
import 'widgets/channel_switch.dart';
import 'widgets/otp_input.dart';

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key, required this.phone});

  /// Номер в формате +77012345678
  final String phone;

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  static const _codeLength = 4;
  static const _resendSeconds = 60;

  final _repo = AuthRepository();
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;

  OtpChannel _channel = OtpChannel.sms;
  int _secondsLeft = _resendSeconds;
  bool _loading = false;
  bool _hasError = false;

  bool get _canSubmit => _controller.text.length == _codeLength;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _secondsLeft = _resendSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        _secondsLeft--;
        if (_secondsLeft <= 0) t.cancel();
      });
    });
  }

  String get _timerText {
    final m = _secondsLeft ~/ 60;
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _send(OtpChannel channel) async {
    setState(() => _channel = channel);
    try {
      await _repo.requestCode(widget.phone, channel: channel.name);
      if (!mounted) return;
      setState(_startTimer);
      _snack(
        channel == OtpChannel.sms
            ? 'Код отправлен по SMS'
            : 'Код отправлен в WhatsApp',
      );
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack('Не удалось отправить код. Попробуйте ещё раз.');
    }
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _hasError = false;
    });
    try {
      final result = await _repo.verifyCode(widget.phone, _controller.text);
      if (!mounted) return;

      if (result.isNew) {
        final token = result.registrationToken;
        if (token == null) {
          _snack('Не удалось начать регистрацию. Попробуйте ещё раз.');
        } else {
          context.go('/register', extra: token);
        }
      } else {
        context.go('/home');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final code = e.statusCode;
      final wrongCode =
          code == 400 ||
          code == 401 ||
          code == 403 ||
          code == 404 ||
          code == 422;
      if (wrongCode) {
        setState(() => _hasError = true);
        _controller.clear();
      } else {
        _snack(e.message);
      }
    } catch (_) {
      if (mounted) _snack('Не удалось подтвердить номер. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focus.dispose();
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
                      onPressed: () => context.pop(),
                      icon: const Icon(
                        Icons.arrow_back,
                        color: AppColors.neutral900,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Подтверждение',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.green800,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            colors: [AppColors.green100, AppColors.green200],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.green900.withAlpha(25),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.sms_outlined,
                          size: 26,
                          color: AppColors.green700,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Введите код',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Отправили $_codeLength цифры на номер\n${KzPhoneFormatter.pretty(widget.phone)}',
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                          color: AppColors.neutral600,
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.pop(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Изменить номер',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ChannelSwitch(
                        value: _channel,
                        onChanged: (c) {
                          if (c == _channel) return;
                          _timer?.cancel();
                          setState(() {
                            _channel = c;
                            _secondsLeft =
                                0; // сразу можно отправить код по новому каналу
                          });
                        },
                      ),
                      const SizedBox(height: 20),
                      OtpInput(
                        controller: _controller,
                        focusNode: _focus,
                        length: _codeLength,
                        hasError: _hasError,
                        onChanged: (_) => setState(() => _hasError = false),
                      ),
                      if (_hasError)
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text(
                            'Неверный код. Попробуйте ещё раз.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.errorText,
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        title: 'Подтвердить номер',
                        showArrow: false,
                        loading: _loading,
                        onPressed: _canSubmit ? _submit : null,
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Column(
                          children: [
                            const Text(
                              'Не пришёл код? Можно отправить снова',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.neutral600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            _secondsLeft > 0
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      'Отправить повторно через $_timerText',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.neutral400,
                                      ),
                                    ),
                                  )
                                : TextButton(
                                    onPressed: () => _send(_channel),
                                    child: const Text(
                                      'Отправить повторно',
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
                      if (_channel == OtpChannel.sms) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: LinearGradient(
                              colors: [
                                AppColors.green100,
                                AppColors.green200.withAlpha(160),
                              ],
                            ),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Нет SMS? Выберите WhatsApp — пришлём код туда.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.green700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
