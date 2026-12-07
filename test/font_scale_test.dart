import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/app/theme/font_scale.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('عوامل حجم الخط مرتبة تصاعدياً والمتوسط هو الافتراضي (1.0)', () {
    expect(AppFontSize.medium.factor, 1.0);
    expect(AppFontSize.small.factor < AppFontSize.medium.factor, isTrue);
    expect(AppFontSize.medium.factor < AppFontSize.large.factor, isTrue);
    expect(AppFontSize.large.factor < AppFontSize.extraLarge.factor, isTrue);
    expect(AppFontSize.fromName(null), AppFontSize.medium);
    expect(AppFontSize.fromName('bogus'), AppFontSize.medium);
    expect(AppFontSize.fromName('large'), AppFontSize.large);
    expect(AppFontSize.values.map((s) => s.label).toList(),
        ['صغير', 'متوسط', 'كبير', 'كبير جداً']);
  });

  testWidgets('FontScaleNotifier يحفظ الخيار ويسترجعه من SharedPreferences',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final notifier = FontScaleNotifier();
    await tester.pumpAndSettle();
    expect(notifier.state, AppFontSize.medium);

    await notifier.setSize(AppFontSize.extraLarge);
    expect(notifier.state, AppFontSize.extraLarge);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(FontScaleNotifier.prefKey), 'extraLarge');

    final reloaded = FontScaleNotifier();
    await tester.pumpAndSettle();
    expect(reloaded.state, AppFontSize.extraLarge);
  });
}
