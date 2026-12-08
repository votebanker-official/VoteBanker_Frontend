import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votebanker/app/theme/app_theme.dart';
import 'package:votebanker/features/profile/screens/my_portfolio_screen.dart';

void main() {
  testWidgets('my portfolio displays profile data returned by the API', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MyPortfolioScreen(
          loadProfile:
              () async => {
                'full_name': 'Asha Rao',
                'designation': 'Councillor',
                'organization': 'Community Alliance',
                'assembly_constituency': 'Central Ward',
                'constituency': 'North District',
                'state_region': 'Karnataka',
                'public_contact': '9876543210',
                'contact_email': 'asha@example.test',
              },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Portfolio'), findsOneWidget);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.text('Councillor · Community Alliance'), findsOneWidget);
    expect(find.text('Central Ward'), findsOneWidget);
    expect(find.text('North District'), findsOneWidget);
    expect(find.text('City / District'), findsOneWidget);
    expect(find.text('Portfolio Details'), findsOneWidget);
    expect(find.text('Public Contact'), findsOneWidget);
    expect(find.text('asha@example.test'), findsOneWidget);
    expect(find.text('No saved portfolio details'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('my portfolio lays out on mobile, tablet, and desktop', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [
      Size(320, 740),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MyPortfolioScreen(
            loadProfile:
                () async => {
                  'full_name': 'Asha Rao',
                  'designation': 'Councillor',
                  'organization': 'Community Alliance',
                  'assembly_constituency': 'Central Ward',
                  'constituency': 'North District',
                  'state_region': 'Karnataka',
                  'public_contact': '9876543210',
                  'contact_email': 'asha@example.test',
                },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Asha Rao'), findsOneWidget);
      expect(find.text('Website'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('my portfolio reports an empty profile without inventing data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MyPortfolioScreen(loadProfile: () async => null),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No saved portfolio details'), findsOneWidget);
    expect(find.text('Sample User'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('my portfolio photo falls back to the default icon on error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MyPortfolioScreen(
          loadProfile:
              () async => {
                'profile_photo_url':
                    'https://images.example.test/missing-photo.jpg',
              },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('my-portfolio-profile-photo')), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
