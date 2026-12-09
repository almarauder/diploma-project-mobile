class KatoRegion {
  const KatoRegion({required this.code, required this.name});

  final String code;
  final String name;
}

class ProfileData {
  const ProfileData({
    required this.name,
    this.phone,
    this.iinBin,
    this.role,
    this.email,
    this.birthDate,
    this.katoCode,
    this.farmType,
    this.iinVerified,
  });

  final String? name;
  final String? phone;
  final String? iinBin;

  /// Сырое значение роли из /me (owner, vet, …); может отсутствовать.
  final String? role;

  final String? email;
  final DateTime? birthDate;
  final String? katoCode;
  final String? farmType;

  /// null — сервер не сообщил статус ИИН.
  final bool? iinVerified;

  /// «+7 (701) 123-45-67»; если формат неожиданный — как пришло.
  String? get phonePretty {
    final p = phone;
    if (p == null || p.isEmpty) return null;
    final d = p.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && (d.startsWith('7') || d.startsWith('8'))) {
      return '+7 (${d.substring(1, 4)}) ${d.substring(4, 7)}-${d.substring(7, 9)}-${d.substring(9, 11)}';
    }
    return p;
  }

  /// Роль для подписи под именем. Если сервер роль не прислал — «Владелец».
  String get roleLabel {
    switch (role?.trim().toLowerCase()) {
      case 'admin':
      case 'administrator':
        return 'Администратор';
      case 'vet':
      case 'veterinarian':
        return 'Ветеринар';
      case 'zootechnician':
      case 'agronomist':
        return 'Зоотехник';
      case 'worker':
      case 'employee':
      case 'staff':
        return 'Сотрудник';
      default:
        return 'Владелец';
    }
  }

  /// «Крестьянское хозяйство», «ТОО»… null — тип не пришёл.
  String? get farmTypeLabel {
    final t = farmType?.trim();
    if (t == null || t.isEmpty) return null;
    final l = t.toLowerCase();
    if (l.contains('peasant') || l.contains('farmer') || l.contains('крестьян'))
      return 'Крестьянское хозяйство';
    if (l.contains('individual') || l.contains('person') || l.contains('физ'))
      return 'Физическое лицо';
    if (l.contains('llp') ||
        l.contains('legal') ||
        l.contains('company') ||
        l.contains('тоо'))
      return 'ТОО';
    return t;
  }
}
