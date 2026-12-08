import '../../../core/network/api_client.dart';
import '../domain/profile_data.dart';

class ProfileRepository {
  final _api = ApiClient.instance;

  /// /me + хозяйства + животные (для счётчиков). Если не загрузилось ничего — ошибка,
  /// если часть — экран показывает то, что есть.
  Future<ProfileData> load() async {
    Object? firstError;
    var failed = 0;

    Future<dynamic> safe(Future<dynamic> f) async {
      try {
        return await f;
      } catch (e) {
        failed++;
        firstError ??= e;
        return null;
      }
    }

    final r = await Future.wait<dynamic>([
      safe(_api.get('/me')),
      safe(_api.get('/reference/farms')),
      safe(_api.get('/animals', query: {'limit': '200'})),
    ]);

    if (failed == 3) throw firstError!;

    final me = r[0] is Map
        ? (r[0] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final farmsJson = _list(r[1]);
    final animalsJson = _list(r[2]);

    final perFarm = <int, int>{};
    var sick = 0;
    for (final a in animalsJson) {
      final farmId = a['farm_id'];
      if (farmId is int) perFarm[farmId] = (perFarm[farmId] ?? 0) + 1;
      if ((a['health_status'] as String?)?.toUpperCase() == 'SICK') sick++;
    }

    final farms = [
      for (final f in farmsJson)
        ProfileFarm(
          name: (f['name'] as String?) ?? 'Хозяйство',
          animals: perFarm[f['id']] ?? 0,
        ),
    ];

    String? str(dynamic v) =>
        v is String && v.trim().isNotEmpty ? v.trim() : null;

    return ProfileData(
      name: str(me['full_name']) ?? str(me['name']),
      phone: str(me['phone']),
      iinBin: str(me['iin_bin']) ?? str(me['iin']),
      farms: farms,
      animalsCount: animalsJson.length,
      sickCount: sick,
    );
  }

  List<Map<String, dynamic>> _list(dynamic v) {
    final raw = v is List
        ? v
        : (v is Map && v['items'] is List ? v['items'] as List : const []);
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }
}
