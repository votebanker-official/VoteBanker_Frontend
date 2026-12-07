import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:votebanker/app/localization/app_localizations.dart';
import 'package:votebanker/app/routing/app_router.dart';
import 'package:votebanker/app/theme/app_theme.dart';
import 'package:votebanker/core/services/auth_service.dart';
import 'package:votebanker/core/services/theme_controller.dart';
import 'package:votebanker/features/onboarding/state/onboarding_controller.dart';
import 'package:votebanker/features/social_integration/social_integration_screen.dart';
import 'package:votebanker/features/social_integration/social_integration_service.dart';
import 'package:votebanker/features/social_integration/social_platform_mark.dart';
import 'package:votebanker/features/social_integration/social_post_media.dart';

class _FakeImagePicker extends ImagePicker {
  _FakeImagePicker(this.bytes);

  final Uint8List bytes;
  int picks = 0;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    picks += 1;
    return _FakeXFile(bytes);
  }
}

class _FakeXFile extends XFile {
  _FakeXFile(this.bytes) : super('/rally.png');

  final Uint8List bytes;

  @override
  String get name => 'rally.png';

  @override
  Future<Uint8List> readAsBytes() async => bytes;
}

void main() {
  SocialIntegrationService service(MockClient client) {
    return SocialIntegrationService(
      client: client,
      baseUrls: const ['http://example.test'],
    );
  }

  Map<String, dynamic> disconnected() {
    return {
      'success': true,
      'accounts': {
        'facebook': {
          'connected': false,
          'pageCount': 0,
          'status': 'setup_required',
        },
        'instagram': {
          'connected': false,
          'accountCount': 0,
          'status': 'setup_required',
        },
        'whatsapp': {
          'connected': false,
          'businessReady': false,
          'status': 'setup_required',
        },
      },
      'capabilities': {
        'drafts': false,
        'scheduling': false,
        'publishing': false,
        'captions': false,
        'mediaStorage': false,
      },
    };
  }

  Future<void> pump(
    WidgetTester tester,
    SocialIntegrationService api, {
    String name = 'Ramesh Kumar',
    http.Client? client,
    ImagePicker? picker,
    Size size = const Size(1400, 2200),
    RouteFactory? onGenerateRoute,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = OnboardingController()..draft.fullName = name;
    await tester.pumpWidget(
      ThemeScope(
        controller: ThemeController(ThemeMode.dark),
        child: OnboardingScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.dark(),
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            onGenerateRoute: onGenerateRoute,
            home: SocialIntegrationScreen(
              service: api,
              client: client,
              picker: picker,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test(
    'media validation accepts a small png and rejects an oversized file',
    () {
      expect(
        SocialPostMedia.validate(
          name: 'rally.png',
          bytes: 1200,
          kind: SocialMediaKind.image,
        ),
        isNotNull,
      );
      expect(
        SocialPostMedia.validate(
          name: 'rally.png',
          bytes: SocialPostMedia.imageLimit + 1,
          kind: SocialMediaKind.image,
        ),
        isNull,
      );
      expect(
        SocialPostMedia.validate(
          name: 'notes.exe',
          bytes: 100,
          kind: SocialMediaKind.document,
        ),
        isNull,
      );
    },
  );

  testWidgets('unavailable integrations stay not connected', (tester) async {
    await pump(
      tester,
      service(
        MockClient((request) async {
          return http.Response(jsonEncode(disconnected()), 200);
        }),
      ),
    );
    expect(find.text('Setup Required'), findsNWidgets(3));
    expect(find.text('Business API not connected'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    expect(find.text('Ramesh Kumar'), findsOneWidget);
    expect(find.byIcon(Icons.camera_alt_outlined), findsNothing);
    expect(find.byIcon(Icons.chat_outlined), findsNothing);
    expect(find.byIcon(Icons.facebook), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SocialPlatformMark && widget.platform == 'instagram',
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SocialPlatformMark && widget.platform == 'whatsapp',
      ),
      findsWidgets,
    );
  });

  test('social integration can be opened before sign-in', () {
    expect(
      AppRouter.initialRouteForPath(
        AppRoutes.socialIntegration,
        isSignedIn: false,
      ),
      AppRoutes.socialIntegration,
    );
  });

  testWidgets('connected Facebook account and page count are shown', (
    tester,
  ) async {
    final auth = AuthService.instance;
    auth.session = const AuthSession(
      accessToken: 'access',
      refreshToken: 'refresh',
      userId: 'test-user',
      phone: '',
    );
    addTearDown(() => auth.session = null);
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/social/accounts/test-user')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'accounts': [
              {
                'platform': 'facebook',
                'account_name': 'VoteBanker',
                'account_username': '',
                'account_id': 'page-1',
                'has_token': true,
                'connected': true,
              },
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode(disconnected()), 200);
    });
    await pump(tester, service(client), client: client);

    expect(find.text('VoteBanker'), findsWidgets);
    expect(find.text('1 Page'), findsOneWidget);
  });

  testWidgets('screen remains bounded at mobile width', (tester) async {
    final client = MockClient((request) async {
      return http.Response(jsonEncode(disconnected()), 200);
    });
    await pump(
      tester,
      service(client),
      client: client,
      size: const Size(390, 844),
    );

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.text('WhatsApp'), findsWidgets);
    expect(find.text('Add Image'), findsOneWidget);
    expect(find.text('Post Now'), findsOneWidget);
  });

  testWidgets('back button falls back to dashboard when there is no route', (
    tester,
  ) async {
    final client = MockClient((request) async {
      return http.Response(jsonEncode(disconnected()), 200);
    });
    await pump(
      tester,
      service(client),
      client: client,
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.dashboard) {
          return MaterialPageRoute<void>(
            builder:
                (_) => const Scaffold(
                  body: Center(child: Text('Dashboard fallback')),
                ),
          );
        }
        return null;
      },
    );

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard fallback'), findsOneWidget);
  });

  testWidgets(
    'picked image bytes upload and publish with returned media type',
    (tester) async {
      final auth = AuthService.instance;
      auth.session = const AuthSession(
        accessToken: 'access',
        refreshToken: 'refresh',
        userId: 'test-user',
        phone: '',
      );
      addTearDown(() => auth.session = null);

      String? uploadBody;
      Map<String, dynamic>? publishBody;
      final requestPaths = <String>[];
      final client = MockClient((request) async {
        requestPaths.add(request.url.path);
        if (request.url.path.endsWith('/api/social/upload')) {
          uploadBody = request.body;
          return http.Response(
            jsonEncode({
              'success': true,
              'url': 'https://storage.example/rally.png',
              'mediaType': 'image',
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/api/social/publish')) {
          publishBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'success': true}), 200);
        }
        if (request.url.path.endsWith('/api/social/accounts/test-user')) {
          return http.Response(
            jsonEncode({'success': true, 'accounts': []}),
            200,
          );
        }
        return http.Response(jsonEncode(disconnected()), 200);
      });
      final picker = _FakeImagePicker(Uint8List.fromList([1, 2, 3]));
      await pump(tester, service(client), client: client, picker: picker);
      await tester.ensureVisible(find.text('Add Image'));
      await tester.tap(find.text('Add Image'));
      await tester.pumpAndSettle();

      expect(picker.picks, 1);
      expect(find.text('rally.png'), findsOneWidget);
      expect(
        uploadBody,
        contains('name="userId"'),
        reason: 'HTTP requests: $requestPaths',
      );
      expect(uploadBody, contains('test-user'));
      expect(uploadBody, contains('filename="rally.png"'));
      await tester.ensureVisible(find.byKey(const Key('smi-post-now')));
      await tester.tap(find.byKey(const Key('smi-post-now')));
      await tester.pumpAndSettle();

      expect(publishBody?['mediaUrl'], 'https://storage.example/rally.png');
      expect(publishBody?['mediaType'], 'image');
    },
  );

  testWidgets('platform selection and caption update the preview', (
    tester,
  ) async {
    await pump(
      tester,
      service(
        MockClient((request) async {
          return http.Response(jsonEncode(disconnected()), 200);
        }),
      ),
      name: '',
    );
    await tester.enterText(
      find.byKey(const Key('smi-caption')),
      'Town hall tonight',
    );
    await tester.pump();
    expect(find.text('Town hall tonight'), findsWidgets);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Instagram'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Instagram'));
    await tester.pump();
    expect(find.text('Name not set'), findsOneWidget);
    expect(find.text('Instagram'), findsWidgets);
  });

  testWidgets('draft saving confirms only after the server accepts it', (
    tester,
  ) async {
    var posts = 0;
    await pump(
      tester,
      service(
        MockClient((request) async {
          if (request.url.path.endsWith('/posts')) {
            posts += 1;
            return http.Response(jsonEncode({'success': true}), 200);
          }
          return http.Response(jsonEncode(disconnected()), 200);
        }),
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('smi-save-draft')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('smi-save-draft')));
    await tester.pumpAndSettle();
    expect(posts, 1);
    expect(find.text('Draft saved.'), findsOneWidget);
  });

  testWidgets('missing publishing integration shows a setup message', (
    tester,
  ) async {
    final auth = AuthService.instance;
    auth.session = const AuthSession(
      accessToken: 'access',
      refreshToken: 'refresh',
      userId: 'test-user',
      phone: '',
    );
    addTearDown(() => auth.session = null);
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/social/publish')) {
        return http.Response(
          jsonEncode({'success': false, 'error': 'publishing_not_configured'}),
          501,
        );
      }
      if (request.url.path.endsWith('/captions')) {
        return http.Response(
          jsonEncode({'success': false, 'error': 'caption_ai_not_configured'}),
          501,
        );
      }
      return http.Response(jsonEncode(disconnected()), 200);
    });
    await pump(tester, service(client), client: client);
    await tester.ensureVisible(find.byKey(const Key('smi-post-now')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('smi-post-now')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no publishing integration'), findsOneWidget);

    await tester.tap(find.text('Generate with AI'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('caption model is not configured'),
      findsOneWidget,
    );
  });
}
