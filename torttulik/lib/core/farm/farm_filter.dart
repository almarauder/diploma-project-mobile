/// Какое хозяйство выбрано сейчас и как «сузить» под него ответы сервера.
/// Без зависимостей — чтобы ApiClient мог им пользоваться, не создавая циклов.
class FarmFilter {
  FarmFilter._();

  /// Выбранное хозяйство; null — пока не известно (тогда ничего не фильтруем).
  static int? selectedId;

  /// Хозяйство «по умолчанию» (первое): к нему относятся записи без farm_id,
  /// чтобы они не пропадали и не считались сразу во всех хозяйствах.
  static int? defaultId;

  /// Запросы, ответы которых привязаны к хозяйству.
  /// Справочники (/reference/…) намеренно не здесь: хозяйства и загоны нужны все.
  static const _scopedPaths = {
    '/animals',
    '/tasks',
    '/vet/inspections',
    '/vet/vaccinations',
  };

  static bool applies(String path) => _scopedPaths.contains(path);

  /// Убирает записи других хозяйств. Запись без farm_id относится к [defaultId].
  static dynamic filter(dynamic json, int farmId) {
    bool keep(dynamic e) {
      if (e is! Map) return true;
      final f = e['farm_id'] ?? defaultId;
      return f == null || '$f' == '$farmId';
    }

    if (json is List) return json.where(keep).toList();
    if (json is Map && json['items'] is List) {
      return {...json, 'items': (json['items'] as List).where(keep).toList()};
    }
    return json;
  }
}
