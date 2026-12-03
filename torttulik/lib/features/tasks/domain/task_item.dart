enum TaskStatus { overdue, upcoming, done }

enum TaskKind { vaccination, inspection, weighing, treatment, other }

extension TaskKindLabel on TaskKind {
  String get label => switch (this) {
    TaskKind.vaccination => 'Вакцинация',
    TaskKind.inspection => 'Осмотр',
    TaskKind.weighing => 'Взвешивание',
    TaskKind.treatment => 'Лечение',
    TaskKind.other => 'Другое',
  };
}

TaskKind taskKindFromRaw(String? raw) {
  final k = (raw ?? '').toLowerCase();
  if (k.contains('vacc')) return TaskKind.vaccination;
  if (k.contains('inspect')) return TaskKind.inspection;
  if (k.contains('weigh')) return TaskKind.weighing;
  if (k.contains('treat')) return TaskKind.treatment;
  return TaskKind.other;
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class TaskItem {
  const TaskItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.status,
    required this.canComplete,
    this.note,
    this.dueAt,
    this.doneAt,
    this.animalLabel,
  });

  final String id;
  final TaskKind kind;
  final String title;
  final TaskStatus status;
  final bool canComplete;
  final String? note;
  final DateTime? dueAt;
  final DateTime? doneAt;
  final String? animalLabel;

  bool get isToday =>
      dueAt != null && dateOnly(dueAt!) == dateOnly(DateTime.now());

  factory TaskItem.fromJson(Map<String, dynamic> j) {
    final due = DateTime.tryParse((j['due_at'] as String?) ?? '')?.toLocal();
    final done = DateTime.tryParse((j['done_at'] as String?) ?? '')?.toLocal();
    final raw = ((j['status'] as String?) ?? '').toLowerCase();
    final todayStart = dateOnly(DateTime.now());

    final TaskStatus status;
    if (done != null || raw == 'done') {
      status = TaskStatus.done;
    } else if (raw == 'overdue' || (due != null && due.isBefore(todayStart))) {
      status = TaskStatus.overdue;
    } else {
      status = TaskStatus.upcoming;
    }

    return TaskItem(
      id: '${j['id']}',
      kind: taskKindFromRaw(j['kind'] as String?),
      title: (j['title'] as String?) ?? 'Задача',
      status: status,
      canComplete: (j['can_complete'] as bool?) ?? false,
      note: j['note'] as String?,
      dueAt: due,
      doneAt: done,
      animalLabel: j['animal_label'] as String?,
    );
  }
}
