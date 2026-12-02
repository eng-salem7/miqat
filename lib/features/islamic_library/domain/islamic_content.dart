enum IslamicContentCategory {
  prophetStory('prophet_story', 'قصص الأنبياء'),
  islamicStory('islamic_story', 'قصص إسلامية');

  const IslamicContentCategory(this.code, this.arabicLabel);
  final String code;
  final String arabicLabel;

  static IslamicContentCategory fromString(String val) {
    return IslamicContentCategory.values.firstWhere(
      (c) => c.code == val || c.name == val,
      orElse: () => IslamicContentCategory.islamicStory,
    );
  }
}

/// Represents an item in the Islamic Library (story or educational text).
class IslamicContent {
  const IslamicContent({
    required this.id,
    required this.title,
    required this.contentBody,
    required this.category,
    this.author,
    this.duration,
    this.audioUrl,
    this.imageUrl,
    this.createdAt,
  });

  final String id;
  final String title;

  /// Full text for stories
  final String contentBody;
  final IslamicContentCategory category;
  final String? author;
  final String? duration;

  /// Optional audio narration URL
  final String? audioUrl;
  final String? imageUrl;
  final DateTime? createdAt;

  factory IslamicContent.fromMap(Map<String, dynamic> map) {
    final rawAudio = (map['audio_url'] ?? map['audio']) as String?;
    final rawBody = (map['content_body'] ?? map['content'] ?? map['description']) as String? ?? '';

    return IslamicContent(
      id: map['id']?.toString() ?? '',
      title: map['title'] as String? ?? '',
      contentBody: rawBody,
      category: IslamicContentCategory.fromString(map['category'] as String? ?? ''),
      author: (map['author'] ?? map['source']) as String?,
      duration: map['duration'] as String?,
      audioUrl: (rawAudio != null && rawAudio.isNotEmpty) ? rawAudio : null,
      imageUrl: (map['image_url'] ?? map['image']) as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content_body': contentBody,
      'category': category.code,
      if (author != null) 'author': author,
      if (duration != null) 'duration': duration,
      if (audioUrl != null) 'audio_url': audioUrl,
      if (imageUrl != null) 'image_url': imageUrl,
    };
  }
}
