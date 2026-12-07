import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/profile_service.dart';
import '../models/website_builder_draft.dart';

class WebsiteBuilderApiException implements Exception {
  const WebsiteBuilderApiException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Talks to VoteBanker backend website draft endpoints.
class WebsiteBuilderApi {
  WebsiteBuilderApi({http.Client? client}) : _client = client ?? http.Client();

  static final WebsiteBuilderApi instance = WebsiteBuilderApi();

  final http.Client _client;

  Future<WebsiteBuilderDraft?> fetchMine() async {
    final session = AuthService.instance.session;
    if (session == null) return null;
    try {
      final response = await _client
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/websites/me'),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 404) return null;
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      final website = decoded['website'];
      if (website is! Map) return null;
      return WebsiteBuilderDraft.fromJson(Map<String, dynamic>.from(website));
    } on TimeoutException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Uploads selected cover/profile images, then saves draft fields and URLs.
  Future<WebsiteBuilderDraft?> saveDraft(WebsiteBuilderDraft draft) async {
    final session = AuthService.instance.session;
    if (session == null) return null;

    try {
      if (!await _persistMedia(
            draft.profilePhoto,
            'profile-photo',
            session.accessToken,
          ) ||
          !await _persistMedia(
            draft.coverPhoto,
            'cover-photo',
            session.accessToken,
          )) {
        return null;
      }
      final payload = draft.toJson(includeBase64: false);
      final response = await _client
          .put(
            Uri.parse('${AppConfig.apiBaseUrl}/api/websites/me'),
            headers: {
              'Authorization': 'Bearer ${session.accessToken}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 25));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      final website = decoded['website'];
      if (website is! Map) return null;
      final saved = WebsiteBuilderDraft.fromJson(
        Map<String, dynamic>.from(website),
      );
      // Keep local image bytes that were not uploaded yet.
      mergeLocalMedia(saved, draft);
      return saved;
    } on TimeoutException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Requests publication only after required fields are complete.
  /// Does not invent payment success — backend decides.
  Future<({WebsiteBuilderDraft? draft, String? error})> publish(
    WebsiteBuilderDraft draft,
  ) async {
    final session = AuthService.instance.session;
    if (session == null) {
      return (draft: null, error: 'sign_in_required');
    }
    final reasons = draft.publishBlockingReasons();
    if (reasons.isNotEmpty) {
      return (draft: null, error: 'validation_failed');
    }
    try {
      final response = await _client
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/websites/me/publish'),
            headers: {
              'Authorization': 'Bearer ${session.accessToken}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'websiteName': draft.design.websiteName}),
          )
          .timeout(const Duration(seconds: 25));
      final decoded = jsonDecode(response.body);
      final body =
          decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return (
          draft: null,
          error: (body['error'] as String?) ?? 'publish_failed',
        );
      }
      final website = body['website'];
      if (website is! Map) {
        return (draft: null, error: 'publish_failed');
      }
      final saved = WebsiteBuilderDraft.fromJson(
        Map<String, dynamic>.from(website),
      );
      mergeLocalMedia(saved, draft);
      return (draft: saved, error: null);
    } on TimeoutException {
      return (draft: null, error: 'timeout');
    } catch (_) {
      return (draft: null, error: 'network');
    }
  }

  Future<bool> _persistMedia(MediaRef media, String slot, String token) async {
    if (media.url.trim().isNotEmpty ||
        media.base64 == null ||
        media.base64!.isEmpty) {
      return true;
    }
    final bytes = media.bytes;
    if (bytes == null || bytes.length > ProfileService.maxPhotoBytes) {
      return false;
    }
    final contentType = ProfileService.photoContentType(bytes);
    if (contentType == null) return false;
    try {
      final response = await _client
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/websites/me/media/$slot'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': contentType,
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) return false;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return false;
      final mediaResponse = decoded['media'];
      if (mediaResponse is! Map) return false;
      final url = mediaResponse['url'];
      if (url is! String || url.trim().isEmpty) return false;
      final path = mediaResponse['path'];
      media
        ..url = url.trim()
        ..path = path is String ? path : ''
        ..base64 = null;
      return true;
    } catch (_) {
      return false;
    }
  }

  void mergeLocalMedia(WebsiteBuilderDraft target, WebsiteBuilderDraft source) {
    if (!target.profilePhoto.hasImage && source.profilePhoto.hasImage) {
      target.profilePhoto = source.profilePhoto;
    }
    if (!target.coverPhoto.hasImage && source.coverPhoto.hasImage) {
      target.coverPhoto = source.coverPhoto;
    }
    if (!target.design.logo.hasImage && source.design.logo.hasImage) {
      target.design.logo = source.design.logo;
    }
    if (!target.design.heroImage.hasImage && source.design.heroImage.hasImage) {
      target.design.heroImage = source.design.heroImage;
    }
  }
}
