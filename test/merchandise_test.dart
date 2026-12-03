import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:votebanker/app/localization/app_localizations.dart';
import 'package:votebanker/app/routing/app_routes.dart';
import 'package:votebanker/app/theme/app_colors.dart';
import 'package:votebanker/app/theme/app_theme.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';
import 'package:votebanker/features/onboarding/screens/voter_support_assistant_screen.dart';
import 'package:votebanker/features/merchandise/models/merchandise_pricing.dart';
import 'package:votebanker/features/merchandise/models/merchandise_product.dart';
import 'package:votebanker/features/merchandise/screens/campaign_templates_screen.dart';
import 'package:votebanker/features/merchandise/screens/merchandise_design_screen.dart';
import 'package:votebanker/features/merchandise/screens/merchandise_screen.dart';
import 'package:votebanker/features/merchandise/services/merchandise_service.dart';

void main() {
  testWidgets('campaign template colors follow light and dark themes', (
    tester,
  ) async {
    for (final size in [const Size(1280, 900), const Size(390, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final theme = ThemeController();
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        _app(
          CampaignTemplatesScreen(
            products: [campaignTemplateProducts.first],
            service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
          ),
          themeController: theme,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
        const Color(0xFFF4F7FB),
      );
      final quantityLabel = tester.widget<Text>(find.text('Quantity'));
      expect(quantityLabel.style?.color, const Color(0xFF64748B));

      await tester.tap(find.byIcon(Icons.dark_mode_outlined));
      await tester.pumpAndSettle();

      final palette = AppPalette.dark;
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
        palette.background,
      );
      expect(
        tester.widget<Text>(find.text('Quantity')).style?.color,
        palette.textMuted,
      );
      expect(
        tester.widget<Text>(find.text('Total Price')).style?.color,
        palette.textMuted,
      );
      expect(
        tester.widget<Text>(find.text('T-Shirt')).style?.color,
        palette.text,
      );
      expect(
        tester.widget<Text>(find.text('Wear Your Support')).style?.color,
        palette.textMuted,
      );
      final quantityField = find.byType(DropdownButtonFormField<int>);
      expect(
        tester
            .widget<Text>(find.text('50 pieces — ₹199/piece').first)
            .style
            ?.color,
        palette.text,
      );
      expect(
        tester
            .widget<InputDecorator>(
              find.descendant(
                of: quantityField,
                matching: find.byType(InputDecorator),
              ),
            )
            .decoration
            .fillColor,
        palette.surface,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('merchPriceTotal')))
            .style
            ?.color,
        palette.accent,
      );
      expect(
        tester.widget<Text>(find.text('₹199 per piece')).style?.color,
        palette.secondary,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.light_mode_outlined));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
        const Color(0xFFF4F7FB),
      );
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('the marketplace lists campaign merchandise', (tester) async {
    tester.view.physicalSize = const Size(1280, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        MerchandiseScreen(
          initialCatalog: MerchandiseCatalog(
            storageReady: true,
            products: const [
              MerchandiseProduct(
                slug: 'cap',
                name: 'Cap',
                description: 'A cap printed with the line you supply.',
                sizes: ['Free size'],
                colors: ['Navy'],
              ),
              MerchandiseProduct(
                slug: 'mug',
                name: 'Mug',
                description: 'A mug printed with the line you supply.',
                sizes: ['330 ml'],
                colors: ['White'],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Cap'), findsOneWidget);
    expect(find.text('Mug'), findsOneWidget);
    expect(find.text('Design & Order'), findsWidgets);
    expect(find.text('Coming later'), findsNothing);
    expect(find.text('Skip for now'), findsNothing);
    expect(find.text('VOTE BANKER'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a design request keeps the line the user typed and does not charge',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Map<String, dynamic>? saved;
      await tester.pumpWidget(
        _app(
          MerchandiseDesignScreen(
            product: const MerchandiseProduct(
              slug: 'cap',
              name: 'Cap',
              description: 'A cap printed with the line you supply.',
              sizes: ['Free size'],
              colors: ['Navy'],
            ),
            onSubmit: (payload) async {
              saved = payload;
            },
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(
        find.byType(TextField).at(0),
        'River Ward meetings',
      );
      await tester.pump();
      final preview = tester.widget<Text>(
        find.byKey(const Key('merchPreviewLine')),
      );
      expect(preview.data, 'River Ward meetings');
      expect(find.text('LIVE PREVIEW'), findsOneWidget);
      expect(find.text('Add your photo'), findsOneWidget);
      expect(find.byKey(const ValueKey('merchAddPhoto')), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), 'Meera Rao');
      final save = find.text('Order now');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(saved?['campaign_line'], 'River Ward meetings');
      expect(saved?['contact_name'], 'Meera Rao');
      expect(saved?['product_slug'], 'cap');
      expect(saved?.containsKey('campaign_photo'), isFalse);
      expect(find.textContaining('nothing is charged'), findsOneWidget);
      expect(
        find.text(
          'Your product is booked, and our VoteBanker team will contact you soon.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cap'), findsWidgets);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the merchandise sidebar stays off phone-width screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        const MerchandiseScreen(
          initialCatalog: MerchandiseCatalog(
            storageReady: true,
            products: [
              MerchandiseProduct(
                slug: 'cap',
                name: 'Cap',
                description: 'A cap printed with the line you supply.',
                sizes: ['Free size'],
                colors: ['Navy'],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('VOTE BANKER'), findsNothing);
    expect(find.text('Cap'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('campaign templates shows one product with the three actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          service: MerchandiseService(
            client: MockClient(
              (request) async =>
                  http.Response('{"error":"price_not_configured"}', 409),
            ),
            baseUrls: const ['http://127.0.0.1:9'],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Create Your Campaign Merchandise'), findsOneWidget);
    expect(find.text('Campaign Templates'), findsNothing);
    expect(find.text('T-Shirt'), findsWidgets);
    expect(find.text('Scarf'), findsNothing);
    expect(find.text('Design & Order'), findsOneWidget);
    expect(find.text('Order now'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('50 pieces — ₹199/piece'), findsOneWidget);
    expect(find.text('₹199 per piece'), findsOneWidget);
    expect(find.text('Total Price'), findsOneWidget);
    expect(find.text('₹9,950'), findsOneWidget);
    expect(find.textContaining('Selected quantity'), findsNothing);
    expect(find.text('Custom quantity'), findsNothing);
    expect(find.text('Price is not configured'), findsNothing);
    expect(find.textContaining('GST'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Order now'));
    await tester.tap(find.text('Order now'));
    await tester.pump();
    expect(find.text('Booked'), findsNothing);
    expect(find.text('Order now'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.chevron_right).hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('Scarf'), findsWidgets);
    expect(
      find.text('2 of ${campaignTemplateProducts.length}'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Design & Order'), findsOneWidget);
    expect(find.text('Order now'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Skip on campaign templates opens voter support booking page', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          service: MerchandiseService(
            client: MockClient(
              (_) async => http.Response('{"error":"unavailable"}', 503),
            ),
            baseUrls: const ['http://merchandise.test'],
          ),
        ),
        routes: {
          AppRoutes.voterSupportAssistant:
              (_) => const VoterSupportAssistantScreen(),
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Voter Support Assistant'), findsWidgets);
    expect(find.byKey(const Key('voter-support-price')), findsOneWidget);

    expect(find.byKey(const Key('voter-support-book-now')), findsOneWidget);
    expect(find.text('Book Now'), findsOneWidget);
    expect(find.text('Secure Payment'), findsNothing);
  });

  testWidgets('last campaign template proceeds to voter support', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          products: [campaignTemplateProducts.first],
          service: MerchandiseService(
            client: MockClient(
              (_) async => http.Response('{"error":"unavailable"}', 503),
            ),
            baseUrls: const ['http://merchandise.test'],
          ),
        ),
        routes: {
          AppRoutes.voterSupportAssistant:
              (_) => const VoterSupportAssistantScreen(),
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_right).hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('Voter Support Assistant'), findsWidgets);
    expect(find.byKey(const Key('voter-support-price')), findsOneWidget);
  });

  testWidgets(
    'campaign arrows glow and remain touch navigable on phone and tablet viewports',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _app(
          CampaignTemplatesScreen(
            products: campaignTemplateProducts.take(2).toList(),
            service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AnimatedScale>(
              find.byKey(const ValueKey('merchArrowRingScale-next')),
            )
            .scale,
        1.5,
      );

      final ring = find.byKey(const ValueKey('merchArrowRing-next'));
      var ringDecoration =
          tester.widget<Container>(ring).decoration! as BoxDecoration;
      expect(tester.getSize(ring), const Size(52, 52));
      expect(ringDecoration.gradient, isA<RadialGradient>());
      final phoneShadow = ringDecoration.boxShadow!.first;
      final restingGlow =
          (ringDecoration.gradient! as RadialGradient).colors.first.a;
      expect(restingGlow, greaterThan(0));
      final nextArrow = find.byKey(const ValueKey('merchArrow-next'));
      expect(tester.getSize(nextArrow), const Size(40, 40));
      expect(
        tester
            .widget<IconButton>(
              find.descendant(of: nextArrow, matching: find.byType(IconButton)),
            )
            .iconSize,
        20,
      );

      final press = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('merchArrow-next'))),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 100));
      ringDecoration =
          tester.widget<Container>(ring).decoration! as BoxDecoration;
      expect(
        (ringDecoration.gradient! as RadialGradient).colors.first.a,
        greaterThan(restingGlow),
      );
      await press.up();
      await tester.pumpAndSettle();
      expect(find.text(campaignTemplateProducts[1].name), findsOneWidget);
      for (final direction in ['previous', 'next']) {
        final arrow = find.byKey(ValueKey('merchArrow-$direction'));
        expect(tester.getSize(arrow), const Size(40, 40));
        expect(
          tester
              .widget<IconButton>(
                find.descendant(of: arrow, matching: find.byType(IconButton)),
              )
              .iconSize,
          20,
        );
      }

      await tester.tap(find.byKey(const ValueKey('merchArrow-previous')));
      await tester.pumpAndSettle();
      expect(find.text(campaignTemplateProducts.first.name), findsOneWidget);

      tester.view.physicalSize = const Size(820, 1180);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedScale>(
              find.byKey(const ValueKey('merchArrowRingScale-next')),
            )
            .scale,
        2,
      );
      final tabletDecoration =
          tester.widget<Container>(ring).decoration! as BoxDecoration;
      final tabletNextArrow = find.byKey(const ValueKey('merchArrow-next'));
      expect(tester.getSize(tabletNextArrow), const Size(52, 52));
      expect(
        tester
            .widget<IconButton>(
              find.descendant(
                of: tabletNextArrow,
                matching: find.byType(IconButton),
              ),
            )
            .iconSize,
        26,
      );
      expect(
        tabletDecoration.boxShadow!.first.blurRadius,
        greaterThan(phoneShadow.blurRadius),
      );
      expect(
        tabletDecoration.boxShadow!.first.spreadRadius,
        greaterThan(phoneShadow.spreadRadius),
      );
      await tester.tap(find.byKey(const ValueKey('merchArrow-next')));
      await tester.pumpAndSettle();
      for (final direction in ['previous', 'next']) {
        final arrow = find.byKey(ValueKey('merchArrow-$direction'));
        expect(tester.getSize(arrow), const Size(52, 52));
        expect(
          tester
              .widget<IconButton>(
                find.descendant(of: arrow, matching: find.byType(IconButton)),
              )
              .iconSize,
          26,
        );
      }
      expect(
        tester
            .widget<AnimatedScale>(
              find.byKey(const ValueKey('merchArrowRingScale-previous')),
            )
            .scale,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'both campaign carousel arrows glow on hover without changing size',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _app(
          CampaignTemplatesScreen(
            products: campaignTemplateProducts.take(2).toList(),
            service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
          ),
          targetPlatform: TargetPlatform.windows,
        ),
      );
      await tester.pumpAndSettle();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);

      Future<void> expectHoveredArrow(String direction, IconData icon) async {
        final arrow = find.byKey(ValueKey('merchArrow-$direction'));
        final ring = find.byKey(ValueKey('merchArrowRing-$direction'));
        final ringScale = find.byKey(
          ValueKey('merchArrowRingScale-$direction'),
        );
        final idleDecoration =
            tester.widget<Container>(ring).decoration! as BoxDecoration;
        final idleGlow =
            (idleDecoration.gradient! as RadialGradient).colors.first.a;
        await mouse.moveTo(tester.getCenter(arrow));
        await tester.pump(const Duration(milliseconds: 320));

        expect(tester.getSize(arrow), const Size(52, 52));
        expect(tester.getSize(ring), const Size(52, 52));
        expect(tester.widget<AnimatedScale>(ringScale).scale, 2);
        final buttonDecoration =
            tester.widget<AnimatedContainer>(arrow).decoration!
                as BoxDecoration;
        expect(buttonDecoration.color, const Color(0xFF1E40AF));
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: arrow, matching: find.byIcon(icon)),
              )
              .color,
          Colors.white,
        );
        final ringDecoration =
            tester.widget<Container>(ring).decoration! as BoxDecoration;
        expect(ringDecoration.border, isNotNull);
        expect(
          (ringDecoration.gradient! as RadialGradient).colors.first.a,
          greaterThan(idleGlow),
        );
      }

      await expectHoveredArrow('next', Icons.chevron_right);
      await tester.tap(find.byKey(const ValueKey('merchArrow-next')));
      await tester.pumpAndSettle();
      await expectHoveredArrow('previous', Icons.chevron_left);

      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 320));
      final ring = find.byKey(const ValueKey('merchArrowRing-previous'));
      expect(
        tester
            .widget<AnimatedScale>(
              find.byKey(const ValueKey('merchArrowRingScale-previous')),
            )
            .scale,
        2,
      );
      final restingDecoration =
          tester.widget<Container>(ring).decoration! as BoxDecoration;
      expect(restingDecoration.gradient, isA<RadialGradient>());
      await tester.tap(find.byKey(const ValueKey('merchArrow-previous')));
      await tester.pumpAndSettle();
      expect(find.text(campaignTemplateProducts.first.name), findsOneWidget);
      await mouse.removePointer();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('campaign arrow glow completes a smooth 1.5-second pulse', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          products: campaignTemplateProducts.take(2).toList(),
          service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
        ),
        animateArrowGlow: true,
      ),
    );

    expect(
      tester
          .widget<AnimatedScale>(
            find.byKey(const ValueKey('merchArrowRingScale-next')),
          )
          .scale,
      1.5,
    );
    final ring = find.byKey(const ValueKey('merchArrowRing-next'));
    double glowOpacity() {
      final decoration =
          tester.widget<Container>(ring).decoration! as BoxDecoration;
      return (decoration.gradient! as RadialGradient).colors.first.a;
    }

    final initialGlow = glowOpacity();
    await tester.pump(const Duration(milliseconds: 375));
    expect(glowOpacity(), greaterThan(initialGlow));
    await tester.pump(const Duration(milliseconds: 1125));
    expect(glowOpacity(), closeTo(initialGlow, 0.01));
  });

  testWidgets('hover smoothly increases and then restores the arrow glow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          products: campaignTemplateProducts.take(2).toList(),
          service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
        ),
        targetPlatform: TargetPlatform.windows,
        animateArrowGlow: true,
      ),
    );

    final ring = find.byKey(const ValueKey('merchArrowRing-next'));
    double glowOpacity() {
      final decoration =
          tester.widget<Container>(ring).decoration! as BoxDecoration;
      return (decoration.gradient! as RadialGradient).colors.first.a;
    }

    final idleGlow = glowOpacity();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('merchArrow-next'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final risingGlow = glowOpacity();
    expect(risingGlow, greaterThan(idleGlow));
    await tester.pump(const Duration(milliseconds: 120));
    final hoveredGlow = glowOpacity();
    expect(hoveredGlow, greaterThan(risingGlow));

    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 1));
    await mouse.removePointer();
    await tester.pump(const Duration(milliseconds: 1499));
    expect(glowOpacity(), lessThan(hoveredGlow));
    expect(glowOpacity(), greaterThan(0));
  });

  testWidgets('every merchandise product keeps its own quantity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
        ),
      ),
    );
    await tester.pump();

    expect(
      tester
          .getSize(find.byKey(const ValueKey('merchArrow-next')))
          .shortestSide,
      52,
    );
    expect(
      tester
          .widget<IconButton>(
            find.descendant(
              of: find.byKey(const ValueKey('merchArrow-next')),
              matching: find.byType(IconButton),
            ),
          )
          .iconSize,
      26,
    );
    expect(find.byKey(const ValueKey('merchArrow-previous')), findsNothing);
    final art = tester.getSize(
      find.byKey(const ValueKey('merchProductArt-t-shirt')),
    );
    expect(art.shortestSide, greaterThanOrEqualTo(320));

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    expect(find.text('Custom quantity'), findsNothing);
    expect(find.text('1000 pieces — ₹199/piece'), findsWidgets);
    await tester.tap(find.text('100 pieces — ₹199/piece').last);
    await tester.pumpAndSettle();
    expect(find.text('100 pieces — ₹199/piece'), findsOneWidget);
    expect(find.text('₹19,900'), findsOneWidget);

    for (var index = 0; index < campaignTemplateProducts.length; index++) {
      final product = campaignTemplateProducts[index];
      expect(find.text(product.name), findsOneWidget);
      expect(find.text('Total Price'), findsWidgets);
      expect(find.textContaining('GST'), findsNothing);
      expect(find.textContaining('Tax'), findsNothing);
      final label = switch (product.slug) {
        't-shirt' => '100 pieces — ₹199/piece',
        'scarf' => '50 pieces — ₹50/piece',
        'flag' => '50 pieces — ₹100/piece',
        'badge' => '50 pieces — ₹60/piece',
        'cap' => '50 pieces — ₹120/piece',
        'mug' => '50 pieces — ₹80/piece',
        'poster' => '50 pieces — ₹150/piece',
        'sticker' => '50 pieces — ₹20/piece',
        'keychain' => '50 pieces — ₹40/piece',
        'pen' => '50 pieces — ₹10/piece',
        'bag' => '50 pieces — ₹150/piece',
        'gift-box' => '50 pieces — ₹50/piece',
        _ => '50 pieces',
      };
      final total = switch (product.slug) {
        't-shirt' => '₹19,900',
        'scarf' => '₹2,500',
        'flag' => '₹5,000',
        'badge' => '₹3,000',
        'cap' => '₹6,000',
        'mug' => '₹4,000',
        'poster' => '₹7,500',
        'sticker' => '₹1,000',
        'keychain' => '₹2,000',
        'pen' => '₹500',
        'bag' => '₹7,500',
        'gift-box' => '₹2,500',
        _ => '',
      };
      expect(find.text(label), findsOneWidget);
      expect(find.text(total), findsOneWidget);
      expect(find.text('Price is not configured'), findsNothing);
      expect(
        find.byIcon(Icons.chevron_left).hitTestable(),
        index == 0 ? findsNothing : findsOneWidget,
      );
      expect(find.byIcon(Icons.chevron_right).hitTestable(), findsOneWidget);
      if (index < campaignTemplateProducts.length - 1) {
        await tester.tap(find.byIcon(Icons.chevron_right).hitTestable());
        await tester.pumpAndSettle();
      }
    }

    for (var index = campaignTemplateProducts.length - 1; index > 0; index--) {
      await tester.tap(find.byIcon(Icons.chevron_left).hitTestable());
      await tester.pumpAndSettle();
    }
    expect(find.text('T-Shirt'), findsOneWidget);
    expect(find.text('100 pieces — ₹199/piece'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the quantity menu lists only the seven priced options', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          products:
              campaignTemplateProducts
                  .where((item) => item.slug == 'mug')
                  .toList(),
          service: MerchandiseService(baseUrls: const ['http://127.0.0.1:9']),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    for (final quantity in merchandisePresetQuantities) {
      expect(find.text('$quantity pieces — ₹80/piece'), findsWidgets);
    }
    expect(find.text('Custom quantity'), findsNothing);
    expect(find.byKey(const ValueKey('merchCustomQuantity')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a configured price is confirmed before booking', (tester) async {
    tester.view.physicalSize = const Size(1280, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/quote')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final quantity = body['quantity'] as int;
        final unit = quantity >= 100 ? 1800 : 2500;
        return http.Response(
          jsonEncode({
            'product_slug': body['product_slug'],
            'product_name': 'Cap',
            'quantity': quantity,
            'unit_price_paise': unit,
            'line_total_paise': unit * quantity,
            'currency': 'INR',
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      _app(
        CampaignTemplatesScreen(
          products: const [
            MerchandiseProduct(
              slug: 'cap',
              name: 'Cap',
              description: 'A cap printed with the line you supply.',
              sizes: ['Free size'],
              colors: ['Navy'],
              priceSlabs: [
                MerchandisePriceSlab(minQuantity: 50, unitPricePaise: 2500),
                MerchandisePriceSlab(minQuantity: 100, unitPricePaise: 2000),
              ],
            ),
          ],
          service: MerchandiseService(
            client: client,
            baseUrls: const ['http://127.0.0.1:9'],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('₹25 per piece'), findsOneWidget);
    expect(find.text('₹1,250'), findsOneWidget);
    expect(find.textContaining('GST'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('100 pieces — ₹20/piece').last);
    await tester.pumpAndSettle();
    expect(find.text('₹20 per piece'), findsOneWidget);
    expect(find.text('₹2,000'), findsOneWidget);

    await tester.ensureVisible(find.text('Order now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order now').first);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Your product is booked, and our VoteBanker team will contact you soon.',
      ),
      findsOneWidget,
    );
    expect(find.text('₹1,800'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Booked'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(
  Widget home, {
  Map<String, WidgetBuilder> routes = const {},
  ThemeController? themeController,
  TargetPlatform? targetPlatform,
  bool animateArrowGlow = false,
}) {
  final theme = themeController ?? ThemeController();
  return ThemeScope(
    controller: theme,
    child: OnboardingScope(
      controller: OnboardingController(),
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: theme,
        builder: (context, themeMode, _) {
          return MaterialApp(
            theme: AppTheme.light().copyWith(platform: targetPlatform),
            darkTheme: AppTheme.dark().copyWith(platform: targetPlatform),
            themeMode: themeMode,
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routes: routes,
            home: home,
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(disableAnimations: !animateArrowGlow),
                  child: child!,
                ),
          );
        },
      ),
    ),
  );
}
