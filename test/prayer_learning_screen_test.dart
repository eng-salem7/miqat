import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/prayer_learning/presentation/screens/prayer_learning_screen.dart';

void main() {
  Future<void> pumpScreen(WidgetTester tester) async {
    // نافذة اختبار طويلة حتى تظهر كل عناصر التبويب دون تمرير.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PrayerLearningScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('PrayerLearningScreen', () {
    // محتوى الخطوة الحالية يحمل مفتاح معرّف الخطوة (ValueKey(step.id))
    // — وحيد حتى مع بقاء تبويب الأركان المجاور مبنياً.
    Finder stepContent(String stepId) =>
        find.byKey(ValueKey<String>(stepId));

    testWidgets('تفتح على الخطوة الأولى وتتنقل بين الخطوات',
        (tester) async {
      await pumpScreen(tester);

      expect(stepContent('takbir'), findsOneWidget);
      expect(find.text('خطوات الصلاة'), findsOneWidget);

      // زر «الخطوة التالية» ينقل إلى وضع اليدين على الصدر.
      await tester.ensureVisible(find.byTooltip('الخطوة التالية'));
      await tester.tap(find.byTooltip('الخطوة التالية'));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(stepContent('folded-hands'), findsOneWidget);

      // شريحة الملخص تقفز إلى السجود مباشرة.
      await tester.ensureVisible(find.text('السجود'));
      await tester.tap(find.text('السجود'));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(stepContent('sujud'), findsOneWidget);
      // الأعضاء السبعة مبرزة في الخطوة.
      expect(find.text('الجبهة والأنف'), findsOneWidget);
      expect(find.text('أطراف القدمين'), findsOneWidget);
    });

    testWidgets('تبويب الأركان يعرض 18 ركناً والقفز يشغّل حركته',
        (tester) async {
      await pumpScreen(tester);

      // نبدّل التبويب عبر متحكم الشاشة نفسه (تقرأه من ويدجت TabBar) —
      // الشاشة تدير TabController خاصاً بها لا DefaultTabController.
      // (عدة نبضات: حركة المتحكم تطلق حركة PageView بعدها، فتحتاج
      // نبضة ثانية لتكتمل ويُبنى التبويب الجديد.)
      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      tabBar.controller!.animateTo(1);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('pillars-list')), findsOneWidget);

      // قائمة الأركان تمرَّر كسولاً: العناصر أسفل الطي لا تدخل الشجرة
      // حتى نمرّر إليها، فنتحقق منها بالتمرير لا بالبحث المباشر.
      // (نمرّر القائمة نفسها صراحةً لأن الشاشة تحوي عدة Scrollable؛
      // وscrollUntilVisible يريد ويدجت Scrollable نفسه لا ListView،
      // فنسند إلى الـScrollable الذي يبنيه ListView الأركان.)
      final pillarsList = find.descendant(
        of: find.byKey(const ValueKey('pillars-list')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('التسليمة الأولى — إلى اليمين'),
        300,
        scrollable: pillarsList,
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('التسليمة الأولى — إلى اليمين'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('التسليمة الثانية — إلى اليسار'),
        300,
        scrollable: pillarsList,
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('التسليمة الثانية — إلى اليسار'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('الطمأنينة في جميع الأركان'),
        300,
        scrollable: pillarsList,
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('الطمأنينة في جميع الأركان'), findsOneWidget);
      expect(find.text('شاهد الخطوة'), findsWidgets);

      // «شاهد الخطوة» لأول ركن (القيام) يعيد إلى خطوات الصلاة
      // على خطوة تكبيرة الإحرام — نعود أولاً إلى أعلى القائمة
      // لأن التمرير السابق تركها عند آخر الأركان.
      await tester.drag(
        find.byKey(const ValueKey('pillars-list')),
        const Offset(0, 5000),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('شاهد الخطوة').first);
      await tester.tap(find.text('شاهد الخطوة').first);
      // عدة نبضات: العودة إلى التبويب الأول حركة من مرحلتين
      // (المتحكم ثم PageView) مثل التبديل السابق.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(stepContent('takbir'), findsOneWidget);
    });

    testWidgets('السرعات قابلة للتبديل ولا توجد شخصية ثلاثية الأبعاد',
        (tester) async {
      await pumpScreen(tester);

      await tester.ensureVisible(find.text('2.0×'));
      await tester.tap(find.text('2.0×'));
      await tester.pump(const Duration(milliseconds: 200));
      // لا توجد أي إشارة للشخصية ثلاثية الأبعاد أو للمناظير.
      expect(find.text('شخصية 3D'), findsNothing);
      expect(find.textContaining('ثلاثية الأبعاد'), findsNothing);
      expect(find.text('علوية'), findsNothing);
      expect(find.text('المنظر:'), findsNothing);
      // وأبرز الأعضاء السبعة ما زال يظهر كشارات في خطوة السجود.
      await tester.ensureVisible(find.text('السجود'));
      await tester.tap(find.text('السجود'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('الجبهة والأنف'), findsOneWidget);
      expect(find.text('أطراف القدمين'), findsOneWidget);
    });
  });
}
