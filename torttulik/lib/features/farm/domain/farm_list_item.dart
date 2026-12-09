/// Строка списка «Места содержания».
class FarmListItem {
  const FarmListItem({
    required this.id,
    required this.name,
    required this.pens,
    this.typeLabel,
    this.regionName,
  });

  final int? id;
  final String name;
  final String? typeLabel;
  final String? regionName;
  final int pens; // число загонов
}
