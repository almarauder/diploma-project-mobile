import '../../../core/auth/auth_store.dart';
import '../../../core/network/api_client.dart';

class VerifyResult {
  const VerifyResult({required this.isNew, this.registrationToken});

  final bool isNew; // true — номер новый, нужна регистрация
  final String? registrationToken;
}

class AuthRepository {
  final _api = ApiClient.instance;

  /// POST /auth/send-code. Параметра «канал» (SMS / WhatsApp) в backend пока нет.
  Future<void> requestCode(String phoneE164, {String channel = 'sms'}) async {
    await _api.post('/auth/send-code', body: {'phone': phoneE164}, auth: false);
  }

  /// POST /auth/verify-code. Если пользователь уже есть — сразу сохраняет токены.
  Future<VerifyResult> verifyCode(String phoneE164, String code) async {
    final j =
        await _api.post(
              '/auth/verify-code',
              body: {'phone': phoneE164, 'code': code},
              auth: false,
            )
            as Map<String, dynamic>;

    final isNew = j['is_new'] as bool;
    if (!isNew) {
      final t = j['tokens'] as Map<String, dynamic>;
      await AuthStore.instance.saveTokens(
        access: t['access_token'] as String,
        refresh: t['refresh_token'] as String,
      );
      return const VerifyResult(isNew: false);
    }
    return VerifyResult(
      isNew: true,
      registrationToken: j['registration_token'] as String?,
    );
  }

  /// POST /auth/register. После успеха сохраняет токены — роутер сам откроет главную.
  Future<void> register({
    required String registrationToken,
    required String fullName,
    required String iinBin,
    required bool consent,
  }) async {
    final t =
        await _api.post(
              '/auth/register',
              auth: false,
              body: {
                'registration_token': registrationToken,
                'full_name': fullName,
                'iin_bin': iinBin,
                'consent': consent,
              },
            )
            as Map<String, dynamic>;
    await AuthStore.instance.saveTokens(
      access: t['access_token'] as String,
      refresh: t['refresh_token'] as String,
    );
  }

  /// POST /auth/logout. Даже если запрос не прошёл, на телефоне всё равно выходим.
  Future<void> logout() async {
    final rt = AuthStore.instance.refreshToken;
    if (rt != null) {
      try {
        await _api.post(
          '/auth/logout',
          body: {'refresh_token': rt},
          auth: false,
        );
      } catch (_) {}
    }
    await AuthStore.instance.signOut();
  }
}
