import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/onboarding_screen.dart';
import 'package:spendsmart/screens/splash_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

class _FlakyStorageService extends StorageService {
  bool failInit = true;
  int initCalls = 0;

  @override
  Future<void> init() async {
    initCalls++;
    if (failInit) throw StateError('could not open stored data');
  }
}

void main() {
  testWidgets('a failed startup shows an error and Retry can recover', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboardingDone': false});
    final prefs = await SharedPreferences.getInstance();
    final storage = _FlakyStorageService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SplashScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Could not open your data'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(SplashScreen), findsOneWidget);

    storage.failInit = false;
    await tester.tap(find.text('Retry'));
    // Elapse the splash minimum-display timer explicitly: during the retry
    // wait no animation is running, so pumpAndSettle alone would return
    // before the timer fires and navigation happens.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(storage.initCalls, 2);
    expect(tester.takeException(), isNull);
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });
}
