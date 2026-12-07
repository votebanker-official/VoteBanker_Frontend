import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:votebanker/app/localization/app_localizations.dart';
import 'package:votebanker/app/routing/app_router.dart';
import 'package:votebanker/core/services/auth_service.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/onboarding/screens/voter_support_assistant_screen.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';
import 'package:votebanker/features/onboarding/voter_support/voter_support_booking_service.dart';

void main() {
  testWidgets('named route resolves to the assistant screen', (tester) async {
    await tester.pumpWidget(
      _app(
        const SizedBox.shrink(),
        initialRoute: AppRoutes.voterSupportAssistant,
        onGenerateRoute: AppRouter.onGenerateRoute,
        onGenerateInitialRoutes:
            (route) => [AppRouter.onGenerateRoute(RouteSettings(name: route))],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Personal Vote Banker'), findsWidgets);
    expect(find.byKey(const Key('voter-support-price')), findsOneWidget);
  });

  testWidgets('assistant page fits phone, tablet, and desktop layouts', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [
      Size(320, 640),
      Size(390, 844),
      Size(820, 1180),
      Size(1440, 1000),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_app(const VoterSupportAssistantScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Personal Vote Banker'), findsWidgets);
      expect(find.text('Manage follow-ups'), findsOneWidget);
      expect(find.text('Get regular updates'), findsOneWidget);
      expect(find.text('Dedicated voter support'), findsOneWidget);
      expect(find.text('₹15,000'), findsOneWidget);
      expect(find.text('Book Now'), findsOneWidget);
      expect(find.byKey(const Key('voter-support-book-now')), findsOneWidget);
      expect(find.text('Go Back'), findsNothing);
      expect(find.text('Pay ₹15,000'), findsNothing);
      expect(find.text('Secure Payment'), findsNothing);
      expect(find.text('Continue'), findsNothing);
      expect(find.text('English'), findsOneWidget);
      for (final headerControl in const [
        Key('voter-support-header-back'),
        Key('voter-support-header-theme'),
        Key('voter-support-header-language'),
        Key('voter-support-header-skip'),
      ]) {
        expect(find.byKey(headerControl), findsOneWidget);
      }
      final backHeaderRect = tester.getRect(
        find.byKey(const Key('voter-support-header-back')),
      );
      final themeHeaderRect = tester.getRect(
        find.byKey(const Key('voter-support-header-theme')),
      );
      final languageHeaderRect = tester.getRect(
        find.byKey(const Key('voter-support-header-language')),
      );
      final skipHeaderRect = tester.getRect(
        find.byKey(const Key('voter-support-header-skip')),
      );
      expect(backHeaderRect.left, lessThan(themeHeaderRect.left));
      expect(themeHeaderRect.left, lessThan(languageHeaderRect.left));
      expect(languageHeaderRect.left, lessThan(skipHeaderRect.left));
      expect(skipHeaderRect.right, lessThanOrEqualTo(size.width));
      expect(find.byType(Drawer), findsNothing);
      expect(find.byIcon(Icons.menu), findsNothing);
      for (final navigationLabel in const [
        'Dashboard',
        'Campaigns',
        'Voter List',
        'Website',
        'Blue Tick Assistants',
        'Merchandise',
        'Reports',
        'Support',
      ]) {
        expect(find.text(navigationLabel), findsNothing);
      }
      expect(tester.takeException(), isNull, reason: 'Viewport $size');
    }
  });

  testWidgets('header Back and Skip follow the onboarding routes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const VoterSupportAssistantScreen(),
        routes: {
          AppRoutes.campaignTemplates:
              (_) => const Scaffold(body: Text('campaign-destination')),
          AppRoutes.ready:
              (_) => const Scaffold(body: Text('ready-destination')),
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('voter-support-header-skip')));
    await tester.pumpAndSettle();
    expect(find.text('ready-destination'), findsOneWidget);

    Navigator.of(tester.element(find.text('ready-destination'))).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voter-support-header-back')), findsOneWidget);

    await tester.tap(find.byKey(const Key('voter-support-header-back')));
    await tester.pumpAndSettle();
    expect(find.text('campaign-destination'), findsOneWidget);
  });

  testWidgets(
    'Book Now confirms only after saving and ignores duplicate taps in flight',
    (tester) async {
      final previousSession = AuthService.instance.session;
      addTearDown(() => AuthService.instance.session = previousSession);
      AuthService.instance.session = const AuthSession(
        accessToken: 'test-access-token',
        refreshToken: 'test-refresh-token',
        userId: '00000000-0000-4000-8000-000000000001',
        phone: '+919800000001',
        fullName: 'Asha Leader',
      );

      final bookingResponse = Completer<http.Response>();
      var requestCount = 0;
      final client = MockClient((request) async {
        requestCount++;
        expect(request.method, 'POST');
        expect(request.url.path, '/api/voter-support/bookings');
        expect(request.headers['authorization'], 'Bearer test-access-token');
        expect(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ).hasMatch(request.headers['idempotency-key']!),
          isTrue,
        );
        expect(jsonDecode(request.body), isEmpty);
        return bookingResponse.future;
      });
      addTearDown(client.close);
      final service = VoterSupportBookingService(
        client: client,
        baseUrls: const ['https://backend.test'],
      );

      await tester.pumpWidget(
        _app(
          VoterSupportAssistantScreen(bookingService: service),
          routes: {
            AppRoutes.ready:
                (_) => const Scaffold(body: Text('ready-destination')),
          },
        ),
      );
      await tester.pumpAndSettle();

      final bookNow = find.byKey(const Key('voter-support-book-now'));
      await tester.ensureVisible(bookNow);
      await tester.tap(bookNow);
      await tester.pump();

      expect(requestCount, 1);
      expect(tester.widget<FilledButton>(bookNow).onPressed, isNull);
      expect(find.text('Booking Confirmed!'), findsNothing);

      await tester.tap(bookNow);
      await tester.pump();
      expect(requestCount, 1);
      expect(find.text('Booking Confirmed!'), findsNothing);

      bookingResponse.complete(
        http.Response(
          jsonEncode({
            'created': true,
            'booking': {
              'bookingId': 'booking-123',
              'userId': '00000000-0000-4000-8000-000000000001',
              'userName': 'Asha Leader',
              'serviceName': 'Voter Support Assistant',
              'servicePriceInr': 15000,
              'bookingDate': '2026-12-02T06:30:00.000Z',
              'bookingStatus': 'Pending Review',
            },
          }),
          201,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('voter-support-booking-confirmation')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('voter-support-booking-success-icon')),
        findsOneWidget,
      );
      expect(find.text('Booking Confirmed!'), findsOneWidget);
      expect(
        find.text(
          'Your Personal Vote Banker booking has been successfully confirmed.',
        ),
        findsOneWidget,
      );
      expect(find.text('Booking ID: booking-123'), findsOneWidget);
      expect(find.text('OK'), findsOneWidget);
      expect(find.text('Secure Payment'), findsNothing);

      await tester.tap(
        find.byKey(const Key('voter-support-booking-confirmation-ok')),
      );
      await tester.pumpAndSettle();
      expect(find.text('ready-destination'), findsOneWidget);
      expect(find.byType(VoterSupportAssistantScreen), findsNothing);
      expect(requestCount, 1);
    },
  );

  testWidgets('failed booking save shows an error without confirmation', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;

    final previousSession = AuthService.instance.session;
    addTearDown(() => AuthService.instance.session = previousSession);
    AuthService.instance.session = const AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      userId: '00000000-0000-4000-8000-000000000001',
      phone: '+919800000001',
      fullName: 'Asha Leader',
    );

    final client = MockClient(
      (_) async => http.Response('{"error":"request_failed"}', 500),
    );
    addTearDown(client.close);
    final service = VoterSupportBookingService(
      client: client,
      baseUrls: const ['https://backend.test'],
    );
    await tester.pumpWidget(
      _app(
        VoterSupportAssistantScreen(bookingService: service),
        routes: {
          AppRoutes.ready:
              (_) => const Scaffold(body: Text('ready-destination')),
        },
      ),
    );
    await tester.pumpAndSettle();

    final bookNow = find.byKey(const Key('voter-support-book-now'));
    await tester.ensureVisible(bookNow);
    await tester.tap(bookNow);
    await tester.pumpAndSettle();

    expect(
      find.text('The booking could not be saved. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Booking Confirmed!'), findsNothing);
    expect(find.byKey(const Key('voter-support-booking-id')), findsNothing);
  });

  testWidgets(
    'Book Now requires a signed-in user and shows an explicit error',
    (tester) async {
      final previousSession = AuthService.instance.session;
      addTearDown(() => AuthService.instance.session = previousSession);
      AuthService.instance.session = null;

      await tester.pumpWidget(_app(const VoterSupportAssistantScreen()));
      await tester.pumpAndSettle();

      final bookNow = find.byKey(const Key('voter-support-book-now'));
      await tester.ensureVisible(bookNow);
      await tester.tap(bookNow);
      await tester.pumpAndSettle();

      expect(find.text('Please sign in to create a booking.'), findsOneWidget);
      expect(find.byKey(const Key('voter-support-booking-id')), findsNothing);
      expect(find.text('Secure Payment'), findsNothing);
    },
  );

  testWidgets('booking confirmation dialog fits phone, tablet, and desktop', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previousSession = AuthService.instance.session;
    addTearDown(() => AuthService.instance.session = previousSession);
    AuthService.instance.session = const AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      userId: '00000000-0000-4000-8000-000000000001',
      phone: '+919800000001',
      fullName: 'Asha Leader',
    );
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'booking': {
            'bookingId': 'booking-123',
            'userId': '00000000-0000-4000-8000-000000000001',
            'userName': 'Asha Leader',
            'serviceName': 'Voter Support Assistant',
            'servicePriceInr': 15000,
            'bookingDate': '2026-12-02T06:30:00.000Z',
            'bookingStatus': 'Pending Review',
          },
        }),
        201,
      ),
    );
    addTearDown(client.close);
    final service = VoterSupportBookingService(
      client: client,
      baseUrls: const ['https://backend.test'],
    );

    for (final size in const [
      Size(320, 640),
      Size(390, 844),
      Size(820, 1180),
      Size(1440, 1000),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        _app(VoterSupportAssistantScreen(bookingService: service)),
      );
      await tester.pumpAndSettle();

      final bookNow = find.byKey(const Key('voter-support-book-now'));
      await tester.ensureVisible(bookNow);
      await tester.tap(bookNow);
      await tester.pumpAndSettle();

      expect(find.text('Booking Confirmed!'), findsOneWidget);
      expect(find.text('Booking ID: booking-123'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.byKey(const Key('voter-support-booking-confirmation-ok')),
      );
      await tester.pumpAndSettle();
    }
  });
}

Widget _app(
  Widget home, {
  Map<String, WidgetBuilder> routes = const {},
  String? initialRoute,
  RouteFactory? onGenerateRoute,
  List<Route<dynamic>> Function(String)? onGenerateInitialRoutes,
}) {
  final themeController = ThemeController();
  final onboardingController = OnboardingController();
  return ThemeScope(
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
        routes: routes,
        initialRoute: initialRoute,
        onGenerateRoute: onGenerateRoute,
        onGenerateInitialRoutes: onGenerateInitialRoutes,
        home: onGenerateInitialRoutes == null ? home : null,
      ),
    ),
  );
}
