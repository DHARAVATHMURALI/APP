// lib/services/api_service.dart
//
// REST API client for the Suraksha Voice backend.
// Configure server URL and API key from SettingsProvider.
//
// Endpoints:
//   GET  {baseUrl}/announcements/recent       → List<TrainAnnouncementResponse>
//   POST {baseUrl}/announcements/{id}/played  → Mark as played

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/congestion_alert.dart';
import '../models/train_announcement.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  const ApiException(this.statusCode, this.message);

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiService {
  final String baseUrl;
  final String apiKey;

  // Timeout for all requests
  static const _timeout = Duration(seconds: 60);

  ApiService({
    required this.baseUrl,
    required this.apiKey,
  });

  // ── Headers ───────────────────────────────────────────────────────────────

  Map<String, String> _headers({String? authToken}) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (apiKey.isNotEmpty) 'X-API-Token': apiKey,
        if (authToken != null && authToken.isNotEmpty)
          'Authorization': 'Bearer $authToken',
      };

  // ── Firebase Cloud Messaging device registration ──────────────────────────

  Future<void> registerFcmDevice({
    required String fcmToken,
    String? authToken,
    String? userId,
    String? mobile,
  }) async {
    final uri = Uri.parse('$baseUrl/notifications/register-device');
    final body = json.encode({
      'token': fcmToken,
      'fcmToken': fcmToken,
      'platform': 'android',
      if (userId != null && userId.isNotEmpty) 'userId': userId,
      if (mobile != null && mobile.isNotEmpty) 'mobile': mobile,
      'phoneNumber': mobile ?? '',
    });

    final response = await http
        .post(uri, headers: _headers(authToken: authToken), body: body)
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        'Failed to register FCM device: ${response.reasonPhrase}',
      );
    }
  }

  Future<void> unregisterFcmDevice({
    required String fcmToken,
    String? authToken,
    String? userId,
    String? mobile,
  }) async {
    final uri = Uri.parse('$baseUrl/notifications/unregister-device');
    final body = json.encode({
      'token': fcmToken,
      'fcmToken': fcmToken,
      if (userId != null && userId.isNotEmpty) 'userId': userId,
      if (mobile != null && mobile.isNotEmpty) 'mobile': mobile,
      'phoneNumber': mobile ?? '',
    });

    final response = await http
        .post(uri, headers: _headers(authToken: authToken), body: body)
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        'Failed to unregister FCM device: ${response.reasonPhrase}',
      );
    }
  }

  // ── Fetch recent announcements ────────────────────────────────────────────

  /// Returns the full list of train announcements from the backend.
  /// Throws [ApiException] on non-2xx response.
  /// Pass [authToken] (JWT) to authenticate the request when logged in.
  Future<List<TrainAnnouncementResponse>> fetchRecentAnnouncements({
    String? authToken,
  }) async {
    final uri = Uri.parse('$baseUrl/announcements/recent');

    debugPrint('── ANNOUNCEMENTS API ───────────────────────');
    debugPrint('[API] URL     : $uri');
    debugPrint('[API] Method  : GET');
    debugPrint('[API] Headers : ${_headers(authToken: authToken)}');

    try {
      final response = await http
          .get(uri, headers: _headers(authToken: authToken))
          .timeout(_timeout);

      debugPrint('[API] Status  : ${response.statusCode}');
      debugPrint('[API] Body    : ${response.body}');

      if (response.statusCode == 200) {
        final dynamic decoded = json.decode(response.body);

        // Backend may return a JSON array OR {"data": [...]}
        List<dynamic> items;
        if (decoded is List) {
          items = decoded;
          debugPrint('[API] Shape   : JSON array — ${items.length} item(s)');
        } else if (decoded is Map && decoded.containsKey('data')) {
          items = decoded['data'] as List<dynamic>;
          debugPrint(
              '[API] Shape   : {data:[]} wrapper — ${items.length} item(s)');
        } else {
          debugPrint('[API] ✗ Unexpected response shape: $decoded');
          throw const ApiException(200, 'Unexpected response shape');
        }

        final result = items
            .whereType<Map<String, dynamic>>()
            .map(TrainAnnouncementResponse.fromJson)
            .toList();
        debugPrint('[API] ✓ Parsed ${result.length} announcement(s)');
        debugPrint('────────────────────────────────────────────');
        return result;
      } else {
        debugPrint(
            '[API] ✗ Non-200 response: ${response.statusCode} ${response.reasonPhrase}');
        debugPrint('────────────────────────────────────────────');
        throw ApiException(
          response.statusCode,
          'Failed to fetch announcements: ${response.reasonPhrase}',
        );
      }
    } catch (e) {
      if (e is ApiException) rethrow;
      debugPrint('[API] ✗ Network/timeout error: $e');
      debugPrint('────────────────────────────────────────────');
      rethrow;
    }
  }

  Future<List<CongestionAlert>> fetchCongestionAlerts({
    String? authToken,
  }) async {
    final uri = Uri.parse('$baseUrl/announcements/congestion');

    debugPrint('── CONGESTION ALERTS API ───────────────────');
    debugPrint('[API] URL     : $uri');
    debugPrint('[API] Method  : GET');
    debugPrint('[API] Headers : ${_headers(authToken: authToken)}');

    try {
      final response = await http
          .get(uri, headers: _headers(authToken: authToken))
          .timeout(_timeout);

      debugPrint('[API] Status  : ${response.statusCode}');
      debugPrint('[API] Body    : ${response.body}');

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is! List) {
          debugPrint('[API] ✗ Unexpected congestion response shape: $decoded');
          debugPrint('────────────────────────────────────────────');
          throw const ApiException(
              200, 'Unexpected congestion alert response shape');
        }
        final result = decoded
            .whereType<Map<String, dynamic>>()
            .map(CongestionAlert.fromJson)
            .toList();
        debugPrint('[API] ✓ Parsed ${result.length} congestion alert(s)');
        debugPrint('────────────────────────────────────────────');
        return result;
      }

      debugPrint(
          '[API] ✗ Non-200 response: ${response.statusCode} ${response.reasonPhrase}');
      debugPrint('────────────────────────────────────────────');
      throw ApiException(
        response.statusCode,
        'Failed to fetch congestion alerts: ${response.reasonPhrase}',
      );
    } catch (e) {
      if (e is ApiException) rethrow;
      debugPrint('[API] ✗ Network/timeout error: $e');
      debugPrint('────────────────────────────────────────────');
      rethrow;
    }
  }

  // ── Mark as played ────────────────────────────────────────────────────────

  /// Notifies the backend that a specific announcement type was played.
  Future<void> markAsPlayed(
    String trainId,
    AnnouncementType type, {
    String? authToken,
  }) async {
    final uri = Uri.parse('$baseUrl/announcements/$trainId/played');

    final body = json.encode({'type': type.jsonKey});

    final response = await http
        .post(uri, headers: _headers(authToken: authToken), body: body)
        .timeout(_timeout);

    if (response.statusCode != 200 && response.statusCode != 204) {
      // Non-critical: ignore silently in production
    }
  }

  // ── GPS location update ───────────────────────────────────────────────────

  /// Sends the current GPS coordinates to the backend.
  /// Called on app launch and every 15 minutes.
  Future<void> postLocation({
    required double lat,
    required double lng,
    required DateTime timestamp,
    String? authToken,
    String? userId,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/location/update');
      final body = json.encode({
        'lat': lat,
        'lng': lng,
        'timestamp': timestamp.toUtc().toIso8601String(),
        if (userId != null) 'userId': userId,
      });
      await http
          .post(uri, headers: _headers(authToken: authToken), body: body)
          .timeout(_timeout);
    } catch (_) {
      // Non-critical: GPS posting failure must not break the app
    }
  }

  // ── Send OTP (with location) ─────────────────────────────────────────────

  /// POST /send-otp — sends phone + lat/long, triggers WhatsApp OTP.
  /// Throws [ApiException] on failure.
  Future<String> sendOtpWithLocation({
    required String phoneNumber,
    required double latitude,
    required double longitude,
    required String platform,
  }) async {
    final uri = Uri.parse('$baseUrl/send-otp');
    final body = json.encode({
      'phoneNumber': phoneNumber,
      'latitude': latitude,
      'longitude': longitude,
      'platform': platform,
    });

    debugPrint('── SEND OTP API ───────────────────────────');
    debugPrint('URL: $uri');
    debugPrint('Headers: ${_headers()}');
    debugPrint('Body: $body');

    try {
      final response = await http
          .post(uri, headers: _headers(), body: body)
          .timeout(_timeout);

      debugPrint('Response [${response.statusCode}]: ${response.body}');

      final decoded = _decodeBody(response);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded['message'] as String? ?? 'OTP sent';
      }
      final msg = decoded['message'] as String? ??
          decoded['error'] as String? ??
          decoded['detail'] as String? ??
          'Network error, please try again later (${response.statusCode})';
      throw ApiException(response.statusCode, msg);
    } catch (e) {
      debugPrint('── SEND OTP ERROR ─────────────────────────');
      debugPrint('Error type: ${e.runtimeType}');
      debugPrint('Error: $e');
      rethrow;
    }
  }

  // ── Verify OTP ──────────────────────────────────────────────────────────

  /// POST /verify-otp — verifies the 6-digit code.
  /// Returns the full decoded response map (includes firebase_token).
  /// Throws [ApiException] on failure.
  Future<Map<String, dynamic>> verifyOtpDirect({
    required String phoneNumber,
    required String otp,
  }) async {
    final uri = Uri.parse('$baseUrl/verify-otp');
    final body = json.encode({
      'phoneNumber': phoneNumber,
      'otp': otp,
    });

    debugPrint('── VERIFY OTP API ─────────────────────────');
    debugPrint('URL: $uri');
    debugPrint('Headers: ${_headers()}');
    debugPrint('Body: $body');

    try {
      final response = await http
          .post(uri, headers: _headers(), body: body)
          .timeout(_timeout);

      debugPrint('Response [${response.statusCode}]: ${response.body}');

      final decoded = _decodeBody(response);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded;
      }
      final msg = decoded['message'] as String? ??
          decoded['error'] as String? ??
          decoded['detail'] as String? ??
          'OTP verification failed (${response.statusCode})';
      throw ApiException(response.statusCode, msg);
    } catch (e) {
      debugPrint('── VERIFY OTP ERROR ───────────────────────');
      debugPrint('Error type: ${e.runtimeType}');
      debugPrint('Error: $e');
      rethrow;
    }
  }

  /// Safely decode JSON body, returning empty map on failure.
  Map<String, dynamic> _decodeBody(http.Response response) {
    try {
      return json.decode(response.body) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  // ── Legacy location-based login (commented out) ─────────────────────────
  // Future<String> loginWithLocation({ ... }) async { ... }

  // ── Legacy auth endpoints (commented out) ───────────────────────────────
  // Future<bool> sendOtp(String mobileNumber) async { ... }
  // Future<Map<String, dynamic>?> verifyOtp({ ... }) async { ... }

  // ── Connection test ───────────────────────────────────────────────────────

  /// Returns true if the server responds with HTTP 200.
  Future<bool> testConnection() async {
    try {
      final uri = Uri.parse('$baseUrl/health');
      final response = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      // Try the announcements endpoint as fallback health check
      try {
        final uri = Uri.parse('$baseUrl/announcements/recent');
        final response = await http
            .get(uri, headers: _headers())
            .timeout(const Duration(seconds: 8));
        return response.statusCode == 200 || response.statusCode == 401;
      } catch (_) {
        return false;
      }
    }
  }
}
