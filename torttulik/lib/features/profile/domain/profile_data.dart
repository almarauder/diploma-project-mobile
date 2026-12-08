class ProfileFarm {
  const ProfileFarm({required this.name, required this.animals});

  final String name;
  final int animals;
}

class ProfileData {
  const ProfileData({
    required this.name,
    required this.farms,
    required this.animalsCount,
    required this.sickCount,
    this.phone,
    this.iinBin,
  });

  final String? name;
  final String? phone;
  final String? iinBin;
  final List<ProfileFarm> farms;
  final int animalsCount;
  final int sickCount;

  /// «+7 701 123 45 67»; если формат неожиданный — как пришло.
  String? get phonePretty {
    final p = phone;
    if (p == null || p.isEmpty) return null;
    final d = p.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && (d.startsWith('7') || d.startsWith('8'))) {
      return '+7 ${d.substring(1, 4)} ${d.substring(4, 7)} ${d.substring(7, 9)} ${d.substring(9, 11)}';
    }
    return p;
  }

  /// «9801 ••••••••» — полностью номер не показываем.
  String? get iinMasked {
    final v = iinBin;
    if (v == null || v.length < 4) return null;
    return '${v.substring(0, 4)} ${'•' * (v.length - 4)}';
  }
}
