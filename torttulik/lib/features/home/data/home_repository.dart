import '../../../core/auth/auth_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_ru.dart';
import '../../animals/data/animals_repository.dart';
import '../../animals/domain/animal.dart';
import '../domain/home_data.dart';

class HomeRepository {
  final _api = ApiClient.instance;
  final _animalsRepo = AnimalsRepository();

  Future<HomeData> load() async {
    final r = await Future.wait<dynamic>([
      _animalsRepo.load(),
      _api.get('/reference/farms'),
      _api.get('/reference/kato').catchError((_) => <dynamic>[]),
      _api.get('/me').catchError((_) => null),
      _api
          .get('/tasks', query: {'status': 'overdue', 'limit': '2'})
          .catchError((_) => <dynamic>[]),
      _api
          .get('/tasks', query: {'status': 'upcoming', 'limit': '2'})
          .catchError((_) => <dynamic>[]),
      _api.get('/notifications/unread-count').catchError((_) => null),
    ]);

    List<Map<String, dynamic>> list(dynamic v) =>
        v is List ? v.cast<Map<String, dynamic>>() : <Map<String, dynamic>>[];

    final animals = (r[0] as AnimalsData).animals;
    final farms = list(r[1]);
    final kato = list(r[2]);
    final farm = farms.isEmpty ? null : farms.first;

    // ── Виды ──
    final counts = <Species, int>{};
    for (final a in animals) {
      counts[a.species] = (counts[a.species] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final bySpecies = {for (final e in sorted.take(4)) e.key.label: e.value};

    // ── Здоровье ──
    final needCheck = animals
        .where((a) => a.status != AnimalStatus.healthy)
        .length;

    // ── Имя ──
    final userName = _nameFromMe(r[3]);
    AuthStore.instance.userName = userName;

    // ── Задачи: сначала просроченные, потом ближайшие ──
    final now = DateTime.now();
    final tasks = [
      ...list(r[4]),
      ...list(r[5]),
    ].take(2).map((j) => _task(j, now)).toList();

    return HomeData(
      userName: userName,
      farmName: (farm?['name'] as String?) ?? 'Моё хозяйство',
      region: _regionName(farm?['kato_code'] as String?, kato),
      total: animals.length,
      bySpecies: bySpecies,
      healthy: animals.length - needCheck,
      needCheck: needCheck,
      tasks: tasks,
      unreadNotifications: _asCount(r[6]),
      syncedAt: now,
    );
  }

  /// Из полного ФИО берём имя: при записи «Фамилия Имя Отчество» это второе слово.
  String? _nameFromMe(dynamic me) {
    if (me is! Map) return null;
    final full = (me['full_name'] ?? me['name']) as String?;
    if (full == null || full.trim().isEmpty) return null;
    final parts = full.trim().split(RegExp(r'\s+'));
    return parts.length >= 2 ? parts[1] : parts.first;
  }

  /// Ответ /notifications/unread-count пока без описания схемы — читаем и число, и {"count": n}.
  int _asCount(dynamic v) {
    if (v is int) return v;
    if (v is Map) {
      for (final k in ['count', 'unread', 'unread_count', 'total']) {
        final x = v[k];
        if (x is int) return x;
      }
      for (final x in v.values) {
        if (x is int) return x;
      }
    }
    return 0;
  }

  /// Область по коду КАТО: первые 2 цифры совпадают, остальные нули (например 110000000).
  String? _regionName(String? katoCode, List<Map<String, dynamic>> kato) {
    if (katoCode == null || katoCode.length < 2) return null;
    final prefix = katoCode.substring(0, 2);
    for (final k in kato) {
      final code = k['code'] as String;
      if (code.startsWith(prefix) && RegExp(r'^\d{2}0+$').hasMatch(code))
        return k['name_ru'] as String;
    }
    return null;
  }

  HomeTask _task(Map<String, dynamic> j, DateTime now) {
    final due = DateTime.tryParse((j['due_at'] as String?) ?? '')?.toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    final dueDay = due == null ? null : DateTime(due.year, due.month, due.day);
    final daysLeft = dueDay?.difference(todayStart).inDays;

    final isOverdue =
        (j['status'] as String?) == 'overdue' ||
        (daysLeft != null && daysLeft < 0);
    final isToday = !isOverdue && daysLeft == 0;

    final tone = isOverdue
        ? TaskTone.overdue
        : (isToday ? TaskTone.today : TaskTone.normal);
    final chip = isOverdue
        ? 'Просрочено'
        : isToday
        ? 'Сегодня'
        : daysLeft == null
        ? 'Без срока'
        : daysLeft == 1
        ? 'Завтра'
        : 'Через $daysLeft дн.';

    var when = 'Без срока';
    if (due != null) {
      final day = isToday ? 'Сегодня' : formatDayMonthRu(due);
      final hh = due.hour.toString().padLeft(2, '0');
      final mm = due.minute.toString().padLeft(2, '0');
      when = (due.hour == 0 && due.minute == 0) ? day : '$day, $hh:$mm';
    }
    final label = j['animal_label'] as String?;

    return HomeTask(
      title: (j['title'] as String?) ?? 'Задача',
      subtitle: (label != null && label.isNotEmpty) ? '$when · $label' : when,
      chip: chip,
      tone: tone,
      kind: (j['kind'] as String?) ?? 'other',
    );
  }
}
