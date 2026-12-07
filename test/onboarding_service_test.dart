import 'package:flutter_test/flutter_test.dart';
import 'package:miqat/features/onboarding/data/onboarding_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('علامة إتمام الترحيب: false في البداية ثم true بعد الإتمام',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    expect(await OnboardingService.isCompleted(), isFalse);

    await OnboardingService.markCompleted();
    expect(await OnboardingService.isCompleted(), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(OnboardingService.completedKey), isTrue);
  });
}
