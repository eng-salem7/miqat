class NameOfAllah {
  const NameOfAllah({
    required this.id,
    required this.name,
    required this.transliteration,
    required this.meaningAr,
    required this.meaningEn,
    this.virtue,
  });

  final int id;
  final String name;
  final String transliteration;
  final String meaningAr;
  final String meaningEn;
  final String? virtue;

  factory NameOfAllah.fromJson(Map<String, dynamic> json) {
    return NameOfAllah(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      transliteration: json['transliteration'] as String? ?? '',
      meaningAr: json['meaning_ar'] as String? ?? '',
      meaningEn: json['meaning_en'] as String? ?? '',
      virtue: json['virtue'] as String?,
    );
  }
}
