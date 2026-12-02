import 'dart:convert';
import 'package:flutter/services.dart';

import '../domain/hadith_models.dart';

class HadithService {
  HadithService._();
  static final HadithService instance = HadithService._();

  final Map<String, HadithCollection> _cachedCollections = {};

  static const List<HadithCollectionInfo> availableCollections = [
    HadithCollectionInfo(
      key: 'nawawi40',
      assetPath: 'assets/data/hadith/forties/nawawi40.json',
      title: 'الأربعون النووية',
      author: 'الإمام يحيى بن شرف النووي',
      count: 42,
      category: 'forties',
      description: 'أعظم جوامع الكلم وقواعد الإسلام التي يدور عليها الدين',
    ),
    HadithCollectionInfo(
      key: 'qudsi40',
      assetPath: 'assets/data/hadith/forties/qudsi40.json',
      title: 'الأحاديث القدسية',
      author: 'الأربعون القدسية',
      count: 40,
      category: 'forties',
      description: 'أحاديث يرويها النبي ﷺ عن ربه تبارك وتعالى في الرجاء والرحمة والفضل',
    ),
    HadithCollectionInfo(
      key: 'shahwaliullah40',
      assetPath: 'assets/data/hadith/forties/shahwaliullah40.json',
      title: 'أربعون شاه ولي الله',
      author: 'الشاه ولي الدين الدهلوي',
      count: 40,
      category: 'forties',
      description: 'أحاديث نبوية جامعة في الآداب والأخلاق والإيمان',
    ),
    HadithCollectionInfo(
      key: 'bukhari',
      assetPath: 'assets/data/hadith/books/bukhari.json',
      title: 'صحيح البخاري',
      author: 'الإمام محمد بن إسماعيل البخاري',
      count: 7277,
      category: 'sahih',
      description: 'أصح كتاب بعد كتاب الله عز وجل، مرتب على الأبواب الفقهية',
    ),
    HadithCollectionInfo(
      key: 'muslim',
      assetPath: 'assets/data/hadith/books/muslim.json',
      title: 'صحيح مسلم',
      author: 'الإمام مسلم بن الحجاج النيسابوري',
      count: 3033,
      category: 'sahih',
      description: 'الجامع الصحيح المتقن في صياغة الأسانيد والمتون',
    ),
    HadithCollectionInfo(
      key: 'malik',
      assetPath: 'assets/data/hadith/books/malik.json',
      title: 'موطأ الإمام مالك',
      author: 'الإمام مالك بن أنس رحمه الله',
      count: 1858,
      category: 'sahih',
      description: 'أقدم مصنف جامع في الحديث النبوي وفقه أهل المدينة المنورة',
    ),
  ];

  /// Loads a collection from JSON assets with memory caching.
  Future<HadithCollection> loadCollection(HadithCollectionInfo info) async {
    if (_cachedCollections.containsKey(info.key)) {
      return _cachedCollections[info.key]!;
    }

    final jsonStr = await rootBundle.loadString(info.assetPath);
    final Map<String, dynamic> map = jsonDecode(jsonStr);
    final collection = HadithCollection.fromJson(info.key, map);
    _cachedCollections[info.key] = collection;
    return collection;
  }
}
