/// Загон или помещение хозяйства.
class Pen {
  const Pen({
    required this.id,
    required this.name,
    required this.occupied,
    this.capacity,
    this.description,
  });

  final int? id;
  final String name;
  final int occupied; // сколько животных сейчас в загоне
  final int? capacity; // вместимость; null — сервер не прислал
  final String? description;

  bool get overfilled => capacity != null && occupied > capacity!;
}
