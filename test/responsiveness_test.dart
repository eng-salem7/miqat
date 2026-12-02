import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:miqat/features/adhkar/domain/adhkar_models.dart';
import 'package:miqat/features/adhkar/presentation/screens/adhkar_list_screen.dart';
import 'package:miqat/features/adhkar/presentation/screens/adhkar_reading_screen.dart';
import 'package:miqat/features/islamic_library/domain/islamic_content.dart';
import 'package:miqat/features/islamic_library/presentation/screens/names_of_allah_screen.dart';
import 'package:miqat/features/islamic_library/presentation/screens/story_details_screen.dart';
import 'package:miqat/features/prayer_times/presentation/screens/prayer_times_screen.dart';
import 'package:miqat/features/tasbeeh/presentation/screens/tasbeeh_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final screenSizes = <String, Size>{
    'Compact Phone (320x568)': const Size(320, 568),
    'Standard Phone (390x844)': const Size(390, 844),
    'Tablet (768x1024)': const Size(768, 1024),
  };

  group('Multi-Device Screen Responsiveness & Overflow Tests', () {
    for (final entry in screenSizes.entries) {
      final name = entry.key;
      final size = entry.value;

      testWidgets('PrayerTimesScreen fits on $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: PrayerTimesScreen())),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });

      testWidgets('TasbeehScreen fits on $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: TasbeehScreen())),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });

      testWidgets('AdhkarListScreen fits on $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: AdhkarListScreen())),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });

      testWidgets('AdhkarReadingScreen fits on $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const category = AdhkarCategoryItem(
          id: 'morning',
          title: 'أذكار الصباح والمساء المشتركة لحفظ المسلم وتحصينه',
          description: 'أذكار الصباح حفظ وحصن للمسلم في يومه من كل سوء',
          icon: Icons.wb_sunny_rounded,
          badge: 'يومي',
        );

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: AdhkarReadingScreen(category: category))),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });

      testWidgets('StoryDetailsScreen fits on $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const story = IslamicContent(
          id: 'test_story',
          title: 'قصة أصحاب الكهف وفتية الإيمان والتوكل على الله',
          contentBody: 'نص تجريبي لقراءة القصة بدون أي مشاكل في تجاوز أبعاد الشاشات المختلفة.',
          category: IslamicContentCategory.islamicStory,
          author: 'القرآن الكريم',
          duration: '10 دقائق',
          audioUrl: 'https://example.com/story.mp3',
        );

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: StoryDetailsScreen(story: story))),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });

      testWidgets('NamesOfAllahScreen fits on $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: NamesOfAllahScreen())),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Accessibility scaling 1.4x test on compact phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
        child: const ProviderScope(child: MaterialApp(home: AdhkarListScreen())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
  });
}
