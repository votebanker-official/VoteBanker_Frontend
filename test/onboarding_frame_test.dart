import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votebanker/app/localization/app_localizations.dart';
import 'package:votebanker/app/theme/app_colors.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';
import 'package:votebanker/features/onboarding/widgets/onboarding_frame.dart';

void main() {
  testWidgets('onboarding content renders without a full-page fade', (
    tester,
  ) async {
    final themeController = ThemeController();
    final onboardingController = OnboardingController();
    addTearDown(themeController.dispose);
    addTearDown(onboardingController.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final centerChild in [false, true]) {
      await tester.pumpWidget(
        ThemeScope(
          controller: themeController,
          child: OnboardingScope(
            controller: onboardingController,
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              theme: ThemeData(extensions: const [AppPalette.light]),
              home: OnboardingFrame(
                centerChild: centerChild,
                child: const Text('Onboarding content'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Onboarding content'), findsOneWidget);
      expect(find.byType(Opacity), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
