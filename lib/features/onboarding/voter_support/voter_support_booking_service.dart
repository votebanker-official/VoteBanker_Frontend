import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/services/auth_service.dart';
import 'voter_support_booking.dart';

class VoterSupportBookingException implements Exception {
  const VoterSupportBookingException(this.code);

  final String code;
}

class VoterSupportBookingService {
  VoterSupportBookingService({http.Client? client, this.baseUrls = const []})
    : _client = client ?? http.Client();

  static final instance = VoterSupportBookingService();

  final http.Client _client;
  final List<String> baseUrls;

  Future<VoterSupportBooking> createBooking({
    required String idempotencyKey,
  }) async {
    final session = AuthService.instance.session;
    if (session == null ||
        session.accessToken.isEmpty ||
        session.userId.isEmpty) {
      throw const VoterSupportBookingException('unauthorized');
    }

    var networkError = 'unreachable';
    for (final base in _bases) {
      http.Response response;
      try {
        response = await _client
            .post(
              Uri.parse('$base/api/voter-support/bookings'),
              headers: {
                'Authorization': 'Bearer ${session.accessToken}',
                'Content-Type': 'application/json',
                'Idempotency-Key': idempotencyKey,
              },
              body: '{}',
            )
            .timeout(const Duration(seconds: 25));
      } on TimeoutException {
        networkError = 'timeout';
        continue;
      } on http.ClientException {
        networkError = 'unreachable';
        continue;
      }

      if (response.statusCode == 404) continue;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw VoterSupportBookingException(_errorCode(response));
      }

      try {
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic> ||
            decoded['booking'] is! Map<String, dynamic>) {
          throw const FormatException('Invalid booking response');
        }
        final booking = VoterSupportBooking.fromJson(
          decoded['booking'] as Map<String, dynamic>,
        );
        if (booking.userId != session.userId) {
          throw const FormatException('Booking belongs to another user');
        }
        return booking;
      } on FormatException {
        throw const VoterSupportBookingException('bad_response');
      }
    }
    if (networkError != 'unreachable') {
      throw VoterSupportBookingException(networkError);
    }
    throw const VoterSupportBookingException('endpoint_unavailable');
  }

  List<String> get _bases =>
      baseUrls.isNotEmpty ? baseUrls : AppConfig.debugApiBases();

  String _errorCode(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } on FormatException {
      return 'request_failed';
    }
    return switch (response.statusCode) {
      401 => 'unauthorized',
      400 => 'invalid_request',
      _ => 'request_failed',
    };
  }
}
