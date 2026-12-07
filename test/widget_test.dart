import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:votebanker/app/app.dart';
import 'package:votebanker/app/theme/app_colors.dart';
import 'package:votebanker/app/localization/translations/en.dart';
import 'package:votebanker/app/localization/translations/hi.dart';
import 'package:votebanker/app/localization/translations/kn.dart';
import 'package:votebanker/app/localization/translations/ml.dart';
import 'package:votebanker/app/localization/translations/ta.dart';
import 'package:votebanker/app/localization/translations/te.dart';
import 'package:votebanker/core/services/auth_service.dart';
import 'package:votebanker/core/widgets/language_selector.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/onboarding/services/domain_service.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';
import 'package:votebanker/features/onboarding/widgets/domain_result_card.dart';
import 'package:votebanker/features/website/models/website_builder_draft.dart';
import 'package:votebanker/features/website/services/website_builder_store.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('initial route notifications do not rebuild during mounting', (
    tester,
  ) async {
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(const VoteBankerApp());

    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'english is the default and every language updates the login screen',
    (tester) async {
      await _setSurface(tester, const Size(1280, 900));
      await tester.pumpWidget(const VoteBankerApp());
      await tester.pumpAndSettle();

      final catalogs = {
        'English': enTranslations,
        'ಕನ್ನಡ': knTranslations,
        'हिन्दी': hiTranslations,
        'తెలుగు': teTranslations,
        'தமிழ்': taTranslations,
        'മലയാളം': mlTranslations,
      };

      for (final entry in catalogs.entries) {
        if (entry.key != 'English') {
          await _chooseLanguage(tester, entry.key);
        }
        expect(find.text(enTranslations['loginWelcome']!), findsOneWidget);
        expect(find.text(entry.value['continueWhatsApp']!), findsOneWidget);
        expect(find.text(entry.value['continueFacebook']!), findsOneWidget);
        expect(find.text(enTranslations['continueGoogle']!), findsOneWidget);
        expect(find.text('Continue with Email'), findsNothing);
        expect(find.text(entry.value['appName']!), findsWidgets);
      }
    },
  );

  testWidgets('sanskrit updates the welcome screen', (tester) async {
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await _chooseLanguage(tester, 'संस्कृतम् (Sanskrit)');

    expect(find.text(enTranslations['loginWelcome']!), findsOneWidget);
    expect(find.text('Welcome Leader!'), findsNothing);
    expect(find.textContaining('WhatsApp द्वारा अग्रेसरतु'), findsOneWidget);
  });

  testWidgets('a language Flutter does not ship still leaves the page usable', (
    tester,
  ) async {
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await _chooseLanguage(tester, 'ᱥᱟᱱᱛᱟᱲᱤ (Santali)');

    expect(tester.takeException(), isNull);
    expect(find.byType(MaterialApp), findsOneWidget);
    final context = tester.element(find.byType(LanguageSelector));
    expect(MaterialLocalizations.of(context), isNotNull);
    expect(Localizations.localeOf(context).languageCode, 'sat');
  });

  testWidgets('language change keeps the profile screen and typed name', (
    tester,
  ) async {
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await _tapLabel(tester, 'Skip');
    await tester.enterText(
      find.byType(TextField).hitTestable().first,
      'Arjun Verma',
    );
    await _chooseLanguage(tester, 'हिन्दी');

    expect(find.text('लीडर प्रोफ़ाइल'), findsOneWidget);
    final profileContext = tester.element(find.text('लीडर प्रोफ़ाइल'));
    expect(OnboardingScope.of(profileContext).draft.fullName, 'Arjun Verma');
    expect(find.text('VOTE BANKER में आपका स्वागत है'), findsNothing);
  });

  testWidgets(
    'login skip clears a restored session and leftover website draft',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        WebsiteBuilderStore.prefsKey: jsonEncode({
          'templateId': WebsiteTemplates.professional,
          'profileData': {'fullName': 'Someone Else', 'party': 'Other Party'},
        }),
      });
      AuthService.instance.session = const AuthSession(
        accessToken: 'demo-token',
        refreshToken: 'refresh',
        userId: 'user-1',
        phone: '+919876543210',
        fullName: 'Someone Else',
      );
      addTearDown(() => AuthService.instance.session = null);

      final controller = OnboardingController();
      addTearDown(controller.dispose);
      controller.draft
        ..fullName = 'Someone Else'
        ..organization = 'Other Party';
      controller.websiteBuilder.fullName = 'Someone Else';

      await _setSurface(tester, const Size(1280, 900));
      await tester.pumpWidget(VoteBankerApp(controller: controller));
      await tester.pumpAndSettle();

      await _tapLabel(tester, 'Skip');
      // Allow background SharedPreferences clears from skip to finish.
      await tester.pump();

      expect(AuthService.instance.session, isNull);
      expect(controller.draft.fullName, isEmpty);
      expect(controller.draft.organization, isEmpty);
      expect(controller.websiteBuilder.fullName, isEmpty);
      expect(controller.ignoreStoredWebsiteDrafts, isTrue);
      expect(find.text('Leader Profile'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('profileLeaderName')),
          matching: find.text('Someone Else'),
        ),
        findsNothing,
      );
      expect(await WebsiteBuilderStore.instance.loadLocal(), isNull);
    },
  );

  testWidgets(
    'profile skip leaves an empty profile and does not restore cached website data',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        WebsiteBuilderStore.prefsKey: jsonEncode({
          'templateId': WebsiteTemplates.professional,
          'profileData': {
            'fullName': 'Cached Leader',
            'party': 'Cached Party',
            'shortIntro': 'Should not appear after skip',
          },
        }),
      });

      final controller = OnboardingController();
      addTearDown(controller.dispose);
      controller.draft
        ..fullName = 'Fetched Leader'
        ..organization = 'Fetched Party'
        ..designation = 'MLA';
      controller.websiteBuilder
        ..fullName = 'Cached Leader'
        ..shortIntro = 'Should not appear after skip';

      await _setSurface(tester, const Size(1280, 900));
      await tester.pumpWidget(VoteBankerApp(controller: controller));
      await tester.pumpAndSettle();

      await _tapLabel(tester, 'Skip');
      expect(find.text('Leader Profile'), findsOneWidget);

      await _tapLabel(tester, 'Skip');
      await tester.pump();

      expect(find.text('My Website'), findsOneWidget);
      expect(controller.draft.fullName, isEmpty);
      expect(controller.draft.organization, isEmpty);
      expect(controller.draft.designation, isEmpty);
      expect(controller.websiteBuilder.fullName, isEmpty);
      expect(controller.websiteBuilder.shortIntro, isEmpty);
      expect(controller.ignoreStoredWebsiteDrafts, isTrue);
      expect(find.text('Cached Leader'), findsNothing);
      expect(find.text('Should not appear after skip'), findsNothing);
      expect(find.text('Fetched Leader'), findsNothing);
    },
  );

  testWidgets('login opens the WhatsApp OTP screen', (tester) async {
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text(enTranslations['continueMobile']!), findsWidgets);
  });

  testWidgets('light mode is the default and the toggle switches to dark', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    BuildContext appContext() => tester.element(find.byType(Scaffold).first);
    expect(Theme.of(appContext()).brightness, Brightness.light);
    expect(appContext().palette.isDark, isFalse);
    final loginScaffold = find.byType(Scaffold).first;
    final loginField = find.byType(TextFormField).first;
    expect(
      tester.widget<Scaffold>(loginScaffold).backgroundColor,
      const Color(0xFFEDF6FF),
    );
    expect(
      tester
          .widget<InputDecorator>(
            find.descendant(
              of: loginField,
              matching: find.byType(InputDecorator),
            ),
          )
          .decoration
          .fillColor,
      Colors.white,
    );

    // The toggle sits to the left of the language selector.
    final toggle = find.byIcon(Icons.dark_mode_outlined);
    final language = find.byType(LanguageSelector);
    expect(toggle, findsOneWidget);
    expect(
      tester.getCenter(toggle).dx,
      lessThan(tester.getCenter(language).dx),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(Theme.of(appContext()).brightness, Brightness.dark);
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);
    expect(
      tester.widget<Scaffold>(loginScaffold).backgroundColor,
      AppPalette.dark.background,
    );
    expect(
      tester
          .widget<InputDecorator>(
            find.descendant(
              of: loginField,
              matching: find.byType(InputDecorator),
            ),
          )
          .decoration
          .fillColor,
      AppPalette.dark.surface,
    );
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: loginField,
              matching: find.byType(EditableText),
            ),
          )
          .style
          .color,
      AppPalette.dark.text,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    final restoredTheme = ThemeController();
    addTearDown(restoredTheme.dispose);
    await restoredTheme.load();
    await tester.pumpWidget(VoteBankerApp(themeController: restoredTheme));
    await tester.pumpAndSettle();
    expect(Theme.of(appContext()).brightness, Brightness.dark);

    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pumpAndSettle();
    expect(Theme.of(appContext()).brightness, Brightness.light);

    await ThemeScope.of(appContext()).setMode(ThemeMode.system);
    await tester.pumpAndSettle();
    expect(
      Theme.of(appContext()).brightness,
      tester.binding.platformDispatcher.platformBrightness,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('theme_mode'),
      'system',
    );
  });

  testWidgets('mobile login switches all form surfaces to dark mode', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _setSurface(tester, const Size(390, 844));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.dark_mode_outlined));
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    final field = find.byType(TextFormField).first;
    final input = tester.widget<InputDecorator>(
      find.descendant(of: field, matching: find.byType(InputDecorator)),
    );
    expect(scaffold.backgroundColor, AppPalette.dark.background);
    expect(input.decoration.fillColor, AppPalette.dark.surface);
  });

  testWidgets('sign-up keeps the selected dark theme after navigation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _setSurface(tester, const Size(390, 844));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.dark_mode_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text(enTranslations['loginSignUp']!));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppPalette.dark.background,
    );
    final field = find.byType(TextFormField).first;
    final input = tester.widget<InputDecorator>(
      find.descendant(of: field, matching: find.byType(InputDecorator)),
    );
    expect(input.decoration.fillColor, AppPalette.dark.surface);
  });

  testWidgets('profile, domain selection, and back keep temporary state', (
    tester,
  ) async {
    await _setSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(
      DomainServiceHost(
        service: _mockDomainService(),
        child: const VoteBankerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await _tapLabel(tester, 'Skip');
    expect(find.text('Leader Profile'), findsOneWidget);

    // Profile skip must leave an empty profile (no fetched/cached leader data).
    await _tapLabel(tester, 'Skip');
    expect(find.text('My Website'), findsOneWidget);
    expect(find.byKey(const Key('mobile-bottom-nav')), findsNothing);
    final websiteContext = tester.element(find.text('My Website'));
    expect(OnboardingScope.of(websiteContext).draft.fullName, isEmpty);

    // Book Now opens domain search for portfolio name selection.
    await _tapLabel(tester, 'Book Now');
    await tester.pumpAndSettle();
    expect(find.text('Name Your Website'), findsWidgets);

    await tester.enterText(
      find.byType(TextField).hitTestable().first,
      'Arjun Verma',
    );
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('arjunverma.com'), findsOneWidget);
    expect(find.textContaining('\$12.50'), findsOneWidget);

    final card = find.ancestor(
      of: find.text('arjunverma.com'),
      matching: find.byType(DomainResultCard),
    );
    await tester.ensureVisible(card);
    await tester.tap(
      find.descendant(of: card, matching: find.text('Select Domain')),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);
    await _tapLabel(tester, 'Continue');
    expect(find.text('Your website is ready'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('purchaseWebsitePreview')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('payWebsite')));
    expect(find.textContaining('₹999'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('publishWebsite')));
    expect(find.byKey(const ValueKey('publishWebsite')), findsOneWidget);

    final purchaseContext = tester.element(find.text('Your website is ready'));
    final draft = OnboardingScope.of(purchaseContext).draft;
    expect(draft.fullName, isEmpty);
    expect(draft.domainQuery, 'Arjun Verma');
    expect(draft.selectedDomain, 'arjunverma.com');

    await _tapLabel(tester, 'Continue editing');
    await tester.pumpAndSettle();
    expect(find.text('My Website'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Speech Generator'), findsWidgets);
    await _tapLabel(tester, 'Skip');
    expect(find.text('Social Media Setup'), findsOneWidget);

    await _tapLabel(tester, 'Skip for now');
    expect(find.text('Get Your Blue Tick Assistance'), findsOneWidget);
    await _tapLabel(tester, 'Skip Now');
    expect(find.text('Get Your Voter Lists'), findsWidgets);
    await _tapLabel(tester, 'Skip');
    expect(find.text('Create Your Campaign Merchandise'), findsOneWidget);
    expect(find.text('Design & Order'), findsWidgets);
    expect(find.text('Dashboard'), findsNothing);
  });

  testWidgets('template continue opens website details without payment', (
    tester,
  ) async {
    await _setSurface(tester, const Size(1280, 1400));
    await tester.pumpWidget(const VoteBankerApp());
    await tester.pumpAndSettle();

    await _tapLabel(tester, 'Skip');
    await _tapLabel(tester, 'Skip');
    expect(find.text('My Website'), findsOneWidget);
    expect(find.text(enTranslations['portfolioGetWebsite']!), findsNothing);
    expect(find.byKey(const ValueKey('customizeTemplate')), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('continueTemplate')));
    await tester.tap(find.byKey(const ValueKey('continueTemplate')));
    await tester.pumpAndSettle();
    expect(find.text('Tell us about your website'), findsOneWidget);
  });

  testWidgets('narrow malayalam layout does not overflow', (tester) async {
    await _setSurface(tester, const Size(320, 740));
    await tester.pumpWidget(
      DomainServiceHost(
        service: _mockDomainService(),
        child: const VoteBankerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await _chooseLanguage(tester, 'മലയാളം');
    expect(find.text(enTranslations['loginWelcome']!), findsOneWidget);

    await _tapLabel(tester, 'Skip');
    expect(find.text(mlTranslations['basicProfile']!), findsOneWidget);

    await _tapLabel(tester, 'Skip');
    expect(find.text(mlTranslations['portfolioMyWebsite']!), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _tapLabel(tester, 'Book Now');
    await tester.pumpAndSettle();
    expect(find.text(mlTranslations['domainTitle']!), findsOneWidget);

    await tester.enterText(find.byType(TextField).hitTestable(), 'Arjun Verma');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('domainSearchButton')));
    await tester.pumpAndSettle();
    expect(find.text('arjunverma.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

DomainService _mockDomainService() {
  final client = MockClient((request) async {
    return http.Response(
      jsonEncode({
        'success': true,
        'results': [
          {
            'domain': 'arjunverma.com',
            'available': true,
            'status': 'free',
            'price': {'amount': 12.5, 'currency': 'USD'},
            'isPremium': false,
          },
          {
            'domain': 'arjunverma.in',
            'available': false,
            'status': 'in use',
            'price': null,
            'isPremium': false,
          },
        ],
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  });
  return DomainService(client: client, baseUrls: const ['http://domain.test']);
}

Future<void> _setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _chooseLanguage(WidgetTester tester, String nativeName) async {
  await tester.tap(find.byType(PopupMenuButton<String>));
  await tester.pumpAndSettle();
  final item = find.textContaining(nativeName);
  await tester.scrollUntilVisible(
    item,
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
  await tester.tap(item.last);
  await tester.pumpAndSettle();
}

Future<void> _tapLabel(WidgetTester tester, String text) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  var finder = find.text(text);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(text),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    finder = find.text(text);
  }
  final target = finder.last;
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}
