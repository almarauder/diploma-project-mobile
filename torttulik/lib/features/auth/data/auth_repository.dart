/// Запрос кода по SMS/WhatsApp. Пока бэкенда нет — имитация.
/// Потом: POST {API_URL}/api/v1/auth/request-code  { "phone": "+77012345678" }
class AuthRepository {
  Future<void> requestCode(String phoneE164) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
  }
}
