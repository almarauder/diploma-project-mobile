import '../../../core/network/api_client.dart';
import '../domain/profile_data.dart';

class ProfileRepository {
  final _api = ApiClient.instance;

  static String? _str(dynamic v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// GET /me
  Future<ProfileData> load() async {
    final r = await _api.get('/me');
    final me = r is Map ? r.cast<String, dynamic>() : <String, dynamic>{};

    bool? verified;
    final v = me['iin_verified'] ?? me['is_iin_verified'];
    if (v is bool) {
      verified = v;
    } else {
      final s = _str(me['iin_status'])?.toLowerCase();
      if (s != null)
        verified =
            s.contains('verif') ||
            s.contains('confirm') ||
            s.contains('подтвержд');
    }

    final birth =
        _str(me['birth_date']) ??
        _str(me['birthday']) ??
        _str(me['date_of_birth']);

    return ProfileData(
      name: _str(me['full_name']) ?? _str(me['name']),
      phone: _str(me['phone']),
      iinBin: _str(me['iin_bin']) ?? _str(me['iin']),
      role: _str(me['role']),
      email: _str(me['email']),
      birthDate: birth == null ? null : DateTime.tryParse(birth),
      katoCode: _str(me['kato_code']),
      farmType: _str(me['farm_type']) ?? _str(me['owner_type']),
      iinVerified: verified,
    );
  }

  /// Области и города республиканского значения из справочника КАТО
  /// (код вида «19» + нули, например 190000000).
  Future<List<KatoRegion>> regions() async {
    final r = await _api.get('/reference/kato');
    final raw = r is List
        ? r
        : (r is Map && r['items'] is List ? r['items'] as List : const []);
    final result = <KatoRegion>[];
    for (final e in raw.whereType<Map>()) {
      final code = e['code'];
      final name = e['name_ru'];
      if (code is String &&
          name is String &&
          RegExp(r'^\d{2}0+$').hasMatch(code)) {
        result.add(KatoRegion(code: code, name: name));
      }
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  /// PATCH /me — сохраняем личные данные.
  Future<void> update({
    required String fullName,
    DateTime? birthDate,
    String? email,
    String? katoCode,
  }) async {
    await _api.patch(
      '/me',
      body: {
        'full_name': fullName,
        if (birthDate != null) 'birth_date': _ymd(birthDate),
        if (email != null && email.isNotEmpty) 'email': email,
        if (katoCode != null) 'kato_code': katoCode,
      },
    );
  }
}
