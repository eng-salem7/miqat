class HadithItem {
  const HadithItem({
    required this.id,
    required this.idInBook,
    required this.chapterId,
    required this.bookId,
    required this.arabic,
    this.englishNarrator,
    this.englishText,
  });

  final int id;
  final int idInBook;
  final int chapterId;
  final int bookId;
  final String arabic;
  final String? englishNarrator;
  final String? englishText;

  factory HadithItem.fromJson(Map<String, dynamic> json) {
    String? narrator;
    String? text;
    if (json['english'] is Map<String, dynamic>) {
      final eng = json['english'] as Map<String, dynamic>;
      narrator = eng['narrator'] as String?;
      text = eng['text'] as String?;
    } else if (json['english'] is String) {
      text = json['english'] as String;
    }

    return HadithItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      idInBook: (json['idInBook'] as num?)?.toInt() ?? 0,
      chapterId: (json['chapterId'] as num?)?.toInt() ?? 0,
      bookId: (json['bookId'] as num?)?.toInt() ?? 0,
      arabic: json['arabic'] as String? ?? '',
      englishNarrator: narrator,
      englishText: text,
    );
  }
}

class HadithChapter {
  const HadithChapter({
    required this.id,
    required this.bookId,
    required this.arabic,
    this.english,
  });

  final int id;
  final int bookId;
  final String arabic;
  final String? english;

  factory HadithChapter.fromJson(Map<String, dynamic> json) {
    return HadithChapter(
      id: (json['id'] as num?)?.toInt() ?? 0,
      bookId: (json['bookId'] as num?)?.toInt() ?? 0,
      arabic: json['arabic'] as String? ?? '',
      english: json['english'] as String?,
    );
  }
}

class HadithBookMetadata {
  const HadithBookMetadata({
    required this.id,
    required this.length,
    required this.titleAr,
    required this.authorAr,
    this.introduction,
  });

  final int id;
  final int length;
  final String titleAr;
  final String authorAr;
  final String? introduction;

  factory HadithBookMetadata.fromJson(Map<String, dynamic> json) {
    final ar = json['arabic'] as Map<String, dynamic>? ?? {};
    return HadithBookMetadata(
      id: (json['id'] as num?)?.toInt() ?? 0,
      length: (json['length'] as num?)?.toInt() ?? 0,
      titleAr: ar['title'] as String? ?? '',
      authorAr: ar['author'] as String? ?? '',
      introduction: ar['introduction'] as String?,
    );
  }
}

class HadithCollection {
  const HadithCollection({
    required this.id,
    required this.metadata,
    required this.chapters,
    required this.hadiths,
  });

  final String id;
  final HadithBookMetadata metadata;
  final List<HadithChapter> chapters;
  final List<HadithItem> hadiths;

  factory HadithCollection.fromJson(String id, Map<String, dynamic> json) {
    final meta = HadithBookMetadata.fromJson(
        json['metadata'] as Map<String, dynamic>? ?? {});

    final chapList = (json['chapters'] as List<dynamic>?)
            ?.map((e) => HadithChapter.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];

    final hadithList = (json['hadiths'] as List<dynamic>?)
            ?.map((e) => HadithItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];

    return HadithCollection(
      id: id,
      metadata: meta,
      chapters: chapList,
      hadiths: hadithList,
    );
  }
}

class HadithCollectionInfo {
  const HadithCollectionInfo({
    required this.key,
    required this.assetPath,
    required this.title,
    required this.author,
    required this.count,
    required this.category,
    required this.description,
  });

  final String key;
  final String assetPath;
  final String title;
  final String author;
  final int count;
  final String category; // 'forties' or 'sahih'
  final String description;
}
