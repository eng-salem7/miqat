/// Models for parsing AlQuran Cloud Tafsir JSON structure.
class TafsirResponse {
  final int? code;
  final String? status;
  final TafsirData data;

  const TafsirResponse({
    this.code,
    this.status,
    required this.data,
  });

  factory TafsirResponse.fromJson(Map<String, dynamic> json) {
    return TafsirResponse(
      code: json['code'] as int?,
      status: json['status'] as String?,
      data: TafsirData.fromJson(json['data'] as Map<String, dynamic>? ?? {}),
    );
  }
}

class TafsirData {
  final List<TafsirSurah> surahs;

  const TafsirData({required this.surahs});

  factory TafsirData.fromJson(Map<String, dynamic> json) {
    final list = json['surahs'] as List<dynamic>? ?? [];
    return TafsirData(
      surahs: list
          .map((s) => TafsirSurah.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TafsirSurah {
  final int number;
  final String name;
  final String? englishName;
  final String? englishNameTranslation;
  final String? revelationType;
  final List<TafsirAyah> ayahs;

  const TafsirSurah({
    required this.number,
    required this.name,
    this.englishName,
    this.englishNameTranslation,
    this.revelationType,
    required this.ayahs,
  });

  factory TafsirSurah.fromJson(Map<String, dynamic> json) {
    final list = json['ayahs'] as List<dynamic>? ?? [];
    return TafsirSurah(
      number: json['number'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      englishName: json['englishName'] as String?,
      englishNameTranslation: json['englishNameTranslation'] as String?,
      revelationType: json['revelationType'] as String?,
      ayahs: list
          .map((a) => TafsirAyah.fromJson(a as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TafsirAyah {
  final int number;
  final String text;
  final int numberInSurah;
  final int? juz;
  final int? page;

  const TafsirAyah({
    required this.number,
    required this.text,
    required this.numberInSurah,
    this.juz,
    this.page,
  });

  factory TafsirAyah.fromJson(Map<String, dynamic> json) {
    return TafsirAyah(
      number: json['number'] as int? ?? 0,
      text: json['text'] as String? ?? '',
      numberInSurah: json['numberInSurah'] as int? ?? 0,
      juz: json['juz'] as int?,
      page: json['page'] as int?,
    );
  }
}
