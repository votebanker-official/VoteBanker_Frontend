import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../features/onboarding/models/onboarding_draft.dart';
import '../config/app_config.dart';
import 'auth_service.dart';

class ProfileServiceException implements Exception {
  const ProfileServiceException(this.code);

  final String code;

  @override
  String toString() => code;
}

/// Saves onboarding answers to the signed-in user's profile.
class ProfileService {
  ProfileService({http.Client? client}) : _client = client ?? http.Client();

  static final ProfileService instance = ProfileService();

  final http.Client _client;
  Future<bool> _inFlight = Future.value(true);
  final List<void Function()> _profilePhotoListeners = [];

  void addProfilePhotoListener(void Function() listener) {
    _profilePhotoListeners.add(listener);
  }

  void removeProfilePhotoListener(void Function() listener) {
    _profilePhotoListeners.remove(listener);
  }

  void _notifyProfilePhotoChanged() {
    for (final listener in List<void Function()>.of(_profilePhotoListeners)) {
      listener();
    }
  }

  /// Saves are queued in order. Returns false if the profile or pending photo
  /// could not be saved.
  Future<bool> saveDraft(OnboardingDraft draft) {
    final session = AuthService.instance.session;
    if (session == null) return Future.value(false);

    final payload = profilePayload(draft);

    _inFlight = _inFlight.then((_) async {
      final photoSaved = await _syncPhoto(session.accessToken, draft);
      final profileSaved = await _put(session.accessToken, payload);
      return photoSaved && profileSaved;
    });
    return _inFlight;
  }

  /// Saved profile for the signed-in user. Null when signed out or unreachable.
  Future<Map<String, dynamic>?> fetchProfile() async {
    final session = AuthService.instance.session;
    if (session == null) return null;
    try {
      final response = await _client
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile'),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, session.accessToken);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      final profile = decoded['profile'];
      if (profile is! Map<String, dynamic>) return null;
      return profile;
    } catch (_) {
      return null;
    }
  }

  /// Loads a profile for authenticated views without hiding API failures.
  Future<Map<String, dynamic>?> fetchProfileForPortfolio() async {
    final session = AuthService.instance.session;
    if (session == null || session.accessToken.isEmpty) {
      throw const ProfileServiceException('unauthorized');
    }
    try {
      final response = await _client
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile'),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 401) {
        await _clearSessionOnUnauthorized(response, session.accessToken);
        throw const ProfileServiceException('unauthorized');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ProfileServiceException('request_failed');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ProfileServiceException('bad_response');
      }
      final profile = decoded['profile'];
      if (profile == null) return null;
      if (profile is! Map) {
        throw const ProfileServiceException('bad_response');
      }
      return Map<String, dynamic>.from(profile);
    } on ProfileServiceException {
      rethrow;
    } on TimeoutException {
      throw const ProfileServiceException('timeout');
    } on FormatException {
      throw const ProfileServiceException('bad_response');
    } catch (_) {
      throw const ProfileServiceException('unreachable');
    }
  }

  /// Returns true when a profile exists, false when onboarding is incomplete,
  /// and null when the profile service could not be reached.
  Future<bool?> hasProfile() async {
    final session = AuthService.instance.session;
    if (session == null) return null;
    try {
      final response = await _client
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile'),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, session.accessToken);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      return decoded['profile'] is Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchProfileState() async {
    final session = AuthService.instance.session;
    if (session == null) return null;
    try {
      final response = await _client
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile'),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, session.accessToken);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastRoute(String route) async {
    final session = AuthService.instance.session;
    if (session == null) return;
    try {
      final response = await _client
          .put(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile'),
            headers: {
              'Authorization': 'Bearer ${session.accessToken}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'last_route': route}),
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, session.accessToken);
    } catch (_) {
      // Route persistence must not block navigation.
    }
  }

  Future<void> _clearSessionOnUnauthorized(
    http.Response response,
    String accessToken,
  ) async {
    if (response.statusCode == 401 &&
        AuthService.instance.session?.accessToken == accessToken) {
      await AuthService.instance.clearSession();
    }
  }

  Future<Uint8List?> downloadPhoto(String url) async {
    try {
      final response = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      if (response.bodyBytes.length > maxPhotoBytes) return null;
      return response.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  /// Fields that are actually filled in. Empty values are left out so a blank
  /// form cannot overwrite a saved profile. The assembly label is stored on
  /// its own; [OnboardingDraft.designation] is the leader's role.
  static Map<String, dynamic> profilePayload(OnboardingDraft draft) {
    final text = <String, String?>{
      'full_name': draft.leaderName,
      'designation': draft.designation,
      'assembly_constituency': draft.assemblyConstituency,
      'organization': draft.party,
      'country': draft.country,
      'state_region': draft.stateRegion,
      'constituency': draft.constituency,
      'public_contact': draft.publicContact,
      'contact_email': draft.email,
      'language':
          draft.preferredLanguage.isNotEmpty
              ? draft.preferredLanguage
              : draft.selectedLanguage,
      'selected_domain': draft.selectedDomain,
      'website_template': draft.websiteTemplate,
      'booth_number': draft.boothNumber,
      'booth_name': draft.boothName,
    };
    return <String, dynamic>{
      for (final entry in text.entries)
        if (entry.value != null && entry.value!.isNotEmpty)
          entry.key: entry.value,
      if (draft.assemblyConstituencyId != null)
        'assembly_constituency_id': draft.assemblyConstituencyId,
      if (draft.socialChannels.isNotEmpty)
        'social_channels': draft.socialChannels.toList(),
      if (draft.additionalProfile.isNotEmpty)
        'additional_profile': draft.additionalProfile,
    };
  }

  static const maxPhotoBytes = 2 * 1024 * 1024;

  /// JPEG, PNG, or WebP from the file bytes. Null for anything else.
  static String? photoContentType(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  /// Fills only fields the user has not already typed in this session.
  static String? photoUrlFromProfile(Map<String, dynamic> profile) {
    final url = profile['profile_photo_url'];
    if (url is! String || url.trim().isEmpty) return null;
    final normalizedUrl = url.trim();
    final updatedAt = profile['updated_at'];
    if (updatedAt is! String || updatedAt.trim().isEmpty) {
      return normalizedUrl;
    }

    final uri = Uri.tryParse(normalizedUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return normalizedUrl;
    }
    return uri
        .replace(
          queryParameters: {...uri.queryParameters, 'v': updatedAt.trim()},
        )
        .toString();
  }

  static void applyProfile(
    OnboardingDraft draft,
    Map<String, dynamic> profile,
  ) {
    void fill(String key, String current, void Function(String value) set) {
      final value = profile[key];
      if (current.trim().isNotEmpty ||
          value is! String ||
          value.trim().isEmpty) {
        return;
      }
      set(value.trim());
    }

    fill('full_name', draft.leaderName, (value) => draft.leaderName = value);
    fill('organization', draft.party, (value) => draft.party = value);
    final assembly = profile['assembly_constituency'];
    final storedRole = profile['designation'];
    if (assembly is String && assembly.trim().isNotEmpty) {
      if (draft.assemblyConstituency.trim().isEmpty) {
        draft.assemblyConstituency = assembly.trim();
      }
      if (draft.designation.trim().isEmpty &&
          storedRole is String &&
          storedRole.trim().isNotEmpty) {
        draft.designation = storedRole.trim();
      }
    } else if (storedRole is String &&
        storedRole.trim().isNotEmpty &&
        draft.assemblyConstituency.trim().isEmpty) {
      // Profiles saved before the assembly column stored the label here.
      draft.assemblyConstituency = storedRole.trim();
    }
    fill('contact_email', draft.email, (value) => draft.email = value);
    fill('country', draft.country, (value) => draft.country = value);
    fill(
      'state_region',
      draft.stateRegion,
      (value) => draft.stateRegion = value,
    );
    fill(
      'constituency',
      draft.constituency,
      (value) => draft.constituency = value,
    );
    fill(
      'public_contact',
      draft.contactNumber,
      (value) => draft.contactNumber = value,
    );
    fill(
      'booth_number',
      draft.boothNumber,
      (value) => draft.boothNumber = value,
    );
    fill('booth_name', draft.boothName, (value) => draft.boothName = value);
    fill(
      'language',
      draft.preferredLanguage,
      (value) => draft.preferredLanguage = value,
    );
    final additional = profile['additional_profile'];
    if (draft.additionalProfile.isEmpty && additional is Map) {
      draft.additionalProfile = Map<String, dynamic>.from(additional);
    }
    if (!draft.photoPendingUpload && !draft.photoRemoved) {
      final oldPhotoBytes = draft.photoBytes;
      final oldPhotoUrl = draft.profilePhotoUrl;
      final nextPhotoUrl = photoUrlFromProfile(profile) ?? '';
      final keepPhotoBytes =
          oldPhotoBytes != null &&
          oldPhotoUrl.isNotEmpty &&
          nextPhotoUrl.isNotEmpty &&
          _photoReferenceKey(oldPhotoUrl) == _photoReferenceKey(nextPhotoUrl);
      draft
        ..photoBytes = keepPhotoBytes ? oldPhotoBytes : null
        ..profilePhotoUrl = nextPhotoUrl;
      if ((!keepPhotoBytes && oldPhotoBytes != null) ||
          oldPhotoUrl != draft.profilePhotoUrl) {
        instance._notifyProfilePhotoChanged();
      }
    }
  }

  static String _photoReferenceKey(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return url.trim();
    final query = Map<String, String>.of(uri.queryParameters)..remove('v');
    return uri.replace(queryParameters: query).toString();
  }

  Future<bool> _syncPhoto(String token, OnboardingDraft draft) async {
    if (draft.photoPendingUpload) {
      final bytes = draft.photoBytes;
      if (bytes == null) return false;
      final uploaded = await _uploadPhoto(token, bytes);
      if (uploaded == null || uploaded.isEmpty) return false;
      draft
        ..profilePhotoUrl = uploaded
        ..photoPendingUpload = false
        ..photoRemoved = false;
      _notifyProfilePhotoChanged();
      return true;
    }
    if (draft.photoRemoved) {
      final removed = await _deletePhoto(token);
      if (!removed) return false;
      draft
        ..profilePhotoUrl = ''
        ..photoRemoved = false;
      _notifyProfilePhotoChanged();
    }
    return true;
  }

  Future<String?> _uploadPhoto(String token, Uint8List bytes) async {
    final type = photoContentType(bytes);
    if (type == null || bytes.length > maxPhotoBytes) return null;
    try {
      final response = await _client
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile/photo'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': type},
            body: bytes,
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, token);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return '';
      final profile = decoded['profile'];
      if (profile is! Map<String, dynamic>) return '';
      return photoUrlFromProfile(profile) ?? '';
    } catch (_) {
      return null;
    }
  }

  Future<bool> _deletePhoto(String token) async {
    try {
      final response = await _client
          .delete(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile/photo'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, token);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _put(String token, Map<String, dynamic> payload) async {
    try {
      final response = await _client
          .put(
            Uri.parse('${AppConfig.apiBaseUrl}/api/profile'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));
      await _clearSessionOnUnauthorized(response, token);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
