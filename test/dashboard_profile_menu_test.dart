import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:votebanker/app/localization/app_localizations.dart';
import 'package:votebanker/app/routing/app_router.dart';
import 'package:votebanker/app/theme/app_theme.dart';
import 'package:votebanker/core/services/auth_service.dart';
import 'package:votebanker/core/services/profile_service.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/dashboard/screens/dashboard_placeholder_screen.dart';
import 'package:votebanker/features/profile/screens/my_portfolio_screen.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('profile menu fits mobile, tablet, and desktop headers', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in const [
      Size(320, 740),
      Size(768, 1024),
      Size(1024, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_dashboardApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
      await tester.pumpAndSettle();

      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('My Profile opens the existing portfolio with saved details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_dashboardApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(MyPortfolioScreen), findsOneWidget);
    expect(find.text('Test Leader'), findsOneWidget);
    expect(find.text('Councillor · People Party'), findsOneWidget);
    expect(find.text('Constituency'), findsOneWidget);
    expect(find.text('City / District'), findsOneWidget);
    expect(find.text('North District'), findsOneWidget);
    expect(find.text('Portfolio Details'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard avatar loads the saved profile photo URL', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller =
        OnboardingController()
          ..draft.profilePhotoUrl =
              'https://images.example.test/profile-photo.jpg';
    addTearDown(controller.dispose);
    await tester.pumpWidget(_dashboardApp(controller: controller));
    await tester.pumpAndSettle();

    final photo = tester.widget<Image>(
      find.byKey(const Key('dashboard-profile-photo')),
    );
    expect(photo.fit, BoxFit.cover);
    final welcomePhoto = tester.widget<Image>(
      find.byKey(const Key('dashboard-welcome-profile-photo')),
    );
    expect(welcomePhoto.fit, BoxFit.cover);
    expect(
      (welcomePhoto.image as NetworkImage).url,
      'https://images.example.test/profile-photo.jpg',
    );
    expect(
      find.byKey(const Key('dashboard-profile-photo-fallback')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('dashboard-welcome-profile-photo-fallback')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop welcome banner uses the top-right profile photo URL', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller =
        OnboardingController()
          ..draft.profilePhotoUrl =
              'https://images.example.test/profile-photo.jpg';
    addTearDown(controller.dispose);

    await tester.pumpWidget(_dashboardApp(controller: controller));
    await tester.pumpAndSettle();

    final welcomePhoto = tester.widget<Image>(
      find.byKey(const Key('dashboard-welcome-profile-photo')),
    );
    expect(welcomePhoto.fit, BoxFit.cover);
    expect(
      (welcomePhoto.image as NetworkImage).url,
      'https://images.example.test/profile-photo.jpg',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard avatar refreshes after a profile photo update', (
    tester,
  ) async {
    final controller = OnboardingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_dashboardApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-profile-photo')), findsNothing);

    ProfileService.applyProfile(controller.draft, {
      'profile_photo_url': 'https://images.example.test/new-photo.jpg',
      'updated_at': '2026-12-05T10:01:00Z',
    });
    await tester.pumpAndSettle();

    final photo = tester.widget<Image>(
      find.byKey(const Key('dashboard-profile-photo')),
    );
    expect(photo.fit, BoxFit.cover);
    expect(
      (photo.image as NetworkImage).url,
      'https://images.example.test/new-photo.jpg?v=2026-12-05T10%3A01%3A00Z',
    );
    final welcomePhoto = tester.widget<Image>(
      find.byKey(const Key('dashboard-welcome-profile-photo')),
    );
    expect(
      (welcomePhoto.image as NetworkImage).url,
      'https://images.example.test/new-photo.jpg?v=2026-12-05T10%3A01%3A00Z',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile fetch failure preserves the cached dashboard photo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final previousSession = AuthService.instance.session;
    AuthService.instance.session = const AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      userId: '00000000-0000-4000-8000-000000000001',
      phone: '+919800000001',
    );
    addTearDown(() => AuthService.instance.session = previousSession);

    final client = MockClient(
      (_) async => http.Response('{"error":"unavailable"}', 503),
    );
    addTearDown(client.close);
    final controller =
        OnboardingController()
          ..draft.profilePhotoUrl = 'https://storage.example.test/profile.jpg';
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _dashboardApp(
        controller: controller,
        profileService: ProfileService(client: client),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      controller.draft.profilePhotoUrl,
      'https://storage.example.test/profile.jpg',
    );
    final photo = tester.widget<Image>(
      find.byKey(const Key('dashboard-profile-photo')),
    );
    expect(
      (photo.image as NetworkImage).url,
      'https://storage.example.test/profile.jpg',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile menu confirms logout and clears the local session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'auth.access_token': 'saved-token',
    });
    AuthService.instance.session = const AuthSession(
      accessToken: '',
      refreshToken: '',
      userId: 'user-id',
      phone: '',
    );
    addTearDown(() => AuthService.instance.session = null);

    await tester.pumpWidget(
      ThemeScope(
        controller: ThemeController(),
        child: OnboardingScope(
          controller: OnboardingController(),
          child: MaterialApp(
            locale: const Locale('en'),
            theme: AppTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.login) {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('Login screen')),
                );
              }
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => const DashboardPlaceholderScreen(),
              );
            },
            initialRoute: AppRoutes.dashboard,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
    await tester.pumpAndSettle();
    expect(find.text('My Profile'), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Logout'), findsOneWidget);

    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    expect(find.text('Are you sure you want to logout?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardPlaceholderScreen), findsOneWidget);
    expect(AuthService.instance.session, isNotNull);

    await tester.tap(find.byKey(const Key('dashboard-profile-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Logout').last);
    await tester.pumpAndSettle();

    final preferences = await SharedPreferences.getInstance();
    expect(AuthService.instance.session, isNull);
    expect(preferences.getString('auth.access_token'), isNull);
    expect(find.text('Login screen'), findsOneWidget);
    expect(find.byType(DashboardPlaceholderScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _dashboardApp({
  OnboardingController? controller,
  ProfileService? profileService,
}) {
  return ThemeScope(
    controller: ThemeController(),
    child: OnboardingScope(
      controller: controller ?? OnboardingController(),
      child: MaterialApp(
        locale: const Locale('en'),
        theme: AppTheme.light(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routes: {
          AppRoutes.profile: (_) => const Scaffold(body: Text('Profile')),
          AppRoutes.settings: (_) => const Scaffold(body: Text('Settings')),
          AppRoutes.myPortfolio:
              (_) => MyPortfolioScreen(
                loadProfile:
                    () async => {
                      'full_name': 'Test Leader',
                      'designation': 'Councillor',
                      'organization': 'People Party',
                      'assembly_constituency': 'Central Ward',
                      'constituency': 'North District',
                      'state_region': 'Karnataka',
                      'public_contact': '9876543210',
                      'contact_email': 'leader@example.test',
                    },
              ),
        },
        home: DashboardPlaceholderScreen(profileService: profileService),
      ),
    ),
  );
}
