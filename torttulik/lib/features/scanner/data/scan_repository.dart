import '../../../core/network/api_client.dart';

/// Найденное животное — достаточно, чтобы открыть карточку.
class ScannedAnimal {
  const ScannedAnimal({required this.id, required this.title});

  final int id;
  final String title;
}

/// Результат поиска по номеру бирки.
class ScanLookup {
  const ScanLookup.found(ScannedAnimal this.animal) : candidates = 1;

  /// Ничего не нашлось.
  const ScanLookup.notFound() : animal = null, candidates = 0;

  /// Нашлось несколько похожих — нужен более точный номер.
  const ScanLookup.ambiguous(this.candidates) : animal = null;

  final ScannedAnimal? animal;
  final int candidates;

  bool get isFound => animal != null;
}

class ScanRepository {
  final _api = ApiClient.instance;

  /// Убирает пробелы и приводит к верхнему регистру: «kz 02 0000 0007» → «KZ0200000007».
  static String normalize(String s) =>
      s.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  List<Map<String, dynamic>> _list(dynamic v) {
    final raw = v is List
        ? v
        : (v is Map && v['items'] is List ? v['items'] as List : const []);
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  ScannedAnimal _toAnimal(Map<String, dynamic> j) {
    final name = (j['name'] as String?)?.trim();
    final title = (name != null && name.isNotEmpty)
        ? name
        : ((j['tag_number'] as String?) ??
              (j['inj_number'] as String?) ??
              'Животное');
    return ScannedAnimal(id: j['id'] as int, title: title);
  }

  bool _isExact(Map<String, dynamic> j, String wanted) {
    for (final key in const ['tag_number', 'inj_number', 'rfid_chip']) {
      final v = j[key];
      if (v is String && normalize(v) == wanted) return true;
    }
    return false;
  }

  Future<List<Map<String, dynamic>>> _search(String text) async {
    final r = await _api.get(
      '/animals',
      query: {'search': text, 'limit': '20'},
    );
    return _list(r);
  }

  /// Ищет животное по номеру бирки / ИНЖ / RFID.
  ///
  /// 1) GET /animals?search=… (с пробелами и без) — точное совпадение или единственный результат;
  /// 2) GET /animals/by-tag/{code} — запасной вариант (404 = не найдено).
  Future<ScanLookup> find(String raw) async {
    final code = raw.trim();
    final wanted = normalize(code);
    if (wanted.isEmpty) return const ScanLookup.notFound();

    var ambiguous = 0;

    for (final text in {code, wanted}) {
      final found = await _search(text);
      for (final j in found) {
        if (_isExact(j, wanted)) return ScanLookup.found(_toAnimal(j));
      }
      if (found.length == 1) return ScanLookup.found(_toAnimal(found.first));
      if (found.length > ambiguous) ambiguous = found.length;
    }

    try {
      final r = await _api.get('/animals/by-tag/$wanted');
      if (r is Map<String, dynamic> && r['id'] is int)
        return ScanLookup.found(_toAnimal(r));
    } on ApiException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 422) rethrow;
    }

    return ambiguous > 1
        ? ScanLookup.ambiguous(ambiguous)
        : const ScanLookup.notFound();
  }
}
