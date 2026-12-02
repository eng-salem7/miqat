import 'islamic_content.dart';

/// Comprehensive Data Model for "Stories of the Prophets" (قصص الأنبياء).
class ProphetStory {
  const ProphetStory({
    required this.id,
    required this.name,
    required this.title,
    required this.content,
    this.summary,
    this.era,
    this.quranicSurahs = const [],
    this.lessons = const [],
    this.readingTimeMinutes = 5,
    this.audioUrl,
  });

  final String id;
  final String name;
  final String title;
  final String content;
  final String? summary;
  final String? era;
  final List<String> quranicSurahs;
  final List<String> lessons;
  final int readingTimeMinutes;
  final String? audioUrl;

  factory ProphetStory.fromJson(Map<String, dynamic> json) {
    return ProphetStory(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? json['title'] as String? ?? '',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? json['content_body'] as String? ?? '',
      summary: json['summary'] as String?,
      era: json['era'] as String?,
      quranicSurahs: (json['quranic_surahs'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      lessons: (json['lessons'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      readingTimeMinutes: (json['reading_time_minutes'] as num?)?.toInt() ?? 5,
      audioUrl: json['audio_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'title': title,
      'category': 'prophet_story',
      if (summary != null) 'summary': summary,
      'content': content,
      if (era != null) 'era': era,
      'quranic_surahs': quranicSurahs,
      'lessons': lessons,
      'reading_time_minutes': readingTimeMinutes,
      if (audioUrl != null) 'audio_url': audioUrl,
    };
  }

  IslamicContent toIslamicContent() {
    return IslamicContent(
      id: id,
      title: title,
      contentBody: content,
      category: IslamicContentCategory.prophetStory,
      author: era,
      duration: '$readingTimeMinutes دقائق قراءة',
      audioUrl: audioUrl,
    );
  }
}

/// Comprehensive Data Model for "Islamic Stories" (قصص إسلامية).
/// Supports both Qalb bedtime audio stories and classical Quranic stories.
class IslamicStory {
  const IslamicStory({
    required this.id,
    required this.title,
    this.titleEn,
    required this.content,
    this.summary,
    this.categoryType = 'قصص وعبر إسلامية',
    this.readingTimeMinutes = 8,
    this.audioUrl,
    this.imageUrl,
    this.source,
  });

  final String id;
  final String title;
  final String? titleEn;
  final String content;
  final String? summary;
  final String categoryType;
  final int readingTimeMinutes;
  final String? audioUrl;
  final String? imageUrl;
  final String? source;

  factory IslamicStory.fromJson(Map<String, dynamic> json) {
    return IslamicStory(
      id: json['id']?.toString() ?? '',
      title: json['title'] as String? ?? '',
      titleEn: json['title_en'] as String?,
      content: json['content_body'] as String? ?? json['content'] as String? ?? json['description'] as String? ?? '',
      summary: json['description'] as String? ?? json['summary'] as String?,
      categoryType: json['category_type'] as String? ?? 'قصص وعبر إسلامية',
      readingTimeMinutes: (json['reading_time_minutes'] as num?)?.toInt() ?? 8,
      audioUrl: json['audio_url'] as String?,
      imageUrl: json['image_url'] as String?,
      source: json['author'] as String? ?? json['source'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      if (titleEn != null) 'title_en': titleEn,
      'category': 'islamic_story',
      'category_type': categoryType,
      if (summary != null) 'description': summary,
      'content_body': content,
      'reading_time_minutes': readingTimeMinutes,
      if (audioUrl != null) 'audio_url': audioUrl,
      if (imageUrl != null) 'image_url': imageUrl,
      if (source != null) 'author': source,
    };
  }

  IslamicContent toIslamicContent() {
    return IslamicContent(
      id: id,
      title: title,
      contentBody: content,
      category: IslamicContentCategory.islamicStory,
      author: source,
      duration: '$readingTimeMinutes دقائق قراءة',
      audioUrl: audioUrl,
      imageUrl: imageUrl,
    );
  }
}
