enum TaskTone { normal, today, overdue }

class HomeTask {
  const HomeTask({
    required this.title,
    required this.subtitle,
    required this.chip,
    required this.tone,
    required this.kind,
  });

  final String title;
  final String subtitle;
  final String chip; // «Сегодня», «Просрочено», «Завтра»…
  final TaskTone tone;
  final String kind; // weighing / inspection / treatment / other / …
}

class HomeData {
  const HomeData({
    required this.userName,
    required this.farmName,
    required this.region,
    required this.total,
    required this.bySpecies,
    required this.healthy,
    required this.needCheck,
    required this.tasks,
    required this.unreadNotifications,
    required this.syncedAt,
  });

  final String? userName;
  final String farmName;
  final String? region;
  final int total;
  final Map<String, int> bySpecies; // до 4 видов, по убыванию
  final int healthy;
  final int needCheck;
  final List<HomeTask> tasks;
  final int unreadNotifications;
  final DateTime syncedAt;
}
