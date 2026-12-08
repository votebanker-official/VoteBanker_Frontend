import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:votebanker/core/services/auth_service.dart';
import 'package:votebanker/core/services/profile_service.dart';
import 'package:votebanker/features/onboarding/models/onboarding_draft.dart';
import 'package:votebanker/features/website/models/website_builder_draft.dart';
import 'package:votebanker/features/website/services/leader_profile_binding.dart';
import 'package:votebanker/features/website/services/website_builder_api.dart';

void main() {
  test('profile photo bytes survive a refresh of the same stored URL', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final draft =
        OnboardingDraft()
          ..photoBytes = bytes
          ..profilePhotoUrl =
              'https://storage.example/profile.jpg?v=2026-12-01';

    ProfileService.applyProfile(draft, {
      'profile_photo_url': 'https://storage.example/profile.jpg',
      'updated_at': '2026-12-07T10:00:00Z',
    });

    expect(draft.photoBytes, same(bytes));
    expect(
      Uri.parse(draft.profilePhotoUrl).queryParameters['v'],
      '2026-12-07T10:00:00Z',
    );
  });

  test(
    'website binding uses the saved profile photo URL over transient bytes',
    () {
      final profile =
          OnboardingDraft()
            ..photoBytes = Uint8List.fromList([1, 2, 3])
            ..profilePhotoUrl = 'https://storage.example/profile.jpg';
      final website = WebsiteBuilderDraft();

      applyLeaderProfile(website, profile);

      expect(website.profilePhoto.url, profile.profilePhotoUrl);
      expect(website.profilePhoto.base64, isNull);
    },
  );

  test('website cover photos upload and save their storage references', () async {
    final previousSession = AuthService.instance.session;
    addTearDown(() => AuthService.instance.session = previousSession);
    AuthService.instance.session = const AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      userId: '00000000-0000-4000-8000-000000000001',
      phone: '',
    );

    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.path);
      if (request.url.path == '/api/websites/me/media/cover-photo') {
        expect(request.headers['content-type'], 'image/jpeg');
        expect(request.bodyBytes, [0xff, 0xd8, 0xff]);
        return http.Response(
          jsonEncode({
            'media': {
              'url': 'https://storage.example/website/cover.jpg?v=1',
              'path':
                  '00000000-0000-4000-8000-000000000001/website/cover-photo.jpg',
            },
          }),
          200,
        );
      }
      if (request.method == 'PUT' && request.url.path == '/api/websites/me') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final profileData = payload['profileData'] as Map<String, dynamic>;
        final cover = profileData['coverPhoto'] as Map<String, dynamic>;
        expect(cover['url'], 'https://storage.example/website/cover.jpg?v=1');
        expect(cover['path'], endsWith('/website/cover-photo.jpg'));
        expect(cover.containsKey('base64'), isFalse);
        return http.Response(
          jsonEncode({
            'website': {...payload, 'id': 'website-1'},
          }),
          200,
        );
      }
      return http.Response('Unexpected request', 500);
    });
    addTearDown(client.close);

    final draft =
        WebsiteBuilderDraft()
          ..coverPhoto = MediaRef(base64: base64Encode([0xff, 0xd8, 0xff]));
    final saved = await WebsiteBuilderApi(client: client).saveDraft(draft);

    expect(requests, [
      '/api/websites/me/media/cover-photo',
      '/api/websites/me',
    ]);
    expect(
      saved?.coverPhoto.url,
      'https://storage.example/website/cover.jpg?v=1',
    );
    expect(saved?.coverPhoto.path, endsWith('/website/cover-photo.jpg'));
    expect(draft.coverPhoto.base64, isNull);
  });
}
