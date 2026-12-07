import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votebanker/app/localization/app_localizations.dart';
import 'package:votebanker/app/routing/app_router.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/dashboard/screens/dashboard_placeholder_screen.dart';
import 'package:votebanker/features/onboarding/screens/ready_screen.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Dashboard Back skips Login and returns through onboarding pages',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;

      final onboarding =
          OnboardingController()..draft.fullName = 'Saved leader';
      addTearDown(onboarding.dispose);
      await tester.pumpWidget(_app(onboarding, initialRoute: '/earlier'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('earlier-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('previous-sign-in')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('login-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('otp-success')));
      await tester.pumpAndSettle();

      expect(find.byType(DashboardPlaceholderScreen), findsOneWidget);
      expect(find.byKey(const Key('dashboard-mobile-back')), findsOneWidget);

      await tester.tap(find.byKey(const Key('dashboard-mobile-back')));
      await tester.pumpAndSettle();
      expect(find.text('Previous onboarding page'), findsOneWidget);

      await tester.tap(find.byKey(const Key('previous-onboarding-back')));
      await tester.pumpAndSettle();
      expect(find.text('Earlier onboarding page'), findsOneWidget);
      expect(onboarding.draft.fullName, 'Saved leader');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Desktop Dashboard Back returns to the previous onboarding page',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;

      await tester.pumpWidget(
        _app(OnboardingController(), initialRoute: '/previous'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('previous-sign-in')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('login-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('otp-success')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dashboard-welcome-back')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dashboard-welcome-back')));
      await tester.pumpAndSettle();

      expect(find.text('Previous onboarding page'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Dashboard Back after root sign-in does not return to Login', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      _app(OnboardingController(), initialRoute: AppRoutes.login),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('otp-success')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dashboard-mobile-back')));
    await tester.pumpAndSettle();

    expect(find.byType(ReadyScreen), findsOneWidget);
    expect(find.text('Login'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard Back at the root opens the Ready onboarding page', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      _app(OnboardingController(), initialRoute: AppRoutes.dashboard),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dashboard-mobile-back')));
    await tester.pumpAndSettle();

    expect(find.byType(ReadyScreen), findsOneWidget);
    expect(find.byKey(const Key('ready-back')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(OnboardingController onboarding, {required String initialRoute}) {
  return ThemeScope(
    controller: ThemeController(),
    child: OnboardingScope(
      controller: onboarding,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        initialRoute: initialRoute,
        onGenerateRoute: (settings) {
          switch (settings.name) {
            case '/earlier':
              return _page(
                settings,
                _FlowPage(
                  title: 'Earlier onboarding page',
                  buttonKey: const Key('earlier-continue'),
                  buttonLabel: 'Continue to previous',
                  nextRoute: '/previous',
                ),
              );
            case '/previous':
              return _page(
                settings,
                _FlowPage(
                  title: 'Previous onboarding page',
                  buttonKey: const Key('previous-sign-in'),
                  buttonLabel: 'Sign in',
                  nextRoute: AppRoutes.login,
                  backKey: const Key('previous-onboarding-back'),
                ),
              );
            case AppRoutes.login:
              return _page(
                settings,
                _FlowPage(
                  title: 'Login',
                  buttonKey: const Key('login-continue'),
                  buttonLabel: 'Continue to OTP',
                  nextRoute: AppRoutes.otp,
                ),
              );
            case AppRoutes.otp:
              return _page(
                settings,
                _FlowPage(
                  title: 'OTP',
                  buttonKey: const Key('otp-success'),
                  buttonLabel: 'Complete sign-in',
                  nextRoute: AppRoutes.dashboard,
                  replaceNext: true,
                ),
              );
            default:
              return AppRouter.onGenerateRoute(settings);
          }
        },
      ),
    ),
  );
}

MaterialPageRoute<void> _page(RouteSettings settings, Widget child) {
  return MaterialPageRoute<void>(settings: settings, builder: (_) => child);
}

class _FlowPage extends StatelessWidget {
  const _FlowPage({
    required this.title,
    required this.buttonKey,
    required this.buttonLabel,
    required this.nextRoute,
    this.backKey,
    this.replaceNext = false,
  });

  final String title;
  final Key buttonKey;
  final String buttonLabel;
  final String nextRoute;
  final Key? backKey;
  final bool replaceNext;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title),
            if (backKey != null)
              TextButton(
                key: backKey,
                onPressed: Navigator.of(context).pop,
                child: const Text('Back one onboarding page'),
              ),
            TextButton(
              key: buttonKey,
              onPressed: () {
                final navigator = Navigator.of(context);
                if (replaceNext) {
                  navigator.pushReplacementNamed(nextRoute);
                } else {
                  navigator.pushNamed(nextRoute);
                }
              },
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
