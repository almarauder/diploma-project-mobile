import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/farm/data/farm_repository.dart';
import '../../features/farm/domain/farm_passport.dart';
import 'farm_filter.dart';

/// Выбранное хозяйство для всего приложения.
///
/// Экраны слушают его (`addListener`) и перезагружают данные, когда хозяйство меняется.
/// Сами запросы к серверу сужаются через [FarmFilter] (см. ApiClient).
class FarmScope extends ChangeNotifier {
  FarmScope._();
  static final instance = FarmScope._();

  static const _prefsKey = 'selected_farm_id';

  List<FarmPassport> _farms = const [];
  int? _selectedId;
  bool _loaded = false;
  Future<void>? _loading;

  List<FarmPassport> get farms => _farms;
  int? get selectedId => _selectedId;
  bool get loaded => _loaded;

  FarmPassport? get selected {
    for (final f in _farms) {
      if (f.id == _selectedId) return f;
    }
    return _farms.isEmpty ? null : _farms.first;
  }

  int get selectedIndex {
    final i = _farms.indexWhere((f) => f.id == _selectedId);
    return i < 0 ? 0 : i;
  }

  /// Загружает список хозяйств. [force] — обновить, даже если уже загружено.
  Future<void> load({bool force = false}) {
    if (_loaded && !force) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    // выбор с прошлого запуска — до ответа сервера, чтобы первые запросы уже шли с фильтром
    if (_selectedId == null) {
      try {
        final p = await SharedPreferences.getInstance();
        _selectedId = p.getInt(_prefsKey);
        FarmFilter.selectedId = _selectedId;
      } catch (_) {}
    }

    List<FarmPassport> list;
    try {
      list = await FarmRepository().loadAll();
    } catch (_) {
      return; // нет связи — остаёмся с тем, что было
    }

    final before = _signature();
    _farms = list;
    // выбранного хозяйства больше нет (удалили) или ещё не выбирали — берём первое
    if (!_farms.any((f) => f.id == _selectedId)) {
      _selectedId = _farms.isEmpty ? null : _farms.first.id;
      _persist();
    }
    FarmFilter.selectedId = _selectedId;
    FarmFilter.defaultId = _farms.isEmpty ? null : _farms.first.id;
    _loaded = true;

    if (_signature() != before) notifyListeners();
  }

  /// Переключить хозяйство: все экраны получат уведомление и перезагрузят данные.
  void select(int id) {
    if (_selectedId == id) return;
    _selectedId = id;
    FarmFilter.selectedId =
        id; // раньше уведомления, чтобы новые запросы уже шли с фильтром
    _persist();
    notifyListeners();
  }

  /// После выхода из аккаунта.
  void reset() {
    _farms = const [];
    _selectedId = null;
    _loaded = false;
    FarmFilter.selectedId = null;
    FarmFilter.defaultId = null;
    _persist();
    notifyListeners();
  }

  String _signature() =>
      '$_selectedId|${_farms.map((f) => '${f.id}:${f.name}:${f.total}:${f.regionName}').join(',')}';

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (_selectedId == null) {
        await p.remove(_prefsKey);
      } else {
        await p.setInt(_prefsKey, _selectedId!);
      }
    } catch (_) {}
  }
}
