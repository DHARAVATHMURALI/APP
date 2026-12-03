// lib/providers/auth_provider.dart
//
// Handles WhatsApp OTP authentication flow:
//   1. User enters mobile number  → sendOtp()
//   2. User enters OTP            → verifyOtp()
//   3. JWT stored in SharedPreferences
//   4. isLoggedIn = true  →  app proceeds to feed
//
// The JWT is sent with every API call as `Authorization: Bearer <token>`.

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/auth_model.dart';
import '../services/notification_service.dart';

enum AuthState {
  initial, // just launched, haven't checked prefs yet
  unauthenticated,
  otpSent, // OTP was requested, waiting for user to enter it
  verifying, // verifying OTP with server
  authenticated,
  error,
}

class AuthProvider extends ChangeNotifier {
  static const _keyToken = 'sv_auth_token';
  static const _keyUserId = 'sv_auth_user_id';
  static const _keyMobile = 'sv_auth_mobile';
  static const _keyName = 'sv_auth_name';
  static const _keySessionLoggedIn = 'sv_session_logged_in';

  // ── State ─────────────────────────────────────────────────────────────────
  AuthState _state = AuthState.initial;
  AuthUser? _user;
  String? _pendingMobile; // mobile during OTP flow
  String? _errorMessage;
  bool _sendingOtp = false;

  // ── Getters ───────────────────────────────────────────────────────────────
  AuthState get state => _state;
  AuthUser? get user => _user;
  String? get pendingMobile => _pendingMobile;
  String? get errorMessage => _errorMessage;
  bool get isLoggedIn => _state == AuthState.authenticated && _user != null;
  bool get sendingOtp => _sendingOtp;

  String? get token => _user?.token;
  String? get userId => _user?.id;

  // ── Init ──────────────────────────────────────────────────────────────────

  AuthProvider() {
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_keyToken);
    final userId = prefs.getString(_keyUserId);
    final mobile = prefs.getString(_keyMobile);
    final sessionLoggedIn = prefs.getBool(_keySessionLoggedIn) ?? false;

    if (token != null && token.isNotEmpty && userId != null) {
      _user = AuthUser(
        id: userId,
        mobile: mobile ?? '',
        name: prefs.getString(_keyName),
        token: token,
      );
      _state = AuthState.authenticated;
    } else if (sessionLoggedIn && mobile != null && mobile.isNotEmpty) {
      _user = AuthUser(
        id: 'local-session-user',
        mobile: mobile,
        name: prefs.getString(_keyName),
        token: '',
      );
      _state = AuthState.authenticated;
    } else {
      _state = AuthState.unauthenticated;
    }
    notifyListeners();
  }

  // ── Step 1: Request OTP ───────────────────────────────────────────────────

  /// Calls the backend to send a WhatsApp OTP to [mobile].
  /// Uses [apiService] (lambda) to avoid circular dependency with SettingsProvider.
  Future<bool> sendOtp({
    required String mobile,
    required Future<bool> Function(String mobile) sendOtpFn,
  }) async {
    _sendingOtp = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final success = await sendOtpFn(mobile);
      if (success) {
        _pendingMobile = mobile;
        _state = AuthState.otpSent;
        notifyListeners();
        return true;
      } else {
        _errorMessage = 'Network error, please try again later';
        _state = AuthState.unauthenticated;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _errorMessage = 'Network error: $e';
      _state = AuthState.unauthenticated;
      notifyListeners();
      return false;
    } finally {
      _sendingOtp = false;
      notifyListeners();
    }
  }

  // ── Step 2: Verify OTP ────────────────────────────────────────────────────

  /// Verifies the OTP. On success, stores the JWT and marks user authenticated.
  Future<bool> verifyOtp({
    required String otp,
    required Future<Map<String, dynamic>?> Function({
      required String mobileNumber,
      required String otp,
    }) verifyOtpFn,
  }) async {
    if (_pendingMobile == null) return false;

    _state = AuthState.verifying;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = await verifyOtpFn(
        mobileNumber: _pendingMobile!,
        otp: otp,
      );

      if (data != null) {
        _user = AuthUser.fromJson(data);
        _state = AuthState.authenticated;
        await _persistSession(_user!);
        notifyListeners();
        return true;
      } else {
        _errorMessage = 'Invalid OTP. Please check and try again.';
        _state = AuthState.otpSent;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _errorMessage = 'Verification failed: $e';
      _state = AuthState.otpSent;
      notifyListeners();
      return false;
    }
  }

  // ── Logout ────────────────────────────────────────────────────────────────

  Future<void> logout() async {
    _user = null;
    _pendingMobile = null;
    _errorMessage = null;
    _state = AuthState.unauthenticated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyToken);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyMobile);
    await prefs.remove(_keyName);
    await prefs.remove(_keySessionLoggedIn);
    try {
      await NotificationService.instance.unregisterConfiguredDevice();
      await FirebaseMessaging.instance.deleteToken();
      print('[FB] FCM token deleted');
    } catch (_) {
      // Non-critical: don't block logout if FCM token deletion fails
    }
    notifyListeners();
  }

  Future<void> markLoggedInSession({
    required String mobile,
    String? name,
  }) async {
    _user = AuthUser(
      id: 'local-session-user',
      mobile: mobile,
      name: name,
      token: '',
    );
    _state = AuthState.authenticated;
    _errorMessage = null;
    _pendingMobile = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySessionLoggedIn, true);
    await prefs.setString(_keyMobile, mobile);
    if (name != null && name.trim().isNotEmpty) {
      await prefs.setString(_keyName, name.trim());
    }
    notifyListeners();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<void> _persistSession(AuthUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyToken, user.token);
    await prefs.setString(_keyUserId, user.id);
    await prefs.setString(_keyMobile, user.mobile);
    if (user.name != null) await prefs.setString(_keyName, user.name!);
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
