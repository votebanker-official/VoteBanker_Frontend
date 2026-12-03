import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votebanker/app/app.dart';
import 'package:votebanker/app/routing/app_routes.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/core/widgets/mobile_bottom_nav.dart';
import 'package:votebanker/features/about/about_screen.dart';
import 'package:votebanker/features/dashboard/screens/dashboard_placeholder_screen.dart';
import 'package:votebanker/features/onboarding/screens/login_screen.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';

void main() {
  testWidgets('Back to Dashboard removes the stale shared mobile navigation', (
    tester,
  ) async {
    final onboarding = OnboardingController();
    final theme = ThemeController();
    addTearDown(onboarding.dispose);
    addTearDown(theme.dispose);

    await tester.pumpWidget(
      VoteBankerApp(controller: onboarding, themeController: theme),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    final navigator = Navigator.of(tester.element(find.byType(LoginScreen)));
    navigator.pushNamed(AppRoutes.dashboard);
    await tester.pumpAndSettle();
    expect(find.byType(DashboardPlaceholderScreen), findsOneWidget);
    expect(find.byType(MobileBottomNav), findsOneWidget);
    expect(find.byKey(const Key('mobile-bottom-nav')), findsNothing);

    navigator.pushNamed(AppRoutes.about);
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.byKey(const Key('mobile-bottom-nav')), findsOneWidget);

    navigator.pop();
    await tester.pump();

    expect(find.byType(DashboardPlaceholderScreen), findsOneWidget);
    expect(find.byType(MobileBottomNav), findsOneWidget);
    expect(find.byKey(const Key('mobile-bottom-nav')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
