/// Пока бэкенда нет — имитация.
/// Потом:
///   POST /api/v1/auth/request-code  { "phone": "+77012345678", "channel": "sms" | "whatsapp" }
///   POST /api/v1/auth/verify-code   { "phone": "+77012345678", "code": "2418" }
class AuthRepository {
  Future<void> requestCode(String phoneE164, {String channel = 'sms'}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
  }

  Future<void> verifyCode(String phoneE164, String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    // Заглушка для проверки состояния ошибки: код 0000 считается неверным
    if (code == '0000') throw Exception('invalid_code');
  }
}
