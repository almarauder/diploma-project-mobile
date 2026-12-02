class HomeTask {
  const HomeTask({
    required this.title,
    required this.subtitle,
    required this.chip,
    required this.today,
  });

  final String title;
  final String subtitle;
  final String chip; // «Сегодня» или «8 голов»
  final bool today;
}

class HomeData {
  const HomeData({
    required this.farmName,
    required this.region,
    required this.total,
    required this.bySpecies,
    required this.healthy,
    required this.needCheck,
    required this.tasks,
    required this.syncedAt,
  });

  final String farmName;
  final String? region;
  final int total;
  final Map<String, int> bySpecies; // до 4 видов, по убыванию
  final int healthy;
  final int needCheck;
  final List<HomeTask> tasks;
  final DateTime syncedAt;
}
