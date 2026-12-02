/// Represents a prophet summary item from index.json
class ProphetItem {
  const ProphetItem({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.order,
    required this.summaryAr,
    required this.summaryEn,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final int order;
  final String summaryAr;
  final String summaryEn;

  factory ProphetItem.fromJson(Map<String, dynamic> json) {
    return ProphetItem(
      id: json['id'] as String? ?? '',
      nameAr: json['nameAr'] as String? ?? '',
      nameEn: json['nameEn'] as String? ?? '',
      order: (json['order'] as num?)?.toInt() ?? 0,
      summaryAr: json['summaryAr'] as String? ?? '',
      summaryEn: json['summaryEn'] as String? ?? '',
    );
  }
}

/// Represents a single chapter inside a prophet's story
class ProphetChapter {
  const ProphetChapter({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.contentAr,
    required this.contentEn,
    this.quranReferences = const [],
    this.lessonsAr = const [],
    this.lessonsEn = const [],
  });

  final int id;
  final String titleAr;
  final String titleEn;
  final String contentAr;
  final String contentEn;
  final List<String> quranReferences;
  final List<String> lessonsAr;
  final List<String> lessonsEn;

  factory ProphetChapter.fromJson(Map<String, dynamic> json) {
    return ProphetChapter(
      id: (json['id'] as num?)?.toInt() ?? 0,
      titleAr: json['titleAr'] as String? ?? '',
      titleEn: json['titleEn'] as String? ?? '',
      contentAr: json['contentAr'] as String? ?? '',
      contentEn: json['contentEn'] as String? ?? '',
      quranReferences: (json['quranReferences'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      lessonsAr: (json['lessonsAr'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      lessonsEn: (json['lessonsEn'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

/// Complete Prophet story containing Adult (in-depth) and Kids (simplified) chapters
class ProphetDetail {
  const ProphetDetail({
    required this.prophetName,
    required this.adultChapters,
    required this.kidsChapters,
  });

  final String prophetName;
  final List<ProphetChapter> adultChapters;
  final List<ProphetChapter> kidsChapters;

  factory ProphetDetail.fromJson(Map<String, dynamic> json) {
    final adultList = (json['adult'] as List<dynamic>?)
            ?.map((e) => ProphetChapter.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];
    final kidsList = (json['kids'] as List<dynamic>?)
            ?.map((e) => ProphetChapter.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];

    return ProphetDetail(
      prophetName: json['prophet'] as String? ?? '',
      adultChapters: adultList,
      kidsChapters: kidsList,
    );
  }
}
